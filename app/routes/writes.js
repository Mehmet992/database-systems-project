const express = require('express');
const pool = require('../db');

const router = express.Router();

const MATCH_STATUSES = ['SCHEDULED', 'COMPLETED', 'POSTPONED'];
const CONTRACT_TYPES = ['PERMANENT', 'LOAN'];
const EVENT_TYPES = [
  'GOAL',
  'OWN_GOAL',
  'PENALTY_GOAL',
  'YELLOW_CARD',
  'RED_CARD',
  'SUBSTITUTION',
];

const SUCCESS_MESSAGES = {
  match_created: 'Match scheduled successfully.',
  match_updated: 'Match result updated successfully.',
  match_deleted: 'Match deleted successfully.',
  event_created: 'Match event added successfully.',
  event_deleted: 'Match event deleted successfully.',
  transfer:
    'COMMIT: the contract records and the club budget were updated in one transaction.',
};

// Raised for invalid input or a broken business rule; shown next to the form.
class UserError extends Error {}

// ---------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------
function text(value) {
  return typeof value === 'string' ? value.trim() : '';
}

function isId(value) {
  return /^[1-9]\d{0,8}$/.test(text(value));
}

function parseId(value, label) {
  if (!isId(value)) {
    throw new UserError(`Please select a valid ${label}.`);
  }
  return Number(value);
}

function parseInteger(value, label, min, max) {
  const raw = text(value);
  const number = Number(raw);
  if (!/^\d+$/.test(raw) || number < min || number > max) {
    throw new UserError(`${label} must be a whole number between ${min} and ${max}.`);
  }
  return number;
}

// Kept as a string so that DECIMAL values never pass through a float.
function parseMoney(value, label, integerDigits) {
  const raw = text(value);
  if (!new RegExp(`^\\d{1,${integerDigits}}(\\.\\d{1,2})?$`).test(raw)) {
    throw new UserError(
      `${label} must be a non-negative amount with at most ${integerDigits} digits and 2 decimals.`
    );
  }
  return raw;
}

function parseDate(value, label) {
  const raw = text(value);
  const date = new Date(`${raw}T00:00:00Z`);
  if (
    !/^\d{4}-\d{2}-\d{2}$/.test(raw) ||
    Number.isNaN(date.getTime()) ||
    date.toISOString().slice(0, 10) !== raw
  ) {
    throw new UserError(`${label} must be a valid date.`);
  }
  return raw;
}

// <input type="datetime-local"> sends YYYY-MM-DDTHH:MM
function parseDateTime(value, label) {
  const match = /^(\d{4}-\d{2}-\d{2})T([01]\d|2[0-3]):([0-5]\d)$/.exec(text(value));
  if (!match) {
    throw new UserError(`${label} must be a valid date and time.`);
  }
  return `${parseDate(match[1], label)} ${match[2]}:${match[3]}:00`;
}

function parseChoice(value, label, choices) {
  const raw = text(value);
  if (!choices.includes(raw)) {
    throw new UserError(`${label} must be one of: ${choices.join(', ')}.`);
  }
  return raw;
}

function successMessage(req) {
  const key = text(req.query.ok);
  return Object.hasOwn(SUCCESS_MESSAGES, key) ? SUCCESS_MESSAGES[key] : null;
}

// Returns a message for errors the user can fix, or null for real failures.
function userMessage(err) {
  if (err instanceof UserError) return err.message;
  switch (err.code) {
    case 'ER_SIGNAL_EXCEPTION': // SIGNAL '45000' from the procedure or a trigger
      return err.sqlMessage;
    case 'ER_DUP_ENTRY':
      return 'A record with the same key already exists.';
    case 'ER_NO_REFERENCED_ROW_2':
      return 'One of the selected records no longer exists.';
    case 'ER_CHECK_CONSTRAINT_VIOLATED':
      return 'The values violate a database CHECK constraint.';
    default:
      return null;
  }
}

async function withTransaction(work) {
  const connection = await pool.getConnection();
  try {
    await connection.beginTransaction();
    const result = await work(connection);
    await connection.commit();
    return result;
  } catch (err) {
    await connection.rollback();
    throw err;
  } finally {
    connection.release();
  }
}

// ---------------------------------------------------------------------
// Matches list + new match form
// ---------------------------------------------------------------------
async function renderMatches(res, { form = {}, error = null, success = null } = {}) {
  const [matches] = await pool.execute(
    `SELECT m.match_id,
            m.matchday,
            DATE_FORMAT(m.match_date, '%Y-%m-%d %H:%i') AS match_date_fmt,
            ht.team_name  AS home_team,
            awt.team_name AS away_team,
            m.home_score,
            m.away_score,
            st.stadium_name,
            m.attendance,
            m.status
     FROM Matches AS m
     JOIN Team    AS ht  ON ht.team_id    = m.home_team_id
     JOIN Team    AS awt ON awt.team_id   = m.away_team_id
     JOIN Stadium AS st  ON st.stadium_id = m.stadium_id
     ORDER BY m.match_date DESC, m.match_id DESC`
  );
  const [seasons] = await pool.execute(
    `SELECT s.season_id,
            CONCAT(c.competition_name, ' ', s.season_name) AS season_label,
            DATE_FORMAT(s.start_date, '%Y-%m-%d') AS start_date,
            DATE_FORMAT(s.end_date, '%Y-%m-%d')   AS end_date
     FROM Season AS s
     JOIN Competition AS c ON c.competition_id = s.competition_id
     ORDER BY s.start_date DESC`
  );
  const [teams] = await pool.execute(
    'SELECT team_id, team_name FROM Team ORDER BY team_name ASC'
  );
  const [stadiums] = await pool.execute(
    'SELECT stadium_id, stadium_name FROM Stadium ORDER BY stadium_name ASC'
  );
  const [referees] = await pool.execute(
    `SELECT r.person_id AS referee_id, CONCAT(p.first_name, ' ', p.surname) AS referee_name
     FROM Referee AS r
     JOIN Person AS p ON p.person_id = r.person_id
     ORDER BY referee_name ASC`
  );

  res.status(error ? 400 : 200).render('matches', {
    title: 'Manage Matches',
    matches,
    seasons,
    teams,
    stadiums,
    referees,
    form,
    error,
    success,
  });
}

router.get('/matches', (req, res, next) => {
  renderMatches(res, { success: successMessage(req) }).catch(next);
});

/**
 * INSERT: Schedule a new match.
 * The season row is locked so that two simultaneous requests cannot both pass
 * the schedule checks.
 */
router.post('/matches', async (req, res, next) => {
  try {
    const seasonId = parseId(req.body.season_id, 'season');
    const matchday = parseInteger(req.body.matchday, 'Matchday', 1, 255);
    const matchDate = parseDateTime(req.body.match_date, 'Match date');
    const homeTeamId = parseId(req.body.home_team_id, 'home team');
    const awayTeamId = parseId(req.body.away_team_id, 'away team');
    const stadiumId = parseId(req.body.stadium_id, 'stadium');
    const refereeId = parseId(req.body.referee_id, 'referee');

    if (homeTeamId === awayTeamId) {
      throw new UserError('Home and away teams must be different.');
    }

    await withTransaction(async (connection) => {
      const [seasonRows] = await connection.execute(
        `SELECT DATE(?) BETWEEN start_date AND end_date AS in_season
         FROM Season
         WHERE season_id = ?
         FOR UPDATE`,
        [matchDate, seasonId]
      );
      if (seasonRows.length === 0) {
        throw new UserError('Please select a valid season.');
      }
      if (!seasonRows[0].in_season) {
        throw new UserError('Match date must fall within the selected season.');
      }

      const [registered] = await connection.execute(
        'SELECT team_id FROM Competes_In WHERE season_id = ? AND team_id IN (?, ?)',
        [seasonId, homeTeamId, awayTeamId]
      );
      if (registered.length !== 2) {
        throw new UserError('Both teams must be registered in the selected season.');
      }

      const [sameMatchday] = await connection.execute(
        `SELECT match_id
         FROM Matches
         WHERE season_id = ? AND matchday = ?
           AND (home_team_id IN (?, ?) OR away_team_id IN (?, ?))
         LIMIT 1`,
        [seasonId, matchday, homeTeamId, awayTeamId, homeTeamId, awayTeamId]
      );
      if (sameMatchday.length > 0) {
        throw new UserError('One of the teams already has a match on this matchday.');
      }

      const [clashes] = await connection.execute(
        `SELECT match_id
         FROM Matches
         WHERE match_date = ? AND status <> 'POSTPONED'
           AND (home_team_id IN (?, ?) OR away_team_id IN (?, ?)
                OR stadium_id = ? OR referee_id = ?)
         LIMIT 1`,
        [matchDate, homeTeamId, awayTeamId, homeTeamId, awayTeamId, stadiumId, refereeId]
      );
      if (clashes.length > 0) {
        throw new UserError(
          'Schedule clash: a team, the stadium or the referee already has a match at this date and time.'
        );
      }

      // Scores (0), status (SCHEDULED) and attendance (NULL) use the column defaults
      await connection.execute(
        `INSERT INTO Matches
           (match_date, matchday, season_id, stadium_id, home_team_id, away_team_id, referee_id)
         VALUES (?, ?, ?, ?, ?, ?, ?)`,
        [matchDate, matchday, seasonId, stadiumId, homeTeamId, awayTeamId, refereeId]
      );
    });

    res.redirect('/matches?ok=match_created');
  } catch (err) {
    const error = userMessage(err);
    if (!error) return next(err);
    renderMatches(res, { form: req.body, error }).catch(next);
  }
});

/**
 * DELETE: Remove an unplayed match.
 * The status condition is part of the statement, so a COMPLETED match (and its
 * cascading Plays_In / Match_Event rows) can never be removed here.
 */
router.post('/matches/:id/delete', async (req, res, next) => {
  try {
    const matchId = parseId(req.params.id, 'match');
    const [result] = await pool.execute(
      "DELETE FROM Matches WHERE match_id = ? AND status <> 'COMPLETED'",
      [matchId]
    );
    if (result.affectedRows === 0) {
      throw new UserError(
        'Match was not deleted: it does not exist or it is already COMPLETED.'
      );
    }
    res.redirect('/matches?ok=match_deleted');
  } catch (err) {
    const error = userMessage(err);
    if (!error) return next(err);
    renderMatches(res, { error }).catch(next);
  }
});

// ---------------------------------------------------------------------
// Single match: result form + events
// ---------------------------------------------------------------------
async function renderMatch(
  req,
  res,
  next,
  { resultForm = null, eventForm = {}, error = null, success = null } = {}
) {
  if (!isId(req.params.id)) return next(); // falls through to the 404 page
  const matchId = Number(req.params.id);

  const [rows] = await pool.execute(
    `SELECT m.match_id,
            m.matchday,
            DATE_FORMAT(m.match_date, '%Y-%m-%d %H:%i') AS match_date_fmt,
            ht.team_name  AS home_team,
            awt.team_name AS away_team,
            m.home_score,
            m.away_score,
            m.attendance,
            m.status,
            st.stadium_name,
            st.capacity
     FROM Matches AS m
     JOIN Team    AS ht  ON ht.team_id    = m.home_team_id
     JOIN Team    AS awt ON awt.team_id   = m.away_team_id
     JOIN Stadium AS st  ON st.stadium_id = m.stadium_id
     WHERE m.match_id = ?`,
    [matchId]
  );
  if (rows.length === 0) return next();

  const [events] = await pool.execute(
    `SELECT me.event_seq_no,
            me.minute,
            me.event_type,
            me.description,
            CONCAT(p.first_name, ' ', p.surname) AS player_name
     FROM Match_Event AS me
     JOIN Person AS p ON p.person_id = me.player_id
     WHERE me.match_id = ?
     ORDER BY me.minute ASC, me.event_seq_no ASC`,
    [matchId]
  );
  // Only players with a Plays_In row are offered, as trg_match_event_check requires
  const [players] = await pool.execute(
    `SELECT pin.player_id, CONCAT(p.first_name, ' ', p.surname) AS player_name
     FROM Plays_In AS pin
     JOIN Person AS p ON p.person_id = pin.player_id
     WHERE pin.match_id = ?
     ORDER BY player_name ASC`,
    [matchId]
  );

  res.status(error ? 400 : 200).render('match_detail', {
    title: 'Edit Match',
    match: rows[0],
    events,
    players,
    statuses: MATCH_STATUSES,
    eventTypes: EVENT_TYPES,
    resultForm: resultForm || rows[0],
    eventForm,
    error,
    success,
  });
}

router.get('/matches/:id', (req, res, next) => {
  renderMatch(req, res, next, { success: successMessage(req) }).catch(next);
});

/**
 * UPDATE: Set the status, final score and attendance of a match.
 * Unplayed matches are always stored as 0-0 without attendance (CHECK constraint).
 */
router.post('/matches/:id/result', async (req, res, next) => {
  try {
    const matchId = parseId(req.params.id, 'match');
    const status = parseChoice(req.body.status, 'Status', MATCH_STATUSES);

    let homeScore = 0;
    let awayScore = 0;
    let attendance = null;
    if (status === 'COMPLETED') {
      homeScore = parseInteger(req.body.home_score, 'Home score', 0, 255);
      awayScore = parseInteger(req.body.away_score, 'Away score', 0, 255);
      if (text(req.body.attendance) !== '') {
        attendance = parseInteger(req.body.attendance, 'Attendance', 0, 4294967295);
      }
    }

    await withTransaction(async (connection) => {
      const [rows] = await connection.execute(
        `SELECT st.capacity,
                (EXISTS (SELECT 1 FROM Plays_In AS pin WHERE pin.match_id = m.match_id)
                 OR EXISTS (SELECT 1 FROM Match_Event AS me WHERE me.match_id = m.match_id)) AS has_records
         FROM Matches AS m
         JOIN Stadium AS st ON st.stadium_id = m.stadium_id
         WHERE m.match_id = ?
         FOR UPDATE`,
        [matchId]
      );
      if (rows.length === 0) {
        throw new UserError('This match no longer exists.');
      }
      if (status !== 'COMPLETED' && rows[0].has_records) {
        throw new UserError(
          `A match with player statistics or events cannot be set to ${status}.`
        );
      }
      if (attendance !== null && attendance > rows[0].capacity) {
        throw new UserError(
          `Attendance cannot exceed the stadium capacity (${rows[0].capacity}).`
        );
      }

      await connection.execute(
        `UPDATE Matches
         SET status = ?, home_score = ?, away_score = ?, attendance = ?
         WHERE match_id = ?`,
        [status, homeScore, awayScore, attendance, matchId]
      );
    });

    res.redirect(`/matches/${matchId}?ok=match_updated`);
  } catch (err) {
    const error = userMessage(err);
    if (!error) return next(err);
    renderMatch(req, res, next, { resultForm: req.body, error }).catch(next);
  }
});

/**
 * INSERT: Add a Match_Event.
 * event_seq_no is the next number within the match; the match row is locked so
 * that two simultaneous inserts cannot take the same number. The rule "player
 * must appear in Plays_In" is enforced by trg_match_event_check.
 */
router.post('/matches/:id/events', async (req, res, next) => {
  try {
    const matchId = parseId(req.params.id, 'match');
    const playerId = parseId(req.body.player_id, 'player');
    const eventType = parseChoice(req.body.event_type, 'Event type', EVENT_TYPES);
    const minute = parseInteger(req.body.minute, 'Minute', 1, 130);
    const description = text(req.body.description);
    if (description.length > 255) {
      throw new UserError('Description can be at most 255 characters.');
    }

    await withTransaction(async (connection) => {
      const [matchRows] = await connection.execute(
        'SELECT match_id FROM Matches WHERE match_id = ? FOR UPDATE',
        [matchId]
      );
      if (matchRows.length === 0) {
        throw new UserError('This match no longer exists.');
      }
      const [seqRows] = await connection.execute(
        `SELECT COALESCE(MAX(event_seq_no), 0) + 1 AS next_seq
         FROM Match_Event
         WHERE match_id = ?`,
        [matchId]
      );
      await connection.execute(
        `INSERT INTO Match_Event
           (match_id, event_seq_no, minute, event_type, description, player_id)
         VALUES (?, ?, ?, ?, ?, ?)`,
        [matchId, seqRows[0].next_seq, minute, eventType, description || null, playerId]
      );
    });

    res.redirect(`/matches/${matchId}?ok=event_created`);
  } catch (err) {
    const error = userMessage(err);
    if (!error) return next(err);
    renderMatch(req, res, next, { eventForm: req.body, error }).catch(next);
  }
});

// DELETE: Remove an erroneous Match_Event.
router.post('/matches/:id/events/:seq/delete', async (req, res, next) => {
  try {
    const matchId = parseId(req.params.id, 'match');
    const eventSeqNo = parseId(req.params.seq, 'event');
    const [result] = await pool.execute(
      'DELETE FROM Match_Event WHERE match_id = ? AND event_seq_no = ?',
      [matchId, eventSeqNo]
    );
    if (result.affectedRows === 0) {
      throw new UserError('This event no longer exists.');
    }
    res.redirect(`/matches/${matchId}?ok=event_deleted`);
  } catch (err) {
    const error = userMessage(err);
    if (!error) return next(err);
    renderMatch(req, res, next, { error }).catch(next);
  }
});

// ---------------------------------------------------------------------
// Player transfer (transaction inside sp_transfer_player)
// ---------------------------------------------------------------------
async function renderTransfer(res, { form = {}, error = null, success = null } = {}) {
  const [players] = await pool.execute(
    `SELECT player_id, full_name, current_team
     FROM v_public_players
     ORDER BY full_name ASC`
  );
  const [teams] = await pool.execute(
    `SELECT team_id, team_name, transfer_budget_eur
     FROM Team
     ORDER BY team_name ASC`
  );
  // salary_eur is a sensitive column, so it is masked in the audit values
  const [auditRows] = await pool.execute(
    `SELECT audit_id,
            action_type,
            record_key,
            REGEXP_REPLACE(old_values, 'salary_eur=[^;]*', 'salary_eur=***') AS old_values,
            REGEXP_REPLACE(new_values, 'salary_eur=[^;]*', 'salary_eur=***') AS new_values,
            changed_by,
            DATE_FORMAT(changed_at, '%Y-%m-%d %H:%i:%s') AS changed_at_fmt
     FROM Audit_Log
     ORDER BY audit_id DESC
     LIMIT 10`
  );

  res.status(error ? 400 : 200).render('transfer', {
    title: 'Player Transfer',
    players,
    teams,
    auditRows,
    contractTypes: CONTRACT_TYPES,
    form,
    error,
    success,
  });
}

router.get('/transfer', (req, res, next) => {
  renderTransfer(res, {
    // Highlights the acquiring club in the budget table after a transfer
    form: { team_id: text(req.query.team_id) },
    success: successMessage(req),
  }).catch(next);
});

/**
 * TRANSACTION: sp_transfer_player closes the old contract, inserts the new one
 * and deducts the fee, then COMMITs; any failure ROLLBACKs all three steps.
 */
router.post('/transfer', async (req, res, next) => {
  try {
    const playerId = parseId(req.body.player_id, 'player');
    const teamId = parseId(req.body.team_id, 'target club');
    const transferDate = parseDate(req.body.transfer_date, 'Transfer date');
    const endDate = parseDate(req.body.end_date, 'Contract end date');
    const jerseyNumber = parseInteger(req.body.jersey_number, 'Jersey number', 1, 99);
    const salary = parseMoney(req.body.salary_eur, 'Salary', 10);
    const fee = parseMoney(req.body.transfer_fee, 'Transfer fee', 12);
    const contractType = parseChoice(req.body.contract_type, 'Contract type', CONTRACT_TYPES);

    await pool.execute('CALL sp_transfer_player(?, ?, ?, ?, ?, ?, ?, ?)', [
      playerId,
      teamId,
      transferDate,
      endDate,
      jerseyNumber,
      salary,
      fee,
      contractType,
    ]);

    res.redirect(`/transfer?ok=transfer&team_id=${teamId}`);
  } catch (err) {
    const message = userMessage(err);
    if (!message) return next(err);
    // Database errors were raised inside the procedure, which rolled back
    const error = err instanceof UserError ? message : `ROLLBACK: ${message} No changes were saved.`;
    renderTransfer(res, { form: req.body, error }).catch(next);
  }
});

module.exports = router;
