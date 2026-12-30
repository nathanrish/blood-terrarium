# Blood Terrarium

> **A GPU-accelerated, time-scrubbing living terminal multiplexer built in [Blood](https://github.com/anomalyco/blood) (`v0.0.27`).**

Every terminal pane hosts a **100,000-entity, SIMD-driven artificial-life simulation** powered by a bounded 16-opcode self-mutating bytecode VM. Shell `stdout`/`stderr` streams, ANSI output, and keystrokes act as live thermal nutrients and environmental forces on the terminal cell grid—while the entire universe is deterministically event-sourced in `bsqlite` (`std.compress.zstd` keyframes + delta logs) for `< 10ms` random-access time-scrubbing, `O(1)` parallel-universe timeline forking, and live `< 1 KB/tick` WebAssembly (`wasm32`) browser mirroring.

---

## Repository Structure

| Directory | Purpose |
|---|---|
| [`program-management/`](./program-management/) | Master Phase -> Epic -> Feature -> Story delivery ledger ([`dl.md`](./program-management/dl.md)), [`ADRs.md`](./program-management/ADRs.md), 100% open-source [`TECH_STACK.md`](./program-management/TECH_STACK.md), [`ARCHITECTURE.md`](./program-management/ARCHITECTURE.md) (Mermaid diagrams), [`PRD.md`](./program-management/PRD.md), and [`ERD.sql`](./program-management/ERD.sql) |
| [`repo/`](./repo/) | Blood `v0.0.27` source package, unit & `std.Tape` property-shrinking test suites, `bsqlite` time-machine, `vt` bridge, native `ui` scene/scrubber, and `wasm32` mirror protocol |

---

## Quick Start

```powershell
cd repo
blood check
blood lint
blood test
```

## License

100% Open Source under the [MIT License](./LICENSE).
