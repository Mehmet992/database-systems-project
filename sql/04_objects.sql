-- =====================================================================
-- SE 2230 - Phase 3 | SQL Objects (Views, Function, Procedure, Triggers)
-- Project 9.4: Teams in a League (football_league_db)
--
-- Prerequisites: Run sql/01_schema.sql and sql/02_data.sql first.
-- Compatibility: MySQL Server 8.0.16+ (ONLY_FULL_GROUP_BY & log_bin safe).
--
-- Objects Defined (fixed names for sql/05_roles.sql GRANT statements):
--   * Table (guard): Audit_Log
--   * Views (3):     v_public_players, v_league_standings, v_player_season_stats
--   * Function (1):  fn_player_goal_contributions
--   * Procedure (1): sp_transfer_player
--   * Triggers (2):  trg_plays_for_audit, trg_match_event_check
-- =====================================================================

SET NAMES utf8mb4;
USE football_league_db;

-- Safety guard in case 04_objects.sql is run independently of updated 01_schema.sql
CREATE TABLE IF NOT EXISTS Audit_Log (
    audit_id INT PRIMARY KEY AUTO_INCREMENT,
    table_name VARCHAR(64) NOT NULL,
    action_type ENUM('INSERT', 'UPDATE', 'DELETE') NOT NULL,
    record_key VARCHAR(120) NOT NULL,
    old_values TEXT DEFAULT NULL,
    new_values TEXT DEFAULT NULL,
    changed_by VARCHAR(100) NOT NULL,
    changed_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- =====================================================================
-- 1. FUNCTION
-- =====================================================================
DROP FUNCTION IF EXISTS fn_player_goal_contributions;

DELIMITER $$

-- Returns total goal contributions (goals + assists) for a given player across Plays_In
CREATE FUNCTION fn_player_goal_contributions(p_player_id INT)
RETURNS INT
READS SQL DATA
BEGIN
    DECLARE v_total INT DEFAULT 0;

    SELECT COALESCE(SUM(pin.goals + pin.assists), 0)
      INTO v_total
    FROM Plays_In AS pin
    WHERE pin.player_id = p_player_id;

    RETURN v_total;
END$$

DELIMITER ;

-- =====================================================================
-- 2. VIEWS (3)
-- =====================================================================

-- View 1: Public player directory hiding ALL sensitive columns
-- Excluded: Person.email, Person.phone, Plays_For.salary_eur, Coach.salary_eur, Team.transfer_budget_eur
-- Uses Season '2025/26' date overlap instead of CURDATE() so active season contracts resolve consistently.
CREATE OR REPLACE VIEW v_public_players AS
SELECT pl.person_id AS player_id,
       CONCAT(p.first_name, ' ', p.surname) AS full_name,
       p.pseudonym,
       TIMESTAMPDIFF(YEAR, p.date_of_birth, s.end_date) AS age_in_season,
       p.place_of_birth,
       p.country_of_birth,
       c.country_name AS citizenship,
       c.confederation,
       p.second_citizenship,
       p.height_cm,
       p.is_active,
       pl.preferred_foot,
       pl.market_value_eur,
       pl.national_team_status,
       pl.national_team,
       pl.intl_appearances,
       pos.position_code AS main_position_code,
       pos.position_name AS main_position_name,
       pos.position_group,
       t.team_id AS current_team_id,
       t.team_name AS current_team,
       t.short_code AS team_short_code,
       pf.jersey_number,
       pf.is_captain,
       pf.contract_type,
       pf.end_date AS contract_end_date,
       fn_player_goal_contributions(pl.person_id) AS goal_contributions
FROM Player AS pl
JOIN Person AS p       ON p.person_id = pl.person_id
JOIN Country AS c      ON c.country_id = p.citizenship_country_id
LEFT JOIN Can_Play AS cp
       ON cp.player_id = pl.person_id
      AND cp.is_main_position = TRUE
LEFT JOIN Position AS pos
       ON pos.position_id = cp.position_id
LEFT JOIN Season AS s
       ON s.season_name = '2025/26'
LEFT JOIN Plays_For AS pf
       ON pf.player_id = pl.person_id
      AND pf.start_date = (
          SELECT MAX(pf2.start_date)
          FROM Plays_For AS pf2
          WHERE pf2.player_id = pl.person_id
            AND pf2.start_date <= s.end_date
            AND pf2.end_date   >= s.start_date
      )
LEFT JOIN Team AS t
       ON t.team_id = pf.team_id;

-- View 2: League standings per season (including Competes_In.points_deduction)
-- Computes played, won, drawn, lost, goals for (gf), goals against (ga), goal difference (gd), and points.
CREATE OR REPLACE VIEW v_league_standings AS
SELECT s.season_id,
       s.season_name,
       comp.competition_name,
       ROW_NUMBER() OVER (
           PARTITION BY s.season_id
           ORDER BY (
               COALESCE(SUM(
                   CASE
                       WHEN (m.home_team_id = ci.team_id AND m.home_score > m.away_score)
                         OR (m.away_team_id = ci.team_id AND m.away_score > m.home_score) THEN 1
                       ELSE 0
                   END
               ), 0) * 3
               + COALESCE(SUM(
                   CASE
                       WHEN m.match_id IS NOT NULL AND m.home_score = m.away_score THEN 1
                       ELSE 0
                   END
               ), 0)
               - ci.points_deduction
           ) DESC,
           (
               COALESCE(SUM(
                   CASE
                       WHEN m.home_team_id = ci.team_id THEN m.home_score
                       WHEN m.away_team_id = ci.team_id THEN m.away_score
                       ELSE 0
                   END
               ), 0)
               - COALESCE(SUM(
                   CASE
                       WHEN m.home_team_id = ci.team_id THEN m.away_score
                       WHEN m.away_team_id = ci.team_id THEN m.home_score
                       ELSE 0
                   END
               ), 0)
           ) DESC,
           COALESCE(SUM(
               CASE
                   WHEN m.home_team_id = ci.team_id THEN m.home_score
                   WHEN m.away_team_id = ci.team_id THEN m.away_score
                   ELSE 0
               END
           ), 0) DESC,
           t.team_name ASC
       ) AS rank_pos,
       t.team_id,
       t.team_name,
       t.short_code,
       COUNT(m.match_id) AS played,
       COALESCE(SUM(
           CASE
               WHEN (m.home_team_id = ci.team_id AND m.home_score > m.away_score)
                 OR (m.away_team_id = ci.team_id AND m.away_score > m.home_score) THEN 1
               ELSE 0
           END
       ), 0) AS won,
       COALESCE(SUM(
           CASE
               WHEN m.match_id IS NOT NULL AND m.home_score = m.away_score THEN 1
               ELSE 0
           END
       ), 0) AS drawn,
       COALESCE(SUM(
           CASE
               WHEN (m.home_team_id = ci.team_id AND m.home_score < m.away_score)
                 OR (m.away_team_id = ci.team_id AND m.away_score < m.home_score) THEN 1
               ELSE 0
           END
       ), 0) AS lost,
       COALESCE(SUM(
           CASE
               WHEN m.home_team_id = ci.team_id THEN m.home_score
               WHEN m.away_team_id = ci.team_id THEN m.away_score
               ELSE 0
           END
       ), 0) AS gf,
       COALESCE(SUM(
           CASE
               WHEN m.home_team_id = ci.team_id THEN m.away_score
               WHEN m.away_team_id = ci.team_id THEN m.home_score
               ELSE 0
           END
       ), 0) AS ga,
       (
           COALESCE(SUM(
               CASE
                   WHEN m.home_team_id = ci.team_id THEN m.home_score
                   WHEN m.away_team_id = ci.team_id THEN m.away_score
                   ELSE 0
               END
           ), 0)
           - COALESCE(SUM(
               CASE
                   WHEN m.home_team_id = ci.team_id THEN m.away_score
                   WHEN m.away_team_id = ci.team_id THEN m.home_score
                   ELSE 0
               END
           ), 0)
       ) AS gd,
       ci.points_deduction,
       (
           COALESCE(SUM(
               CASE
                   WHEN (m.home_team_id = ci.team_id AND m.home_score > m.away_score)
                     OR (m.away_team_id = ci.team_id AND m.away_score > m.home_score) THEN 1
                   ELSE 0
               END
           ), 0) * 3
           + COALESCE(SUM(
               CASE
                   WHEN m.match_id IS NOT NULL AND m.home_score = m.away_score THEN 1
                   ELSE 0
               END
           ), 0)
           - ci.points_deduction
       ) AS points
FROM Competes_In AS ci
JOIN Season AS s         ON s.season_id = ci.season_id
JOIN Competition AS comp ON comp.competition_id = s.competition_id
JOIN Team AS t           ON t.team_id = ci.team_id
LEFT JOIN Matches AS m
       ON m.season_id = ci.season_id
      AND m.status = 'COMPLETED'
      AND (m.home_team_id = ci.team_id OR m.away_team_id = ci.team_id)
GROUP BY s.season_id, s.season_name, comp.competition_name,
         t.team_id, t.team_name, t.short_code, ci.points_deduction;

-- View 3: Aggregated per-player season statistics from Plays_In
-- Excludes all sensitive columns so it can be exposed safely to read-only viewers.
CREATE OR REPLACE VIEW v_player_season_stats AS
SELECT s.season_id,
       s.season_name,
       pl.person_id AS player_id,
       CONCAT(p.first_name, ' ', p.surname) AS player_name,
       COUNT(pin.match_id) AS matches_played,
       COALESCE(SUM(CASE WHEN pin.is_starter = TRUE THEN 1 ELSE 0 END), 0) AS starts,
       COALESCE(SUM(pin.minutes_played), 0) AS total_minutes,
       COALESCE(SUM(pin.goals), 0) AS total_goals,
       COALESCE(SUM(pin.assists), 0) AS total_assists,
       COALESCE(SUM(pin.goals + pin.assists), 0) AS goal_contributions,
       ROUND(AVG(pin.match_rating), 2) AS avg_rating,
       COALESCE(SUM(pin.yellow_cards), 0) AS total_yellow_cards,
       COALESCE(SUM(pin.red_cards), 0) AS total_red_cards
FROM Plays_In AS pin
JOIN Matches AS m ON m.match_id = pin.match_id
JOIN Season AS s  ON s.season_id = m.season_id
JOIN Player AS pl ON pl.person_id = pin.player_id
JOIN Person AS p  ON p.person_id = pl.person_id
GROUP BY s.season_id, s.season_name, pl.person_id, p.first_name, p.surname;

-- =====================================================================
-- 3. STORED PROCEDURE (Parameterized + Atomic Transaction)
-- =====================================================================
DROP PROCEDURE IF EXISTS sp_transfer_player;

DELIMITER $$

-- Atomically transfers a player to a new team:
--   1. Validates player, target team, dates, fee, salary, budget, and jersey availability.
--   2. Closes any active contract overlapping p_transfer_date (fires trg_plays_for_audit).
--   3. Inserts the new Plays_For contract row.
--   4. Deducts p_transfer_fee from the acquiring team's transfer_budget_eur.
-- Rolls back cleanly and raises SQLSTATE '45000' with a clear message on any failure.
CREATE PROCEDURE sp_transfer_player(
    IN p_player_id     INT,
    IN p_new_team_id   INT,
    IN p_transfer_date DATE,
    IN p_new_end_date  DATE,
    IN p_jersey_number TINYINT UNSIGNED,
    IN p_salary_eur    DECIMAL(12, 2),
    IN p_transfer_fee  DECIMAL(14, 2),
    IN p_contract_type ENUM('PERMANENT', 'LOAN')
)
BEGIN
    DECLARE v_player_exists  INT DEFAULT 0;
    DECLARE v_team_exists    INT DEFAULT 0;
    DECLARE v_budget         DECIMAL(14, 2) DEFAULT 0.00;
    DECLARE v_jersey_taken   INT DEFAULT 0;
    DECLARE v_old_team_id    INT DEFAULT NULL;
    DECLARE v_old_start_date DATE DEFAULT NULL;

    -- Silently handle 0-row SELECT INTO when transferring a free agent
    DECLARE CONTINUE HANDLER FOR NOT FOUND BEGIN END;

    -- Roll back all changes if any SQL error or SIGNAL occurs
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    -- Basic parameter validation
    IF p_new_end_date < p_transfer_date THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Transfer failed: contract end date cannot precede transfer date.';
    END IF;

    IF p_jersey_number < 1 OR p_jersey_number > 99 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Transfer failed: jersey number must be between 1 and 99.';
    END IF;

    IF p_salary_eur < 0 OR p_transfer_fee < 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Transfer failed: salary and transfer fee must be non-negative.';
    END IF;

    -- Verify player exists
    SELECT COUNT(*) INTO v_player_exists
    FROM Player
    WHERE person_id = p_player_id;

    IF v_player_exists = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Transfer failed: player does not exist.';
    END IF;

    -- Verify target team exists and lock its budget row for the transaction
    SELECT COUNT(*) INTO v_team_exists
    FROM Team
    WHERE team_id = p_new_team_id;

    IF v_team_exists = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Transfer failed: target team does not exist.';
    END IF;

    SELECT transfer_budget_eur INTO v_budget
    FROM Team
    WHERE team_id = p_new_team_id
    FOR UPDATE;

    -- Check transfer budget
    IF v_budget < p_transfer_fee THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Transfer failed: insufficient transfer budget at target team.';
    END IF;

    -- Check jersey number availability among active contracts at target team on p_transfer_date
    SELECT COUNT(*) INTO v_jersey_taken
    FROM Plays_For
    WHERE team_id = p_new_team_id
      AND jersey_number = p_jersey_number
      AND start_date <= p_transfer_date
      AND end_date   >= p_transfer_date
    FOR UPDATE;

    IF v_jersey_taken > 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Transfer failed: jersey number is already occupied at target team.';
    END IF;

    -- Locate player's current active contract overlapping p_transfer_date (if any)
    SELECT team_id, start_date
      INTO v_old_team_id, v_old_start_date
    FROM Plays_For
    WHERE player_id = p_player_id
      AND start_date <= p_transfer_date
      AND end_date   >= p_transfer_date
    ORDER BY start_date DESC
    LIMIT 1
    FOR UPDATE;

    IF v_old_team_id IS NOT NULL THEN
        IF v_old_team_id = p_new_team_id THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Transfer failed: player is already contracted to the target team.';
        END IF;

        IF p_transfer_date <= v_old_start_date THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Transfer failed: transfer date must be after current contract start date.';
        END IF;

        -- Close previous contract one day before transfer date (triggers trg_plays_for_audit)
        UPDATE Plays_For
        SET end_date   = DATE_SUB(p_transfer_date, INTERVAL 1 DAY),
            is_captain = FALSE
        WHERE player_id  = p_player_id
          AND team_id    = v_old_team_id
          AND start_date = v_old_start_date;
    END IF;

    -- Insert new contract at the acquiring club
    INSERT INTO Plays_For (
        player_id, team_id, start_date, end_date,
        jersey_number, is_captain, contract_type, salary_eur
    ) VALUES (
        p_player_id, p_new_team_id, p_transfer_date, p_new_end_date,
        p_jersey_number, FALSE, p_contract_type, p_salary_eur
    );

    -- Deduct transfer fee from acquiring club's budget
    UPDATE Team
    SET transfer_budget_eur = transfer_budget_eur - p_transfer_fee
    WHERE team_id = p_new_team_id;

    COMMIT;
END$$

DELIMITER ;

-- =====================================================================
-- 4. TRIGGERS (2)
-- =====================================================================
DROP TRIGGER IF EXISTS trg_plays_for_audit;
DROP TRIGGER IF EXISTS trg_match_event_check;

DELIMITER $$

-- Trigger 1 (Audit Log): Logs contract / salary changes on Plays_For into Audit_Log
CREATE TRIGGER trg_plays_for_audit
AFTER UPDATE ON Plays_For
FOR EACH ROW
BEGIN
    IF OLD.end_date      <> NEW.end_date
       OR OLD.salary_eur <> NEW.salary_eur
       OR OLD.jersey_number <> NEW.jersey_number
       OR OLD.is_captain <> NEW.is_captain
       OR OLD.contract_type <> NEW.contract_type THEN

        INSERT INTO Audit_Log (
            table_name,
            action_type,
            record_key,
            old_values,
            new_values,
            changed_by
        ) VALUES (
            'Plays_For',
            'UPDATE',
            CONCAT('player_id=', NEW.player_id, ',team_id=', NEW.team_id, ',start_date=', NEW.start_date),
            CONCAT(
                'end_date=', OLD.end_date,
                '; salary_eur=', OLD.salary_eur,
                '; jersey_number=', OLD.jersey_number,
                '; is_captain=', OLD.is_captain,
                '; contract_type=', OLD.contract_type
            ),
            CONCAT(
                'end_date=', NEW.end_date,
                '; salary_eur=', NEW.salary_eur,
                '; jersey_number=', NEW.jersey_number,
                '; is_captain=', NEW.is_captain,
                '; contract_type=', NEW.contract_type
            ),
            CURRENT_USER()
        );
    END IF;
END$$

-- Trigger 2 (Business Rule): Prevents inserting a Match_Event for a player not in Plays_In for that match
CREATE TRIGGER trg_match_event_check
BEFORE INSERT ON Match_Event
FOR EACH ROW
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM Plays_In AS pin
        WHERE pin.match_id  = NEW.match_id
          AND pin.player_id = NEW.player_id
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Business rule violation: player must appear in Plays_In for this match before logging a Match_Event.';
    END IF;
END$$

DELIMITER ;
