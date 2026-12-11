const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const crypto = require('node:crypto');
const zlib = require('node:zlib');
const { DatabaseSync } = require('node:sqlite');
const { DEFAULT_SETTINGS, SEED_FOODS, createEmptyDayPlan } = require('./seedData');

const PORT = Number(process.env.PORT || 3456);
const DATA_DIR = process.env.DATA_DIR || path.join(__dirname, 'data');
const PUBLIC_DIR = path.join(__dirname, 'public');
const AUTH_SECRET = process.env.AUTH_SECRET || 'hb-default-secret-change-in-env-2027';
const INIT_USER = process.env.ADMIN_USERNAME || 'admin';
const INIT_PASS = process.env.ADMIN_PASSWORD || 'healthybar2027';

fs.mkdirSync(DATA_DIR, { recursive: true });

const dbPath = path.join(DATA_DIR, 'healthybar.sqlite');
const db = new DatabaseSync(dbPath);

// Initialize SQLite schema
db.exec(`
  PRAGMA journal_mode = WAL;

  CREATE TABLE IF NOT EXISTS kv_store (
    key TEXT PRIMARY KEY,
    value_json TEXT NOT NULL,
    updated_at TEXT NOT NULL
  );

  CREATE TABLE IF NOT EXISTS foods (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    category TEXT NOT NULL,
    base_amount REAL NOT NULL,
    unit TEXT NOT NULL,
    kcal INTEGER NOT NULL,
    protein REAL NOT NULL,
    carb REAL NOT NULL,
    fat REAL NOT NULL,
    is_custom INTEGER NOT NULL DEFAULT 0,
    updated_at TEXT NOT NULL
  );

  CREATE TABLE IF NOT EXISTS daily_plans (
    date TEXT PRIMARY KEY,
    plan_json TEXT NOT NULL,
    updated_at TEXT NOT NULL
  );

  CREATE TABLE IF NOT EXISTS scale_readings (
    id TEXT PRIMARY KEY,
    timestamp TEXT NOT NULL,
    weight_kg REAL NOT NULL,
    impedance_ohm REAL,
    protocol_variant TEXT NOT NULL,
    device_name TEXT NOT NULL,
    hardware_id TEXT NOT NULL,
    raw_hex TEXT NOT NULL,
    updated_at TEXT NOT NULL
  );
`);

function hashPassword(password, salt) {
  return crypto.pbkdf2Sync(String(password), salt, 100000, 32, 'sha256').toString('hex');
}

function getAuthAccount() {
  const row = db.prepare('SELECT value_json FROM kv_store WHERE key = ?').get('auth_account');
  if (row) {
    try {
      return JSON.parse(row.value_json);
    } catch {}
  }
  const salt = crypto.randomBytes(16).toString('hex');
  const initial = {
    username: INIT_USER,
    salt,
    passwordHash: hashPassword(INIT_PASS, salt)
  };
  db.prepare('INSERT OR REPLACE INTO kv_store (key, value_json, updated_at) VALUES (?, ?, ?)').run(
    'auth_account',
    JSON.stringify(initial),
    new Date().toISOString()
  );
  return initial;
}

function updateAuthAccount(newUsername, newPassword) {
  const salt = crypto.randomBytes(16).toString('hex');
  const next = {
    username: String(newUsername).trim(),
    salt,
    passwordHash: hashPassword(newPassword, salt)
  };
  db.prepare('INSERT OR REPLACE INTO kv_store (key, value_json, updated_at) VALUES (?, ?, ?)').run(
    'auth_account',
    JSON.stringify(next),
    new Date().toISOString()
  );
  return next;
}

function createSignedToken(username) {
  const payloadObj = {
    u: username,
    exp: Date.now() + 365 * 24 * 60 * 60 * 1000 // 365 days validity for seamless mobile sync
  };
  const payloadB64 = Buffer.from(JSON.stringify(payloadObj)).toString('base64url');
  const sig = crypto.createHmac('sha256', AUTH_SECRET).update(payloadB64).digest('base64url');
  return `${payloadB64}.${sig}`;
}

function verifySignedToken(token) {
  if (!token || typeof token !== 'string' || !token.includes('.')) return null;
  const [payloadB64, sig] = token.split('.');
  const expectedSig = crypto.createHmac('sha256', AUTH_SECRET).update(payloadB64).digest('base64url');
  const bufA = Buffer.from(sig || '');
  const bufB = Buffer.from(expectedSig);
  if (bufA.length !== bufB.length || !crypto.timingSafeEqual(bufA, bufB)) return null;
  try {
    const parsed = JSON.parse(Buffer.from(payloadB64, 'base64url').toString('utf8'));
    if (!parsed.exp || Date.now() > parsed.exp) return null;
    const acc = getAuthAccount();
    if (parsed.u.toLowerCase() !== acc.username.toLowerCase()) return null;
    return parsed;
  } catch {
    return null;
  }
}

function extractRequestToken(req, parsedUrl) {
  const authHeader = req.headers['authorization'] || '';
  if (authHeader.startsWith('Bearer ')) {
    return authHeader.slice(7).trim();
  }
  return parsedUrl.searchParams.get('token') || '';
}

// Bootstrap initial seed data if empty
function bootstrapIfNeeded() {
  getAuthAccount();
  const now = new Date().toISOString();
  const settingsRow = db.prepare('SELECT value_json FROM kv_store WHERE key = ?').get('settings');
  if (!settingsRow) {
    db.prepare('INSERT INTO kv_store (key, value_json, updated_at) VALUES (?, ?, ?)').run(
      'settings',
      JSON.stringify(DEFAULT_SETTINGS),
      now
    );
  }

  const foodCount = db.prepare('SELECT COUNT(*) AS cnt FROM foods').get().cnt;
  if (foodCount === 0) {
    const ins = db.prepare(`
      INSERT INTO foods (id, name, category, base_amount, unit, kcal, protein, carb, fat, is_custom, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    `);
    for (const f of SEED_FOODS) {
      ins.run(f.id, f.name, f.category, f.baseAmount, f.unit, f.kcal, f.protein, f.carb, f.fat, f.isCustom ? 1 : 0, now);
    }
  }
}

bootstrapIfNeeded();

// Auto-seed user's 61-day Tet menu if daily_plans is completely empty on fresh container boot
try {
  const planCnt = db.prepare('SELECT COUNT(*) AS cnt FROM daily_plans').get().cnt;
  if (planCnt === 0 && fs.existsSync(path.join(__dirname, 'applyUserTetMenu.js'))) {
    require('./applyUserTetMenu.js');
  }
} catch (e) {
  console.error('Optional Tet seed skipped:', e.message);
}

// Helpers
function getLanIPv4List() {
  const nets = os.networkInterfaces();
  const results = [];
  for (const name of Object.keys(nets)) {
    for (const net of nets[name] || []) {
      if (net.family === 'IPv4' && !net.internal && !net.address.startsWith('169.254.')) {
        results.push({ interface: name, address: net.address });
      }
    }
  }
  return results;
}

function getSettings() {
  const row = db.prepare('SELECT value_json FROM kv_store WHERE key = ?').get('settings');
  if (!row) return { ...DEFAULT_SETTINGS };
  try {
    return { ...DEFAULT_SETTINGS, ...JSON.parse(row.value_json) };
  } catch {
    return { ...DEFAULT_SETTINGS };
  }
}

function saveSettings(nextSettings) {
  const merged = { ...getSettings(), ...nextSettings };
  db.prepare(`
    INSERT INTO kv_store (key, value_json, updated_at)
    VALUES ('settings', ?, ?)
    ON CONFLICT(key) DO UPDATE SET value_json = excluded.value_json, updated_at = excluded.updated_at
  `).run(JSON.stringify(merged), new Date().toISOString());
  return merged;
}

function getAllFoods() {
  const rows = db.prepare('SELECT * FROM foods ORDER BY is_custom DESC, name ASC').all();
  return rows.map((r) => ({
    id: r.id,
    name: r.name,
    category: r.category,
    baseAmount: r.base_amount,
    unit: r.unit,
    kcal: r.kcal,
    protein: r.protein,
    carb: r.carb,
    fat: r.fat,
    isCustom: Boolean(r.is_custom)
  }));
}

function getDayPlan(dateStr) {
  const row = db.prepare('SELECT plan_json FROM daily_plans WHERE date = ?').get(dateStr);
  if (!row) return createEmptyDayPlan(dateStr);
  try {
    const parsed = JSON.parse(row.plan_json);
    parsed.date = dateStr;
    return parsed;
  } catch {
    return createEmptyDayPlan(dateStr);
  }
}

function saveDayPlan(dateStr, planObj) {
  const normalized = {
    ...createEmptyDayPlan(dateStr),
    ...planObj,
    date: dateStr
  };
  db.prepare(`
    INSERT INTO daily_plans (date, plan_json, updated_at)
    VALUES (?, ?, ?)
    ON CONFLICT(date) DO UPDATE SET plan_json = excluded.plan_json, updated_at = excluded.updated_at
  `).run(dateStr, JSON.stringify(normalized), new Date().toISOString());
  return normalized;
}

function getDaysRange(fromDate, toDate) {
  let rows;
  if (fromDate && toDate) {
    rows = db.prepare('SELECT date, plan_json FROM daily_plans WHERE date >= ? AND date <= ? ORDER BY date ASC').all(fromDate, toDate);
  } else {
    rows = db.prepare('SELECT date, plan_json FROM daily_plans ORDER BY date ASC').all();
  }
  const map = {};
  for (const r of rows) {
    try {
      map[r.date] = JSON.parse(r.plan_json);
    } catch {}
  }
  return map;
}

function getAllReadings(limit = 365) {
  const rows = db.prepare('SELECT * FROM scale_readings ORDER BY timestamp DESC LIMIT ?').all(limit);
  return rows.map((r) => ({
    id: r.id,
    timestamp: r.timestamp,
    weightKg: r.weight_kg,
    impedanceOhm: r.impedance_ohm,
    protocolVariant: r.protocol_variant,
    deviceName: r.device_name,
    hardwareId: r.hardware_id,
    rawHex: r.raw_hex
  }));
}

function upsertReading(item) {
  const id = item.id || crypto.randomUUID();
  const ts = item.timestamp || new Date().toISOString();
  const weightKg = Number(item.weightKg);
  if (!Number.isFinite(weightKg) || weightKg < 2 || weightKg > 300) {
    throw new Error('Invalid weightKg');
  }
  const imp = item.impedanceOhm != null && Number(item.impedanceOhm) > 0 ? Number(item.impedanceOhm) : null;
  db.prepare(`
    INSERT INTO scale_readings (id, timestamp, weight_kg, impedance_ohm, protocol_variant, device_name, hardware_id, raw_hex, updated_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(id) DO UPDATE SET
      timestamp = excluded.timestamp,
      weight_kg = excluded.weight_kg,
      impedance_ohm = excluded.impedance_ohm,
      protocol_variant = excluded.protocol_variant,
      device_name = excluded.device_name,
      hardware_id = excluded.hardware_id,
      raw_hex = excluded.raw_hex,
      updated_at = excluded.updated_at
  `).run(
    id,
    ts,
    Math.round(weightKg * 100) / 100,
    imp,
    item.protocolVariant || 'Nhập thủ công',
    item.deviceName || 'HealthyBar',
    item.hardwareId || 'SERVER',
    item.rawHex || '',
    new Date().toISOString()
  );
}

function cloneDayWithFreshIds(sourcePlan, targetDate, existingTargetPlan, copyMeals, copyWorkout) {
  const result = JSON.parse(JSON.stringify(existingTargetPlan));
  result.date = targetDate;

  if (copyMeals) {
    result.meals = (sourcePlan.meals || []).map((slot) => ({
      ...slot,
      items: (slot.items || []).map((item) => ({
        ...item,
        id: crypto.randomUUID(),
        done: false
      }))
    }));
    result.prepDone = false;
  }

  if (copyWorkout && sourcePlan.workout) {
    result.workout = {
      ...sourcePlan.workout,
      tasks: (sourcePlan.workout.tasks || []).map((t) => ({
        ...t,
        id: crypto.randomUUID(),
        done: false
      }))
    };
  }
  return result;
}

function readBodyJson(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    req.on('data', (chunk) => chunks.push(chunk));
    req.on('end', () => {
      if (chunks.length === 0) return resolve({});
      try {
        resolve(JSON.parse(Buffer.concat(chunks).toString('utf8')));
      } catch (err) {
        reject(err);
      }
    });
    req.on('error', reject);
  });
}

function computeMobileOtaVersion() {
  const mobileDir = path.join(PUBLIC_DIR, 'mobile');
  if (!fs.existsSync(mobileDir)) return '4.0.0-init';
  const hash = crypto.createHash('sha256');
  const files = fs.readdirSync(mobileDir).sort();
  for (const f of files) {
    const fp = path.join(mobileDir, f);
    if (fs.statSync(fp).isFile()) {
      hash.update(f);
      hash.update(fs.readFileSync(fp));
    }
  }
  return hash.digest('hex').slice(0, 12);
}

function sendJson(res, statusCode, payload) {
  const rawBuf = Buffer.from(JSON.stringify(payload), 'utf8');
  const headers = {
    'Content-Type': 'application/json; charset=utf-8',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, POST, PUT, PATCH, DELETE, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization'
  };
  if (rawBuf.length > 1024 && res._acceptGzip) {
    const gz = zlib.gzipSync(rawBuf);
    headers['Content-Encoding'] = 'gzip';
    res.writeHead(statusCode, headers);
    return res.end(gz);
  }
  res.writeHead(statusCode, headers);
  res.end(rawBuf);
}

const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.png': 'image/png',
  '.svg': 'image/svg+xml'
};

const server = http.createServer(async (req, res) => {
  res._acceptGzip = String(req.headers['accept-encoding'] || '').includes('gzip');
  if (req.method === 'OPTIONS') {
    res.writeHead(204, {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'GET, POST, PUT, PATCH, DELETE, OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type, Authorization'
    });
    return res.end();
  }

  const parsedUrl = new URL(req.url, `http://${req.headers.host || 'localhost'}`);
  const pathname = parsedUrl.pathname;

  try {
    // Public Health & OTA Version Endpoints
    if (req.method === 'GET' && (pathname === '/api/health' || pathname === '/api/ota-version')) {
      return sendJson(res, 200, {
        ok: true,
        version: '4.0.0',
        otaBuild: computeMobileOtaVersion(),
        authRequired: true,
        serverTime: new Date().toISOString()
      });
    }

    // Public Login Endpoint
    if (req.method === 'POST' && pathname === '/api/auth/login') {
      const body = await readBodyJson(req);
      const username = String(body.username || '').trim();
      const password = String(body.password || '');
      const acc = getAuthAccount();
      const computed = hashPassword(password, acc.salt);

      const userMatch = username.toLowerCase() === acc.username.toLowerCase();
      const passMatch = crypto.timingSafeEqual(Buffer.from(computed), Buffer.from(acc.passwordHash));

      if (!userMatch || !passMatch) {
        return sendJson(res, 401, { ok: false, error: 'Sai tài khoản hoặc mật khẩu' });
      }
      const token = createSignedToken(acc.username);
      return sendJson(res, 200, { ok: true, username: acc.username, token });
    }

    // Protect all /api/* routes below with Bearer Token Authentication
    if (pathname.startsWith('/api/')) {
      const token = extractRequestToken(req, parsedUrl);
      const verified = verifySignedToken(token);
      if (!verified) {
        return sendJson(res, 401, { ok: false, error: 'Unauthorized — vui lòng đăng nhập' });
      }

      // Change Username / Password endpoint
      if (req.method === 'POST' && pathname === '/api/auth/change-password') {
        const body = await readBodyJson(req);
        const nextUser = String(body.newUsername || verified.u).trim();
        const nextPass = String(body.newPassword || '');
        if (nextPass.length < 4) {
          return sendJson(res, 400, { ok: false, error: 'Mật khẩu mới cần ít nhất 4 ký tự' });
        }
        const updated = updateAuthAccount(nextUser, nextPass);
        const newToken = createSignedToken(updated.username);
        return sendJson(res, 200, { ok: true, username: updated.username, token: newToken });
      }

      if (req.method === 'GET' && pathname === '/api/state') {
        const from = parsedUrl.searchParams.get('from');
        const to = parsedUrl.searchParams.get('to');
        return sendJson(res, 200, {
          username: verified.u,
          settings: getSettings(),
          foods: getAllFoods(),
          days: getDaysRange(from, to),
          readings: getAllReadings(),
          lanInterfaces: getLanIPv4List(),
          port: PORT
        });
      }

      if (req.method === 'PUT' && pathname === '/api/settings') {
        const body = await readBodyJson(req);
        const updated = saveSettings(body);
        return sendJson(res, 200, { ok: true, settings: updated });
      }

      if (req.method === 'POST' && pathname === '/api/foods') {
        const f = await readBodyJson(req);
        const id = f.id || `custom-${crypto.randomUUID()}`;
        db.prepare(`
          INSERT INTO foods (id, name, category, base_amount, unit, kcal, protein, carb, fat, is_custom, updated_at)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
          ON CONFLICT(id) DO UPDATE SET
            name = excluded.name,
            category = excluded.category,
            base_amount = excluded.base_amount,
            unit = excluded.unit,
            kcal = excluded.kcal,
            protein = excluded.protein,
            carb = excluded.carb,
            fat = excluded.fat,
            updated_at = excluded.updated_at
        `).run(
          id,
          String(f.name || 'Món mới').trim(),
          f.category || 'protein',
          Number(f.baseAmount || 100),
          String(f.unit || 'g'),
          Math.round(Number(f.kcal || 0)),
          Number(f.protein || 0),
          Number(f.carb || 0),
          Number(f.fat || 0),
          f.isCustom === false ? 0 : 1,
          new Date().toISOString()
        );
        return sendJson(res, 200, { ok: true, foods: getAllFoods() });
      }

      if (req.method === 'DELETE' && pathname.startsWith('/api/foods/')) {
        const id = decodeURIComponent(pathname.replace('/api/foods/', ''));
        db.prepare('DELETE FROM foods WHERE id = ?').run(id);
        return sendJson(res, 200, { ok: true, foods: getAllFoods() });
      }

      if (req.method === 'POST' && pathname === '/api/days/copy') {
        const body = await readBodyJson(req);
        const sourcePlan = getDayPlan(body.sourceDate);
        const copyMeals = body.copyMeals !== false;
        const copyWorkout = body.copyWorkout !== false;
        const targetDates = Array.isArray(body.targetDates) ? body.targetDates : [];

        const updatedDays = {};
        for (const td of targetDates) {
          if (!/^\d{4}-\d{2}-\d{2}$/.test(td) || td === body.sourceDate) continue;
          const existing = getDayPlan(td);
          const cloned = cloneDayWithFreshIds(sourcePlan, td, existing, copyMeals, copyWorkout);
          updatedDays[td] = saveDayPlan(td, cloned);
        }
        return sendJson(res, 200, { ok: true, updatedCount: Object.keys(updatedDays).length, updatedDays });
      }

      const dayQuickMatch = pathname.match(/^\/api\/days\/(\d{4}-\d{2}-\d{2})\/quick$/);
      if (dayQuickMatch && req.method === 'PATCH') {
        const dateStr = dayQuickMatch[1];
        const body = await readBodyJson(req);
        const plan = getDayPlan(dateStr);

        if (body.action === 'toggleMealItem') {
          for (const slot of plan.meals || []) {
            for (const item of slot.items || []) {
              if (item.id === body.itemId) {
                item.done = typeof body.done === 'boolean' ? body.done : !item.done;
              }
            }
          }
        } else if (body.action === 'toggleMealSlot') {
          const slot = (plan.meals || []).find((s) => s.slotType === body.slotType);
          if (slot && slot.items.length > 0) {
            const allDone = slot.items.every((i) => i.done);
            const nextDone = typeof body.done === 'boolean' ? body.done : !allDone;
            for (const item of slot.items) item.done = nextDone;
          }
        } else if (body.action === 'toggleWorkoutTask') {
          for (const t of plan.workout?.tasks || []) {
            if (t.id === body.taskId) {
              t.done = typeof body.done === 'boolean' ? body.done : !t.done;
            }
          }
        } else if (body.action === 'setPrepDone') {
          plan.prepDone = Boolean(body.prepDone);
        } else if (body.action === 'setWaterMl') {
          plan.waterMl = Math.max(0, Math.min(8000, Number(body.waterMl || 0)));
        }

        const saved = saveDayPlan(dateStr, plan);
        return sendJson(res, 200, { ok: true, day: saved });
      }

      const dayMatch = pathname.match(/^\/api\/days\/(\d{4}-\d{2}-\d{2})$/);
      if (dayMatch) {
        const dateStr = dayMatch[1];
        if (req.method === 'GET') {
          return sendJson(res, 200, { day: getDayPlan(dateStr) });
        }
        if (req.method === 'PUT') {
          const body = await readBodyJson(req);
          const saved = saveDayPlan(dateStr, body);
          return sendJson(res, 200, { ok: true, day: saved });
        }
      }

      if (req.method === 'POST' && pathname === '/api/readings') {
        const body = await readBodyJson(req);
        if (Array.isArray(body.items)) {
          for (const it of body.items) upsertReading(it);
        } else {
          upsertReading(body);
        }
        return sendJson(res, 200, { ok: true, readings: getAllReadings() });
      }

      if (req.method === 'DELETE' && pathname.startsWith('/api/readings/')) {
        const id = decodeURIComponent(pathname.replace('/api/readings/', ''));
        db.prepare('DELETE FROM scale_readings WHERE id = ?').run(id);
        return sendJson(res, 200, { ok: true, readings: getAllReadings() });
      }

      return sendJson(res, 404, { ok: false, error: 'API route not found' });
    }

    // Static Web Admin, Mobile OTA App & Simulator Files
    let relPath = pathname;
    if (relPath === '/') relPath = '/index.html';
    if (relPath === '/mobile' || relPath === '/mobile/') relPath = '/mobile/index.html';
    let filePath = path.join(PUBLIC_DIR, relPath);
    if (!filePath.startsWith(PUBLIC_DIR)) {
      res.writeHead(403);
      return res.end('Forbidden');
    }
    if (fs.existsSync(filePath) && fs.statSync(filePath).isFile()) {
      const ext = path.extname(filePath).toLowerCase();
      res.writeHead(200, {
        'Content-Type': MIME_TYPES[ext] || 'application/octet-stream',
        'Cache-Control': 'no-cache'
      });
      return fs.createReadStream(filePath).pipe(res);
    }

    res.writeHead(404);
    res.end('Not found');
  } catch (err) {
    console.error('[Server Error]', err);
    sendJson(res, 500, { ok: false, error: err.message || 'Internal Server Error' });
  }
});

server.listen(PORT, '0.0.0.0', () => {
  console.log(`[HealthyBar Server v4.0 OTA] Listening on 0.0.0.0:${PORT} | OTA Build: ${computeMobileOtaVersion()} | DB: ${dbPath}`);
});
