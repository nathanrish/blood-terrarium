# Project Terrarium — Master Delivery Ledger (`dl.md`)

**Project:** Project Terrarium (Time-Scrubbing, Living Terminal Multiplexer in Blood)
**Toolchain:** Blood `0.0.27` (MIT, open-source)
**Structure:** `Phase -> Epic -> Feature -> Story`
**Quality Gate per Story:** `blood check` + `blood lint` + `blood test` must pass before marking `[x]` Done.

---

## Delivery Progress Tracker

| Phase | Epic ID | Epic Name | Features | Stories | Status |
|---|---|---|---|---|---|
| **Phase 1** | `EPIC-1` | Headless SIMD Physics & Deterministic Bytecode VM Core | 3 (`F1.1`–`F1.3`) | 6 (`S1.1.1`–`S1.3.2`) | `[~] In Progress` |
| **Phase 2** | `EPIC-2` | `bsqlite` Deterministic Time-Machine & Timeline Forking | 3 (`F2.1`–`F2.3`) | 6 (`S2.1.1`–`S2.3.2`) | `[ ] Pending` |
| **Phase 3** | `EPIC-3` | Native GPU Terminal Multiplexer (`vt` + `pty` + `ui`) | 3 (`F3.1`–`F3.3`) | 6 (`S3.1.1`–`S3.3.2`) | `[ ] Pending` |
| **Phase 4** | `EPIC-4` | Live WebAssembly Browser Mirror & Delta Streaming (`wasm32`) | 3 (`F4.1`–`F4.3`) | 6 (`S4.1.1`–`S4.3.2`) | `[ ] Pending` |

---

# PHASE 1 — Headless Simulation Core
## `EPIC-1`: Headless SIMD Physics & Deterministic Bytecode VM Core
**Epic Goal:** Deliver a pure, capability-free (`caps: []`, zero `std.Unsafe`, zero host `needs`) simulation engine in `repo/` capable of stepping 100,000+ artificial-life organisms over a terminal-sized `heat_grid` with bit-identical deterministic replay and automatic failure shrinking via `std.Tape`.

---

### Feature `F1.1`: Columnar World Domain Model & Thermal Grid (`sim/world`)
Design and implement the cache-aligned Structure-of-Arrays (`@derive(Copy, std.SoA)`) organism storage, fixed-length genome representation, and 2D flattened terminal `heat_grid` with deterministic seeded initialization.

#### Story `S1.1.1`: Workspace Bootstrap, `Organism.SoA` Schema & `Genome` Types
- **Status:** `[x] Done`
- **Description:** Initialize the Blood package in `repo/` (`package.blood` pinned to `toolchain: "0.0.27"`), define the 16-instruction `Op` bytecode enum (`@derive(Copy, Eq, Show)`), fixed 16-slot `Genome` struct, and `@derive(Copy, Eq, Show, std.SoA)` `Organism` struct (`x`, `y`, `vx`, `vy`, `energy`, `genome_idx`, `pc`) with safe columnar accessors in its home namespace.
- **Target Files:** `repo/package.blood`, `repo/sim_world.blood`, `repo/sim_world_tests.blood`
- **Unit Test Specification (`repo/sim_world_tests.blood`):**
  - `test "organism SoA push, view, swap_remove, and column contiguity"`: Pushes multiple `Organism` records into `Organism.SoA`, verifies `len()`, reads contiguous column slices (`x`, `y`, `vx`, `vy`, `energy`, `genome_idx`, `pc`) via `view_of`, mutates lanes via `view_of_mut`, and validates `swap_remove` preserves invariants without leaking or misaligning sibling columns.
  - `test "genome fixed 16-op layout and equality"`: Verifies `Genome` stores `[Op; 16]`, supports value copy/equality, and clamps program counter masks (`pc & 15u8`).
- **Success Criteria:**
  - `Organism.SoA` stores 7 independent contiguous `Vec` columns with zero per-entity heap pointers.
  - Zero heap allocations occur when reading or mutating existing organism slots via `view_of_mut`.
- **Acceptance Criteria:**
  - [x] `repo/package.blood` builds cleanly with `toolchain: "0.0.27"` and zero `ffi` or `std.Unsafe` grants in core simulation files.
  - [x] `Organism` derives `Copy`, `Eq`, `Show`, and `std.SoA`; `Op` derives `Copy`, `Eq`, and `Show`.
  - [x] `blood check`, `blood lint`, and `blood test` pass on `sim_world_tests.blood` with exit code `0`.

#### Story `S1.1.2`: Thermal `HeatGrid` & Deterministic `std.Tape` World Seeding
- **Status:** `[ ] Pending`
- **Description:** Implement `World` combining `Organism.SoA`, `Vec<Genome>`, grid dimensions (`cols`, `rows`), flattened row-major `heat_grid: Vec<f32>`, and `tick: u64`. Add coordinate-to-cell mapping, bounded heat injection/consumption/decay helpers, and `init_world(count, cols, rows, mut rng: std.Tape) -> World`.
- **Target Files:** `repo/sim_world.blood`, `repo/sim_world_tests.blood`
- **Unit Test Specification (`repo/sim_world_tests.blood`):**
  - `test "init_world with identical std.Tape seeds produces identical initial worlds" (seed: u64)`: Initializes two worlds with `std.tape.fresh(seed)` for varied `cols`, `rows`, and `count`, asserting identical organism coordinates, velocities, energies, genome tables, and heat grids.
  - `test "heat_grid coordinate clamping, injection, and non-negative consumption"`: Tests boundary coordinates (`(0, 0)`, `(cols - 1, rows - 1)`, and clamped overflow inputs), verifying heat injection adds energy and consumption never drops cell heat below `0.0`.
- **Success Criteria:**
  - 100% of seeded organisms spawn strictly within `[0.0, cols.to_f32()] x [0.0, rows.to_f32()]` with valid `genome_idx < genomes.len()`.
  - `heat_grid` contains `cols * rows` contiguous `f32` cells with `O(1)` lookup and zero out-of-bounds traps on edge coordinates.
- **Acceptance Criteria:**
  - [ ] `init_world` uses `std.Tape` exclusively (zero `std.sys.Random` or `std.sys.Clock` dependencies).
  - [ ] Out-of-range cell lookups safely clamp to `[0, cols - 1]` and `[0, rows - 1]`.
  - [ ] `blood check`, `blood lint`, and `blood test` pass all unit and seeded property tests.

---

### Feature `F1.2`: Zero-Unsafe SIMD Physics & Metabolism Engine (`sim/simd`)
Implement the 8-wide `std.simd.f32x8` vectorized kinematics, drag, boundary clamping, and metabolic decay loop with an exact scalar tail and zero-allocation hot path.

#### Story `S1.2.1`: 8-Wide `std.simd.f32x8` Kinematics, Drag, Clamping & Scalar Tail
- **Status:** `[ ] Pending`
- **Description:** Implement `step_physics_simd(mut w: World, dt: f32, drag: f32)` using `std.simd.f32x8.load_slice` and `store_slice` over `Organism.SoA` mutable column slices (`x`, `y`, `vx`, `vy`, `energy`) in batches of 8 lanes, applying drag (`vx * drag`), Euler integration (`x + vx * dt`, avoiding platform-divergent fused instructions so SIMD and scalar tail stay bit-identical), world-bound clamping (`[0.0, cols]` / `[0.0, rows]`), and non-negative metabolic energy decay, followed by a matching scalar tail for `n % 8` remainder entities.
- **Target Files:** `repo/sim_simd.blood`, `repo/sim_simd_tests.blood`
- **Unit Test Specification (`repo/sim_simd_tests.blood`):**
  - `test "simd 8-lane step matches scalar reference bit-for-bit across non-multiple-of-8 counts" (seed: u64, mut t: std.Tape)`: Tests organism counts across `0, 1, 7, 8, 9, 15, 16, 63, 64, 137`, comparing `step_physics_simd` against a pure scalar reference implementation and asserting exact `f32` equality on every lane.
  - `test "physics clamps positions at world borders and floors energy at zero"`: Places organisms moving rapidly past all 4 walls (`-100.0`, `+1000.0`) and near-zero energy (`0.0001`), verifying post-step coordinates stay within `[0.0, cols]` / `[0.0, rows]` and energy clamps cleanly to `0.0` with no `NaN` or `-0.0` drift issues.
- **Success Criteria:**
  - Exact `f32` parity between SIMD 8-wide lanes (`0..n - (n % 8)`) and scalar tail (`n % 8`) across all tested entity counts.
  - Zero `NaN`, `Inf`, or out-of-bounds positions across 1,000+ randomized trials.
- **Acceptance Criteria:**
  - [ ] Uses `std.simd.f32x8.load_slice` / `store_slice` with zero `std.Unsafe` blocks.
  - [ ] Handles `n == 0`, `n < 8`, `n % 8 == 0`, and `n % 8 != 0` without bounds traps.
  - [ ] `blood check`, `blood lint`, and `blood test` pass with exit code `0`.

#### Story `S1.2.2`: Zero-Allocation Budget Gate & 100k-Organism Throughput Benchmark
- **Status:** `[ ] Pending`
- **Description:** Add thermal grid passive diffusion/decay per tick (`step_heat_grid`), enforce a `@budget(max_heap_allocs: 0)` test wrapper around the hot physics + thermal step, and write a `pub fn bench_step_physics_100k(mut b: std.perf.Bencher) -> u64` benchmark harness for `blood bench`.
- **Target Files:** `repo/sim_simd.blood`, `repo/sim_simd_tests.blood`
- **Unit Test Specification (`repo/sim_simd_tests.blood`):**
  - `test "hot physics and heat decay step performs zero heap allocations"`: Pre-allocates a `World` of 256 organisms, wraps `step_physics_simd` + `step_heat_grid` inside a `@budget(max_heap_allocs: 0, max_buffer_copies: 0)` helper, and verifies 100 consecutive ticks trigger zero heap allocations or hidden buffer copies.
  - `test "heat_grid passive decay monotonically cools toward ambient floor"`: Seeds elevated heat spikes (`5.0`) and verifies decay reduces cell values smoothly without dipping below `0.0`.
- **Success Criteria:**
  - `heap_allocs == 0` and `buffer_copies == 0` during steady-state physics & thermal stepping.
  - `bench_step_physics_100k` executes cleanly under `blood bench` and targets `< 4.0ms` per 100k-entity physics step in native release builds.
- **Acceptance Criteria:**
  - [ ] `@budget(max_heap_allocs: 0, max_buffer_copies: 0)` test passes on the steady-state simulation loop.
  - [ ] `bench_step_physics_100k` declares zero `needs`, `fails`, or `requires` (conforming to `blood bench` rules).
  - [ ] `blood check`, `blood lint`, and `blood test` pass with exit code `0`.

---

### Feature `F1.3`: 16-Opcode Bytecode VM, Blake3 State Hash & Shrinkable Property Verification (`sim/vm` & `sim/hash`)
Implement the bounded 1 instruction/tick organism VM, canonical 32-byte `std.hash.Blake3` world state hashing, and 10,000-tick `std.Tape` determinism & shrinking verification suite.

#### Story `S1.3.1`: Bounded 16-Instruction Bytecode VM & `std.Tape`-Driven Mutation
- **Status:** `[ ] Pending`
- **Description:** Implement `step_vm(mut w: World, mut rng: std.Tape)` executing exactly 1 opcode per living organism (`energy > 0.0`) per tick with `pc = (pc + 1u8) & 15u8`: `Nop`, `SenseHeat`, `ThrustX(i8)`, `ThrustY(i8)`, `Feed`, `JmpIfLow(u8)`, and `Mutate` (cloning-on-write or mutating an unshared/newly spawned genome slot deterministically via `std.Tape`). Dead organisms (`energy <= 0.0`) skip execution in `O(1)`.
- **Target Files:** `repo/sim_vm.blood`, `repo/sim_vm_tests.blood`
- **Unit Test Specification (`repo/sim_vm_tests.blood`):**
  - `test "each VM opcode transitions organism and heat_grid state per spec"`: Unit-tests every `Op` variant individually (`Nop`, `SenseHeat`, `ThrustX`, `ThrustY`, `Feed`, `JmpIfLow`, `Mutate`) plus dead-organism skip (`energy == 0.0`), asserting exact `pc`, `vx`/`vy`, `energy`, `heat_grid`, and genome mutation outcomes.
  - `test "VM execution stays bounded to O(N) with 1 instruction per tick even on self-jumps"`: Places `JmpIfLow(0)` at `pc = 0` with low energy (`0.05`) and verifies `step_vm` terminates in 1 step per organism (no infinite intra-tick loop) and increments `w.tick` by `1`.
- **Success Criteria:**
  - 100% branch coverage across all 7 `Op` variants + dead-organism guard.
  - Guaranteed single-instruction bounded execution per organism per tick (zero possibility of intra-tick infinite loops).
- **Acceptance Criteria:**
  - [ ] All stochastic choices inside `.Mutate` draw strictly from `mut rng: std.Tape`.
  - [ ] `.Feed` conserves energy between `heat_grid[cell]` and `organism.energy` (cell heat reduced by exact bite added to organism).
  - [ ] `blood check`, `blood lint`, and `blood test` pass with exit code `0`.

#### Story `S1.3.2`: Canonical 32-Byte Blake3 State Hash & Multi-Tick Determinism Property Suite
- **Status:** `[ ] Pending`
- **Description:** Implement `world_state_hash(w: World) -> [u8; 32]` using `std.hash.Blake3` over canonical little-endian encodings of `tick`, `cols`, `rows`, `heat_grid` IEEE-754 bit patterns (`f32.to_bits()`), `genomes`, and `Organism.SoA` columns. Add `pkg/verify` (`test_deps`) and write randomized `std.Tape` property tests plus a 10,000-tick deterministic endurance test verifying bit-identical `state_hash` parity and bounds safety.
- **Target Files:** `repo/sim_hash.blood`, `repo/sim_determinism_tests.blood`
- **Unit Test Specification (`repo/sim_determinism_tests.blood`):**
  - `test "world_state_hash is sensitive to single-bit changes in any column, genome, or heat cell"`: Computes baseline 32-byte Blake3 digest, perturbs 1 ULP in `x`, `y`, `energy`, `pc`, `heat_grid`, and `Genome.code`, and asserts every perturbation changes the 32-byte hash.
  - `test "simulation is bit-identical across independent runs and stays in bounds" (seed: u64, mut random: std.Tape)`: Runs two independent `World` instances initialized from `std.tape.fresh(seed)` across randomized entity counts and tick sequences with interleaved `heat_grid` injections, asserting `world_state_hash(w_a) == world_state_hash(w_b)` and zero `NaN`/out-of-bounds values.
  - `test "10000-tick deterministic endurance checkpoint matches bit-for-bit"`: Runs two independent worlds for `10,000` ticks and asserts identical 32-byte `world_state_hash` at ticks `1_000`, `5_000`, and `10_000`.
- **Success Criteria:**
  - Bit-identical 32-byte Blake3 `world_state_hash` after 10,000 ticks across independent runs.
  - Zero `NaN`, `Inf`, negative energy, or out-of-bounds coordinates across all property trials.
- **Acceptance Criteria:**
  - [ ] `world_state_hash` uses canonical little-endian byte serialization (architecture-endianness independent for x86-64 / ARM64 / `wasm32` parity).
  - [ ] Phase 1 Gate met: `blood check`, `blood lint`, and `blood test` pass all `F1.1`–`F1.3` test suites with exit code `0`.

---

# PHASE 2 — `bsqlite` Deterministic Time-Machine
## `EPIC-2`: `bsqlite` Deterministic Time-Machine & Timeline Forking
**Epic Goal:** Persist simulation timelines as zstd-compressed keyframes + per-tick delta events in `bsqlite`, enabling `< 10ms` random-access time-scrubbing to any historical tick `T` and `O(1)` immutable timeline branching ("parallel universes"), tested 100% deterministically in memory via `provide { std.sys.MemFs }`.

---

### Feature `F2.1`: Binary Snapshot Codec & Zstandard Compression (`store/snapshot`)
Serialize and deserialize `World` (`Organism.SoA`, `genomes`, `heat_grid`), terminal grid snapshots, and `std.Tape` PRNG state into compact, versioned binary frames compressed with `std.compress.zstd`.

#### Story `S2.1.1`: Deterministic Little-Endian Binary Codec for `World` & `std.Tape` State
- **Status:** `[ ] Pending`
- **Description:** Implement versioned binary serialization (`encode_world_snapshot`, `decode_world_snapshot`, `encode_tape_state`, `decode_tape_state`) using `std.bytes.Bytes` (`push_u32_le`, `push_u64_le`, `f32` bit patterns) with magic header `TRSN` (`Terrarium Snapshot v1`), strict bounds/length validation, and `Malformed` error reporting on truncated or corrupt payloads.
- **Target Files:** `repo/store_snapshot.blood`, `repo/store_snapshot_tests.blood`
- **Unit Test Specification (`repo/store_snapshot_tests.blood`):**
  - `test "world and tape binary round-trip preserves exact state_hash and future trajectory" (seed: u64, mut t: std.Tape)`: Advances a world `K` ticks, encodes `World` + `Tape` state to bytes, decodes into a fresh `World` + `Tape`, asserts `world_state_hash` equality immediately AND after stepping both original and restored worlds another `50` ticks.
  - `test "decode_world_snapshot rejects bad magic, version mismatch, and truncated buffers"`: Feeds corrupted magic headers and every prefix truncation of a valid snapshot, asserting clean `fails { SnapshotError }` handling with zero panics/traps.
- **Success Criteria:**
  - Restored `World` + `Tape` produces 100% identical `world_state_hash` both at snapshot tick `K` and at tick `K + 50`.
  - Corrupt or truncated byte slices fail closed via typed `SnapshotError` (`BadMagic`, `UnsupportedVersion`, `Truncated`, `InvalidOpcode`).
- **Acceptance Criteria:**
  - [ ] Binary format is strictly little-endian and platform-width invariant.
  - [ ] Zero `std.Unsafe` used in encoder or decoder.
  - [ ] `blood check`, `blood lint`, and `blood test` pass with exit code `0`.

#### Story `S2.1.2`: `std.compress.zstd` Keyframe Compression & Integrity Envelope
- **Status:** `[ ] Pending`
- **Description:** Wrap binary world/VT snapshots in `std.compress.zstd.compress` and `std.compress.zstd.decompress` with bounded `max_out` anti-zip-bomb guards and embedded 32-byte Blake3 `state_hash` verification upon decompression.
- **Target Files:** `repo/store_snapshot.blood`, `repo/store_snapshot_tests.blood`
- **Unit Test Specification (`repo/store_snapshot_tests.blood`):**
  - `test "zstd keyframe compress/decompress shrinks snapshot size and verifies state_hash"`: Compresses a 2,000-organism world snapshot, verifies compressed size `<` raw uncompressed size, decompresses it, and verifies `state_hash` matches.
  - `test "zstd keyframe decode rejects tampered hash and oversized max_out payloads"`: Mutates a single byte in the expected `state_hash` and tests `max_out` cap enforcement, asserting typed `HashMismatch` / `DecompressFailed` errors.
- **Success Criteria:**
  - Zstd compression achieves `>= 2.0x` compression ratio on typical `World` snapshots.
  - Any 1-bit divergence between stored `state_hash` and decoded `world_state_hash` raises `SnapshotError.HashMismatch`.
- **Acceptance Criteria:**
  - [ ] Uses built-in `std.compress.zstd` (zero C FFI dependencies).
  - [ ] Enforces explicit `max_out` limit during decompression.
  - [ ] `blood check`, `blood lint`, and `blood test` pass with exit code `0`.

---

### Feature `F2.2`: `bsqlite` Schema, Timeline Persistence & Batched Delta Log (`store/db`)
Wire Blood's pure `bsqlite` package (`blood pkg add bsqlite`) to persist `timelines`, `keyframes`, `delta_events`, and `genome_mutations` following `ERD.sql`.

#### Story `S2.2.1`: `bsqlite` Schema Migration & Timeline / Keyframe CRUD Repository
- **Status:** `[ ] Pending`
- **Description:** Add `bsqlite` dependency to `repo/package.blood`, embed the `ERD.sql` DDL (`timelines`, `keyframes`, `delta_events`, `genome_mutations` + seek/replay indexes), and implement `TimelineStore.open(path)` (`needs { std.sys.Fs }`), `create_timeline`, `insert_keyframe`, and `load_nearest_keyframe(timeline_id, target_tick)`.
- **Target Files:** `repo/package.blood`, `repo/store_db.blood`, `repo/store_db_tests.blood`
- **Unit Test Specification (`repo/store_db_tests.blood`):**
  - `test "TimelineStore initializes schema and persists keyframes in MemFs"`: Runs inside `provide { std.sys.MemFs }`, opens `bsqlite` DB, creates a root timeline, inserts keyframes at ticks `0`, `120`, and `240`, and asserts `load_nearest_keyframe` returns tick `0` for `target=59`, tick `120` for `target=120` and `239`, and tick `240` for `target=500`.
  - `test "schema foreign keys and unique (timeline_id, tick) constraints hold"`: Attempts duplicate `(timeline_id, tick)` keyframe insertion and invalid `parent_timeline_id`/`fork_tick` combinations, asserting SQLite constraint rejection.
- **Success Criteria:**
  - Full SQLite schema + 4 indexes execute cleanly inside `provide { std.sys.MemFs }` with zero real disk files created during unit tests.
  - `load_nearest_keyframe` resolves in a single indexed backward query (`ORDER BY tick DESC LIMIT 1`).
- **Acceptance Criteria:**
  - [ ] `ERD.sql` tables and `CHECK`/`UNIQUE` constraints are enforced (`PRAGMA foreign_keys = ON`).
  - [ ] All DB operations declare `needs { std.sys.Fs }` and propagate typed errors cleanly.
  - [ ] `blood check`, `blood lint`, and `blood test` pass with exit code `0`.

#### Story `S2.2.2`: Atomic Per-Frame `DeltaEvent` Batching & Ordered Range Queries
- **Status:** `[ ] Pending`
- **Description:** Define `DeltaEvent` (`PtyOut`, `KeyIn`, `Resize`, `MutateInject`), implement transactional batch insertion (`append_deltas_batch` inside `db.transaction`) and ordered range retrieval (`load_deltas_range(timeline_id, after_tick, up_to_tick)`) sorted by `(tick ASC, seq ASC)`, plus lineage recording into `genome_mutations`.
- **Target Files:** `repo/store_db.blood`, `repo/store_db_tests.blood`
- **Unit Test Specification (`repo/store_db_tests.blood`):**
  - `test "batched delta_events round-trip in strict (tick, seq) order across range queries"`: Appends multi-event batches across ticks `1..=300` (with 4 events sharing tick `42` at `seq = 0, 1, 2, 3`), queries `(120, 240]`, and verifies exact ordering, payload byte equality, and boundary exclusion of tick `120` / inclusion of tick `240`.
  - `test "failed batch rolls back atomically without partial tick writes"`: Injects a duplicate `(timeline_id, tick, seq)` mid-batch inside `append_deltas_batch` and verifies `0` rows from the failed transaction were committed.
- **Success Criteria:**
  - 100% atomic per-frame batch commits via `bsqlite.Database.transaction`.
  - Exact `(tick ASC, seq ASC)` replay ordering across all 4 `DeltaEvent` variants.
- **Acceptance Criteria:**
  - [ ] Supports `PTY_OUT (1)`, `KEY_IN (2)`, `RESIZE (3)`, and `MUTATE_INJECT (4)`.
  - [ ] Tested end-to-end under `provide { std.sys.MemFs }`.
  - [ ] `blood check`, `blood lint`, and `blood test` pass with exit code `0`.

---

### Feature `F2.3`: Sub-10ms Time-Scrubbing & Parallel Universe Forking (`store/timeline`)
Combine `KEYFRAME_INTERVAL = 120` snapshotting and delta replay to jump to any tick `T` in `< 10ms` and fork immutable child timelines at arbitrary historical ticks.

#### Story `S2.3.1`: Bounded Headless Replay & Sub-10ms Random-Access `seek(T)` Engine
- **Status:** `[ ] Pending`
- **Description:** Implement `TimeMachine` orchestrating live simulation stepping (auto-writing a keyframe every `120` ticks), delta application (`apply_delta_event`), and `seek(timeline_id, target_tick)` which loads the nearest keyframe `<= target_tick` and replays at most `119` ticks headlessly with recorded `DeltaEvent`s.
- **Target Files:** `repo/store_timeline.blood`, `repo/store_timeline_tests.blood`
- **Unit Test Specification (`repo/store_timeline_tests.blood`):**
  - `test "seeking to arbitrary historical ticks reproduces exact live world_state_hash"`: Runs a world for `650` ticks with injected `MutateInject` / heat delta events at prime-numbered ticks, records live `world_state_hash` at every tick `0..=650`, then seeks backward and forward randomly (`650 -> 125 -> 0 -> 499 -> 120 -> 649`) and asserts `seek` matches the original live `world_state_hash` bit-for-bit at every single target tick.
  - `test "seek replay boundedness and latency benchmark"`: Verifies `seek` never replays more than `KEYFRAME_INTERVAL - 1` (`119`) ticks and measures seek latency via `std.perf.now_ns()`.
- **Success Criteria:**
  - 100% bit-identical `world_state_hash` between original forward execution at tick `T` and `seek(timeline_id, T)` for any `0 <= T <= max_tick`.
  - Seek latency `< 10ms` on keyframe + `<= 119`-tick replay benchmark.
- **Acceptance Criteria:**
  - [ ] Handles exact keyframe boundary seeks (`T % 120 == 0`, 0 replay steps) and mid-interval seeks (`T % 120 != 0`).
  - [ ] Returns typed `SeekOutOfRange` error if `target_tick` exceeds recorded history.
  - [ ] `blood check`, `blood lint`, and `blood test` pass with exit code `0`.

#### Story `S2.3.2`: `O(1)` Timeline Forking (`parent_timeline_id` DAG) & Parent Immutability
- **Status:** `[ ] Pending`
- **Description:** Implement `fork_timeline(parent_id, fork_tick, name)` creating a child row in `timelines` referencing `(parent_id, fork_tick)`, writing an anchor keyframe at `fork_tick`, and allowing divergent `DeltaEvent` streams on the child branch while supporting recursive ancestor resolution if seeking prior to `fork_tick` (`T < fork_tick`).
- **Target Files:** `repo/store_timeline.blood`, `repo/store_timeline_tests.blood`
- **Unit Test Specification (`repo/store_timeline_tests.blood`):**
  - `test "5000-tick run, scrub to 1250, fork divergent universe, and verify parent immutability"`: Runs root timeline `TL-1` for `5,000` ticks (recording hashes at `600`, `1250`, and `5000`), seeks back to `1250`, forks `TL-2`, injects a heat spike on `TL-2` and runs to `2,000`:
    1. Asserts `seek(TL-2, 600)` (pre-fork) equals `TL-1` hash at `600`.
    2. Asserts `seek(TL-2, 1250)` (fork point) equals `TL-1` hash at `1250`.
    3. Asserts `seek(TL-2, 1500) != seek(TL-1, 1500)` (diverged universe).
    4. Asserts `seek(TL-1, 5000)` still equals original `TL-1` hash at `5000` (100% parent immutability).
- **Success Criteria:**
  - `O(1)` fork creation without copying pre-fork `delta_events` rows.
  - Multi-generation forks (`TL-1 -> TL-2 -> TL-3`) resolve ancestor ticks `< fork_tick` accurately and never mutate parent hashes.
- **Acceptance Criteria:**
  - [ ] Phase 2 Gate met: 5,000-tick scrub + fork acceptance test passes in `blood test` under `provide { std.sys.MemFs }`.
  - [ ] Zero parent rows modified or deleted when advancing or scrubbing child timelines.
  - [ ] `blood check`, `blood lint`, and `blood test` pass with exit code `0`.

---

# PHASE 3 — Native GPU Terminal Multiplexer
## `EPIC-3`: Native GPU Terminal Multiplexer (`vt` + `pty` + `ui`)
**Epic Goal:** Fuse Blood's pure virtual terminal (`vt`), capability-isolated pseudo-terminal service (`PtyIo` over `pty` / mock streams), and native GPU UI (`ui` / `ui.app`) into a live living terminal multiplexer with an interactive timeline scrubber bar.

---

### Feature `F3.1`: Virtual Terminal (`vt`) Emulator & Thermal Cell-Diff Bridge (`term/vt_bridge`)
Wrap Blood's `[pure]` `vt` package so raw ANSI/UTF-8 shell bytes update a virtual screen AND deterministically convert character writes, ANSI color intensities, and error output into `World.heat_grid` energy spikes.

#### Story `S3.1.1`: Pure `vt` Screen Wrapper, ANSI Stream Ingestion & Snapshot Serialization
- **Status:** `[ ] Pending`
- **Description:** Add `vt` (`[pure]`) to `repo/package.blood`, implement `TermPane` wrapping `vt` screen state (`cols`, `rows`, cursor, cell glyph/color attributes), `feed_pty_bytes(mut pane, bytes: [u8])`, and deterministic `vt_blob_zstd` snapshot encode/decode so terminal text rewinds alongside organisms during time-scrubbing.
- **Target Files:** `repo/package.blood`, `repo/term_vt_bridge.blood`, `repo/term_vt_bridge_tests.blood`
- **Unit Test Specification (`repo/term_vt_bridge_tests.blood`):**
  - `test "TermPane parses ANSI escape sequences, cursor moves, and UTF-8 glyphs deterministically"`: Feeds ANSI color sequences (`\x1b[31mERROR\x1b[0m`), cursor jumps, newlines, and screen clears into `TermPane`, asserting exact cell characters, foreground/background colors, and cursor position.
  - `test "TermPane zstd snapshot round-trip restores exact terminal screen and cursor state"`: Feeds shell output, serializes `vt_blob_zstd`, restores into a fresh `TermPane`, feeds additional bytes to both, and asserts identical terminal grids.
- **Success Criteria:**
  - `TermPane` remains 100% pure (`needs {}`, zero `ffi`), compiling identically for Native and `wasm32`.
  - Restoring a keyframe restores the exact terminal character grid, ANSI attributes, and cursor state.
- **Acceptance Criteria:**
  - [ ] Uses Blood's official `vt` package (`source: .Blood`).
  - [ ] `vt_blob_zstd` integrates into Phase 2's `Keyframe` record seamlessly.
  - [ ] `blood check`, `blood lint`, and `blood test` pass with exit code `0`.

#### Story `S3.1.2`: Terminal Activity-to-`HeatGrid` Energy Coupling & Resize Resampling
- **Status:** `[ ] Pending`
- **Description:** Implement `bridge_term_to_heat(mut pane: TermPane, mut world: World)` computing per-cell diffs on dirty terminal cells and injecting calibrated thermal energy into `world.heat_grid` (standard ASCII glyph = baseline nutrient pulse; bold/bright/red ANSI error output = high-energy thermal flare; whitespace clear = cooling), plus `resize_universe(mut pane, mut world, new_cols, new_rows)` handling `RESIZE` delta events deterministically.
- **Target Files:** `repo/term_vt_bridge.blood`, `repo/term_vt_bridge_tests.blood`
- **Unit Test Specification (`repo/term_vt_bridge_tests.blood`):**
  - `test "stdout text and red ANSI stderr bursts inject calibrated heat spikes that attract feeding organisms"`: Feeds normal text at row 2 and bright-red ANSI `\x1b[1;31mFAIL\x1b[0m` at row 10, verifies `heat_grid` cells at row 10 receive strictly higher energy than row 2 while untouched rows remain at baseline, and verifies organisms placed on row 10 gain energy via `.Feed`.
  - `test "RESIZE delta event resamples heat_grid and clamps organism coordinates deterministically"`: Resizes `(120, 40) -> (80, 24)` and verifies `heat_grid.len() == 80 * 24` and all organisms clamp within `[0.0, 80.0] x [0.0, 24.0]`.
- **Success Criteria:**
  - Dirty-cell tracking updates `heat_grid` in `O(dirty_cells)` when idle (`0` cell scans when no PTY bytes arrived in tick).
  - Terminal resizes preserve determinism across live run and `seek(T)` replay.
- **Acceptance Criteria:**
  - [ ] High-intensity/red ANSI cells inject `>= 2x` energy compared to plain text cells.
  - [ ] `RESIZE` event (`event_type = 3`) is logged and replayed deterministically by `TimeMachine`.
  - [ ] `blood check`, `blood lint`, and `blood test` pass with exit code `0`.

---

### Feature `F3.2`: Typed Effect Capabilities (`PtyIo`, `FrameClock`) & Host Multiplexer Loop (`effects/`)
Isolate all OS process/PTY and wall-clock timing behind Blood typed services (`service` / `layer` with `needs` and `provide`), keeping the core multiplexer deterministic and 100% testable without spawning real shells in CI.

#### Story `S3.2.1`: `PtyIo` & `FrameClock` Services with Deterministic In-Memory Test Layers
- **Status:** `[ ] Pending`
- **Description:** Define `PtyIo` service (`poll_read`, `write_keys`, `resize`) and `FrameClock` service (`now_ns`, `FIXED_DT` accumulator) with `.Memory` / `.Scripted` test layers (`PtyIo.Scripted`, `FrameClock.Simulated`) and host `.Live` adapter wiring (`pty` / `std.sys.Process` isolated in the host entry layer).
- **Target Files:** `repo/effects_pty.blood`, `repo/effects_clock.blood`, `repo/effects_tests.blood`
- **Unit Test Specification (`repo/effects_tests.blood`):**
  - `test "PtyIo.Scripted replays canned shell output and captures keystrokes without OS processes"`: Runs a multiplexer session inside `provide { PtyIo.Scripted, FrameClock.Simulated }`, sends `ls -la\n` via `write_keys`, polls scripted stdout chunks at scheduled ticks, and verifies captured input/output logs match byte-for-byte.
  - `test "FrameClock fixed-timestep accumulator steps exact discrete ticks under variable frame jitter"`: Simulates jittery frame deltas (`4ms`, `19ms`, `8.333ms`, `0ms`, `35ms` with spiral-of-death cap) and verifies exact discrete `FIXED_DT` (`8_333_333ns`) tick counts and remainder carry-over.
- **Success Criteria:**
  - Zero OS child processes spawned during unit tests while achieving 100% coverage of PTY polling, input forwarding, and frame-pacing logic.
  - Spiral-of-death frame cap prevents unbounded tick bursts if the host window stalls.
- **Acceptance Criteria:**
  - [ ] Follows Blood service naming conventions (`Service.Live` / `Service.Scripted`).
  - [ ] Core multiplexer functions declare narrow `needs { PtyIo, FrameClock }` rather than `std.sys.Host`.
  - [ ] `blood check`, `blood lint`, and `blood test` pass with exit code `0`.

#### Story `S3.2.2`: Multi-Pane Session Controller & 6-Stage Deterministic Tick Pipeline
- **Status:** `[ ] Pending`
- **Description:** Implement `MuxSession` managing one or more living terminal panes (`PaneId`, active focus, split layout ratios) and executing the 6-stage tick pipeline (`1. Ingest -> 2. Persist/Emit Deltas -> 3. vt + Heat Update -> 4. VM + SIMD Step -> 5. Periodic 120-tick Keyframe -> 6. Render Snapshot View`).
- **Target Files:** `repo/mux_session.blood`, `repo/mux_session_tests.blood`
- **Unit Test Specification (`repo/mux_session_tests.blood`):**
  - `test "MuxSession 6-stage pipeline coordinates multi-pane PTY ingestion, heat feeding, and bsqlite keyframes"`: Creates a 2-pane `MuxSession` under `provide { std.sys.MemFs, PtyIo.Scripted, FrameClock.Simulated, std.tasks.Tasks.Deterministic }`, steps `250` ticks while feeding shell output into Pane 0 and keystrokes into Pane 1, verifies `2` automatic keyframes (`tick 120`, `tick 240`) were persisted, and verifies scrubbing Pane 0 to `tick 90` restores exact terminal text and organism hash.
- **Success Criteria:**
  - Clean multi-pane isolation and deterministic 6-stage execution order on every tick.
  - Automatic keyframe persistence at `tick % 120 == 0` verified under `Tasks.Deterministic`.
- **Acceptance Criteria:**
  - [ ] Supports creating, focusing, resizing, and stepping multiple panes.
  - [ ] Pause/Scrub mode halts live PTY mutation of historical ticks (buffering or forking cleanly on resume).
  - [ ] `blood check`, `blood lint`, and `blood test` pass with exit code `0`.

---

### Feature `F3.3`: Native GPU UI Renderer & Interactive Timeline Scrubber (`ui/native`)
Render the terminal character cells, 100k organism particle/energy overlay, and bottom timeline scrubber/fork bar using Blood's `ui` architecture (`ui.Scene` / `ui.FakeShell` testable headless model + `ui.app` native desktop runner).

#### Story `S3.3.1`: GPU Render-Plan Builder for Terminal Grid & Organism Particle Overlay
- **Status:** `[ ] Pending`
- **Description:** Implement `RenderFrameModel` and `build_terrarium_scene` transforming `TermPane` cells + `Organism.SoA` (`x`, `y`, `energy`) + HUD telemetry (FPS, tick, living count, timeline name) into declarative `ui` draw primitives / vertex batches with energy-mapped color palettes (high-energy organisms glow warm gold/crimson; starving organisms dim to slate) and spatial viewport culling/LOD batching for 100k entities.
- **Target Files:** `repo/ui_scene.blood`, `repo/ui_scene_tests.blood`
- **Unit Test Specification (`repo/ui_scene_tests.blood`):**
  - `test "build_terrarium_scene maps terminal glyphs, energy color palette, and culls off-viewport entities"`: Builds a scene from a `80x24` `TermPane` and `1,000` organisms across varied energy levels (`0.0`, `0.5`, `2.0`), verifying dead organisms (`0.0`) are culled or dimmed per config, color mapping scales monotonically with energy, and HUD text displays exact tick and timeline metadata.
- **Success Criteria:**
  - Scene generation borrows `Organism.SoA.View` directly without cloning the 100k organism arrays.
  - Headless UI scene construction is 100% unit-testable without opening an OS window.
- **Acceptance Criteria:**
  - [ ] Pure scene/view-model layer has zero OS windowing side effects during tests.
  - [ ] Renders terminal cells, organism overlay, and frame-time/population HUD indicators.
  - [ ] `blood check`, `blood lint`, and `blood test` pass with exit code `0`.

#### Story `S3.3.2`: Interactive Timeline Scrubber Bar, Fork Controls & Native `main.blood` Entrypoint
- **Status:** `[ ] Pending`
- **Description:** Implement the interactive timeline scrubber state machine (`Live`, `Paused`, `Scrubbing(target_tick)`, `ForkPrompt`) handling play/pause toggle, slider drag-to-tick `seek(T)`, heat-brush click injection (`MUTATE_INJECT`), and 1-click "Fork Universe Here" action, wired into the native host entrypoint (`repo/main.blood`).
- **Target Files:** `repo/ui_scrubber.blood`, `repo/main.blood`, `repo/ui_scrubber_tests.blood`
- **Unit Test Specification (`repo/ui_scrubber_tests.blood`):**
  - `test "scrubber state machine transitions Live -> Scrubbing -> Fork -> Live cleanly"`: Drives UI messages (`PauseClicked`, `ScrubberDragged(125)`, `HeatBrushClicked(x: 40, y: 12)`, `ForkClicked("branch-alpha")`, `ResumeClicked`) against a `MuxSession` backed by `MemFs`, verifying that dragging rewinds both terminal text and organisms to tick `125`, clicking Fork creates child timeline `"branch-alpha"` at `fork_tick = 125`, and resuming advances `"branch-alpha"` without altering root history.
- **Success Criteria:**
  - Dragging the scrubber seeks both terminal cells and simulation state synchronously within `< 10ms`.
  - Typing or injecting mutations while scrubbed to a historical tick automatically prompts or forks a new timeline branch rather than corrupting history.
- **Acceptance Criteria:**
  - [ ] Phase 3 Gate met: All `F3.1`–`F3.3` headless + UI interaction tests pass via `blood test`.
  - [ ] `repo/main.blood` wires `provide { std.sys.Host }` cleanly as the native executable entrypoint.
  - [ ] `blood check`, `blood lint`, and `blood test` pass with exit code `0`.

---

# PHASE 4 — Live WebAssembly Mirror & Binary Delta Streaming
## `EPIC-4`: Live WebAssembly Browser Mirror & Delta Streaming (`wasm32`)
**Epic Goal:** Stream compact binary keyframes, live per-tick delta frames (`< 1 KB/tick`), and periodic 32-byte Blake3 `state_hash` parity heartbeats over WebSockets (`http`) to a WebAssembly (`wasm32` + `ui.web`) browser client that computes SIMD/VM physics locally with zero state drift.

---

### Feature `F4.1`: Compact Binary Wire Protocol (`net/protocol`)
Implement the framing codec for `0x01 Handshake` (TimelineMeta + zstd Keyframe), `0x02 Live Delta Frame` (`[tick][count][events...]`), `0x03 Parity Heartbeat` (`[tick][state_hash: 32B]`), and `0x04 Resync Request`.

#### Story `S4.1.1`: Wire Frame Encoder/Decoder (`0x01` Handshake, `0x02` Delta, `0x03` Parity, `0x04` Resync)
- **Status:** `[ ] Pending`
- **Description:** Implement zero-`unsafe` binary wire framing in `repo/net_protocol.blood` with length-prefixed frames, CRC32C / magic integrity checks (`std.hash.crc32c`), and typed encode/decode for all 4 protocol message types.
- **Target Files:** `repo/net_protocol.blood`, `repo/net_protocol_tests.blood`
- **Unit Test Specification (`repo/net_protocol_tests.blood`):**
  - `test "all 4 binary wire frames round-trip with exact payload fidelity" (seed: u64, mut t: std.Tape)`: Generates randomized `Handshake`, `LiveDelta`, `ParityHeartbeat`, and `ResyncRequest` messages via `std.Tape`, encodes to `[u8]`, decodes back, and asserts structural equality and `< 1024` byte frame overhead for typical single-tick shell deltas.
  - `test "wire decoder rejects unknown frame tags, CRC mismatches, and truncated payloads"`: Corrupts single bits in payload and header length fields, asserting typed `ProtocolError` (`BadFrameTag`, `ChecksumMismatch`, `TruncatedFrame`) with zero traps.
- **Success Criteria:**
  - Single-tick idle or typical keystroke `0x02 Live Delta Frame` encodes in `< 64 bytes` (`< 1 KB` for standard terminal line bursts).
  - 100% fuzz/property-tested against malformed untrusted network bytes.
- **Acceptance Criteria:**
  - [ ] Pure `[u8]` / `std.bytes.Bytes` implementation (`needs {}`, compiles identically on Native and `wasm32`).
  - [ ] Includes CRC32C frame integrity check via `std.hash.crc32c`.
  - [ ] `blood check`, `blood lint`, and `blood test` pass with exit code `0`.

#### Story `S4.1.2`: Stream Chunker, Backpressure Ring-Buffer & Late-Joiner Catch-Up Planner
- **Status:** `[ ] Pending`
- **Description:** Implement `MirrorCatchUpPlanner` so a newly connected browser client (or a slow client recovering from backpressure) receives the latest zstd `Keyframe` (`0x01`) plus any trailing `DeltaEvent` frames (`0x02`) since that keyframe to land seamlessly on `current_tick`.
- **Target Files:** `repo/net_protocol.blood`, `repo/net_protocol_tests.blood`
- **Unit Test Specification (`repo/net_protocol_tests.blood`):**
  - `test "late-joining client at tick 317 receives keyframe 240 plus deltas (240..=317) and matches host hash"`: Runs host `TimeMachine` to tick `317`, builds catch-up burst via `MirrorCatchUpPlanner`, applies burst to a blank client `World` + `TermPane`, and asserts client `world_state_hash` at tick `317` equals the host's live hash bit-for-bit.
- **Success Criteria:**
  - Late-joining clients synchronize to `current_tick` in `<= 1` keyframe + `<= 119` delta ticks with exact `state_hash` parity.
  - Bounded ring buffer drops stale live frames cleanly and triggers keyframe resync if a slow client falls `> MAX_LAG_TICKS` behind.
- **Acceptance Criteria:**
  - [ ] Zero memory growth when slow subscribers stall (bounded subscriber queue).
  - [ ] Verified bit-identical catch-up across keyframe boundaries and mid-interval ticks.
  - [ ] `blood check`, `blood lint`, and `blood test` pass with exit code `0`.

---

### Feature `F4.2`: WebSocket Delta Broadcaster & Drift-Resync Coordinator (`net/mirror`)
Implement the host broadcaster and client mirror state machine handling live delta ingestion, `0x03 Parity Heartbeat` verification every 120 ticks, and automatic `0x04 Resync Request` recovery.

#### Story `S4.2.1`: `DeltaStream` Service & Multi-Client Broadcaster Hub
- **Status:** `[ ] Pending`
- **Description:** Define the `DeltaStream` capability interface and `BroadcasterHub` managing subscriber registration, initial `0x01 Handshake` catch-up dispatch, per-tick `0x02 Live Delta` fan-out, periodic `0x03 Parity Heartbeat` emission every 120 ticks, and `http` WebSocket transport wiring.
- **Target Files:** `repo/net_mirror.blood`, `repo/net_mirror_tests.blood`
- **Unit Test Specification (`repo/net_mirror_tests.blood`):**
  - `test "BroadcasterHub fans out live deltas and 120-tick parity heartbeats to multiple subscribers"`: Connects 3 simulated mirror clients at ticks `0`, `75`, and `190` over an in-memory `DeltaStream.Memory` transport under `std.tasks.Tasks.Deterministic`, steps host to tick `360`, and verifies all 3 subscribers reach tick `360` with matching `world_state_hash`.
- **Success Criteria:**
  - Multi-client fan-out synchronizes clients joining at arbitrary ticks (`0`, mid-interval, post-keyframe) with zero dropped state transitions.
  - Disconnecting one subscriber never blocks or faults the host loop or sibling subscribers.
- **Acceptance Criteria:**
  - [ ] Tested deterministically using `std.tasks.Tasks.Deterministic` and in-memory channels/streams.
  - [ ] Emits `0x03 Parity Heartbeat` automatically on every `KEYFRAME_INTERVAL` (`120` ticks).
  - [ ] `blood check`, `blood lint`, and `blood test` pass with exit code `0`.

#### Story `S4.2.2`: Client Mirror Follower, Parity Verifier & Automatic Resync Recovery
- **Status:** `[ ] Pending`
- **Description:** Implement `MirrorClient` ingesting `Handshake`, stepping its local `World` + `TermPane` on each `LiveDelta`, comparing its locally computed `world_state_hash` against every incoming `ParityHeartbeat`, and automatically emitting `0x04 ResyncRequest` (and healing via fresh keyframe) if drift or packet loss is detected.
- **Target Files:** `repo/net_mirror.blood`, `repo/net_mirror_tests.blood`
- **Unit Test Specification (`repo/net_mirror_tests.blood`):**
  - `test "MirrorClient detects artificial state corruption on ParityHeartbeat and heals via ResyncRequest"`: Steps host + `MirrorClient` in lockstep to tick `120` (asserting parity OK), deliberately corrupts 1 organism's `x` coordinate on the client at tick `150`, steps to tick `240` where `ParityHeartbeat` fires, asserts `MirrorClient` raises a drift alert, sends `ResyncRequest`, ingests the host's replacement keyframe, and restores exact `world_state_hash` parity by tick `241`.
- **Success Criteria:**
  - 100% detection rate of any state divergence at 120-tick heartbeat boundaries.
  - Automatic self-healing to bit-identical parity within 1 round-trip resync cycle.
- **Acceptance Criteria:**
  - [ ] Logs structured drift telemetry (`expected_hash`, `local_hash`, `tick`) on mismatch.
  - [ ] Buffers incoming live deltas arrived during keyframe resync so post-resync replay lands on latest tick cleanly.
  - [ ] `blood check`, `blood lint`, and `blood test` pass with exit code `0`.

---

### Feature `F4.3`: `wasm32` Browser Client, Local Detached Scrubbing & End-to-End Parity (`ui/web`)
Deliver the `wasm32` client entrypoint (`ui.web`), detached local browser history scrubbing (so viewers can pause and rewind locally while live deltas continue buffering in the background), and the 2,000-tick cross-target parity gate.

#### Story `S4.3.1`: `wasm_main.blood` (`ui.web`) Client & Detached Local History Scrubber
- **Status:** `[ ] Pending`
- **Description:** Implement the `wasm32`-compatible browser client controller (`MirrorViewer`) supporting two modes: **Live Follow** (rendering incoming host ticks in real time while caching compact keyframes + deltas in an in-memory ring store) and **Detached Local Scrub** (allowing the browser observer to pause and scrub locally through cached history while background live deltas buffer cleanly until "Jump to Live" is clicked), wired to `ui.web` (`repo/wasm_main.blood`).
- **Target Files:** `repo/ui_web.blood`, `repo/wasm_main.blood`, `repo/ui_web_tests.blood`
- **Unit Test Specification (`repo/ui_web_tests.blood`):**
  - `test "MirrorViewer detaches for local browser scrubbing while buffering live stream and snaps back to live"`: Streams ticks `0..=400` into `MirrorViewer`; at tick `200`, detaches viewer and scrubs locally to tick `85` (verifying displayed hash == tick `85`) while ticks `201..=400` continue arriving in the background; clicks `JumpToLive` and verifies viewer fast-forwards cleanly to tick `400` matching host `world_state_hash` at `400`.
- **Success Criteria:**
  - Browser observers remain strictly read-only with respect to host PTY input while enjoying full local `< 10ms` scrubbing over received history.
  - Zero dropped background frames while observer is paused/scrubbing locally (up to configured ring-buffer window).
- **Acceptance Criteria:**
  - [ ] `ui_web.blood` and `wasm_main.blood` contain zero `ffi` or OS-only dependencies (`pty`, host filesystem), compiling cleanly for `wasm32` targets.
  - [ ] Reuses the exact same `sim_*`, `term_vt_bridge`, and `ui_scene` modules as the native host.
  - [ ] `blood check`, `blood lint`, and `blood test` pass with exit code `0`.

#### Story `S4.3.2`: 2,000-Tick End-to-End Host-to-Wasm Parity Suite & Open-Source CI Workflow
- **Status:** `[ ] Pending`
- **Description:** Build the full end-to-end 2,000-tick integration & parity verification test (`parity_e2e_tests.blood`) exercising canned shell output, organism feeding/mutation, timeline forking, WebSocket binary framing, and `MirrorViewer` verification across 16 keyframe checkpoints, plus an open-source GitHub Actions CI workflow (`.github/workflows/ci.yml`) running `blood check`, `blood lint`, `blood test`, and `wasm32` target checks on Linux/Windows.
- **Target Files:** `repo/parity_e2e_tests.blood`, `.github/workflows/ci.yml`
- **Unit Test Specification (`repo/parity_e2e_tests.blood`):**
  - `test "2000-tick end-to-end host to wasm mirror parity passes all 16 keyframe Blake3 checkpoints"`: Runs a complete 2,000-tick living terminal session with realistic ANSI compiler/log output bursts, periodic user keystrokes, terminal resize, and organism evolution, streaming over the binary wire protocol into `MirrorViewer`, and asserts `0` parity mismatches across all `16` keyframe checkpoints (`ticks 120, 240, ..., 1920`) and final tick `2000`.
- **Success Criteria:**
  - `16 / 16` keyframe Blake3 `state_hash` checkpoints match bit-for-bit across 2,000 ticks.
  - Full repository passes `blood check`, `blood lint`, and `blood test` with zero warnings or errors.
- **Acceptance Criteria:**
  - [ ] Phase 4 Gate met: End-to-end 2,000-tick parity suite passes with `0` drift alerts.
  - [ ] `.github/workflows/ci.yml` automates open-source toolchain install, `blood check`, `blood lint`, and `blood test`.
  - [ ] All 24 stories in `dl.md` marked `[x]` Done with green unit tests.
