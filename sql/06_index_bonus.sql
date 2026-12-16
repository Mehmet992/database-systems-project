-- =====================================================================
-- SE 2230 - Phase 4 | Bonus (+5 pts): Secondary Index & EXPLAIN Benchmark
-- Project 9.4: Teams in a League (football_league_db)
--
-- Prerequisites: Run 01_schema.sql -> 02_data.sql -> 03_queries.sql
--                -> 04_objects.sql -> 05_roles.sql first.
-- Compatibility: MySQL Server 8.0.16+ (native DESC indexes & EXPLAIN ANALYZE).
-- Run as:        root (or an account with INDEX privilege on football_league_db;
--                league_app intentionally lacks DDL privileges per 05_roles.sql).
--
-- Objective:
--   Plays_In holds 240 match-appearance rows with only PRIMARY (match_id, player_id)
--   and the implicit FK index on (player_id). Analytical scouting queries that filter
--   and sort top-rated match performances (WHERE match_rating >= 8.5 ORDER BY
--   match_rating DESC) therefore perform a full table scan (type = ALL, rows = 240)
--   plus an extra filesort (Using where; Using filesort).
--
--   Adding the composite covering descending index:
--       idx_plays_in_rating_stats (match_rating DESC, goals, assists)
--   eliminates both the full table scan and the filesort, switching Plays_In to an
--   index-only range scan (type = range, rows = 18, Using where; Using index) because
--   InnoDB secondary index leaves also store the primary key (match_id, player_id).
--
-- Idempotency:
--   Drops idx_plays_in_rating_stats dynamically if it already exists so every run
--   cleanly reproduces both BEFORE and AFTER EXPLAIN plans and leaves the index in place.
-- =====================================================================

USE football_league_db;

-- ---------------------------------------------------------------------
-- 1) Ensure clean BEFORE state (MySQL 8 safe idempotent DROP INDEX)
-- ---------------------------------------------------------------------
SET @idx_exists := (
    SELECT COUNT(*)
    FROM information_schema.STATISTICS
    WHERE TABLE_SCHEMA = DATABASE()
      AND TABLE_NAME   = 'Plays_In'
      AND INDEX_NAME   = 'idx_plays_in_rating_stats'
);
SET @drop_sql := IF(
    @idx_exists > 0,
    'DROP INDEX idx_plays_in_rating_stats ON Plays_In',
    'DO 0'
);
PREPARE drop_idx_stmt FROM @drop_sql;
EXECUTE drop_idx_stmt;
DEALLOCATE PREPARE drop_idx_stmt;

ANALYZE TABLE Plays_In;

-- ---------------------------------------------------------------------
-- 2) BEFORE INDEX: Existing indexes & baseline EXPLAIN plans
-- ---------------------------------------------------------------------
SHOW INDEX FROM Plays_In;

-- Query A (Standalone covering candidate): Top-rated match appearances (>= 8.5)
EXPLAIN
SELECT match_id, player_id, match_rating, goals, assists
FROM Plays_In
WHERE match_rating >= 8.5
ORDER BY match_rating DESC;

-- Query B (Join with Person): Top-rated match appearances with player names
EXPLAIN
SELECT pin.match_id,
       pin.player_id,
       CONCAT(p.first_name, ' ', p.surname) AS player_name,
       pin.match_rating,
       pin.goals,
       pin.assists
FROM Plays_In AS pin
JOIN Person   AS p ON p.person_id = pin.player_id
WHERE pin.match_rating >= 8.5
ORDER BY pin.match_rating DESC;

-- Runtime execution tree & cost BEFORE index
EXPLAIN ANALYZE
SELECT match_id, player_id, match_rating, goals, assists
FROM Plays_In
WHERE match_rating >= 8.5
ORDER BY match_rating DESC;

-- ---------------------------------------------------------------------
-- 3) CREATE BONUS COVERING INDEX on Plays_In (240 rows)
-- ---------------------------------------------------------------------
CREATE INDEX idx_plays_in_rating_stats
    ON Plays_In (match_rating DESC, goals, assists);

ANALYZE TABLE Plays_In;

-- ---------------------------------------------------------------------
-- 4) AFTER INDEX: Updated index metadata & optimized EXPLAIN plans
-- ---------------------------------------------------------------------
SHOW INDEX FROM Plays_In;

-- Query A AFTER index (expected: type = range, key = idx_plays_in_rating_stats,
-- rows = 18, filtered = 100.00, Extra = Using where; Using index — NO filesort)
EXPLAIN
SELECT match_id, player_id, match_rating, goals, assists
FROM Plays_In
WHERE match_rating >= 8.5
ORDER BY match_rating DESC;

-- Query B AFTER index (expected: pin switches from ALL/240/filesort -> range/18/Using index)
EXPLAIN
SELECT pin.match_id,
       pin.player_id,
       CONCAT(p.first_name, ' ', p.surname) AS player_name,
       pin.match_rating,
       pin.goals,
       pin.assists
FROM Plays_In AS pin
JOIN Person   AS p ON p.person_id = pin.player_id
WHERE pin.match_rating >= 8.5
ORDER BY pin.match_rating DESC;

-- Runtime execution tree & cost AFTER index
EXPLAIN ANALYZE
SELECT match_id, player_id, match_rating, goals, assists
FROM Plays_In
WHERE match_rating >= 8.5
ORDER BY match_rating DESC;

-- ---------------------------------------------------------------------
-- 5) Sanity check: actual result rows (18 top-rated appearances)
-- ---------------------------------------------------------------------
SELECT pin.match_id,
       pin.player_id,
       CONCAT(p.first_name, ' ', p.surname) AS player_name,
       pin.match_rating,
       pin.goals,
       pin.assists
FROM Plays_In AS pin
JOIN Person   AS p ON p.person_id = pin.player_id
WHERE pin.match_rating >= 8.5
ORDER BY pin.match_rating DESC, pin.match_id ASC, pin.player_id ASC;
