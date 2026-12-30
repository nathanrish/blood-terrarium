-- =============================================================================
-- Project Terrarium — Canonical bsqlite Entity-Relationship Schema (ERD.sql)
-- =============================================================================
-- Engine: Blood first-party `bsqlite` (MIT, SQLite3-compatible)
-- Purpose: Deterministic event sourcing, zstd-compressed 120-tick keyframes,
--          sub-10ms random-access time-scrubbing, and O(1) timeline forking.
-- =============================================================================

PRAGMA journal_mode = WAL;
PRAGMA synchronous = NORMAL;
PRAGMA foreign_keys = ON;

-- 1. Timelines (Supports parallel-universe branching via self-referential FK)
CREATE TABLE IF NOT EXISTS timelines (
    id                  INTEGER PRIMARY KEY AUTOINCREMENT,
    name                TEXT    NOT NULL,
    parent_timeline_id  INTEGER REFERENCES timelines(id) ON DELETE SET NULL,
    fork_tick           INTEGER,                     -- NULL for root timelines
    initial_seed        INTEGER NOT NULL,            -- Root std.Tape seed (u64 bits)
    cols                INTEGER NOT NULL CHECK (cols > 0),
    rows                INTEGER NOT NULL CHECK (rows > 0),
    head_tick           INTEGER NOT NULL DEFAULT 0 CHECK (head_tick >= 0),
    created_at_ms       INTEGER NOT NULL,
    CHECK (
        (parent_timeline_id IS NULL AND fork_tick IS NULL) OR
        (parent_timeline_id IS NOT NULL AND fork_tick IS NOT NULL AND fork_tick >= 0)
    )
);

-- 2. Keyframes (Periodic zstd-compressed full snapshots every 120 ticks)
CREATE TABLE IF NOT EXISTS keyframes (
    id                  INTEGER PRIMARY KEY AUTOINCREMENT,
    timeline_id         INTEGER NOT NULL REFERENCES timelines(id) ON DELETE CASCADE,
    tick                INTEGER NOT NULL CHECK (tick >= 0),
    state_hash          BLOB    NOT NULL,            -- 32-byte std.hash.Blake3 parity digest
    tape_state          BLOB    NOT NULL,            -- Serialized std.Tape PRNG state
    world_blob_zstd     BLOB    NOT NULL,            -- zstd(Organism.SoA + genomes + heat_grid)
    vt_blob_zstd        BLOB    NOT NULL,            -- zstd(vt terminal cells + cursor + modes)
    organism_count      INTEGER NOT NULL CHECK (organism_count >= 0),
    created_at_ms       INTEGER NOT NULL,
    UNIQUE (timeline_id, tick)
);

-- 3. Delta Events (Ordered causal inputs applied between keyframes)
--    event_type:
--      1 = PTY_OUT        (raw bytes emitted by shell process)
--      2 = KEY_IN         (user keystrokes forwarded to PTY)
--      3 = RESIZE         (new cols: u32, rows: u32)
--      4 = MUTATE_INJECT  (manual heat-brush / genome mutation injection)
CREATE TABLE IF NOT EXISTS delta_events (
    id                  INTEGER PRIMARY KEY AUTOINCREMENT,
    timeline_id         INTEGER NOT NULL REFERENCES timelines(id) ON DELETE CASCADE,
    tick                INTEGER NOT NULL CHECK (tick >= 0),
    seq                 INTEGER NOT NULL CHECK (seq >= 0),
    event_type          INTEGER NOT NULL CHECK (event_type IN (1, 2, 3, 4)),
    payload             BLOB    NOT NULL,
    UNIQUE (timeline_id, tick, seq)
);

-- 4. Genome Mutations (Evolutionary lineage index for UI inspection)
CREATE TABLE IF NOT EXISTS genome_mutations (
    id                  INTEGER PRIMARY KEY AUTOINCREMENT,
    timeline_id         INTEGER NOT NULL REFERENCES timelines(id) ON DELETE CASCADE,
    tick                INTEGER NOT NULL CHECK (tick >= 0),
    genome_idx          INTEGER NOT NULL CHECK (genome_idx >= 0),
    parent_genome_idx   INTEGER,
    bytecode            BLOB    NOT NULL,            -- 16-op encoded bytecode snapshot
    population_peak     INTEGER NOT NULL DEFAULT 1
);

-- Indexes for Sub-10ms Seeking & Ordered Delta Replay
CREATE INDEX IF NOT EXISTS idx_keyframes_seek
    ON keyframes (timeline_id, tick DESC);

CREATE INDEX IF NOT EXISTS idx_deltas_replay
    ON delta_events (timeline_id, tick ASC, seq ASC);

CREATE INDEX IF NOT EXISTS idx_timelines_parent
    ON timelines (parent_timeline_id, fork_tick);

CREATE INDEX IF NOT EXISTS idx_mutations_timeline
    ON genome_mutations (timeline_id, tick DESC);
