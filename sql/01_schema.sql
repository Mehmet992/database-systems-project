-- Database initializations, 4-byte UTF-8 encoding for 
-- letters that are not on English

DROP DATABASE IF EXISTS football_league_db;
CREATE DATABASE football_league_db CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE football_league_db; 

CREATE TABLE Country (
	country_id INT PRIMARY KEY AUTO_INCREMENT,
    country_name VARCHAR(50) UNIQUE NOT NULL,
    iso_code CHAR(3) UNIQUE NOT NULL
    CHECK (CHAR_LENGTH(iso_code) = 3),
    confederation ENUM('UEFA', 'CONMEBOL', 'CAF', 'AFC', 'CONCACAF', 'OFC') NOT NULL
);

CREATE TABLE Position (
	position_id INT PRIMARY KEY AUTO_INCREMENT,
    position_code VARCHAR(10) NOT NULL UNIQUE,
    position_name VARCHAR(60) NOT NULL UNIQUE,
    position_group ENUM('Goalkeeper', 'Defender', 'Midfielder', 'Attack') NOT NULL
);

CREATE TABLE Stadium (
	stadium_id INT PRIMARY KEY AUTO_INCREMENT,
    stadium_name VARCHAR(60) NOT NULL,
	city VARCHAR(60) NOT NULL,
    capacity INT NOT NULL CHECK (capacity > 0), -- capacity should be above 0
    UNIQUE (stadium_name, city) -- a stadium is unique with the city
);

CREATE TABLE Competition (
	competition_id INT PRIMARY KEY AUTO_INCREMENT,
    competition_name VARCHAR(50) UNIQUE NOT NULL,
    division_tier TINYINT NOT NULL CHECK (division_tier BETWEEN 1 AND 5),
    country_id INT NOT NULL, 
    FOREIGN KEY (country_id) REFERENCES Country(country_id) 
    ON DELETE RESTRICT -- restrict the Competition record to be deleted when the Country record is tried to be deleted
    ON UPDATE CASCADE -- update the Competition record when the Country record updated
);

CREATE TABLE Season (
	season_id INT PRIMARY KEY AUTO_INCREMENT,
    season_name VARCHAR(20) NOT NULL,
    start_date DATE NOT NULL,
    end_date DATE NOT NULL,
	competition_id INT NOT NULL,
    CHECK (end_date > start_date),
    FOREIGN KEY (competition_id) REFERENCES Competition(competition_id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
    UNIQUE (competition_id, season_name) -- different competitions may have the same name for the season
);

-- derived attributes age and full name are NOT stored
CREATE TABLE Person (
	person_id INT PRIMARY KEY AUTO_INCREMENT,
    first_name VARCHAR(30) NOT NULL,
    surname VARCHAR(30) NOT NULL, -- full name is derived with these
    pseudonym VARCHAR(30) DEFAULT NULL, -- nickname
    date_of_birth DATE NOT NULL, -- age is derived with this and current date
    place_of_birth VARCHAR(50) DEFAULT NULL,
    country_of_birth VARCHAR(50) DEFAULT NULL,
    citizenship_country_id INT NOT NULL,
    second_citizenship VARCHAR(50) DEFAULT NULL,
    height_cm SMALLINT DEFAULT NULL 
    CHECK (height_cm IS NULL OR height_cm BETWEEN 140 AND 230), -- checking for a reasonable height value
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    email VARCHAR(60) UNIQUE NOT NULL, 
    phone VARCHAR(30) DEFAULT NULL,
    FOREIGN KEY (citizenship_country_id) REFERENCES Country(country_id)
    ON DELETE RESTRICT ON UPDATE CASCADE
);

-- derived attributes career_goals and career_assists are NOT stored
CREATE TABLE Player (
	person_id INT PRIMARY KEY NOT NULL,
    preferred_foot ENUM('LEFT', 'RIGHT', 'BOTH') NOT NULL DEFAULT 'RIGHT',
    market_value_eur DECIMAL(12, 2) NOT NULL DEFAULT 0.00
    CHECK (market_value_eur >= 0),
    national_team_status ENUM('NONE', 'YOUTH', 'CURRENT', 'FORMER') NOT NULL DEFAULT 'NONE',
    national_team VARCHAR(40) DEFAULT NULL,
    intl_appearances SMALLINT UNSIGNED NOT NULL DEFAULT 0, -- # of international matches
    CHECK (national_team_status <> 'NONE' OR (national_team IS NULL AND intl_appearances = 0)), -- if national_team_status is 'NONE', national_team should be NULL and intl_appearances should be 0 
    FOREIGN KEY (person_id) REFERENCES Person(person_id)
    ON DELETE CASCADE ON UPDATE CASCADE -- this foreign key attribute connects the Player subclass to the parent class Person
);

CREATE TABLE Coach (
	person_id INT PRIMARY KEY NOT NULL,
    license_level ENUM('UEFA_PRO','UEFA_A','UEFA_B','NATIONAL') NOT NULL,
    preferred_formation VARCHAR(15) NOT NULL DEFAULT '4-3-3',
    experience_years TINYINT UNSIGNED NOT NULL DEFAULT 0
    CHECK (experience_years <= 60),
    salary_eur DECIMAL(12, 2) NOT NULL CHECK (salary_eur >= 0),
    FOREIGN KEY (person_id) REFERENCES Person(person_id)
    ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE TABLE Referee (
	person_id INT PRIMARY KEY NOT NULL,
    fifa_badge BOOLEAN NOT NULL DEFAULT FALSE,
    certification_tier ENUM('FIFA','TOP_TIER','NATIONAL') NOT NULL,
    CHECK (fifa_badge = FALSE OR certification_tier = 'FIFA'), -- when fifa_badge is TRUE, certification_tier must be 'FIFA'
    FOREIGN KEY (person_id) REFERENCES Person(person_id)
    ON DELETE CASCADE ON UPDATE CASCADE
);

-- derived attributes total_wins and squad_market_value are NOT stored
CREATE TABLE Team (
	team_id INT PRIMARY KEY AUTO_INCREMENT,
    team_name VARCHAR(40) UNIQUE NOT NULL,
    short_code VARCHAR(5) UNIQUE NOT NULL,  -- Abbreviation of the team_name
    founded_year SMALLINT NOT NULL 
    CHECK (founded_year BETWEEN 1850 AND 2026),
    city VARCHAR(40) NOT NULL,
    transfer_budget_eur DECIMAL(14, 2) NOT NULL DEFAULT 0.00
    CHECK (transfer_budget_eur >= 0),
    country_id INT NOT NULL,
    home_stadium_id INT NOT NULL,
    coach_id INT NOT NULL UNIQUE,
    coach_hire_date DATE NOT NULL,
    FOREIGN KEY (country_id) REFERENCES Country(country_id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
    FOREIGN KEY (home_stadium_id) REFERENCES Stadium(stadium_id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
    FOREIGN KEY (coach_id) REFERENCES Coach(person_id)
    ON DELETE RESTRICT ON UPDATE CASCADE
);

-- renamed from Match because MATCH is a reserved keyword in MySQL
CREATE TABLE Matches (
	match_id INT PRIMARY KEY AUTO_INCREMENT,
    match_date DATETIME NOT NULL,
    matchday TINYINT UNSIGNED NOT NULL
    CHECK (matchday >= 1),
    home_score TINYINT UNSIGNED NOT NULL DEFAULT 0,
    away_score TINYINT UNSIGNED NOT NULL DEFAULT 0,
    status ENUM('SCHEDULED', 'COMPLETED', 'POSTPONED') NOT NULL DEFAULT 'SCHEDULED',
    attendance INT UNSIGNED DEFAULT NULL,
    season_id INT NOT NULL,
    stadium_id INT NOT NULL,
    home_team_id INT NOT NULL,
    away_team_id INT NOT NULL,
    referee_id INT NOT NULL,
    UNIQUE (season_id, matchday, home_team_id), -- a team cannot play two home matches in the same matchday
    UNIQUE (season_id, matchday, away_team_id), -- a team cannot play two away matches in the same matchday
    CHECK (home_team_id <> away_team_id), -- a team cannot play against itself
    CHECK (status = 'COMPLETED' OR (home_score = 0 AND away_score = 0 AND attendance IS NULL)), -- unplayed matches cannot have scores or attendance
    FOREIGN KEY (season_id) REFERENCES Season(season_id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
    FOREIGN KEY (stadium_id) REFERENCES Stadium(stadium_id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
    FOREIGN KEY (home_team_id) REFERENCES Team(team_id)
    ON DELETE RESTRICT, -- no ON UPDATE CASCADE because home_team_id is used in a CHECK constraint
    FOREIGN KEY (away_team_id) REFERENCES Team(team_id)
    ON DELETE RESTRICT, -- no ON UPDATE CASCADE because away_team_id is used in a CHECK constraint
    FOREIGN KEY (referee_id) REFERENCES Referee(person_id)
    ON DELETE RESTRICT ON UPDATE CASCADE
);

-- weak entity identified by Matches (owner) and partial key event_seq_no
CREATE TABLE Match_Event (
	match_id INT NOT NULL,
    event_seq_no SMALLINT UNSIGNED NOT NULL
    CHECK (event_seq_no >= 1), -- partial key (sequence number within a match)
    minute TINYINT UNSIGNED NOT NULL
    CHECK (minute BETWEEN 1 AND 130), -- match minute including extra time
    event_type ENUM('GOAL', 'OWN_GOAL', 'PENALTY_GOAL', 'YELLOW_CARD', 'RED_CARD', 'SUBSTITUTION') NOT NULL,
    description VARCHAR(255) DEFAULT NULL,
    player_id INT NOT NULL,
    PRIMARY KEY (match_id, event_seq_no),
    FOREIGN KEY (match_id) REFERENCES Matches(match_id)
    ON DELETE CASCADE ON UPDATE CASCADE, -- weak entity rows are deleted if the parent match is deleted
    FOREIGN KEY (player_id) REFERENCES Player(person_id)
    ON DELETE RESTRICT ON UPDATE CASCADE
);

-- M:N relationship between Season and Team
CREATE TABLE Competes_In (
	season_id INT NOT NULL,
    team_id INT NOT NULL,
    registration_date DATE NOT NULL,
    points_deduction TINYINT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (season_id, team_id),
    FOREIGN KEY (season_id) REFERENCES Season(season_id)
    ON DELETE CASCADE ON UPDATE CASCADE,
    FOREIGN KEY (team_id) REFERENCES Team(team_id)
    ON DELETE RESTRICT ON UPDATE CASCADE
);

-- M:N relationship between Matches and Player (match statistics)
CREATE TABLE Plays_In (
	match_id INT NOT NULL,
    player_id INT NOT NULL,
    minutes_played TINYINT UNSIGNED NOT NULL
    CHECK (minutes_played <= 130),
    is_starter BOOLEAN NOT NULL DEFAULT FALSE,
    goals TINYINT UNSIGNED NOT NULL DEFAULT 0,
    assists TINYINT UNSIGNED NOT NULL DEFAULT 0,
    match_rating DECIMAL(3, 1) DEFAULT NULL
    CHECK (match_rating IS NULL OR match_rating BETWEEN 1.0 AND 10.0), -- rating scale 1.0 to 10.0
    yellow_cards TINYINT UNSIGNED NOT NULL DEFAULT 0
    CHECK (yellow_cards <= 2),
    red_cards TINYINT UNSIGNED NOT NULL DEFAULT 0
    CHECK (red_cards <= 1),
    PRIMARY KEY (match_id, player_id),
    FOREIGN KEY (match_id) REFERENCES Matches(match_id)
    ON DELETE CASCADE ON UPDATE CASCADE,
    FOREIGN KEY (player_id) REFERENCES Player(person_id)
    ON DELETE RESTRICT ON UPDATE CASCADE
);

-- M:N relationship between Player and Team (contracts & transfer history)
CREATE TABLE Plays_For (
	player_id INT NOT NULL,
    team_id INT NOT NULL,
    start_date DATE NOT NULL, -- part of PK so a player can return to the same team later
    end_date DATE NOT NULL,
    jersey_number TINYINT UNSIGNED NOT NULL
    CHECK (jersey_number BETWEEN 1 AND 99),
    is_captain BOOLEAN NOT NULL DEFAULT FALSE,
    contract_type ENUM('PERMANENT', 'LOAN') NOT NULL DEFAULT 'PERMANENT',
    salary_eur DECIMAL(12, 2) NOT NULL
    CHECK (salary_eur >= 0), -- sensitive column
    CHECK (end_date >= start_date), -- contract cannot end before it starts
    PRIMARY KEY (player_id, team_id, start_date),
    FOREIGN KEY (player_id) REFERENCES Player(person_id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
    FOREIGN KEY (team_id) REFERENCES Team(team_id)
    ON DELETE RESTRICT ON UPDATE CASCADE
);

-- M:N relationship between Player and Position
CREATE TABLE Can_Play (
	player_id INT NOT NULL,
    position_id INT NOT NULL,
    is_main_position BOOLEAN NOT NULL DEFAULT FALSE,
    PRIMARY KEY (player_id, position_id),
    FOREIGN KEY (player_id) REFERENCES Player(person_id)
    ON DELETE CASCADE ON UPDATE CASCADE,
    FOREIGN KEY (position_id) REFERENCES Position (position_id)
    ON DELETE RESTRICT ON UPDATE CASCADE
);

-- Audit Log Table
CREATE TABLE Audit_Log (
	audit_id INT PRIMARY KEY AUTO_INCREMENT,
    table_name VARCHAR(64) NOT NULL,
    action_type ENUM('INSERT', 'UPDATE', 'DELETE') NOT NULL,
    record_key VARCHAR(120) NOT NULL,
    old_values TEXT DEFAULT NULL,
    new_values TEXT DEFAULT NULL,
    changed_by VARCHAR(100) NOT NULL,
    changed_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);










