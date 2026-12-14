const express = require('express');
const pool = require('../db');

const router = express.Router();

// Home redirects cleanly to Read 1 (Standings & Fixtures)
router.get('/', (req, res) => {
  res.redirect('/standings');
});

/**
 * READ 1: League Standings & Match Fixtures
 * - Reads standings from v_league_standings (ordered by rank_pos).
 * - Reads completed/scheduled fixtures from Matches with optional parameterized
 *   filters for matchday and team_id.
 */
router.get('/standings', async (req, res, next) => {
  try {
    const matchdayRaw = (req.query.matchday || '').trim();
    const teamIdRaw = (req.query.team_id || '').trim();

    const selectedMatchday = /^\d+$/.test(matchdayRaw) ? Number(matchdayRaw) : null;
    const selectedTeamId = /^\d+$/.test(teamIdRaw) ? Number(teamIdRaw) : null;

    const [standings] = await pool.execute(
      `SELECT rank_pos, season_name, competition_name, team_id, team_name,
              short_code, played, won, drawn, lost, gf, ga, gd,
              points_deduction, points
       FROM v_league_standings
       ORDER BY rank_pos ASC`
    );

    const fixtureConditions = [];
    const fixtureParams = [];

    if (selectedMatchday !== null) {
      fixtureConditions.push('m.matchday = ?');
      fixtureParams.push(selectedMatchday);
    }
    if (selectedTeamId !== null) {
      fixtureConditions.push('(m.home_team_id = ? OR m.away_team_id = ?)');
      fixtureParams.push(selectedTeamId, selectedTeamId);
    }

    const whereClause =
      fixtureConditions.length > 0 ? `WHERE ${fixtureConditions.join(' AND ')}` : '';

    const [fixtures] = await pool.execute(
      `SELECT m.match_id,
              m.matchday,
              DATE_FORMAT(m.match_date, '%Y-%m-%d %H:%i') AS match_date_fmt,
              ht.team_name AS home_team,
              ht.short_code AS home_code,
              m.home_score,
              m.away_score,
              awt.team_name AS away_team,
              awt.short_code AS away_code,
              st.stadium_name,
              m.attendance,
              m.status,
              CONCAT(rp.first_name, ' ', rp.surname) AS referee_name
       FROM Matches AS m
       JOIN Team    AS ht  ON ht.team_id    = m.home_team_id
       JOIN Team    AS awt ON awt.team_id   = m.away_team_id
       JOIN Stadium AS st  ON st.stadium_id = m.stadium_id
       JOIN Referee AS r   ON r.person_id   = m.referee_id
       JOIN Person  AS rp  ON rp.person_id  = r.person_id
       ${whereClause}
       ORDER BY m.matchday ASC, m.match_date ASC, m.match_id ASC`,
      fixtureParams
    );

    const [matchdays] = await pool.execute(
      'SELECT DISTINCT matchday FROM Matches ORDER BY matchday ASC'
    );
    const [teams] = await pool.execute(
      'SELECT team_id, team_name FROM Team ORDER BY team_name ASC'
    );

    res.render('standings', {
      title: 'League Standings & Fixtures',
      standings,
      fixtures,
      matchdays,
      teams,
      filters: {
        matchday: selectedMatchday !== null ? String(selectedMatchday) : '',
        team_id: selectedTeamId !== null ? String(selectedTeamId) : '',
      },
    });
  } catch (err) {
    next(err);
  }
});

/**
 * READ 2: Player & Squad Search (Public View + Season Stats)
 * - Uses v_public_players (hides email, phone, salaries, budgets) joined with
 *   v_player_season_stats.
 * - Every filter uses prepared statement placeholders (?) so SQL injection
 *   payloads such as `' OR '1'='1` are bound strictly as literal text.
 */
router.get('/players', async (req, res, next) => {
  try {
    const q = (req.query.q || '').trim();
    const teamRaw = (req.query.team_id || '').trim();
    const position = (req.query.position || '').trim();
    const country = (req.query.country || '').trim();

    const selectedTeamId = /^\d+$/.test(teamRaw) ? Number(teamRaw) : null;

    const conditions = [];
    const params = [];

    if (q !== '') {
      conditions.push('(vp.full_name LIKE ? OR COALESCE(vp.pseudonym, \'\') LIKE ?)');
      const pattern = `%${q}%`;
      params.push(pattern, pattern);
    }
    if (selectedTeamId !== null) {
      conditions.push('vp.current_team_id = ?');
      params.push(selectedTeamId);
    }
    if (position !== '') {
      conditions.push('vp.main_position_code = ?');
      params.push(position);
    }
    if (country !== '') {
      conditions.push('vp.citizenship = ?');
      params.push(country);
    }

    const whereClause =
      conditions.length > 0 ? `WHERE ${conditions.join(' AND ')}` : '';

    const [players] = await pool.execute(
      `SELECT vp.player_id,
              vp.full_name,
              vp.pseudonym,
              vp.age_in_season,
              vp.citizenship,
              vp.preferred_foot,
              vp.market_value_eur,
              vp.main_position_code,
              vp.main_position_name,
              vp.current_team,
              vp.team_short_code,
              vp.jersey_number,
              vp.is_captain,
              vp.contract_type,
              COALESCE(st.matches_played, 0) AS matches_played,
              COALESCE(st.total_minutes, 0)  AS total_minutes,
              COALESCE(st.total_goals, 0)    AS total_goals,
              COALESCE(st.total_assists, 0)  AS total_assists,
              vp.goal_contributions,
              st.avg_rating
       FROM v_public_players AS vp
       LEFT JOIN v_player_season_stats AS st
              ON st.player_id = vp.player_id
             AND st.season_name = '2025/26'
       ${whereClause}
       ORDER BY vp.goal_contributions DESC, vp.market_value_eur DESC, vp.full_name ASC`,
      params
    );

    const [teams] = await pool.execute(
      'SELECT team_id, team_name FROM Team ORDER BY team_name ASC'
    );
    const [positions] = await pool.execute(
      'SELECT position_code, position_name FROM `Position` ORDER BY position_id ASC'
    );
    const [countries] = await pool.execute(
      `SELECT DISTINCT citizenship AS country_name
       FROM v_public_players
       ORDER BY citizenship ASC`
    );

    res.render('players', {
      title: 'Player & Squad Search',
      players,
      teams,
      positions,
      countries,
      filters: {
        q,
        team_id: selectedTeamId !== null ? String(selectedTeamId) : '',
        position,
        country,
      },
    });
  } catch (err) {
    next(err);
  }
});

module.exports = router;
