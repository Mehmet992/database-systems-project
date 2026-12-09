# SE 2230 Database Systems — Group Project (9.4: Teams in a League)

## Group Members
- **Mehmet Murt** — `23070001007`
- **Buğra Ege Ekin** — `23070001013`
- **Emirhan Şener** — `24070001024`

**Course:** SE 2230 Database Systems (2026–2027 Fall Semester)  
**MySQL Version:** MySQL 8.0+ (MySQL Workbench)

## Project Structure
```text
database-systems-project/
├── README.md
├── docs/
│   ├── proposal.pdf                    # Phase 1 Proposal (2 pages)
│   ├── er_diagram.png                  # Phase 1 ER Diagram
│   ├── phase2_normalization.pdf        # Phase 2 Mapped Schema & BCNF Case Study (7 pages)
│   ├── normalization_verification.sql  # Phase 2 BCNF lossless-join verification script
│   ├── phase3_relational_algebra.md    # Phase 3 – relational algebra for Q1, Q12, Q14
│   └── role_tests/
│       ├── test_league_reader.sql      # Phase 3 – allowed/denied checks for league_reader
│       └── test_league_app.sql         # Phase 3 – allowed/denied checks for league_app
├── sql/
│   ├── 01_schema.sql       # Phase 2 – creates football_league_db (16 BCNF tables + constraints)
│   ├── 02_data.sql         # Phase 2 – sample data (run after 01_schema.sql)
│   ├── 03_queries.sql      # Phase 3 – 15 numbered read-only queries
│   ├── 04_objects.sql      # Phase 3 – Audit_Log, 3 views, procedure, function, 2 triggers
│   └── 05_roles.sql        # Phase 3 – roles, users and privileges
└── app/                    # Phase 4 web application (to be added)
```

## How to Run

Requirements: MySQL Server **8.0.16+** (CHECK constraints are enforced from 8.0.16 on).

> ⚠️ `01_schema.sql` starts with `DROP DATABASE IF EXISTS football_league_db;`, so running it again resets the database. Always run the scripts **in this order**.

### Option A – MySQL Workbench
1. Connect to your local MySQL server.
2. `File → Open SQL Script…` → select `sql/01_schema.sql` → click **Execute** (⚡).
3. `File → Open SQL Script…` → select `sql/02_data.sql` → click **Execute** (⚡).
4. The last statement of `02_data.sql` prints the row count of every table.
5. *(Optional — BCNF Case Study Verification)* Open and execute `docs/normalization_verification.sql` to reproduce the `Flat_Player_Roster` (30 rows) → 5 BCNF tables decomposition and confirm `missing_from_joined = 0` and `extra_in_joined = 0` inside an isolated `normalization_case_study` schema.

### Option B – Command line (from the repository root)
```bash
mysql -u root -p < sql/01_schema.sql
mysql -u root -p < sql/02_data.sql
mysql -u root -p < docs/normalization_verification.sql   # optional BCNF verification
```
If your server runs on a different port, add `-h 127.0.0.1 -P <port>`.

### Expected result (`02_data.sql`)
| Table | Rows | Table | Rows |
|---|---|---|---|
| Country | 44 | Team | 20 |
| Position | 10 | Competes_In | 20 |
| Stadium | 20 | Plays_For | 140 |
| Competition | 1 | Can_Play | 170 |
| Season | 1 | Matches | 20 |
| Person | 160 | **Plays_In** | **240** |
| Player | 120 | Match_Event | 105 |
| Coach | 20 | Referee | 20 |

### About the sample data
- **Scope:** Premier League 2025/26, matchdays 1–2 – 20 teams, 20 stadiums, 20 head coaches, 20 referees, 120 players (6 per team) and 20 matches.
- **Source:** Teams, stadiums, coaches, players (birth date, nationality, height, foot, market value) and the real fixtures/final scores are based on [Transfermarkt](https://www.transfermarkt.com). E-mails/phones (fictional placeholders), salaries, transfer budgets, referee assignments and attendances are representative sample values.
- **Generated rows:** `Plays_In` (240 rows) is filled with an `INSERT … SELECT` over `Matches × Plays_For`, and the goal events are produced with a **MySQL recursive CTE** that expands each match into one row per goal. Goals in `Plays_In` and `Match_Event` therefore always add up to the official final score. All formulas are deterministic, so every run produces the same data.
- **Transfer history:** `Plays_For` also contains earlier spells at league clubs (e.g. Declan Rice at West Ham, Kyle Walker at Tottenham and Manchester City, a loan spell of Wilson Isidor at Sunderland).

## Phase 3 – SQL Layer

### Run order
All five scripts must run **in this order** on a MySQL 8.0.16+ server, as `root`:
```bash
mysql -u root -p < sql/01_schema.sql
mysql -u root -p < sql/02_data.sql
mysql -u root -p --table < sql/03_queries.sql
mysql -u root -p < sql/04_objects.sql
mysql -u root -p --table < sql/05_roles.sql
```
In MySQL Workbench, open and execute each file (⚡) in the same order. `05_roles.sql` must run after `04_objects.sql`, because it grants privileges on the views and stored routines created there. Every script can be run again: `01` resets the database, and `05` drops and re-creates its users and roles.

### Database objects (`04_objects.sql`)
| Type | Name |
|---|---|
| Table | `Audit_Log` |
| Views | `v_public_players`, `v_league_standings`, `v_player_season_stats` |
| Function | `fn_player_goal_contributions` |
| Procedure | `sp_transfer_player` |
| Triggers | `trg_plays_for_audit`, `trg_match_event_check` |

### Roles and users (`05_roles.sql`)
| User | Password | Role | Allowed | Not allowed |
|---|---|---|---|---|
| `league_reader@localhost` | `Reader#2026!` | `role_league_viewer` | `SELECT` on the 3 views and on Country, Position, Stadium, Competition, Season, Player, Referee, Matches, Match_Event, Competes_In, Plays_In, Can_Play | Person, Coach, Plays_For, Team, Audit_Log (e-mail, phone, salary, budget data); any INSERT/UPDATE/DELETE/EXECUTE/DDL |
| `league_app@localhost` | `LeagueApp#2026!` | `role_league_app` | `SELECT/INSERT/UPDATE/DELETE` on the 16 application tables, `SELECT` on the views, `EXECUTE` on `sp_transfer_player` and `fn_player_goal_contributions`, `SELECT` on `Audit_Log` | INSERT/UPDATE/DELETE/TRUNCATE on `Audit_Log`; DROP, ALTER, CREATE, GRANT |

The roles are active at login because the script runs `SET DEFAULT ROLE ALL`. The views use `SQL SECURITY DEFINER`, so `league_reader` can read them without having access to the sensitive tables underneath.

### Role tests
Run these after `05_roles.sql`. The `--force` flag keeps the script running after each expected error, so the successful queries and the denied ones appear in one output:
```bash
mysql -u league_reader -p --force --table < docs/role_tests/test_league_reader.sql
mysql -u league_app    -p --force --table < docs/role_tests/test_league_app.sql
```
Expected result:
- **league_reader:** the views and public tables return rows. Reading Person, Plays_For, Coach, Team or Audit_Log, any write, and `DROP` fail with `ERROR 1142`. Calling the function or the procedure fails with `ERROR 1370`.
- **league_app:** sensitive tables, views and the function return rows. The test row inserted into Country is updated and then deleted, so the database is left unchanged. DELETE/INSERT/TRUNCATE on `Audit_Log`, `DROP`, `ALTER`, `CREATE` and `GRANT` fail with `ERROR 1142`.

### Relational algebra
`docs/phase3_relational_algebra.md` gives the relational algebra for three queries from `03_queries.sql`:
- **Q1:** selection, projection and a multi-table theta join
- **Q12:** `NOT EXISTS` written as a set difference
- **Q14:** `UNION` written as a set union

Phase 4 application setup instructions will be added later.
