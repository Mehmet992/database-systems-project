-- =====================================================================
-- SE 2230 - Phase 3 | Roles, Users & Privileges (RBAC)
-- Project 9.4: Teams in a League (football_league_db)
--
-- Prerequisites: Run 01_schema.sql -> 02_data.sql -> 03_queries.sql
--                -> 04_objects.sql first (the views, procedure and
--                function granted below must already exist).
-- Compatibility: MySQL Server 8.0.16+ (roles require 8.0+).
-- Run as:        root (or any account with CREATE USER / CREATE ROLE /
--                GRANT OPTION). The script is idempotent: it drops and
--                re-creates both users and both roles on every run.
--
-- Roles & Users:
--   role_league_viewer -> 'league_reader'@'localhost'
--       Read-only. SELECT on the 3 public views and the 11 non-sensitive
--       tables only. NO access to Person, Coach, Plays_For, Team or
--       Audit_Log (they hold e-mail, phone, salary and budget data).
--       NO INSERT / UPDATE / DELETE / EXECUTE.
--   role_league_app    -> 'league_app'@'localhost'
--       Application account. SELECT/INSERT/UPDATE/DELETE on the 16
--       application tables, SELECT on the 3 views, EXECUTE on
--       sp_transfer_player and fn_player_goal_contributions, and SELECT
--       only on Audit_Log. NO DROP / ALTER / CREATE / GRANT OPTION and
--       NO INSERT / UPDATE / DELETE on Audit_Log (the audit trail is
--       written only by trg_plays_for_audit, which runs with its
--       definer's privileges).
--
-- Why the views are safe for the viewer role: views are created with the
-- default SQL SECURITY DEFINER, so league_reader can read
-- v_public_players / v_league_standings / v_player_season_stats even
-- though it has no privilege on the underlying Person, Team or
-- Plays_For tables. Only the non-sensitive columns exposed by the views
-- become visible.
-- =====================================================================

USE football_league_db;

-- ---------------------------------------------------------------------
-- 1) Idempotent clean-up (users first, then roles)
-- ---------------------------------------------------------------------
DROP USER IF EXISTS 'league_reader'@'localhost', 'league_reader'@'%',
                    'league_app'@'localhost',    'league_app'@'%';
DROP ROLE IF EXISTS 'role_league_viewer', 'role_league_app';

-- ---------------------------------------------------------------------
-- 2) Roles
-- ---------------------------------------------------------------------
CREATE ROLE 'role_league_viewer', 'role_league_app';

-- ---------------------------------------------------------------------
-- 3) role_league_viewer : read-only, public data only
-- ---------------------------------------------------------------------
-- Public views (sensitive columns already removed)
GRANT SELECT ON football_league_db.v_public_players      TO 'role_league_viewer';
GRANT SELECT ON football_league_db.v_league_standings    TO 'role_league_viewer';
GRANT SELECT ON football_league_db.v_player_season_stats TO 'role_league_viewer';

-- Non-sensitive base tables
GRANT SELECT ON football_league_db.Country     TO 'role_league_viewer';
GRANT SELECT ON football_league_db.Position    TO 'role_league_viewer';
GRANT SELECT ON football_league_db.Stadium     TO 'role_league_viewer';
GRANT SELECT ON football_league_db.Competition TO 'role_league_viewer';
GRANT SELECT ON football_league_db.Season      TO 'role_league_viewer';
GRANT SELECT ON football_league_db.Player      TO 'role_league_viewer';
GRANT SELECT ON football_league_db.Referee     TO 'role_league_viewer';
GRANT SELECT ON football_league_db.Matches     TO 'role_league_viewer';
GRANT SELECT ON football_league_db.Match_Event TO 'role_league_viewer';
GRANT SELECT ON football_league_db.Competes_In TO 'role_league_viewer';
GRANT SELECT ON football_league_db.Plays_In    TO 'role_league_viewer';
GRANT SELECT ON football_league_db.Can_Play    TO 'role_league_viewer';
-- Intentionally NOT granted: Person (email, phone), Coach (salary_eur),
-- Plays_For (salary_eur), Team (transfer_budget_eur), Audit_Log.

-- ---------------------------------------------------------------------
-- 4) role_league_app : application CRUD + views + routines
-- ---------------------------------------------------------------------
-- CRUD on all 16 application tables (table-level, so no DROP/ALTER)
GRANT SELECT, INSERT, UPDATE, DELETE ON football_league_db.Country     TO 'role_league_app';
GRANT SELECT, INSERT, UPDATE, DELETE ON football_league_db.Position    TO 'role_league_app';
GRANT SELECT, INSERT, UPDATE, DELETE ON football_league_db.Stadium     TO 'role_league_app';
GRANT SELECT, INSERT, UPDATE, DELETE ON football_league_db.Competition TO 'role_league_app';
GRANT SELECT, INSERT, UPDATE, DELETE ON football_league_db.Season      TO 'role_league_app';
GRANT SELECT, INSERT, UPDATE, DELETE ON football_league_db.Person      TO 'role_league_app';
GRANT SELECT, INSERT, UPDATE, DELETE ON football_league_db.Player      TO 'role_league_app';
GRANT SELECT, INSERT, UPDATE, DELETE ON football_league_db.Coach       TO 'role_league_app';
GRANT SELECT, INSERT, UPDATE, DELETE ON football_league_db.Referee     TO 'role_league_app';
GRANT SELECT, INSERT, UPDATE, DELETE ON football_league_db.Team        TO 'role_league_app';
GRANT SELECT, INSERT, UPDATE, DELETE ON football_league_db.Matches     TO 'role_league_app';
GRANT SELECT, INSERT, UPDATE, DELETE ON football_league_db.Match_Event TO 'role_league_app';
GRANT SELECT, INSERT, UPDATE, DELETE ON football_league_db.Competes_In TO 'role_league_app';
GRANT SELECT, INSERT, UPDATE, DELETE ON football_league_db.Plays_In    TO 'role_league_app';
GRANT SELECT, INSERT, UPDATE, DELETE ON football_league_db.Plays_For   TO 'role_league_app';
GRANT SELECT, INSERT, UPDATE, DELETE ON football_league_db.Can_Play    TO 'role_league_app';

-- Views (read-only)
GRANT SELECT ON football_league_db.v_public_players      TO 'role_league_app';
GRANT SELECT ON football_league_db.v_league_standings    TO 'role_league_app';
GRANT SELECT ON football_league_db.v_player_season_stats TO 'role_league_app';

-- Audit trail: read-only (written only by trg_plays_for_audit)
GRANT SELECT ON football_league_db.Audit_Log TO 'role_league_app';

-- Stored routines
GRANT EXECUTE ON PROCEDURE football_league_db.sp_transfer_player           TO 'role_league_app';
GRANT EXECUTE ON FUNCTION  football_league_db.fn_player_goal_contributions TO 'role_league_app';

-- ---------------------------------------------------------------------
-- 5) Users (localhost + TCP/Docker '%' host) and role assignment
-- ---------------------------------------------------------------------
CREATE USER 'league_reader'@'localhost' IDENTIFIED BY 'Reader#2026!';
CREATE USER 'league_reader'@'%'         IDENTIFIED BY 'Reader#2026!';
CREATE USER 'league_app'@'localhost'    IDENTIFIED BY 'LeagueApp#2026!';
CREATE USER 'league_app'@'%'            IDENTIFIED BY 'LeagueApp#2026!';

GRANT 'role_league_viewer' TO 'league_reader'@'localhost', 'league_reader'@'%';
GRANT 'role_league_app'    TO 'league_app'@'localhost',    'league_app'@'%';

-- MySQL 8: granted roles are inactive at login unless they are default
-- roles. Without this line both users would log in with no privileges.
SET DEFAULT ROLE ALL TO 'league_reader'@'localhost', 'league_reader'@'%',
                        'league_app'@'localhost',    'league_app'@'%';

-- ---------------------------------------------------------------------
-- 6) Verification (run as root)
-- ---------------------------------------------------------------------
SHOW GRANTS FOR 'role_league_viewer';
SHOW GRANTS FOR 'role_league_app';
SHOW GRANTS FOR 'league_reader'@'localhost' USING 'role_league_viewer';
SHOW GRANTS FOR 'league_app'@'localhost'    USING 'role_league_app';

SELECT user        AS account,
       host,
       default_role_user AS default_role
FROM mysql.default_roles
WHERE user IN ('league_reader', 'league_app')
ORDER BY user;
