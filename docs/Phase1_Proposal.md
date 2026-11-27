# SE 2230 Database Systems — Phase 1 Proposal
**Project 9.4: Teams in a League**

| Field | Detail |
|---|---|
| **Section** | `[Section]` |
| **Group Members (Name & ID)** | `[Member 1 — ID]`, `[Member 2 — ID]`, `[Member 3 — ID]`, `[Member 4 — ID]` |
| **Chosen Project** | **9.4 — Teams in a League** (Football League Management System) |
| **Platform** | MySQL 8 & MySQL Workbench |

---

## 1. Project and Requirements

This database models a football league management system covering competitions, seasons, teams, stadiums, matches, match events, and people (players, coaches, and referees). It supports league standings, player profiles, contract history, and match statistics.

### 1.1 Six Core Use Cases

1. **View Standings & Fixtures (Read):** Display season league tables, fixtures, and match results by competition.
2. **Search Players & Teams (Read):** Filter players by position, country, preferred foot, market value, and stats while hiding private fields.
3. **Add Match & Events (Insert):** Schedule a match and record player match statistics (`Plays_In`) and match events (`Match_Event`).
4. **Transfer a Player (Update / Transaction):** Close the old contract, add a new contract, and update the club budget atomically (`COMMIT` or `ROLLBACK`).
5. **Update Match Result (Update):** Update final scores, attendance, and match status (`COMPLETED` or `POSTPONED`).
6. **Delete Event or Match (Delete):** Remove an erroneous match event or a cancelled unplayed match.

### 1.2 Requirement Statements

1. **Competitions & Seasons:** Each competition has a unique name, a division tier (`1–5`), a host country, and one or more seasons with start and end dates.
2. **Countries:** Countries store unique names, ISO codes, and confederations in a separate entity to prevent redundant data.
3. **Teams & Stadiums:** Each team is based in a country, plays at a home stadium, has a transfer budget, and registers in one or more seasons (`Competes_In`).
4. **Person Specialization:** Every person is classified into exactly one role (`total, disjoint`): `Player`, `Coach`, or `Referee`.
5. **Personal Data:** `Person` stores name, optional pseudonym, birth details, primary citizenship (`Has_Citizenship`), optional second citizenship, height, active status, and private contact info (`email`, `phone`).
6. **Coaches:** Each team is managed by one head coach (`Manages`, 1:1) with a hire date, while a coach may currently be without a team.
7. **Player Positions:** Each player can play one or more positions (`Can_Play`), with one marked as the main position (`is_main_position`).
8. **Contracts:** Player-team history is tracked via `Plays_For`, storing start/end dates, jersey number, captain flag, contract type (`PERMANENT` or `LOAN`), and salary.
9. **Matches & Stats:** Each match (`Matches` in SQL) links to a season, stadium, referee, home team, and away team, while `Plays_In` stores minutes played, starter status, goals, assists, cards, and rating.
10. **Match Events & Privacy:** `Match_Event` is a weak entity identified by `(match_id, event_seq_no)` for goals, cards, and substitutions. Derived values (`/full_name`, `/age`, `/career_goals`, `/career_assists`, `/total_wins`, `/squad_market_value`) are computed dynamically, and sensitive fields (`email`, `phone`, `salary_eur`, `transfer_budget_eur`) are hidden from public views.

---

## 2. ER Diagram and Assumptions

### 2.1 ER Diagram Summary (`docs/er_diagram.png`)

The ER diagram contains **12 entity sets** (8 strong, 3 subclasses, 1 weak), **1 weak entity** (`Match_Event`, partial key `event_seq_no`), **1 total disjoint specialization** (`Person` ISA `Player`, `Coach`, `Referee`), **4 M:N relationships**, and **5 relationships with attributes**.

| # | Relationship | Entities (A ↔ B) | Card. | Participation (A / B) | Attributes |
|---|---|---|---|---|---|
| 1 | `Has_Season` | `Competition` ↔ `Season` | 1:N | Partial (`0..N`) / Total (`1..1`) | — |
| 2 | `Held_In` | `Country` ↔ `Competition` | 1:N | Partial (`0..N`) / Total (`1..1`) | — |
| 3 | `Based_In` | `Country` ↔ `Team` | 1:N | Partial (`0..N`) / Total (`1..1`) | — |
| 4 | `Has_Citizenship` | `Country` ↔ `Person` *(primary)* | 1:N | Partial (`0..N`) / Total (`1..1`) | — |
| 5 | `Competes_In` | `Season` ↔ `Team` | M:N | Partial (`0..N`) / Total (`1..N`) | `registration_date`, `points_deduction` |
| 6 | `In_Season` | `Season` ↔ `Match` | 1:N | Partial (`0..N`) / Total (`1..1`) | — |
| 7 | `Home_Ground` | `Stadium` ↔ `Team` | 1:N | Partial (`0..N`) / Total (`1..1`) | — |
| 8 | `Hosted_At` | `Stadium` ↔ `Match` | 1:N | Partial (`0..N`) / Total (`1..1`) | — |
| 9 | `Home_Plays` | `Team` ↔ `Match` *(home)* | 1:N | Partial (`0..N`) / Total (`1..1`) | — |
| 10 | `Away_Plays` | `Team` ↔ `Match` *(away)* | 1:N | Partial (`0..N`) / Total (`1..1`) | — |
| 11 | `Officiates` | `Referee` ↔ `Match` | 1:N | Partial (`0..N`) / Total (`1..1`) | — |
| 12 | `Has_Event` *(Id.)* | `Match` ↔ `Match_Event` *(Weak)* | 1:N | Partial (`0..N`) / Total (`1..1`) | — |
| 13 | `Involves` | `Player` ↔ `Match_Event` | 1:N | Partial (`0..N`) / Total (`1..1`) | — |
| 14 | `Plays_In` | `Match` ↔ `Player` | M:N | Partial (`0..N`) / Partial (`0..N`) | `minutes_played`, `is_starter`, `goals`, `assists`, `match_rating`, `yellow_cards`, `red_cards` |
| 15 | `Plays_For` | `Player` ↔ `Team` | M:N | Partial (`0..N`) / Total (`1..N`) | `start_date`, `end_date`, `jersey_number`, `is_captain`, `contract_type`, `salary_eur` |
| 16 | `Can_Play` | `Player` ↔ `Position` | M:N | Total (`1..N`) / Partial (`0..N`) | `is_main_position` |
| 17 | `Manages` | `Team` ↔ `Coach` | 1:1 | Total (`1..1`) / Partial (`0..1`) | `hire_date` |

### 2.2 Assumptions (Rules Not Shown in the ER Diagram)

1. **Distinct Teams:** A team cannot play against itself (`home_team_id <> away_team_id`).
2. **Season Registration:** Both teams in a match must be registered in that season, and `match_date` must fall between `start_date` and `end_date`.
3. **Eligible Players:** A player in `Plays_In` or `Match_Event` must have an active contract with the home or away team on `match_date`.
4. **Event Consistency:** Any player involved in a `Match_Event` must also appear in `Plays_In` for that match.
5. **Active Contracts:** A player can hold at most one active contract at a time. Active players without a contract are free agents.
6. **Jersey & Captain Rules:** Within one team's active squad, jersey numbers are unique and at most one player is captain (`is_captain = TRUE`).
7. **One Main Position:** Each player has exactly one main position (`is_main_position = TRUE`).
8. **No Schedule Clashes:** A team, referee, or stadium cannot be assigned to two matches at the same date and time.
9. **Valid Ranges:** `attendance <= Stadium.capacity`, `end_date > start_date`, `minute` is between `1` and `130`, and scores/budgets/salaries are non-negative.
10. **Match Status & Naming:** `SCHEDULED` or `POSTPONED` matches have no `Plays_In` or `Match_Event` rows. Because `MATCH` is a reserved keyword in MySQL, the table will be named `Matches`.

---

## 3. Team Roles (Phase 1) & AI Tool Disclosure

- **Phase 1 Contributions:** `[Member 1 — Data Architect]`, `[Member 2 — ER Modeling]`, `[Member 3 — Requirements & Assumptions]`, `[Member 4 — Documentation & Review]`.
- **AI Tool Disclosure:** AI tools were used to organize requirements, check ER constraints, and format this proposal. All design choices were reviewed by the group.
