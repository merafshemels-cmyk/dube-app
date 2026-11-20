const path = require('path');
const express = require('express');
const cors = require('cors');
const sqlite3 = require('sqlite3').verbose();
const https = require('https');
const bcrypt = require('bcrypt');
const dotenv = require('dotenv');
const { createClient } = require('@supabase/supabase-js');

dotenv.config({ path: path.resolve(__dirname, '..', '.env') });

const requiredEnv = ['SUPABASE_URL', 'SUPABASE_PUBLISHABLE_KEY', 'SUPABASE_SECRET_KEY', 'SUPABASE_JWKS_URL'];
for (const key of requiredEnv) {
  if (!process.env[key]) {
    console.error(`Missing required environment variable ${key}`);
    process.exit(1);
  }
}

const app = express();
const supabaseUrl = process.env.SUPABASE_URL;
const supabasePublishableKey = process.env.SUPABASE_PUBLISHABLE_KEY;
const supabaseSecretKey = process.env.SUPABASE_SECRET_KEY;
const supabaseJwksUrl = process.env.SUPABASE_JWKS_URL;

const supabase = createClient(supabaseUrl, supabasePublishableKey, {
  auth: {
    persistSession: false,
    autoRefreshToken: false,
  },
});

const supabaseAdmin = createClient(supabaseUrl, supabaseSecretKey, {
  auth: {
    persistSession: false,
    autoRefreshToken: false,
  },
});

app.locals.supabase = supabase;
app.locals.supabaseAdmin = supabaseAdmin;
app.locals.supabaseJwksUrl = supabaseJwksUrl;

const dbPath = path.resolve(__dirname, 'database.db');
const db = new sqlite3.Database(dbPath, (err) => {
  if (err) {
    console.error('Unable to open database:', err.message);
    process.exit(1);
  }
});

app.use(express.json());
app.use(cors());

const TELEGRAM_TOKEN = process.env.TELEGRAM_TOKEN;
const TELEGRAM_CHAT_ID = process.env.TELEGRAM_CHAT_ID;

const otpStore = new Map();

function generateOTP() {
  return Math.floor(100000 + Math.random() * 900000).toString();
}

function sendTelegramOTP(phone, code) {
  if (!TELEGRAM_TOKEN || !TELEGRAM_CHAT_ID) {
    return Promise.reject(new Error('TELEGRAM_TOKEN / TELEGRAM_CHAT_ID are not configured'));
  }

  return new Promise((resolve, reject) => {
    const payload = JSON.stringify({
      chat_id: TELEGRAM_CHAT_ID,
      text: `Your OTP is ${code} for phone ${phone}`
    });

    const options = {
      hostname: 'api.telegram.org',
      path: `/bot${TELEGRAM_TOKEN}/sendMessage`,
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Content-Length': Buffer.byteLength(payload)
      }
    };

    const req = https.request(options, (res) => {
      let body = '';
      res.on('data', (chunk) => { body += chunk; });
      res.on('end', () => {
        if (res.statusCode === 200) {
          resolve(true);
        } else {
          reject(new Error(`Telegram API returned ${res.statusCode}: ${body}`));
        }
      });
    });

    req.on('error', (error) => {
      reject(error);
    });

    req.write(payload);
    req.end();
  });
}

function isValidPassword(password) {
  return typeof password === 'string' && password.trim().length >= 4;
}

db.serialize(() => {
  db.run(
    `CREATE TABLE IF NOT EXISTS users (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      phone TEXT UNIQUE NOT NULL,
      password TEXT NOT NULL,
      full_name TEXT,
      object_type TEXT NOT NULL,
      is_shopper INTEGER NOT NULL,
      created_at DATETIME DEFAULT CURRENT_TIMESTAMP
    )`,
    (err) => {
      if (err) {
        console.error('Error creating users table:', err.message);
        process.exit(1);
        return;
      }

      db.all(`PRAGMA table_info(users)`, [], (pragmaErr, columns) => {
        if (pragmaErr) {
          console.error('Error reading users schema:', pragmaErr.message);
          process.exit(1);
          return;
        }

        const hasFullName = columns.some((column) => column.name === 'full_name');
        if (!hasFullName) {
          db.run(`ALTER TABLE users ADD COLUMN full_name TEXT`, (alterErr) => {
            if (alterErr) {
              console.error('Error migrating users table:', alterErr.message);
              process.exit(1);
              return;
            }
            console.log('Database ready');
          });
          return;
        }

        console.log('Database ready');
      });
    }
  );
});

app.post('/register', async (req, res) => {
  const { phone, password, full_name, object_type, is_shopper } = req.body;
  console.log('Incoming Register Data:', { phone, object_type, is_shopper });

  if (!phone || !password || !object_type || typeof is_shopper !== 'boolean') {
    return res.status(400).json({ error: 'phone, password, object_type, and is_shopper are required' });
  }

  if (!isValidPassword(password)) {
    return res.status(400).json({ error: 'Password must be at least 4 characters' });
  }

  try {
    const hashedPassword = await bcrypt.hash(password, 10);

    db.run(
      `INSERT INTO users (phone, password, full_name, object_type, is_shopper) VALUES (?, ?, ?, ?, ?)`,
      [phone, hashedPassword, full_name?.trim() || null, object_type, is_shopper ? 1 : 0],
      function (err) {
        if (err) {
          if (err.message.includes('UNIQUE constraint failed')) {
            return res.status(400).json({ error: 'Phone already registered' });
          }
          return res.status(500).json({ error: err.message });
        }

        console.log("User saved successfully");
        res.status(201).json({ message: 'User registered successfully', userId: this.lastID });
      }
    );
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

app.post('/login', (req, res) => {
  console.log('Login attempt for:', req.body.phone);
  const { phone, password } = req.body;

  if (!phone || !password) {
    return res.status(400).json({ error: 'phone and password are required' });
  }

  db.get(`SELECT * FROM users WHERE phone = ?`, [phone], async (err, row) => {
    if (err) {
      return res.status(500).json({ error: err.message });
    }

    if (!row) {
      return res.status(401).json({ error: 'User not found. Please register first.', code: 'USER_NOT_FOUND' });
    }

    const passwordMatch = await bcrypt.compare(password, row.password);
    if (!passwordMatch) {
      return res.status(401).json({ error: 'Invalid password', code: 'INVALID_PASSWORD' });
    }

    res.json({
      message: 'Login successful',
      user: {
        phone: row.phone,
        full_name: row.full_name,
        is_shopper: row.is_shopper,
        object_type: row.object_type
      }
    });
  });
});

app.post('/verify-otp', (req, res) => {
  const { phone, code } = req.body;

  if (!phone || !code) {
    return res.status(400).json({ error: 'phone and code are required' });
  }

  const entry = otpStore.get(phone);
  if (!entry) {
    return res.status(400).json({ error: 'No OTP found for this phone' });
  }

  if (Date.now() > entry.expiresAt) {
    otpStore.delete(phone);
    return res.status(400).json({ error: 'OTP has expired' });
  }

  if (entry.code !== code) {
    return res.status(400).json({ error: 'OTP does not match' });
  }

  otpStore.delete(phone);
  res.json({ message: 'OTP verified successfully' });
});

app.get('/health', (req, res) => {
  res.json({
    supabaseConfigured: Boolean(supabaseUrl && supabasePublishableKey && supabaseSecretKey),
    supabaseUrl,
    supabaseJwksUrl,
  });
});

const PORT = 3000;
const HOST = '0.0.0.0';
app.listen(PORT, HOST, () => {
  console.log(`Server active on http://${HOST}:${PORT}`);
});
