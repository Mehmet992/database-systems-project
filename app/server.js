const path = require('path');
const express = require('express');
require('dotenv').config({ path: path.join(__dirname, '.env') });

const pool = require('./db');
const readRoutes = require('./routes/reads');
// Part 2 hook (Insert/Update/Delete + Transfer Transaction):
// const writeRoutes = require('./routes/writes');

const app = express();
const PORT = Number(process.env.PORT) || 3000;

app.set('view engine', 'ejs');
app.set('views', path.join(__dirname, 'views'));

app.use(express.urlencoded({ extended: true }));
app.use(express.static(path.join(__dirname, 'public')));

// Expose non-sensitive connection metadata (DB user) to all EJS templates
app.use((req, res, next) => {
  res.locals.dbUser = process.env.DB_USER;
  res.locals.dbName = process.env.DB_NAME;
  res.locals.currentPath = req.path;
  next();
});

app.use('/', readRoutes);
// app.use('/', writeRoutes);

// 404 fallback
app.use((req, res) => {
  res.status(404).render('error', {
    title: 'Page Not Found',
    message: `The requested path "${req.path}" does not exist.`,
  });
});

// Central error handler
app.use((err, req, res, next) => {
  console.error('[Server Error]', err.message);
  res.status(500).render('error', {
    title: 'Database / Server Error',
    message: err.sqlMessage || err.message || 'An unexpected error occurred.',
  });
});

if (require.main === module) {
  pool
    .query('SELECT CURRENT_USER() AS account, DATABASE() AS db')
    .then(([rows]) => {
      console.log(
        `Connected to MySQL database "${rows[0].db}" as "${rows[0].account}".`
      );
      app.listen(PORT, () => {
        console.log(`League web app running at http://localhost:${PORT}`);
      });
    })
    .catch((err) => {
      console.error('Failed to connect to MySQL:', err.message);
      process.exit(1);
    });
}

module.exports = app;
