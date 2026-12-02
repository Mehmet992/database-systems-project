-- =====================================================================
-- SE 2230 - Phase 2 | BCNF Normalization Case Study Verification Script
-- Case Study: Option 1B — Flat_Player_Roster (15 attributes, 30 rows)
--
-- Prerequisites: Run sql/01_schema.sql and sql/02_data.sql first so
--                football_league_db is populated.
-- Safety: Runs inside an isolated schema (normalization_case_study) so
--         football_league_db is never modified.
-- =====================================================================

SET NAMES utf8mb4;

DROP DATABASE IF EXISTS normalization_case_study;
CREATE DATABASE normalization_case_study
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_unicode_ci;
USE normalization_case_study;

-- ---------------------------------------------------------------------
-- 1. Unnormalized / Flat Spreadsheet-Style Table (15 attributes)
--    Combines contract spells, player details, citizenship/confederation,
--    club details, and home stadium details into one redundant table.
-- ---------------------------------------------------------------------
CREATE TABLE Flat_Player_Roster (
    player_id       INT NOT NULL,
    team_id         INT NOT NULL,
    start_date      DATE NOT NULL,
    end_date        DATE NOT NULL,
    jersey_number   TINYINT UNSIGNED NOT NULL,
    contract_type   ENUM('PERMANENT', 'LOAN') NOT NULL,
    salary_eur      DECIMAL(12, 2) NOT NULL,
    player_name     VARCHAR(65) NOT NULL,
    citizenship_id  INT NOT NULL,
    country_name    VARCHAR(50) NOT NULL,
    confederation   ENUM('UEFA', 'CONMEBOL', 'CAF', 'AFC', 'CONCACAF', 'OFC') NOT NULL,
    team_name       VARCHAR(40) NOT NULL,
    home_stadium_id INT NOT NULL,
    stadium_name    VARCHAR(60) NOT NULL,
    stadium_city    VARCHAR(60) NOT NULL,
    PRIMARY KEY (player_id, team_id, start_date)
);

-- Populate 30 real contract rows from football_league_db, deliberately
-- including multi-club transfer histories (e.g., Kyle Walker, Chris Wood,
-- Declan Rice, Cole Palmer, Mohamed Salah) and a loan-to-permanent renewal
-- at the same club (Wilson Isidor at Sunderland) that proves why start_date
-- is required in the composite candidate key (player_id, team_id, start_date).
INSERT INTO Flat_Player_Roster (
    player_id, team_id, start_date, end_date, jersey_number, contract_type, salary_eur,
    player_name, citizenship_id, country_name, confederation,
    team_name, home_stadium_id, stadium_name, stadium_city
)
SELECT
    pf.player_id,
    pf.team_id,
    pf.start_date,
    pf.end_date,
    pf.jersey_number,
    pf.contract_type,
    pf.salary_eur,
    CONCAT(p.first_name, ' ', p.surname) AS player_name,
    c.country_id                         AS citizenship_id,
    c.country_name,
    c.confederation,
    t.team_name,
    s.stadium_id                         AS home_stadium_id,
    s.stadium_name,
    s.city                               AS stadium_city
FROM football_league_db.Plays_For pf
JOIN football_league_db.Person  p ON p.person_id  = pf.player_id
JOIN football_league_db.Country c ON c.country_id = p.citizenship_country_id
JOIN football_league_db.Team    t ON t.team_id    = pf.team_id
JOIN football_league_db.Stadium s ON s.stadium_id = t.home_stadium_id
WHERE pf.player_id IN (
    44,   -- Declan Rice        (Arsenal + West Ham)                 -> 2 rows
    46,   -- Bukayo Saka        (Arsenal)                            -> 1 row
    59,   -- Caoimhin Kelleher  (Brentford + Liverpool)              -> 2 rows
    71,   -- Martin Dubravka    (Burnley + Newcastle)                -> 2 rows
    72,   -- Kyle Walker        (Burnley + Man City + Tottenham)     -> 3 rows
    80,   -- Moises Caicedo     (Chelsea — CONMEBOL)                 -> 1 row
    82,   -- Cole Palmer        (Chelsea + Man City)                 -> 2 rows
    112,  -- Mohamed Salah      (Liverpool + Chelsea — CAF)          -> 2 rows
    113,  -- James Trafford     (Man City + Burnley)                 -> 2 rows
    118,  -- Erling Haaland     (Man City)                           -> 1 row
    123,  -- Bryan Mbeumo       (Man Utd + Brentford — CAF)          -> 2 rows
    136,  -- Chris Wood         (Nottm Forest + Newcastle + Burnley — OFC) -> 3 rows
    142,  -- Wilson Isidor      (Sunderland LOAN + PERMANENT)        -> 2 rows
    146,  -- Joao Palhinha      (Tottenham LOAN + Fulham)            -> 2 rows
    147,  -- Mohammed Kudus     (Tottenham + West Ham — CAF)         -> 2 rows
    154   -- Jarrod Bowen       (West Ham)                           -> 1 row
)
ORDER BY pf.player_id, pf.start_date;

-- Preview sample rows from the flat table
SELECT player_id, player_name, country_name, confederation,
       team_name, stadium_name, start_date, contract_type, jersey_number
FROM Flat_Player_Roster
ORDER BY player_id, start_date
LIMIT 12;

-- ---------------------------------------------------------------------
-- 2. BCNF Decomposition (5 Lossless, Dependency-Preserving BCNF Tables)
--    Step 1: R1 = BCNF_Country   (citizenship_id -> country_name, confederation)
--    Step 2: R2 = BCNF_Player    (player_id -> player_name, citizenship_id)
--    Step 3: R3 = BCNF_Stadium   (home_stadium_id -> stadium_name, stadium_city)
--    Step 4: R4 = BCNF_Team      (team_id -> team_name, home_stadium_id)
--            R5 = BCNF_Plays_For (player_id, team_id, start_date -> terms)
-- ---------------------------------------------------------------------
CREATE TABLE BCNF_Country (
    citizenship_id INT PRIMARY KEY,
    country_name   VARCHAR(50) NOT NULL UNIQUE,
    confederation  ENUM('UEFA', 'CONMEBOL', 'CAF', 'AFC', 'CONCACAF', 'OFC') NOT NULL
);

CREATE TABLE BCNF_Stadium (
    home_stadium_id INT PRIMARY KEY,
    stadium_name    VARCHAR(60) NOT NULL,
    stadium_city    VARCHAR(60) NOT NULL,
    UNIQUE (stadium_name, stadium_city)
);

CREATE TABLE BCNF_Team (
    team_id         INT PRIMARY KEY,
    team_name       VARCHAR(40) NOT NULL UNIQUE,
    home_stadium_id INT NOT NULL,
    FOREIGN KEY (home_stadium_id) REFERENCES BCNF_Stadium(home_stadium_id)
);

CREATE TABLE BCNF_Player (
    player_id      INT PRIMARY KEY,
    player_name    VARCHAR(65) NOT NULL,
    citizenship_id INT NOT NULL,
    FOREIGN KEY (citizenship_id) REFERENCES BCNF_Country(citizenship_id)
);

CREATE TABLE BCNF_Plays_For (
    player_id     INT NOT NULL,
    team_id       INT NOT NULL,
    start_date    DATE NOT NULL,
    end_date      DATE NOT NULL,
    jersey_number TINYINT UNSIGNED NOT NULL,
    contract_type ENUM('PERMANENT', 'LOAN') NOT NULL,
    salary_eur    DECIMAL(12, 2) NOT NULL,
    PRIMARY KEY (player_id, team_id, start_date),
    FOREIGN KEY (player_id) REFERENCES BCNF_Player(player_id),
    FOREIGN KEY (team_id)   REFERENCES BCNF_Team(team_id)
);

-- ---------------------------------------------------------------------
-- 3. Load Decomposed Tables Using INSERT ... SELECT DISTINCT
-- ---------------------------------------------------------------------
INSERT INTO BCNF_Country (citizenship_id, country_name, confederation)
SELECT DISTINCT citizenship_id, country_name, confederation
FROM Flat_Player_Roster;

INSERT INTO BCNF_Stadium (home_stadium_id, stadium_name, stadium_city)
SELECT DISTINCT home_stadium_id, stadium_name, stadium_city
FROM Flat_Player_Roster;

INSERT INTO BCNF_Team (team_id, team_name, home_stadium_id)
SELECT DISTINCT team_id, team_name, home_stadium_id
FROM Flat_Player_Roster;

INSERT INTO BCNF_Player (player_id, player_name, citizenship_id)
SELECT DISTINCT player_id, player_name, citizenship_id
FROM Flat_Player_Roster;

INSERT INTO BCNF_Plays_For (
    player_id, team_id, start_date, end_date, jersey_number, contract_type, salary_eur
)
SELECT DISTINCT
    player_id, team_id, start_date, end_date, jersey_number, contract_type, salary_eur
FROM Flat_Player_Roster;

-- Row-count summary showing redundancy removal
SELECT 'Flat_Player_Roster' AS table_name, COUNT(*) AS row_count FROM Flat_Player_Roster
UNION ALL SELECT 'BCNF_Country',   COUNT(*) FROM BCNF_Country
UNION ALL SELECT 'BCNF_Stadium',   COUNT(*) FROM BCNF_Stadium
UNION ALL SELECT 'BCNF_Team',      COUNT(*) FROM BCNF_Team
UNION ALL SELECT 'BCNF_Player',    COUNT(*) FROM BCNF_Player
UNION ALL SELECT 'BCNF_Plays_For', COUNT(*) FROM BCNF_Plays_For;

-- ---------------------------------------------------------------------
-- 4. Lossless-Join Verification: Reconstruct & Compare with Flat Table
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_Reconstructed_Roster AS
SELECT
    pf.player_id,
    pf.team_id,
    pf.start_date,
    pf.end_date,
    pf.jersey_number,
    pf.contract_type,
    pf.salary_eur,
    pl.player_name,
    c.citizenship_id,
    c.country_name,
    c.confederation,
    t.team_name,
    s.home_stadium_id,
    s.stadium_name,
    s.stadium_city
FROM BCNF_Plays_For pf
JOIN BCNF_Player  pl ON pl.player_id       = pf.player_id
JOIN BCNF_Country c  ON c.citizenship_id   = pl.citizenship_id
JOIN BCNF_Team    t  ON t.team_id          = pf.team_id
JOIN BCNF_Stadium s  ON s.home_stadium_id  = t.home_stadium_id;

-- Check 1: Row counts (Original Flat vs Reconstructed Join)
SELECT
    (SELECT COUNT(*) FROM Flat_Player_Roster)     AS flat_row_count,
    (SELECT COUNT(*) FROM v_Reconstructed_Roster) AS joined_row_count;

-- Check 2: Symmetric Difference (compatible with all MySQL 8.0.16+ versions)
-- Expected result: missing_from_joined = 0, extra_in_joined = 0
SELECT
    (SELECT COUNT(*)
     FROM Flat_Player_Roster f
     WHERE NOT EXISTS (
         SELECT 1 FROM v_Reconstructed_Roster r
         WHERE r.player_id       = f.player_id
           AND r.team_id         = f.team_id
           AND r.start_date      = f.start_date
           AND r.end_date        = f.end_date
           AND r.jersey_number   = f.jersey_number
           AND r.contract_type   = f.contract_type
           AND r.salary_eur      = f.salary_eur
           AND r.player_name     = f.player_name
           AND r.citizenship_id  = f.citizenship_id
           AND r.country_name    = f.country_name
           AND r.confederation   = f.confederation
           AND r.team_name       = f.team_name
           AND r.home_stadium_id = f.home_stadium_id
           AND r.stadium_name    = f.stadium_name
           AND r.stadium_city    = f.stadium_city
     )) AS missing_from_joined,
    (SELECT COUNT(*)
     FROM v_Reconstructed_Roster r
     WHERE NOT EXISTS (
         SELECT 1 FROM Flat_Player_Roster f
         WHERE f.player_id       = r.player_id
           AND f.team_id         = r.team_id
           AND f.start_date      = r.start_date
           AND f.end_date        = r.end_date
           AND f.jersey_number   = r.jersey_number
           AND f.contract_type   = r.contract_type
           AND f.salary_eur      = r.salary_eur
           AND f.player_name     = r.player_name
           AND f.citizenship_id  = r.citizenship_id
           AND f.country_name    = r.country_name
           AND f.confederation   = r.confederation
           AND f.team_name       = r.team_name
           AND f.home_stadium_id = r.home_stadium_id
           AND f.stadium_name    = r.stadium_name
           AND f.stadium_city    = r.stadium_city
     )) AS extra_in_joined;
