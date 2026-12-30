# Open-Source Technology Stack — Project Terrarium

Project Terrarium uses a **100% open-source** software stack with OSI-approved licenses across language, compiler backend, standard libraries, embedded database, virtual terminal, UI rendering, WebAssembly runtime, and CI/CD tooling. Zero proprietary SDKs or closed-source services are required.

---

## 1. Core Language, Compiler & Build Toolchain

| Layer | Technology | Version | License | Source / Repository | Architectural Role |
|---|---|---|---|---|---|
| **Programming Language & Compiler** | **Blood** (`blood`) | `v0.0.27` | **MIT** | `https://github.com/anomalyco/blood` | Primary systems language providing compile-time ownership, `@derive(std.SoA)`, zero-unsafe `std.simd`, typed effects (`needs`/`provide`), incremental checking, and VM/native test runner |
| **Native Backend & Optimizer** | **LLVM / Clang** (`clang`, `LLVM-C`) | `16+` (`18+` recommended) | **Apache-2.0 WITH LLVM-exception** | `https://github.com/llvm/llvm-project` | Native machine-code generation (x86-64 AVX2, ARM64 NEON) and auto-vectorization / bounds-check hoisting |
| **Native & Wasm Linkers** | **LLD** (`lld-link`, `ld.lld`, `wasm-ld`) | `16+` | **Apache-2.0 WITH LLVM-exception** | `https://github.com/llvm/llvm-project` | Fast native binary linking and freestanding/WASI `wasm32` WebAssembly module linking |

---

## 2. Simulation, Verification & Cryptography (`std` & `pkg/verify`)

| Layer | Module / Package | Source | License | Architectural Role |
|---|---|---|---|---|
| **Columnar ECS / Data Layout** | `std.SoA` (`@derive(Copy, std.SoA)`) | Blood `std` | **MIT** | Generates cache-aligned Structure-of-Arrays (`Organism.SoA`) with contiguous `Vec<f32>`/`Vec<u32>`/`Vec<u8>` columns |
| **Vectorized SIMD Math** | `std.simd.f32x8` | Blood `std` | **MIT** | Zero-`unsafe` 8-lane SIMD vector loads (`load_slice`), stores (`store_slice`), clamping, and arithmetic |
| **Deterministic PRNG & Shrinking** | `std.Tape` / `std.tape` | Blood `std` | **MIT** | Seeded deterministic choice stream (`std.tape.fresh`) driving organism mutations and automatic `bt1_` test failure shrinking |
| **Property & Model Verification** | `pkg/verify` (`verify`) | Blood official `pkg/` | **MIT** | Property-based testing, `ReachTracker` anti-vacuity checks, and finite-state model exploration |
| **State Parity & Wire Integrity** | `std.hash.Blake3` & `std.hash.crc32c` | Blood `std` | **MIT** | Canonical 32-byte keyframe parity hashing (`Blake3`) across Native/`wasm32` and fast wire-frame checksums (`crc32c`) |
| **Deterministic Concurrency** | `std.tasks.Tasks.Deterministic` | Blood `std` | **MIT** | Deterministic fiber scheduler for flake-free concurrent multiplexer and WebSocket broadcast tests |

---

## 3. Time-Machine Storage & Compression

| Layer | Module / Package | Source | License | Architectural Role |
|---|---|---|---|---|
| **Embedded Relational Event Store** | `pkg/bsqlite` (`bsqlite`) | Blood official `pkg/` | **MIT** (SQLite3 format: **Public Domain**) | Pure-Blood SQLite3-compatible WAL database storing `timelines`, `keyframes`, `delta_events`, and `genome_mutations`; runs over `std.sys.Fs` (disk) or `std.sys.MemFs` (in-memory tests) |
| **Keyframe Snapshot Compression** | `std.compress.zstd` | Blood `std` | **MIT** (Zstandard RFC 8878 open standard) | Pure-Blood Zstandard frame compressor/decompressor for sub-10ms 120-tick keyframe storage and WebSocket handshake transfers |

---

## 4. Terminal Emulation, Native GPU UI & WebAssembly Mirror

| Layer | Module / Package | Source | License | Architectural Role |
|---|---|---|---|---|
| **Headless Virtual Terminal** | `pkg/vt` (`vt`, `[pure]`) | Blood official `pkg/` | **MIT** | Pure ANSI/VT/UTF-8 terminal state machine shared identically between Native host and `wasm32` browser mirror |
| **OS Pseudo-Terminal** | `pkg/pty` (`pty`) | Blood official `pkg/` | **MIT** | Spawns interactive OS shell processes behind our capability-isolated `PtyIo` service |
| **Native GPU Windowing & Scene** | `pkg/ui` & `pkg/ui.app` | Blood official `pkg/` | **MIT** | Hardware-accelerated cross-platform native desktop windowing, glyph rendering, organism particle overlay, and timeline scrubber bar |
| **Browser Wasm UI & Graphics** | `pkg/ui.web` + **WebAssembly (`wasm32`)** + **WebGL2 / HTML5 Canvas** | Blood official `pkg/` + W3C / Khronos Open Standards | **MIT** / **W3C Royalty-Free** | Zero-plugin open browser runtime executing identical Blood simulation + `vt` core locally at 60–120 FPS |
| **Live Delta Transport** | `pkg/http` (HTTP/1.1, HTTP/2 & RFC 6455 WebSockets) | Blood official `pkg/` | **MIT** | Streams compact `< 1 KB/tick` binary delta frames (`0x02`) and 120-tick Blake3 parity heartbeats (`0x03`) from native host to browsers |

---

## 5. DevOps, Version Control & Program Management

| Layer | Tool / Standard | License / Tier | Architectural Role |
|---|---|---|---|
| **Version Control** | **Git** (`2.51+`) | **GPL-2.0-only** | Distributed source control for story-by-story atomic commits |
| **Forge CLI & Automation** | **GitHub CLI** (`gh`) | **MIT** | Issue, repository, PR, and CI workflow management from terminal |
| **Architecture & Diagrams** | **Markdown (GFM) + Mermaid.js** | **MIT** | Plain-text versioned delivery ledger (`dl.md`), ADRs, PRD, and architecture diagrams (`pkg/mermaid` compatible) |
| **Static Analysis & Profiling** | `blood check`, `blood lint`, `blood bench`, `blood profile` | **MIT** | Built-in sub-second type/effect/linearity checker, linter, zero-alloc `@budget` enforcement, and micro-benchmarking |
