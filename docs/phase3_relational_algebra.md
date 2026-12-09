# Phase 3 — Relational Algebra for Selected Queries

Three queries from `sql/03_queries.sql` (Q1, Q12, Q14) expressed in formal relational algebra. They were chosen because together they cover the three main operator families: **selection / projection / theta-join** (Q1), **set difference** as the algebraic form of `NOT EXISTS` (Q12), and **set union** (Q14).

## Notation

| Symbol | Meaning | Symbol | Meaning |
|---|---|---|---|
| σ<sub>c</sub>(R) | selection | ⋈ | natural join |
| π<sub>L</sub>(R) | projection | ⋈<sub>c</sub> | theta / equi join on condition *c* |
| ρ<sub>X</sub>(R) | rename relation R to X | ρ<sub>a←b</sub>(R) | rename attribute b to a |
| ∪ | union | − | set difference |
| ∧, ∨ | and, or | τ<sub>L</sub>(R) | sort (extended RA, = `ORDER BY`) |

Attributes are qualified by relation name (e.g. `M.season_id`) when the name exists in more than one operand. Relation abbreviations: **M** = Matches, **S** = Season, **St** = Stadium, **R** = Referee, **PF** = Plays_For, **PI** = Plays_In.

Classical relational algebra works on sets and has no string functions or ordering. Two SQL details are therefore handled as follows:
- `CONCAT(first_name, ' ', surname)` → the two attributes are projected separately (the concatenation is a presentation step; in *generalized projection* it would be written `first_name ‖ ' ' ‖ surname → full_name`).
- `ORDER BY` → written with the extended-RA sort operator τ as the outermost step; it does not change the set of tuples.

---

## Q1 — High-attendance completed fixtures (multi-table JOIN)

**Question:** Which completed 2025/26 fixtures had attendance above 50,000, along with stadium, referee, and club names?

**SQL (from `03_queries.sql`):**
```sql
SELECT m.match_id, m.matchday, m.match_date, ht.team_name AS home_team,
       m.home_score, m.away_score, awt.team_name AS away_team,
       st.stadium_name, m.attendance,
       CONCAT(rp.first_name, ' ', rp.surname) AS referee_name
FROM Matches AS m
JOIN Season  AS s   ON s.season_id   = m.season_id
JOIN Stadium AS st  ON st.stadium_id = m.stadium_id
JOIN Team    AS ht  ON ht.team_id    = m.home_team_id
JOIN Team    AS awt ON awt.team_id   = m.away_team_id
JOIN Referee AS r   ON r.person_id   = m.referee_id
JOIN Person  AS rp  ON rp.person_id  = r.person_id
WHERE s.season_name = '2025/26' AND m.status = 'COMPLETED' AND m.attendance > 50000
ORDER BY m.attendance DESC, m.matchday ASC;
```

**Relational algebra (step by step):**

Team is used twice (home and away) and Person is used for the referee, so they are renamed first:

```
HT  ← ρ_HT(Team)
AT  ← ρ_AT(Team)
RP  ← ρ_RP(Person)
```

Selections are pushed down to the base relations (same result, smaller intermediate relations):

```
M1  ← σ_{status = 'COMPLETED' ∧ attendance > 50000}(Matches)
S1  ← σ_{season_name = '2025/26'}(Season)
```

Join chain:

```
J   ← M1 ⋈_{M1.season_id = S1.season_id}     S1
         ⋈_{M1.stadium_id = St.stadium_id}   Stadium
         ⋈_{M1.home_team_id = HT.team_id}    HT
         ⋈_{M1.away_team_id = AT.team_id}    AT
         ⋈_{M1.referee_id = R.person_id}     Referee
         ⋈_{R.person_id = RP.person_id}      RP
```

Projection with renaming, then ordering:

```
Q1  ← τ_{attendance DESC, matchday ASC}(
        ρ_{home_team ← HT.team_name, away_team ← AT.team_name}(
          π_{match_id, matchday, match_date, HT.team_name, home_score, away_score,
             AT.team_name, stadium_name, attendance, RP.first_name, RP.surname}(J)))
```

**Single expression (without τ):**

```
π_{match_id, matchday, match_date, HT.team_name, home_score, away_score, AT.team_name,
   stadium_name, attendance, RP.first_name, RP.surname}(
  σ_{season_name='2025/26' ∧ status='COMPLETED' ∧ attendance>50000}(
    Matches ⋈_{season_id} Season
            ⋈_{stadium_id} Stadium
            ⋈_{home_team_id = HT.team_id} ρ_HT(Team)
            ⋈_{away_team_id = AT.team_id} ρ_AT(Team)
            ⋈_{referee_id = Referee.person_id} Referee
            ⋈_{Referee.person_id = RP.person_id} ρ_RP(Person)))
```

The step-by-step form is the optimized version of this expression (selection pushed below the joins).

---

## Q12 — Players without any card (NOT EXISTS → set difference)

**Question:** Which active 2025/26 players have never received a yellow or red card in any recorded match appearance?

**SQL (from `03_queries.sql`):**
```sql
SELECT p.person_id, CONCAT(p.first_name, ' ', p.surname) AS player_name, t.team_name
FROM Player AS pl
JOIN Person    AS p  ON p.person_id  = pl.person_id
JOIN Plays_For AS pf ON pf.player_id = pl.person_id
JOIN Season    AS s  ON s.season_name = '2025/26'
                    AND pf.start_date <= s.end_date AND pf.end_date >= s.start_date
JOIN Team      AS t  ON t.team_id    = pf.team_id
WHERE p.is_active = TRUE
  AND NOT EXISTS (SELECT 1 FROM Plays_In AS pin
                  WHERE pin.player_id = pl.person_id
                    AND (pin.yellow_cards > 0 OR pin.red_cards > 0))
ORDER BY t.team_name, p.surname, p.first_name;
```

Relational algebra has no `NOT EXISTS`; a correlated `NOT EXISTS` is expressed as **set difference**: take the candidate keys, subtract the keys for which the subquery would return a row, then join back to get the remaining attributes.

**Relational algebra (step by step):**

1. The 2025/26 season and the player contracts that overlap it:
```
S1      ← σ_{season_name = '2025/26'}(Season)
PF1     ← Plays_For ⋈_{PF.start_date ≤ S1.end_date ∧ PF.end_date ≥ S1.start_date} S1
```

2. Active players with their 2025/26 club (Person ⋈ Player is a natural join on `person_id`):
```
Active  ← π_{person_id, first_name, surname, team_name}(
             σ_{is_active = TRUE}(Person) ⋈ Player
               ⋈_{Player.person_id = PF1.player_id} PF1
               ⋈_{PF1.team_id = Team.team_id}       Team)
```

3. Players who have at least one card (the rows the `NOT EXISTS` subquery looks for), with the key renamed to match `Active`:
```
Carded  ← ρ_{person_id ← player_id}(
             π_{player_id}(σ_{yellow_cards > 0 ∨ red_cards > 0}(Plays_In)))
```

4. Set difference on the key (both operands have the single attribute `person_id`, so they are union-compatible), then a natural join to recover name and team:
```
Clean   ← π_{person_id}(Active) − Carded
Q12     ← τ_{team_name, surname, first_name}(Active ⋈ Clean)
```

**Single expression (without τ):**
```
Active ⋈ ( π_{person_id}(Active)
           − ρ_{person_id ← player_id}(π_{player_id}(σ_{yellow_cards>0 ∨ red_cards>0}(Plays_In))) )
```

The difference is taken on `person_id` only, not on the whole `Active` tuple, because `Carded` has a single attribute and the operands of − must be union-compatible.

---

## Q14 — UEFA Pro coaches or FIFA referees (UNION → set union)

**Question:** Which individuals hold either a UEFA_PRO coaching license or a FIFA referee badge?

**SQL (from `03_queries.sql`):**
```sql
SELECT p.person_id, CONCAT(p.first_name, ' ', p.surname) AS full_name,
       'Coach' AS role_type, c.license_level AS credential
FROM Person AS p JOIN Coach AS c ON c.person_id = p.person_id
WHERE c.license_level = 'UEFA_PRO'
UNION
SELECT p.person_id, CONCAT(p.first_name, ' ', p.surname) AS full_name,
       'Referee' AS role_type, r.certification_tier AS credential
FROM Person AS p JOIN Referee AS r ON r.person_id = p.person_id
WHERE r.fifa_badge = TRUE
ORDER BY role_type, full_name;
```

The constant columns `'Coach'` / `'Referee'` are produced with generalized projection (a constant expression renamed to an attribute). Both operands then have the same schema (person_id, first_name, surname, role_type, credential), so they are union-compatible.

**Relational algebra (step by step):**
```
ProCoaches ← π_{person_id, first_name, surname, 'Coach' → role_type, license_level → credential}(
                Person ⋈ σ_{license_level = 'UEFA_PRO'}(Coach))

FifaRefs   ← π_{person_id, first_name, surname, 'Referee' → role_type, certification_tier → credential}(
                Person ⋈ σ_{fifa_badge = TRUE}(Referee))

Q14        ← τ_{role_type, first_name, surname}(ProCoaches ∪ FifaRefs)
```

**Single expression (without τ):**
```
π_{person_id, first_name, surname, 'Coach' → role_type, license_level → credential}(
    Person ⋈ σ_{license_level='UEFA_PRO'}(Coach))
∪
π_{person_id, first_name, surname, 'Referee' → role_type, certification_tier → credential}(
    Person ⋈ σ_{fifa_badge=TRUE}(Referee))
```

SQL `UNION` (without `ALL`) removes duplicates, which is exactly the set semantics of ∪. Person ⋈ Coach and Person ⋈ Referee are natural joins on `person_id` (the shared primary/foreign key of the ISA hierarchy).
