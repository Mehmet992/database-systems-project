-- =====================================================================
-- SE 2230 - Phase 3 | Role test for 'league_reader'@'localhost'
-- (role_league_viewer). Run AFTER 01 -> 05 with:
--
--   mysql -u league_reader -p --force --table < docs/role_tests/test_league_reader.sql
--
-- --force keeps going after each expected "Access denied" error, so the
-- whole output (successes + denials) can be captured in one screenshot.
-- Password: Reader#2026!
-- =====================================================================

USE football_league_db;

SELECT CURRENT_USER() AS logged_in_as, CURRENT_ROLE() AS active_roles;

-- ---------------- ALLOWED (expected: result sets) ----------------
-- A1: public view
SELECT * FROM v_public_players LIMIT 5;
-- A2: standings view
SELECT * FROM v_league_standings LIMIT 5;
-- A3: per-player stats view
SELECT * FROM v_player_season_stats LIMIT 5;
-- A4: non-sensitive base tables
SELECT match_id, matchday, home_team_id, home_score, away_score, away_team_id
FROM Matches ORDER BY match_id LIMIT 5;
SELECT COUNT(*) AS plays_in_rows FROM Plays_In;

-- ---------------- DENIED (expected: ERROR 1142 / 1370) ----------------
-- D1: sensitive contact data                     -> ERROR 1142
SELECT email, phone FROM Person LIMIT 1;
-- D2: player salaries                            -> ERROR 1142
SELECT salary_eur FROM Plays_For LIMIT 1;
-- D3: coach salaries                             -> ERROR 1142
SELECT salary_eur FROM Coach LIMIT 1;
-- D4: transfer budgets                           -> ERROR 1142
SELECT transfer_budget_eur FROM Team LIMIT 1;
-- D5: audit trail                                -> ERROR 1142
SELECT * FROM Audit_Log LIMIT 1;
-- D6: write attempt on an allowed table          -> ERROR 1142
INSERT INTO Country (country_name, iso_code, confederation) VALUES ('Testland', 'TST', 'UEFA');
-- D7: update attempt                             -> ERROR 1142
UPDATE Matches SET attendance = 0 WHERE match_id = 1;
-- D8: delete attempt                             -> ERROR 1142
DELETE FROM Match_Event WHERE match_id = 1;
-- D9: stored function                            -> ERROR 1370 (execute command denied)
SELECT fn_player_goal_contributions(1);
-- D10: stored procedure                          -> ERROR 1370 (execute command denied)
CALL sp_transfer_player();
-- D11: DDL                                       -> ERROR 1142
DROP TABLE Country;
