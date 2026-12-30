# Architecture Decision Records (ADRs) — Project Terrarium

All architectural decisions are grounded in **Blood `v0.0.27`** (MIT) and a strictly **100% open-source** toolchain.

---

## ADR-001: `@derive(Copy, std.SoA)` Columnar Memory Layout + Zero-`unsafe` `std.simd.f32x8` Physics

- **Status:** Accepted
- **Date:** 2026-12-30
- **Context:**
  Stepping 100,000 artificial-life organisms alongside a virtual terminal emulator (`vt`), `bsqlite` delta persistence, and a 120 FPS (`< 8.33ms` frame budget) GPU UI cannot tolerate garbage-collection pauses, per-entity heap allocations, or Array-of-Structures (AoS) cache-line waste (loading unused `genome_idx`/`pc` bytes during position integration). At the same time, Blood's pre-alpha ownership safety model prioritizes zero `std.Unsafe` in application logic.
- **Decision:**
  1. Annotate `Organism` with `@derive(Copy, Eq, Show, std.SoA)` so the compiler automatically emits `Organism.SoA` backed by contiguous `Vec<F>` columns (`x`, `y`, `vx`, `vy`, `energy`, `genome_idx`, `pc`) sealed to the simulation namespace, exposing zero-copy slices via `view_of` and `view_of_mut`.
  2. Implement kinematics, drag, grid clamping, and metabolic decay using 8-wide `std.simd.f32x8.load_slice` and `std.simd.f32x8.store_slice` vector loops with an exact scalar tail for `n % 8` remainder entities, using zero `std.Unsafe` blocks.
  3. Enforce `@budget(max_heap_allocs: 0, max_buffer_copies: 0)` in steady-state unit test wrappers to prevent accidental regressions.
- **Consequences:**
  - **Positive:** Maximizes L1/L2 cache density (32 bytes per 8-lane `f32x8` load), allows LLVM to hoist bounds checks and emit AVX2 / NEON / Wasm SIMD128 instructions safely, and eliminates heap churn in the hot loop.
  - **Trade-off:** Removing dead organisms or dynamically compacting slots requires `Organism.SoA.swap_remove(i)` across all 7 column vectors (or keeping dead slots dormant at `energy == 0.0` until recycled).

---

## ADR-002: Strict Fixed-Timestep (`1/120s`) & IEEE-754 Exact Operations for Native/`wasm32` Parity

- **Status:** Accepted
- **Date:** 2026-12-30
- **Context:**
  Time-scrubbing (`seek(T)`) and live WebSocket browser mirroring (`wasm32`) require x86-64, ARM64, Blood's test VM, and browser WebAssembly engines to compute bit-identical `Organism.SoA` trajectories from the same initial seed and `DeltaEvent` stream. Wall-clock `dt` jitter, OS entropy, hardware-specific fused-multiply-add (`fma`) rounding differences vs. unfused scalar tail arithmetic, or Approximate libm transcendentals (`sin`/`cos`) would cause cumulative butterfly-effect divergence.
- **Decision:**
  1. Ban wall-clock timers and OS RNG from all core simulation modules (`sim_*`, `term_*`).
  2. Advance simulation state in discrete fixed increments of `FIXED_DT = 1.0f32 / 120.0f32` driven by an outer host frame-pacing accumulator.
  3. Drive all stochastic operations (world seeding and `.Mutate` opcodes) exclusively from an explicit `std.Tape` initialized via `std.tape.fresh(seed)`.
  4. Restrict core kinematics to IEEE-754 deterministic basic operations (`add`, `sub`, `mul`, `min`, `max`, `clamp`) identically expressed in `std.simd.f32x8` and the scalar tail (avoiding `fma` in `step_physics_simd` unless paired with identical scalar rounding, and banning platform-libm transcendentals).
  5. Compute a canonical little-endian 32-byte `std.hash.Blake3` digest (`world_state_hash`) at every 120-tick keyframe to prove cross-target parity continuously.
- **Consequences:**
  - **Positive:** Guarantees bit-identical replay across Windows, Linux, macOS, Blood VM, and Chrome/Firefox `wasm32`, while unlocking Blood's automatic `bt1_...` failure shrinking in `blood test`.
  - **Trade-off:** Host UI shells must accumulate real elapsed nanoseconds and step 0, 1, or `<= MAX_STEPS_PER_FRAME` discrete ticks per render frame.

---

## ADR-003: Keyframe + Delta Event Sourcing in `bsqlite` with `std.compress.zstd`

- **Status:** Accepted
- **Date:** 2026-12-30
- **Context:**
  Persisting raw uncompressed snapshots of 100,000 organisms (`~2.1 MB/tick` + `heat_grid` + `vt` cells) at 120 FPS would write `> 250 MB/s` to disk. Conversely, logging only deltas from tick `0` would make seeking to tick `50,000` take hundreds of milliseconds, violating our `< 10ms` scrub latency requirement.
- **Decision:**
  1. Store full snapshots (`Keyframe`) once every `KEYFRAME_INTERVAL = 120` ticks (1 second of wall time) compressed via Blood's pure standard-library Zstandard codec (`std.compress.zstd.compress`), alongside serialized `std.Tape` state and the 32-byte Blake3 `state_hash`.
  2. Between keyframes, persist only external causal inputs (`DeltaEvent`: `PTY_OUT`, `KEY_IN`, `RESIZE`, `MUTATE_INJECT`) batched in a single `bsqlite.Database.transaction` per frame under `PRAGMA journal_mode = WAL`.
  3. Implement `seek(timeline_id, T)` by querying `idx_keyframes_seek` (`tick <= T ORDER BY tick DESC LIMIT 1`), decompressing the keyframe, and replaying at most `119` ticks headlessly.
  4. Represent forked timelines ("parallel universes") via self-referential `(parent_timeline_id, fork_tick)` metadata + an immediate anchor keyframe at `fork_tick`, leaving parent timelines 100% immutable.
- **Consequences:**
  - **Positive:** Bounded `<= 119`-tick worst-case replay guarantees `< 10ms` random-access scrubbing regardless of session length, tiny storage footprint, `O(1)` timeline branching, and 100% in-memory unit testability via `provide { std.sys.MemFs }` (because `bsqlite.Database` only requires `needs { std.sys.Fs }`).
  - **Trade-off:** Requires maintaining a versioned, little-endian binary snapshot codec for `World`, `TermPane`, and `std.Tape`.

---

## ADR-004: Compile-Time Capability Isolation (`needs` / `provide`) & FFI Containment

- **Status:** Accepted
- **Date:** 2026-12-30
- **Context:**
  Blood `v0.0.27` is pre-alpha: runtime traps (exit code 101) bypass `defer`/`errdefer`, and OS pseudo-terminal spawning (`pty`) and native GPU windows (`ui`) require `ffi` grants, whereas `wasm32` targets cannot link POSIX/Win32 OS PTY APIs.
- **Decision:**
  1. Keep all simulation (`sim_*`), virtual terminal (`term_*`), snapshot/protocol (`store_snapshot`, `net_protocol`), and declarative scene (`ui_scene`, `ui_scrubber`) modules strictly pure (zero `ffi`, zero `std.Unsafe`, zero OS `needs`).
  2. Isolate persistence behind `needs { std.sys.Fs }` (`bsqlite`), and isolate PTY I/O, frame timing, and network delta streaming behind narrow typed Blood services (`PtyIo`, `FrameClock`, `DeltaStream`).
  3. Wire `.Live` OS implementations (`std.sys.Host`, `pty`, `ui.app`, `http`) exclusively at the thin native entrypoint (`main.blood`), wire browser adapters (`ui.web`) at `wasm_main.blood`, and wire deterministic `.Scripted`/`.Memory` layers (`std.sys.MemFs`, `std.tasks.Tasks.Deterministic`) in `*_tests.blood`.
- **Consequences:**
  - **Positive:** The entire engine—including SQLite persistence, multi-pane terminal emulation, time-scrubbing, and WebSocket mirror healing—runs headlessly at 1,000x real-time speed in `blood test`, and the core compiles cleanly to `wasm32`.
  - **Trade-off:** Requires defining explicit service interfaces (`PtyIo`, `FrameClock`, `DeltaStream`) between the host entrypoint and session controller.

---

## ADR-005: Bounded 16-Instruction Bytecode VM (`[Op; 16]`, 1 Instruction/Tick)

- **Status:** Accepted
- **Date:** 2026-12-30
- **Context:**
  Allowing organisms to evolve arbitrary Turing-complete scripts with unbounded loops per tick across 100,000 entities would cause frame-time spikes, halting-problem hangs, and heap-allocation churn.
- **Decision:**
  Encode each `Genome` as a fixed-size `[Op; 16]` value array (`Nop`, `SenseHeat`, `ThrustX(i8)`, `ThrustY(i8)`, `Feed`, `JmpIfLow(u8)`, `Mutate`) and execute **strictly 1 instruction per living organism per tick**, wrapping the program counter via bitmask (`pc = (pc + 1u8) & 15u8`).
- **Consequences:**
  - **Positive:** Hard `O(N)` worst-case VM execution time per tick, zero stack/heap allocations, zero risk of intra-tick infinite loops (even on `JmpIfLow(0)`), and fixed 32-byte/64-byte inline serialization per genome.
  - **Trade-off:** Multi-step behaviors (sense -> feed -> thrust -> loop) emerge across consecutive 120 Hz ticks rather than within a single tick.

---

## ADR-006: Thin Delta-Streaming Wire Protocol (`< 1 KB/tick`) with Self-Healing Blake3 Heartbeats

- **Status:** Accepted
- **Date:** 2026-12-30
- **Context:**
  Streaming 100,000 organism positions (`x, y, energy` = 1.2 MB/frame) over WebSockets at 120 FPS would require `~1.15 Gbps` per browser viewer, saturating local networks.
- **Decision:**
  Compile the exact same deterministic `sim_*` and `term_*` Blood modules to `wasm32` in the browser and stream only **causal inputs** (`0x02 Live Delta Frame` containing raw PTY bytes, keystrokes, resizes, and manual mutations, typically `< 64B–1KB/tick` protected by `std.hash.crc32c`). On initial join—or whenever a periodic 120-tick `0x03 Parity Heartbeat` (`[u8; 32]` Blake3 `state_hash`) detects divergence—transmit a zstd-compressed `0x01 Handshake / Keyframe` via `0x04 Resync Request`.
- **Consequences:**
  - **Positive:** Reduces live bandwidth by **> 1,000x** (`~10–50 KB/s` vs `140 MB/s`), enables browser viewers to detach and scrub local history independently, and self-heals automatically if any network/float anomaly ever occurs.
  - **Trade-off:** Browser CPU/Wasm SIMD executes the local simulation step alongside WebGL2/Canvas rendering.

---

## ADR-007: Two-Folder Workspace Split (`program-management/` + `repo/`) & Story-Gated TDD

- **Status:** Accepted
- **Date:** 2026-12-30
- **Context:**
  Large multi-phase R&D builds risk architectural drift if delivery tracking (`dl.md`), ADRs, and schemas are mixed haphazardly with Blood compiler package roots or if stories advance without automated verification.
- **Decision:**
  Partition the project root into two top-level directories:
  1. `program-management/`: Holds `dl.md` (Phase -> Epic -> Feature -> Story ledger), `ADRs.md`, `TECH_STACK.md`, `ARCHITECTURE.md`, `PRD.md`, and `ERD.sql`.
  2. `repo/`: Holds the clean Blood package/workspace (`package.blood`, `*.blood`, `*_tests.blood`).
  Every story in `dl.md` is built sequentially ("story by story") and cannot be marked `[x]` Done until its dedicated unit tests pass `blood test`, `blood check`, and `blood lint`.
- **Consequences:**
  - **Positive:** Clean separation of governance artifacts from compiler sources, 100% traceability from Epic down to unit test, and continuously green `main`/feature commits on GitHub.
  - **Trade-off:** Requires updating `program-management/dl.md` alongside each story commit.
