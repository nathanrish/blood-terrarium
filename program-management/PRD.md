# Product Requirements Document (PRD) — Project Terrarium

**Project Name:** Project Terrarium
**Target Language & Toolchain:** Blood `0.0.27` (100% Open-Source / MIT)
**Delivery Tracker:** See [dl.md](file:///c:/Users/rishinath.r/Documents/0000-Git-Bucket/blood-terrarium/program-management/dl.md)

---

## 1. Vision & Core Thesis

Project Terrarium is a GPU-accelerated, time-scrubbing terminal multiplexer where every terminal pane hosts a **100,000-entity, SIMD-driven artificial-life ecosystem** powered by a bounded 16-opcode self-mutating bytecode VM. Live shell output (`stdout`/`stderr`), ANSI color bursts, and keystrokes inject thermal nutrients into the terminal grid, while the entire causal timeline is event-sourced into `bsqlite` so users can pause, scrub backward like a video editor in `< 10ms`, fork parallel universes, and mirror the live session to any web browser via WebAssembly (`wasm32`).

---

## 2. Non-Functional Budgets & Hard Invariants

| Budget / Invariant | Target | Verification Gate |
|---|---|---|
| **Native Frame Time** | `< 8.33ms` per frame (120 FPS) at 100,000 organisms (`< 4.0ms` headless physics+VM budget) | `blood bench` + steady-state `@budget(max_heap_allocs: 0)` test |
| **Timeline Scrub Latency** | `< 10ms` random-access seek to any tick `T` | Zstd keyframe load + `<= 119`-tick headless replay benchmark |
| **Cross-Target Determinism** | Bit-identical state across Native (`x86_64`/`aarch64`), Blood VM, and `wasm32` | `std.Tape` property tests + 32-byte `std.hash.Blake3` keyframe parity checks |
| **Memory & Capability Safety** | Zero `std.Unsafe` and zero `ffi` in simulation, `vt` bridge, snapshot, and wire protocol layers | Enforced at compile time by Blood package capability rules |
| **Live Mirror Bandwidth** | `< 1 KB/tick` typical delta frame (`> 1,000x` smaller than raw position streaming) | Wire frame size assertions + automatic `0x04 ResyncRequest` self-healing |

---

## 3. Epic Roadmap Summary

1. **`EPIC-1` (Phase 1): Headless SIMD Physics & Deterministic Bytecode VM Core** — `Organism.SoA`, `HeatGrid`, 8-wide `std.simd.f32x8` kinematics, 16-opcode VM, Blake3 `world_state_hash`, and 10,000-tick `std.Tape` determinism verification.
2. **`EPIC-2` (Phase 2): `bsqlite` Deterministic Time-Machine & Timeline Forking** — Little-endian snapshot codec, `std.compress.zstd` keyframe envelope, `bsqlite` WAL repository, `< 10ms` `seek(T)`, and `O(1)` immutable timeline branching.
3. **`EPIC-3` (Phase 3): Native GPU Terminal Multiplexer (`vt` + `pty` + `ui`)** — Pure `vt` ANSI/UTF-8 emulator + thermal cell-diff bridge, `PtyIo`/`FrameClock` effect isolation, multi-pane 6-stage session pipeline, and declarative GPU scene + timeline scrubber UI.
4. **`EPIC-4` (Phase 4): Live WebAssembly Browser Mirror (`wasm32`)** — CRC32C-protected binary delta wire protocol (`0x01`..`0x04`), multi-client WebSocket broadcaster & parity self-healer, detached local browser scrubber (`ui.web`), and 2,000-tick 16-checkpoint end-to-end parity verification + CI.

---

## 4. Explicit Non-Goals

- Replacing production SSH/mosh daemons or implementing legacy DEC terminal modes outside Blood's `vt` package.
- Multi-user concurrent write access to the host shell PTY in Phases 1–4 (browser `wasm32` viewers are read-only live mirrors with independent local history scrubbing).
