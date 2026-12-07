-- =====================================================================
-- SE 2230 - Phase 3 | SQL Queries (15 Numbered Read-Only Queries)
-- Project 9.4: Teams in a League (football_league_db)
--
-- Prerequisites: Run sql/01_schema.sql and sql/02_data.sql first.
-- Compatibility: MySQL Server 8.0.16+ (ONLY_FULL_GROUP_BY safe).
-- Safety: All 15 queries are strictly read-only (SELECT / WITH).
--
-- Rubric Coverage Summary:
--   * Multi-table JOINs (3+ tables): Q1, Q2, Q3, Q4, Q7, Q8, Q10, Q11, Q12, Q15
--   * OUTER JOINs (LEFT / RIGHT):    Q4 (LEFT), Q5 (RIGHT), Q6 (LEFT), Q15 (LEFT)
--   * GROUP BY + HAVING:             Q7, Q8, Q9
--   * Nested / Correlated Subquery:  Q10 (nested scalar), Q11 (correlated)
--   * NOT EXISTS:                    Q12, Q13
--   * Set Operation (UNION):         Q14 (UNION), Q15 (UNION ALL in CTE)
--   * WITH (CTE):                    Q15
--   * Relational Algebra Candidates: Q1, Q12, Q14
-- =====================================================================

SET NAMES utf8mb4;
USE football_league_db;

-- ---------------------------------------------------------------------
-- Multi-Table JOIN Queries
-- ---------------------------------------------------------------------

-- Q1: Which completed 2025/26 fixtures had attendance above 50,000, along with stadium, referee, and club names?
SELECT m.match_id,
       m.matchday,
       m.match_date,
       ht.team_name AS home_team,
       m.home_score,
       m.away_score,
       awt.team_name AS away_team,
       st.stadium_name,
       m.attendance,
       CONCAT(rp.first_name, ' ', rp.surname) AS referee_name
FROM Matches AS m
JOIN Season  AS s   ON s.season_id   = m.season_id
JOIN Stadium AS st  ON st.stadium_id = m.stadium_id
JOIN Team    AS ht  ON ht.team_id    = m.home_team_id
JOIN Team    AS awt ON awt.team_id   = m.away_team_id
JOIN Referee AS r   ON r.person_id   = m.referee_id
JOIN Person  AS rp  ON rp.person_id  = r.person_id
WHERE s.season_name = '2025/26'
  AND m.status = 'COMPLETED'
  AND m.attendance > 50000
ORDER BY m.attendance DESC, m.matchday ASC;

-- Q2: Who are the active 2025/26 club captains, including their club, jersey number, citizenship, and main position?
SELECT t.team_name,
       pf.jersey_number,
       CONCAT(p.first_name, ' ', p.surname) AS captain_name,
       c.country_name AS citizenship,
       pos.position_code,
       pos.position_name AS main_position,
       pl.market_value_eur
FROM Plays_For AS pf
JOIN Season   AS s   ON s.season_name = '2025/26'
                    AND pf.start_date <= s.end_date
                    AND pf.end_date   >= s.start_date
JOIN Team     AS t   ON t.team_id     = pf.team_id
JOIN Player   AS pl  ON pl.person_id  = pf.player_id
JOIN Person   AS p   ON p.person_id   = pl.person_id
JOIN Country  AS c   ON c.country_id  = p.citizenship_country_id
JOIN Can_Play AS cp  ON cp.player_id  = pl.person_id
                    AND cp.is_main_position = TRUE
JOIN Position AS pos ON pos.position_id = cp.position_id
WHERE pf.is_captain = TRUE
ORDER BY t.team_name ASC;

-- Q3: Which match events occurred after the 75th minute, and which player and fixture were involved?
SELECT m.matchday,
       m.match_id,
       CONCAT(ht.short_code, ' ', m.home_score, '-', m.away_score, ' ', awt.short_code) AS fixture,
       me.event_seq_no,
       me.minute,
       me.event_type,
       CONCAT(p.first_name, ' ', p.surname) AS player_name,
       me.description
FROM Match_Event AS me
JOIN Matches AS m   ON m.match_id   = me.match_id
JOIN Team    AS ht  ON ht.team_id   = m.home_team_id
JOIN Team    AS awt ON awt.team_id  = m.away_team_id
JOIN Player  AS pl  ON pl.person_id = me.player_id
JOIN Person  AS p   ON p.person_id  = pl.person_id
WHERE me.minute > 75
ORDER BY m.matchday ASC, m.match_id ASC, me.minute ASC, me.event_seq_no ASC;

-- ---------------------------------------------------------------------
-- OUTER JOIN Queries
-- ---------------------------------------------------------------------

-- Q4: How many players and referees represent each country, including countries with zero players or zero referees?
SELECT c.country_name,
       c.iso_code,
       c.confederation,
       COUNT(DISTINCT pl.person_id) AS player_count,
       COUNT(DISTINCT r.person_id)  AS referee_count
FROM Country AS c
LEFT JOIN Person  AS p  ON p.citizenship_country_id = c.country_id
LEFT JOIN Player  AS pl ON pl.person_id = p.person_id
LEFT JOIN Referee AS r  ON r.person_id  = p.person_id
GROUP BY c.country_id, c.country_name, c.iso_code, c.confederation
ORDER BY player_count DESC, referee_count DESC, c.country_name ASC;

-- Q5: Which positions are held as secondary positions by players, including positions with zero secondary-role players?
SELECT pos.position_code,
       pos.position_name,
       pos.position_group,
       COUNT(cp.player_id) AS secondary_player_count
FROM Can_Play AS cp
RIGHT JOIN Position AS pos ON pos.position_id = cp.position_id
                          AND cp.is_main_position = FALSE
GROUP BY pos.position_id, pos.position_code, pos.position_name, pos.position_group
ORDER BY secondary_player_count DESC, pos.position_id ASC;

-- Q6: What are the total appearances, minutes, goals, assists, and average match ratings for all players, including zero-stat players?
SELECT p.person_id,
       CONCAT(p.first_name, ' ', p.surname) AS player_name,
       COUNT(pin.match_id)                   AS matches_played,
       COALESCE(SUM(pin.minutes_played), 0)  AS total_minutes,
       COALESCE(SUM(pin.goals), 0)           AS total_goals,
       COALESCE(SUM(pin.assists), 0)         AS total_assists,
       ROUND(AVG(pin.match_rating), 2)       AS avg_rating
FROM Player AS pl
JOIN Person    AS p   ON p.person_id  = pl.person_id
LEFT JOIN Plays_In AS pin ON pin.player_id = pl.person_id
GROUP BY pl.person_id, p.first_name, p.surname
ORDER BY total_goals DESC, total_assists DESC, avg_rating DESC, p.surname ASC;

-- ---------------------------------------------------------------------
-- GROUP BY + HAVING Queries
-- ---------------------------------------------------------------------

-- Q7: Which players have contract spells at more than one club in their recorded Plays_For history?
SELECT p.person_id,
       CONCAT(p.first_name, ' ', p.surname) AS player_name,
       COUNT(DISTINCT pf.team_id) AS distinct_clubs,
       COUNT(*) AS total_contract_spells,
       GROUP_CONCAT(
           CONCAT(t.team_name, ' (', YEAR(pf.start_date), ')')
           ORDER BY pf.start_date ASC
           SEPARATOR ' -> '
       ) AS club_timeline
FROM Plays_For AS pf
JOIN Player AS pl ON pl.person_id = pf.player_id
JOIN Person AS p  ON p.person_id  = pl.person_id
JOIN Team   AS t  ON t.team_id    = pf.team_id
GROUP BY p.person_id, p.first_name, p.surname
HAVING COUNT(DISTINCT pf.team_id) > 1
ORDER BY distinct_clubs DESC, total_contract_spells DESC, p.surname ASC;

-- Q8: Which 2025/26 clubs have an average active squad market value above 45,000,000 EUR?
SELECT t.team_name,
       COUNT(pl.person_id) AS squad_size,
       ROUND(AVG(pl.market_value_eur), 2) AS avg_market_value_eur,
       SUM(pl.market_value_eur) AS total_squad_value_eur
FROM Team AS t
JOIN Competes_In AS ci ON ci.team_id   = t.team_id
JOIN Season      AS s  ON s.season_id  = ci.season_id
                      AND s.season_name = '2025/26'
JOIN Plays_For   AS pf ON pf.team_id   = t.team_id
                      AND pf.start_date <= s.end_date
                      AND pf.end_date   >= s.start_date
JOIN Player      AS pl ON pl.person_id = pf.player_id
GROUP BY t.team_id, t.team_name
HAVING AVG(pl.market_value_eur) > 45000000.00
ORDER BY avg_market_value_eur DESC;

-- Q9: Which stadiums averaged more than 50,000 spectators across completed 2025/26 fixtures?
SELECT st.stadium_name,
       st.city,
       st.capacity,
       COUNT(m.match_id) AS completed_matches,
       ROUND(AVG(m.attendance), 0) AS avg_attendance,
       ROUND(AVG(m.attendance) * 100.0 / st.capacity, 1) AS avg_utilization_pct
FROM Stadium AS st
JOIN Matches AS m ON m.stadium_id = st.stadium_id
JOIN Season  AS s ON s.season_id  = m.season_id
                 AND s.season_name = '2025/26'
WHERE m.status = 'COMPLETED'
GROUP BY st.stadium_id, st.stadium_name, st.city, st.capacity
HAVING AVG(m.attendance) > 50000
ORDER BY avg_attendance DESC;

-- ---------------------------------------------------------------------
-- Nested & Correlated Subqueries
-- ---------------------------------------------------------------------

-- Q10: Which active 2025/26 players earn a higher annual salary than the league-wide average active player salary?
SELECT CONCAT(p.first_name, ' ', p.surname) AS player_name,
       t.team_name,
       pf.contract_type,
       pf.salary_eur
FROM Plays_For AS pf
JOIN Season AS s  ON s.season_name = '2025/26'
                 AND pf.start_date <= s.end_date
                 AND pf.end_date   >= s.start_date
JOIN Player AS pl ON pl.person_id  = pf.player_id
JOIN Person AS p  ON p.person_id   = pl.person_id
JOIN Team   AS t  ON t.team_id     = pf.team_id
WHERE pf.salary_eur > (
    SELECT AVG(pf2.salary_eur)
    FROM Plays_For AS pf2
    JOIN Season AS s2 ON s2.season_name = '2025/26'
                     AND pf2.start_date <= s2.end_date
                     AND pf2.end_date   >= s2.start_date
)
ORDER BY pf.salary_eur DESC, p.surname ASC;

-- Q11: Which player(s) hold the highest market value within each 2025/26 club squad?
SELECT t.team_name,
       CONCAT(p.first_name, ' ', p.surname) AS top_valued_player,
       pl.market_value_eur
FROM Plays_For AS pf
JOIN Season AS s  ON s.season_name = '2025/26'
                 AND pf.start_date <= s.end_date
                 AND pf.end_date   >= s.start_date
JOIN Team   AS t  ON t.team_id     = pf.team_id
JOIN Player AS pl ON pl.person_id  = pf.player_id
JOIN Person AS p  ON p.person_id   = pl.person_id
WHERE pl.market_value_eur = (
    SELECT MAX(pl2.market_value_eur)
    FROM Plays_For AS pf2
    JOIN Player AS pl2 ON pl2.person_id = pf2.player_id
    WHERE pf2.team_id    = pf.team_id
      AND pf2.start_date <= s.end_date
      AND pf2.end_date   >= s.start_date
)
ORDER BY pl.market_value_eur DESC, t.team_name ASC;

-- ---------------------------------------------------------------------
-- NOT EXISTS Queries
-- ---------------------------------------------------------------------

-- Q12: Which active 2025/26 players have never received a yellow or red card in any recorded match appearance?
SELECT p.person_id,
       CONCAT(p.first_name, ' ', p.surname) AS player_name,
       t.team_name
FROM Player AS pl
JOIN Person    AS p  ON p.person_id  = pl.person_id
JOIN Plays_For AS pf ON pf.player_id = pl.person_id
JOIN Season    AS s  ON s.season_name = '2025/26'
                    AND pf.start_date <= s.end_date
                    AND pf.end_date   >= s.start_date
JOIN Team      AS t  ON t.team_id    = pf.team_id
WHERE p.is_active = TRUE
  AND NOT EXISTS (
      SELECT 1
      FROM Plays_In AS pin
      WHERE pin.player_id = pl.person_id
        AND (pin.yellow_cards > 0 OR pin.red_cards > 0)
  )
ORDER BY t.team_name ASC, p.surname ASC, p.first_name ASC;

-- Q13: Which 2025/26 clubs have not conceded a single goal in any completed league match so far?
SELECT t.team_id,
       t.team_name,
       t.short_code,
       CONCAT(cp.first_name, ' ', cp.surname) AS head_coach
FROM Competes_In AS ci
JOIN Season AS s  ON s.season_id  = ci.season_id
                 AND s.season_name = '2025/26'
JOIN Team   AS t  ON t.team_id    = ci.team_id
JOIN Coach  AS ch ON ch.person_id = t.coach_id
JOIN Person AS cp ON cp.person_id = ch.person_id
WHERE NOT EXISTS (
    SELECT 1
    FROM Matches AS m
    WHERE m.season_id = s.season_id
      AND m.status = 'COMPLETED'
      AND (
          (m.home_team_id = t.team_id AND m.away_score > 0)
          OR (m.away_team_id = t.team_id AND m.home_score > 0)
      )
)
ORDER BY t.team_name ASC;

-- ---------------------------------------------------------------------
-- Set Operation (UNION)
-- ---------------------------------------------------------------------

-- Q14: Which individuals hold either a UEFA_PRO coaching license or a FIFA referee badge?
SELECT p.person_id,
       CONCAT(p.first_name, ' ', p.surname) AS full_name,
       'Coach' AS role_type,
       c.license_level AS credential
FROM Person AS p
JOIN Coach AS c ON c.person_id = p.person_id
WHERE c.license_level = 'UEFA_PRO'
UNION
SELECT p.person_id,
       CONCAT(p.first_name, ' ', p.surname) AS full_name,
       'Referee' AS role_type,
       r.certification_tier AS credential
FROM Person AS p
JOIN Referee AS r ON r.person_id = p.person_id
WHERE r.fifa_badge = TRUE
ORDER BY role_type ASC, full_name ASC;

-- ---------------------------------------------------------------------
-- WITH (CTE) Query
-- ---------------------------------------------------------------------

-- Q15: What is the 2025/26 league standings table (played, W, D, L, GF, GA, GD, points) ranked by standard tiebreakers?
WITH team_matches AS (
    SELECT m.season_id,
           m.home_team_id AS team_id,
           m.home_score   AS goals_for,
           m.away_score   AS goals_against,
           CASE WHEN m.home_score > m.away_score THEN 1 ELSE 0 END AS wins,
           CASE WHEN m.home_score = m.away_score THEN 1 ELSE 0 END AS draws,
           CASE WHEN m.home_score < m.away_score THEN 1 ELSE 0 END AS losses
    FROM Matches AS m
    WHERE m.status = 'COMPLETED'
    UNION ALL
    SELECT m.season_id,
           m.away_team_id AS team_id,
           m.away_score   AS goals_for,
           m.home_score   AS goals_against,
           CASE WHEN m.away_score > m.home_score THEN 1 ELSE 0 END AS wins,
           CASE WHEN m.away_score = m.home_score THEN 1 ELSE 0 END AS draws,
           CASE WHEN m.away_score < m.home_score THEN 1 ELSE 0 END AS losses
    FROM Matches AS m
    WHERE m.status = 'COMPLETED'
)
SELECT ROW_NUMBER() OVER (
           ORDER BY (COALESCE(SUM(tm.wins), 0) * 3 + COALESCE(SUM(tm.draws), 0) - ci.points_deduction) DESC,
                    (COALESCE(SUM(tm.goals_for), 0) - COALESCE(SUM(tm.goals_against), 0)) DESC,
                    COALESCE(SUM(tm.goals_for), 0) DESC,
                    t.team_name ASC
       ) AS rank_pos,
       t.team_name,
       t.short_code,
       COUNT(tm.team_id)                AS played,
       COALESCE(SUM(tm.wins), 0)        AS won,
       COALESCE(SUM(tm.draws), 0)       AS drawn,
       COALESCE(SUM(tm.losses), 0)      AS lost,
       COALESCE(SUM(tm.goals_for), 0)   AS gf,
       COALESCE(SUM(tm.goals_against), 0) AS ga,
       (COALESCE(SUM(tm.goals_for), 0) - COALESCE(SUM(tm.goals_against), 0)) AS gd,
       (COALESCE(SUM(tm.wins), 0) * 3 + COALESCE(SUM(tm.draws), 0) - ci.points_deduction) AS points
FROM Competes_In AS ci
JOIN Season      AS s  ON s.season_id = ci.season_id
                      AND s.season_name = '2025/26'
JOIN Team        AS t  ON t.team_id   = ci.team_id
LEFT JOIN team_matches AS tm ON tm.season_id = ci.season_id
                            AND tm.team_id   = ci.team_id
GROUP BY t.team_id, t.team_name, t.short_code, ci.points_deduction
ORDER BY rank_pos ASC;
