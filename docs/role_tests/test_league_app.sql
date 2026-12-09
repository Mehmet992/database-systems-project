-- =====================================================================
-- SE 2230 - Phase 3 | Role test for 'league_app'@'localhost'
-- (role_league_app). Run AFTER 01 -> 05 with:
--
--   mysql -u league_app -p --force --table < docs/role_tests/test_league_app.sql
--
-- --force keeps going after each expected "Access denied" error.
-- Password: LeagueApp#2026!
-- Every row this script inserts is deleted again (A4 -> A6), so the
-- database is left exactly as it was.
-- =====================================================================

USE football_league_db;

SELECT CURRENT_USER() AS logged_in_as, CURRENT_ROLE() AS active_roles;

-- ---------------- ALLOWED (expected: result sets / "Query OK") ----------------
-- A1: sensitive tables are readable for the application
SELECT person_id, email, phone FROM Person ORDER BY person_id LIMIT 3;
SELECT team_name, transfer_budget_eur FROM Team ORDER BY team_id LIMIT 3;
-- A2: views
SELECT * FROM v_league_standings LIMIT 5;
-- A3: function EXECUTE
SELECT player_id,
       fn_player_goal_contributions(player_id) AS goal_contributions
FROM Plays_In
GROUP BY player_id
ORDER BY goal_contributions DESC, player_id
LIMIT 5;
-- A4: INSERT (test row)
INSERT INTO Country (country_name, iso_code, confederation) VALUES ('Testland', 'TST', 'UEFA');
-- A5: UPDATE (test row)
UPDATE Country SET confederation = 'OFC' WHERE iso_code = 'TST';
SELECT country_name, iso_code, confederation FROM Country WHERE iso_code = 'TST';
-- A6: DELETE (clean-up of the test row)
DELETE FROM Country WHERE iso_code = 'TST';
SELECT COUNT(*) AS testland_rows_left FROM Country WHERE iso_code = 'TST';
-- A7: audit trail is readable
SELECT COUNT(*) AS audit_rows FROM Audit_Log;

-- ---------------- DENIED (expected: ERROR 1142) ----------------
-- D1: audit rows cannot be deleted               -> ERROR 1142
DELETE FROM Audit_Log;
-- D2: audit rows cannot be forged                -> ERROR 1142
INSERT INTO Audit_Log SELECT * FROM Audit_Log WHERE 1 = 0;
-- D3: audit trail cannot be wiped                -> ERROR 1142
TRUNCATE TABLE Audit_Log;
-- D4: DROP                                       -> ERROR 1142
DROP TABLE Matches;
-- D5: ALTER                                      -> ERROR 1142
ALTER TABLE Team ADD COLUMN hacked INT;
-- D6: CREATE                                     -> ERROR 1142
CREATE TABLE app_tmp (id INT);
-- D7: GRANT (no GRANT OPTION)                    -> ERROR 1142 / 1044
GRANT SELECT ON football_league_db.Person TO 'league_reader'@'localhost';
