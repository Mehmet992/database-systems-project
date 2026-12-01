-- =====================================================================
-- SE 2230 - Phase 2 | Sample data for football_league_db
-- Run AFTER sql/01_schema.sql on a clean MySQL 8.0+ server.
--
-- Scope: Premier League 2025/26, matchdays 1-2 (20 teams, 20 matches).
-- Teams, stadiums, coaches, referees, players, fixtures and final scores
-- are based on Transfermarkt; contact details, salaries, budgets and
-- per-player match statistics are representative sample values.
-- Insert order follows the foreign keys of 01_schema.sql.
-- =====================================================================

SET NAMES utf8mb4;
USE football_league_db;


-- ---------------------------------------------------------------------
-- 1. Lookup tables
-- ---------------------------------------------------------------------
-- Countries (iso_code uses the 3-letter FIFA code, so England/Scotland/Wales/N. Ireland are separate)
INSERT INTO Country (country_id, country_name, iso_code, confederation) VALUES
    (1, 'England', 'ENG', 'UEFA'),
    (2, 'Spain', 'ESP', 'UEFA'),
    (3, 'France', 'FRA', 'UEFA'),
    (4, 'Brazil', 'BRA', 'CONMEBOL'),
    (5, 'Norway', 'NOR', 'UEFA'),
    (6, 'Argentina', 'ARG', 'CONMEBOL'),
    (7, 'Belgium', 'BEL', 'UEFA'),
    (8, 'Serbia', 'SRB', 'UEFA'),
    (9, 'United States', 'USA', 'CONCACAF'),
    (10, 'Ghana', 'GHA', 'CAF'),
    (11, 'Republic of Ireland', 'IRL', 'UEFA'),
    (12, 'Denmark', 'DEN', 'UEFA'),
    (13, 'Germany', 'GER', 'UEFA'),
    (14, 'Netherlands', 'NED', 'UEFA'),
    (15, 'Cameroon', 'CMR', 'CAF'),
    (16, 'Japan', 'JPN', 'AFC'),
    (17, 'Slovakia', 'SVK', 'UEFA'),
    (18, 'Tunisia', 'TUN', 'CAF'),
    (19, 'South Africa', 'RSA', 'CAF'),
    (20, 'Ecuador', 'ECU', 'CONMEBOL'),
    (21, 'Colombia', 'COL', 'CONMEBOL'),
    (22, 'Senegal', 'SEN', 'CAF'),
    (23, 'Guinea-Bissau', 'GNB', 'CAF'),
    (24, 'Nigeria', 'NGA', 'CAF'),
    (25, 'Mexico', 'MEX', 'CONCACAF'),
    (26, 'Wales', 'WAL', 'UEFA'),
    (27, 'Egypt', 'EGY', 'CAF'),
    (28, 'Croatia', 'CRO', 'UEFA'),
    (29, 'Portugal', 'POR', 'UEFA'),
    (30, 'Turkey', 'TUR', 'UEFA'),
    (31, 'Slovenia', 'SVN', 'UEFA'),
    (32, 'Italy', 'ITA', 'UEFA'),
    (33, 'New Zealand', 'NZL', 'OFC'),
    (34, 'Northern Ireland', 'NIR', 'UEFA'),
    (35, 'Paraguay', 'PAR', 'CONMEBOL'),
    (36, 'Switzerland', 'SUI', 'UEFA'),
    (37, 'Greece', 'GRE', 'UEFA'),
    (38, 'Czech Republic', 'CZE', 'UEFA'),
    (39, 'Ivory Coast', 'CIV', 'CAF'),
    (40, 'Uruguay', 'URU', 'CONMEBOL'),
    (41, 'South Korea', 'KOR', 'AFC'),
    (42, 'Austria', 'AUT', 'UEFA'),
    (43, 'Scotland', 'SCO', 'UEFA'),
    (44, 'Australia', 'AUS', 'AFC');

INSERT INTO Position (position_id, position_code, position_name, position_group) VALUES
    (1, 'GK', 'Goalkeeper', 'Goalkeeper'),
    (2, 'CB', 'Centre-Back', 'Defender'),
    (3, 'LB', 'Left-Back', 'Defender'),
    (4, 'RB', 'Right-Back', 'Defender'),
    (5, 'DM', 'Defensive Midfield', 'Midfielder'),
    (6, 'CM', 'Central Midfield', 'Midfielder'),
    (7, 'AM', 'Attacking Midfield', 'Midfielder'),
    (8, 'LW', 'Left Winger', 'Attack'),
    (9, 'RW', 'Right Winger', 'Attack'),
    (10, 'ST', 'Centre-Forward', 'Attack');

INSERT INTO Stadium (stadium_id, stadium_name, city, capacity) VALUES
    (1, 'Emirates Stadium', 'London', 60704),
    (2, 'Villa Park', 'Birmingham', 42640),
    (3, 'Vitality Stadium', 'Bournemouth', 11307),
    (4, 'Gtech Community Stadium', 'London', 17250),
    (5, 'American Express Stadium', 'Brighton', 31876),
    (6, 'Turf Moor', 'Burnley', 21944),
    (7, 'Stamford Bridge', 'London', 40173),
    (8, 'Selhurst Park', 'London', 25486),
    (9, 'Hill Dickinson Stadium', 'Liverpool', 52888),
    (10, 'Craven Cottage', 'London', 29130),
    (11, 'Elland Road', 'Leeds', 37645),
    (12, 'Anfield', 'Liverpool', 61276),
    (13, 'Etihad Stadium', 'Manchester', 52900),
    (14, 'Old Trafford', 'Manchester', 74310),
    (15, 'St James'' Park', 'Newcastle upon Tyne', 52305),
    (16, 'City Ground', 'Nottingham', 30404),
    (17, 'Stadium of Light', 'Sunderland', 48707),
    (18, 'Tottenham Hotspur Stadium', 'London', 62850),
    (19, 'London Stadium', 'London', 62500),
    (20, 'Molineux Stadium', 'Wolverhampton', 31750);

INSERT INTO Competition (competition_id, competition_name, division_tier, country_id) VALUES
    (1, 'Premier League', 1, 1);

INSERT INTO Season (season_id, season_name, start_date, end_date, competition_id) VALUES
    (1, '2025/26', '2025-08-15', '2026-05-24', 1);
