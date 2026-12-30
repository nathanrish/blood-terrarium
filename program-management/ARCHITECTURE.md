# System Architecture — Project Terrarium

Project Terrarium is built on a **Hexagonal Capability-Isolated Architecture** in **Blood `v0.0.27`**. All deterministic business and simulation logic lives inside a pure, `ffi`-free, `std.Unsafe`-free core that compiles unchanged to both native desktop targets (`x86_64` / `aarch64`) and browser WebAssembly (`wasm32`), while all side effects (OS PTY, filesystem, wall clock, GPU windowing, and WebSocket transport) are injected at compile time via Blood's `needs` / `provide` effect system.

---

## 1. High-Level System & Capability Boundary Diagram

```mermaid
flowchart TB
    subgraph HostNative["Native Host Shell (main.blood — provide { std.sys.Host, PtyIo.Live, DeltaStream.Live })"]
        UIApp["pkg/ui + ui.app (120 FPS Native GPU Window)"]
        OSPTY["pkg/pty (Live OS Shell PTY)"]
        WSServer["pkg/http (WebSocket Broadcaster Hub)"]
        DiskFS["std.sys.Fs (WAL Disk Persistence)"]
    end

    subgraph PureCore["Pure Deterministic Core (Zero std.Unsafe, Zero FFI — Shared Native + wasm32)"]
        Mux["MuxSession & 6-Stage Tick Pipeline (FIXED_DT = 1/120s)"]
        VTBridge["term_vt_bridge (pkg/vt Screen + ANSI-to-Heat Coupling)"]
        SimWorld["sim_world (Organism.SoA 100k Entities + HeatGrid)"]
        SimVM["sim_vm (16-Op Bounded Bytecode VM + std.Tape)"]
        SimSIMD["sim_simd (8-Wide std.simd.f32x8 Kinematics & Metabolism)"]
        SimHash["sim_hash (Canonical 32-Byte std.hash.Blake3 Digest)"]
        Scene["ui_scene & ui_scrubber (Declarative Render Plan & Scrubber FSM)"]
        Wire["net_protocol (Binary Wire Codec 0x01..0x04 + CRC32C)"]
    end

    subgraph TimeMachine["Time-Travel Event Store (needs { std.sys.Fs } — Disk or MemFs)"]
        Snap["store_snapshot (Little-Endian Codec + std.compress.zstd)"]
        SQLite["store_db & store_timeline (pkg/bsqlite Keyframes + Delta DAG)"]
    end

    subgraph BrowserWasm["Browser Wasm Mirror (wasm_main.blood — wasm32 + pkg/ui.web)"]
        WSClient["WebSocket MirrorClient & Parity Verifier"]
        LocalScrub["MirrorViewer (Live Follow + Detached Local Ring Scrubber)"]
        WebUI["pkg/ui.web (WebGL2 / Canvas Renderer)"]
    end

    OSPTY -->|"PTY_OUT bytes"| Mux
    UIApp -->|"KEY_IN / Scrubber / HeatBrush"| Mux
    Mux -->|"1. Log Deltas & 120-Tick Keyframes"| SQLite
    SQLite <--> Snap
    SQLite <--> DiskFS
    Mux -->|"2. Apply Shell Bytes"| VTBridge
    VTBridge -->|"3. Dirty-Cell Thermal Energy"| SimWorld
    SimWorld -->|"4a. 1 Op/Tick"| SimVM
    SimVM -->|"4b. Contiguous f32 Slices"| SimSIMD
    SimSIMD --> SimWorld
    SimWorld -->|"5. Every 120 Ticks"| SimHash
    Mux -->|"6. View Borrow"| Scene
    Scene --> UIApp
    Mux -->|"Delta Events & Keyframes"| Wire
    Wire --> WSServer
    WSServer ==>|"Binary Frames (< 1 KB/tick)"| WSClient
    WSClient -->|"Reuses Exact PureCore"| LocalScrub
    LocalScrub --> WebUI
```

---

## 2. Deterministic 6-Stage Tick & Event Pipeline

Every discrete simulation tick (`FIXED_DT = 1.0 / 120.0` seconds) runs the exact same 6-stage deterministic pipeline:

```mermaid
sequenceDiagram
    autonumber
    participant Host as Host Shell (PtyIo / UI)
    participant Mux as MuxSession
    participant Store as bsqlite TimeMachine
    participant VT as TermPane (pkg/vt)
    participant Sim as World (VM + SIMD f32x8)
    participant Net as BroadcasterHub (WS)

    Host->>Mux: Poll PTY bytes, keystrokes, resize, or brush mutations
    Mux->>Mux: Tag ordered DeltaEvent(timeline_id, tick, seq)
    Mux->>Store: Append DeltaEvents batch (WAL transaction)
    Mux->>Net: Broadcast 0x02 Live Delta Frame (< 1 KB)
    Mux->>VT: Apply PTY_OUT / RESIZE to vt cell grid
    VT->>Sim: Inject dirty-cell thermal energy into World.heat_grid
    Mux->>Sim: step_vm(mut world, mut tape) [1 opcode per living organism]
    Mux->>Sim: step_physics_simd(mut world, FIXED_DT, DRAG) + step_heat_grid
    alt tick % 120 == 0 (Keyframe Checkpoint)
        Sim->>Mux: world_state_hash(world) -> [u8; 32] (Blake3)
        Mux->>Store: zstd-compress World + VT + Tape -> INSERT INTO keyframes
        Mux->>Net: Broadcast 0x03 Parity Heartbeat (tick, state_hash)
    end
    Mux->>Host: Build zero-copy ui_scene render frame (terminal + 100k organisms)
```

---

## 3. Time-Travel & Timeline Forking Data Model (`bsqlite` ERD)

Forking a timeline at historical tick `T` records `parent_timeline_id` and `fork_tick` in `O(1)` without duplicating pre-fork history, while writing an immediate anchor keyframe at `T` so all subsequent seeks stay `< 10ms` (`<= 119` headless replay ticks).

```mermaid
erDiagram
    TIMELINES ||--o{ TIMELINES : "forks from (parent_timeline_id)"
    TIMELINES ||--o{ KEYFRAMES : "anchors every 120 ticks"
    TIMELINES ||--o{ DELTA_EVENTS : "records causal inputs"
    TIMELINES ||--o{ GENOME_MUTATIONS : "indexes evolutionary lineages"

    TIMELINES {
        int id PK
        text name
        int parent_timeline_id FK
        int fork_tick
        int initial_seed
        int cols
        int rows
        int created_at_ms
    }

    KEYFRAMES {
        int id PK
        int timeline_id FK
        int tick
        blob state_hash "32-byte Blake3 parity digest"
        blob tape_state "Serialized std.Tape PRNG state"
        blob world_blob_zstd "zstd(Organism.SoA + genomes + heat_grid)"
        blob vt_blob_zstd "zstd(vt cells + cursor + modes)"
        int organism_count
        int created_at_ms
    }

    DELTA_EVENTS {
        int id PK
        int timeline_id FK
        int tick
        int seq
        int event_type "1=PTY_OUT, 2=KEY_IN, 3=RESIZE, 4=MUTATE_INJECT"
        blob payload
    }

    GENOME_MUTATIONS {
        int id PK
        int timeline_id FK
        int tick
        int genome_idx
        int parent_genome_idx
        blob bytecode "16-opcode genome snapshot"
        int population_peak
    }
```

---

## 4. Native-to-Wasm Mirror Protocol & Self-Healing State Machine

Because the `wasm32` browser client executes the identical `sim_*` and `term_*` Blood code locally, the network wire protocol only sends causal deltas and self-heals automatically on any Blake3 heartbeat mismatch:

```mermaid
stateDiagram-v2
    [*] --> Connecting
    Connecting --> SyncingKeyframe: Receive 0x01 Handshake (TimelineMeta + zstd Keyframe)
    SyncingKeyframe --> LiveFollow: Decompress World + VT + Tape & Verify Blake3 Hash
    LiveFollow --> LiveFollow: Receive 0x02 LiveDelta -> Apply & Step VM + SIMD
    LiveFollow --> ParityCheck: Receive 0x03 ParityHeartbeat (every 120 ticks)
    ParityCheck --> LiveFollow: local_hash == host_hash
    ParityCheck --> RequestingResync: local_hash != host_hash (Emit 0x04 ResyncRequest)
    RequestingResync --> SyncingKeyframe: Receive Fresh 0x01 Keyframe + Trailing Deltas
    LiveFollow --> DetachedScrub: User Drags Browser Scrubber / Clicks Pause
    DetachedScrub --> DetachedScrub: Seek Locally (< 10ms) While Buffering Live Stream
    DetachedScrub --> LiveFollow: Click "Jump to Live" (Fast-Forward Buffered Deltas)
```

---

## 5. Project Folder & Module Layout

```text
blood-terrarium/
├── program-management/             # Governance, architecture & story tracking
│   ├── dl.md                       # Master Phase -> Epic -> Feature -> Story delivery ledger
│   ├── ADRs.md                     # Architecture Decision Records (ADR-001..ADR-007)
│   ├── TECH_STACK.md               # 100% Open-Source technology & license matrix
│   ├── ARCHITECTURE.md             # System architecture & Mermaid diagrams (this file)
│   ├── PRD.md                      # Product Requirements Document & hard budgets
│   └── ERD.sql                     # Canonical bsqlite / SQLite3 schema DDL
│
└── repo/                           # Blood v0.0.27 source package & unit test suites
    ├── package.blood               # Package manifest, toolchain pin ("0.0.27"), deps & caps
    ├── main.blood                  # Native desktop entrypoint (wires provide { Host })
    ├── wasm_main.blood             # Browser wasm32 entrypoint (wires ui.web)
    ├── sim_world.blood             # [Phase 1] Organism (@derive(Copy, std.SoA)), Genome, World, HeatGrid
    ├── sim_world_tests.blood
    ├── sim_simd.blood              # [Phase 1] 8-wide std.simd.f32x8 kinematics, drag & @budget bench
    ├── sim_simd_tests.blood
    ├── sim_vm.blood                # [Phase 1] Bounded 16-op bytecode VM (1 op/tick + std.Tape mutation)
    ├── sim_vm_tests.blood
    ├── sim_hash.blood              # [Phase 1] Canonical little-endian 32-byte Blake3 state_hash
    ├── sim_determinism_tests.blood # [Phase 1] Property shrinking + 10,000-tick endurance verification
    ├── store_snapshot.blood        # [Phase 2] Binary snapshot codec + std.compress.zstd envelope
    ├── store_snapshot_tests.blood
    ├── store_db.blood              # [Phase 2] bsqlite schema initialization, keyframes & delta batches
    ├── store_db_tests.blood
    ├── store_timeline.blood        # [Phase 2] < 10ms seek(T) engine & O(1) timeline DAG forking
    ├── store_timeline_tests.blood
    ├── term_vt_bridge.blood        # [Phase 3] Pure pkg/vt wrapper & ANSI dirty-cell-to-heat coupling
    ├── term_vt_bridge_tests.blood
    ├── effects_pty.blood           # [Phase 3] PtyIo service (.Live vs .Scripted test layer)
    ├── effects_clock.blood         # [Phase 3] FrameClock fixed-timestep accumulator service
    ├── effects_tests.blood
    ├── mux_session.blood           # [Phase 3] Multi-pane controller & 6-stage deterministic pipeline
    ├── mux_session_tests.blood
    ├── ui_scene.blood              # [Phase 3] Zero-copy declarative render plan & energy color palette
    ├── ui_scene_tests.blood
    ├── ui_scrubber.blood           # [Phase 3] Interactive scrubber, heat-brush & fork state machine
    ├── ui_scrubber_tests.blood
    ├── net_protocol.blood          # [Phase 4] Binary wire frames (0x01..0x04), CRC32C & catch-up planner
    ├── net_protocol_tests.blood
    ├── net_mirror.blood            # [Phase 4] BroadcasterHub, MirrorClient & self-healing parity resync
    ├── net_mirror_tests.blood
    ├── ui_web.blood                # [Phase 4] Browser MirrorViewer & detached local history scrubber
    ├── ui_web_tests.blood
    └── parity_e2e_tests.blood      # [Phase 4] 2,000-tick 16-checkpoint Host-to-Wasm E2E parity gate
```
