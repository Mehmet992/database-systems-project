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
│   └── normalization_verification.sql  # Phase 2 BCNF lossless-join verification script
├── sql/
│   ├── 01_schema.sql       # Phase 2 – creates football_league_db (16 BCNF tables + constraints)
│   └── 02_data.sql         # Phase 2 – sample data (run after 01_schema.sql)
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

Phase 3–4 scripts (`03_…` to `05_roles.sql`) and application setup instructions will be added later.
