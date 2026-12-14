const path = require('path');
const mysql = require('mysql2/promise');
require('dotenv').config({ path: path.join(__dirname, '.env') });

const dbUser = process.env.DB_USER;
if (!dbUser || !process.env.DB_PASSWORD || !process.env.DB_NAME) {
  throw new Error(
    'Missing database configuration. Copy app/.env.example to app/.env and set DB_USER, DB_PASSWORD, and DB_NAME.'
  );
}

// Enforce Phase 4 security rule: application must never connect as root
if (dbUser.toLowerCase() === 'root') {
  throw new Error(
    'Refusing to start with DB_USER=root. Use the limited database account (league_app) defined in sql/05_roles.sql.'
  );
}

const pool = mysql.createPool({
  host: process.env.DB_HOST || '127.0.0.1',
  port: Number(process.env.DB_PORT) || 3306,
  user: dbUser,
  password: process.env.DB_PASSWORD,
  database: process.env.DB_NAME,
  waitForConnections: true,
  connectionLimit: 10,
  queueLimit: 0,
  namedPlaceholders: false,
  // Required by mysql2 for fresh MySQL 8 caching_sha2_password accounts over local TCP
  allowPublicKeyRetrieval: true,
});

module.exports = pool;
