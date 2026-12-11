/* HealthyBar v4.0 — Mobile OTA App + Offline Cache/Outbox + Native Swift Bridge */
(() => {
  'use strict';

  // ==================== CONSTANTS & STORAGE KEYS ====================
  const LS_SERVER_URL = 'hb_server_url_v4';
  const LS_TOKEN = 'hb_auth_token_v4';
  const LS_SAVED_USER = 'hb_saved_user_v4';
  const LS_SAVED_PASS = 'hb_saved_pass_v4';
  const LS_STATE_CACHE = 'hb_cached_state_v4';
  const LS_OUTBOX = 'hb_outbox_v4';
  const LS_GROCERY = 'hb_grocery_checked_v4';
  const LS_WEB_ALARMS = 'hb_web_alarms_v4';

  const DEFAULT_CLOUD_URL = 'https://healthybar.i4t.pro.vn';

  const SLOT_META = {
    breakfast: { title: '🌅 Bữa Sáng', sub: 'Mang đi làm / Ăn trước 7:30', defaultHour: 7, defaultMin: 15, carry: true },
    lunch: { title: '🍱 Bữa Trưa', sub: 'Hộp cơm trưa văn phòng (12:00)', defaultHour: 12, defaultMin: 0, carry: true },
    snack: { title: '🍎 Bữa Phụ Chiều', sub: 'Ăn nhẹ tại công ty (16:00)', defaultHour: 16, defaultMin: 0, carry: false },
    dinner: { title: '🌙 Bữa Tối', sub: 'Sau 18:00 tan làm về nhà', defaultHour: 19, defaultMin: 0, carry: false }
  };

  const WEEKDAYS_ORDER = [
    { id: 2, short: 'T2' },
    { id: 3, short: 'T3' },
    { id: 4, short: 'T4' },
    { id: 5, short: 'T5' },
    { id: 6, short: 'T6' },
    { id: 7, short: 'T7' },
    { id: 1, short: 'CN' }
  ];

  const PORTION_GUIDE = [
    ['Cơm gạo lứt chín (160–180g)', '3/4 bát đầy (lộ 1,5–2cm thành bát). Cắm 1 cốc gạo khô (~150g) đủ 2 bữa Tối + Trưa mai.'],
    ['Cơm trắng chín (150–160g)', '3/4 bát hơi vơi (có thể nấu trộn 50% gạo lứt + 50% gạo trắng cho dẻo).'],
    ['Bánh mì gạo lứt (2 lát)', 'Bảo quản ngăn đông, sáng bỏ nồi chiên 2–3 phút là nóng giòn.'],
    ['Khoai lang chín (160–180g)', '2/3 củ vừa (bằng nắm tay người lớn) hoặc 1 củ nhỏ.'],
    ['Yến mạch cán dẹt (55–60g)', '5 – 6 thìa canh inox đầy hoặc 1/2 bát ăn cơm.'],
    ['Đậu phụ trắng (110–130g)', '1 bìa vừa ngoài chợ hoặc 1/2 hộp đậu vỉ 300g siêu thị.'],
    ['Rau nấu chín (150–200g)', '1 bát con đầy (rau ít calo có thể ăn thêm thoải mái nếu đói).'],
    ['Rau ăn tươi (100–150g)', '1 quả dưa chuột vừa hoặc 6 – 8 quả cà chua bi.']
  ];

  const GROCERY_GROUPS = [
    {
      id: 'meat',
      heading: '🥩 Thịt & Trứng (~400k – 465k)',
      items: [
        { id: 'g1', title: 'Ức gà phi lê: 1,4 kg (~110–125k)', sub: 'Nhờ chia sẵn 3 túi: 400g xay chả, 600g thái miếng xào sả ớt (3 bữa), 360g thái lát áp chảo (2 bữa)' },
        { id: 'g2', title: 'Thịt đùi gà lọc xương bỏ da: 600g (~55–70k)', sub: 'Hoặc mua 900g–1kg đùi góc tư tự lọc (nướng nồi chiên 3 bữa)' },
        { id: 'g3', title: 'Thịt heo thăn / nạc vai ít mỡ: 400g (~55–65k)', sub: 'Chia 360g thái lát áp chảo (2 bữa) + 40g băm nấu canh bí đỏ' },
        { id: 'g4', title: 'Thịt bò thăn: 350g (~95–110k)', sub: 'Dùng 2 bữa xào đậu cô ve (Tối Thứ 6 & Trưa Thứ 7)' },
        { id: 'g5', title: 'Trứng gà: 3 chục / 30 quả (~85–95k)', sub: 'Thực đơn dùng 27 quả/tuần, dư 3 quả dự phòng' }
      ]
    },
    {
      id: 'dairy',
      heading: '🥛 Đậu phụ & Sữa (~120k – 138k)',
      items: [
        { id: 'g6', title: 'Đậu phụ trắng: 6 bìa vừa (~24–30k)', sub: 'Hoặc mua 3 hộp đậu đóng vỉ 300g siêu thị để ngăn mát cả tuần' },
        { id: 'g7', title: 'Sữa chua không đường: 3 lốc / 12 hộp (~75–80k)', sub: 'Dùng 10 hộp, dư 2 hộp dự phòng' },
        { id: 'g8', title: 'Sữa đậu nành không đường 200ml: 4–6 hộp (~20–28k)', sub: 'Dùng 4 hộp cho bữa sáng & phụ chiều' }
      ]
    },
    {
      id: 'carb',
      heading: '🌾 Tinh bột (~117k – 140k)',
      items: [
        { id: 'g9', title: 'Gạo lứt (đỏ / tím than): 1 kg (~32–38k)', sub: 'Dùng nối sang tuần sau; trộn 50/50 gạo trắng có sẵn ở nhà' },
        { id: 'g10', title: 'Bánh mì gạo lứt gối cắt lát: 1 túi (~35–45k)', sub: 'Dùng 4 lát/tuần (Sáng T4 & CN), phần dư bọc kín cất ngăn đông' },
        { id: 'g11', title: 'Khoai lang: 1 kg / 3–4 củ vừa (~20–25k)', sub: 'Đủ cho 5 bữa sáng và tối' },
        { id: 'g12', title: 'Yến mạch cán dẹt: 1 túi 500g (~50k/túi)', sub: 'Dùng 180g/tuần cho 3 bữa sáng ngâm qua đêm' }
      ]
    },
    {
      id: 'veg',
      heading: '🥦 Rau củ, Trái cây & Gia vị (~135k – 175k)',
      items: [
        { id: 'g13', title: 'Đậu cô ve: 1,4 – 1,5 kg (~35–42k)', sub: 'Luộc và xào thịt bò' },
        { id: 'g14', title: 'Dưa chuột: 7–8 quả (~1,2 kg) + Cà chua bi: 300g', sub: 'Ăn tươi mang hộp đi làm cực nhanh' },
        { id: 'g15', title: 'Bí đỏ (hoặc bí đao): 1 miếng ~400g', sub: 'Luộc & nấu canh thịt băm' },
        { id: 'g16', title: '50g nấm hương khô + 1 mớ ngải cứu + 1 nải chuối 8–10 quả', sub: 'Làm chả ức gà, trứng hấp ngải cứu & bữa phụ' },
        { id: 'g17', title: 'Gia vị: Sả, ớt, tỏi, hành, gừng, mắm, tiêu, tương ớt, dầu ô liu xịt', sub: 'Lưu ý: Cắt hoàn toàn đường!' }
      ]
    }
  ];

  // ==================== NATIVE SWIFT BRIDGE ====================
  function isNativeIos() {
    return Boolean(
      window.__HEALTHYBAR_IOS_NATIVE__ ||
      (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.healthyBar)
    );
  }

  function postNative(action, payload = {}) {
    try {
      if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.healthyBar) {
        window.webkit.messageHandlers.healthyBar.postMessage({ action, payload });
        return true;
      }
    } catch (e) {
      console.warn('[NativeBridge] postMessage failed:', e);
    }
    return false;
  }

  function haptic(style = 'light') {
    postNative('haptic', { style });
  }

  // Expose photo capture helper for future OTA features (e.g. AI Food Calorie Scanner)
  window.HealthyBarCamera = {
    capture(source = 'camera') {
      return new Promise((resolve, reject) => {
        if (!isNativeIos()) {
          const inp = document.createElement('input');
          inp.type = 'file';
          inp.accept = 'image/*';
          if (source === 'camera') inp.capture = 'environment';
          inp.onchange = () => {
            const f = inp.files && inp.files[0];
            if (!f) return reject(new Error('Cancelled'));
            const reader = new FileReader();
            reader.onload = () => resolve({ dataUrl: reader.result });
            reader.onerror = reject;
            reader.readAsDataURL(f);
          };
          inp.click();
          return;
        }
        window.__hbPhotoCallback = (res) => {
          window.__hbPhotoCallback = null;
          if (res && res.dataUrl) resolve(res);
          else reject(new Error((res && res.error) || 'Cancelled'));
        };
        postNative('capturePhoto', { source });
      });
    }
  };

  // ==================== RUNTIME STATE ====================
  const nativeBoot = window.__HB_NATIVE_BOOT__ || {};
  const defaultOrigin =
    window.location.protocol === 'http:' || window.location.protocol === 'https:'
      ? window.location.origin
      : DEFAULT_CLOUD_URL;

  let serverBaseUrl = cleanUrl(
    localStorage.getItem(LS_SERVER_URL) || nativeBoot.serverBaseURL || defaultOrigin
  );
  let authToken =
    localStorage.getItem(LS_TOKEN) ||
    localStorage.getItem('hb_token') ||
    nativeBoot.authToken ||
    '';
  let savedUsername =
    localStorage.getItem(LS_SAVED_USER) ||
    localStorage.getItem('hb_user') ||
    nativeBoot.username ||
    'admin';
  let savedPassword = localStorage.getItem(LS_SAVED_PASS) || nativeBoot.password || '';

  if (authToken) localStorage.setItem(LS_TOKEN, authToken);
  if (savedUsername) localStorage.setItem(LS_SAVED_USER, savedUsername);

  const now = new Date();
  let state = loadCachedState();
  let outbox = loadJson(LS_OUTBOX, []);
  let isServerOnline = false;
  let isSyncing = false;
  let lastSyncTimeText = state.lastSyncedAt || '';
  let bootOtaBuild = null;
  let latestOtaBuild = null;

  // UI view state
  let activeTab = 'home';
  let activePlanSubTab = 'diet';
  let chartMode = 'kg'; // 'kg' | 'bmi'
  let chartYear = now.getFullYear();
  let chartMonth = now.getMonth(); // 0-11
  let selectedPlanDate = toDateKey(now);
  let pickerTargetSlot = 'breakfast';
  let editingAlarmWeekdays = [2, 3, 4, 5, 6, 7];

  // BLE & Native Alarm state
  let bleState = {
    statusMessage: isNativeIos()
      ? 'Đang kết nối chip Bluetooth iPhone...'
      : 'Chế độ trình duyệt — dùng nút Mô phỏng cân thử',
    isScanning: false,
    liveWeightKg: 0,
    liveImpedanceOhm: null,
    isWeightLocked: false,
    activeRawHex: '',
    boundDisplayName: '',
    boundHardwareMac: '',
    boundPeripheralUUID: '',
    showAllBleDevices: false,
    devices: [],
    packetLogs: [],
    latestReading: null
  };

  let nativeAlarmState = {
    alarms: loadJson(LS_WEB_ALARMS, [
      {
        id: uuid(),
        hour: 6,
        minute: 15,
        label: 'Dậy cân sáng & Đi làm',
        repeatWeekdays: [2, 3, 4, 5, 6, 7],
        isEnabled: false,
        soundId: null,
        snoozeEnabled: true
      }
    ]),
    customSounds: [],
    isRecordingVoice: false,
    recordingSeconds: 0,
    previewingSoundId: null
  };

  // ==================== HELPERS ====================
  function $(id) {
    return document.getElementById(id);
  }

  function uuid() {
    if (window.crypto && crypto.randomUUID) return crypto.randomUUID();
    return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, (c) => {
      const r = (Math.random() * 16) | 0;
      const v = c === 'x' ? r : (r & 0x3) | 0x8;
      return v.toString(16);
    });
  }

  function cleanUrl(u) {
    let s = String(u || '').trim().replace(/\/+$/, '');
    if (!s) return DEFAULT_CLOUD_URL;
    if (!/^https?:\/\//i.test(s)) s = 'https://' + s;
    return s;
  }

  function loadJson(key, fallback) {
    try {
      const raw = localStorage.getItem(key);
      return raw ? JSON.parse(raw) : fallback;
    } catch {
      return fallback;
    }
  }

  function saveJson(key, val) {
    try {
      localStorage.setItem(key, JSON.stringify(val));
    } catch (e) {
      console.warn('localStorage write error:', e);
    }
  }

  function loadCachedState() {
    const def = {
      settings: {
        isMale: true,
        age: 25,
        heightCm: 178,
        targetWeightKg: 73.0,
        phaseTitle: 'GĐ1: ~1,900 kcal | GĐ2: Bỏ chuối 16h',
        dailyKcal: 1900,
        proteinGrams: 145,
        carbGrams: 185,
        fatGrams: 58,
        waterGoalMl: 2800,
        leaveWorkRemindEnabled: true,
        leaveWorkHour: 17,
        leaveWorkMinute: 50,
        eveningPrepRemindEnabled: true,
        eveningPrepHour: 20,
        eveningPrepMinute: 30,
        officeWaterRemindEnabled: true
      },
      foods: [],
      days: {},
      readings: [],
      lastSyncedAt: ''
    };
    const cached = loadJson(LS_STATE_CACHE, null);
    if (!cached || typeof cached !== 'object') return def;
    return {
      settings: { ...def.settings, ...(cached.settings || {}) },
      foods: Array.isArray(cached.foods) ? cached.foods : [],
      days: cached.days && typeof cached.days === 'object' ? cached.days : {},
      readings: Array.isArray(cached.readings) ? cached.readings : [],
      lastSyncedAt: cached.lastSyncedAt || ''
    };
  }

  function persistStateCache() {
    saveJson(LS_STATE_CACHE, state);
  }

  function persistOutbox() {
    saveJson(LS_OUTBOX, outbox);
    renderSyncBar();
  }

  function toDateKey(d) {
    const y = d.getFullYear();
    const m = String(d.getMonth() + 1).padStart(2, '0');
    const day = String(d.getDate()).padStart(2, '0');
    return `${y}-${m}-${day}`;
  }

  function parseDateKey(key) {
    const [y, m, d] = String(key).split('-').map(Number);
    return new Date(y, (m || 1) - 1, d || 1);
  }

  function formatVnFullDate(dateObj) {
    const names = ['Chủ Nhật', 'Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy'];
    const dd = String(dateObj.getDate()).padStart(2, '0');
    const mm = String(dateObj.getMonth() + 1).padStart(2, '0');
    return `${names[dateObj.getDay()]}, ${dd}/${mm}/${dateObj.getFullYear()}`;
  }

  function formatShortDow(dateObj) {
    const names = ['CN', 'T2', 'T3', 'T4', 'T5', 'T6', 'T7'];
    return names[dateObj.getDay()];
  }

  function pad2(n) {
    return String(Number(n) || 0).padStart(2, '0');
  }

  function esc(str) {
    return String(str ?? '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  let toastTimer = null;
  function showToast(msg) {
    const el = $('mobileToast');
    if (!el) return;
    el.textContent = msg;
    el.classList.remove('hidden');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => el.classList.add('hidden'), 2600);
  }

  function createEmptyDay(dateKey) {
    return {
      date: dateKey,
      prepDone: false,
      waterMl: 0,
      meals: [
        { slotType: 'breakfast', hour: 7, minute: 15, notifyEnabled: true, note: '', items: [] },
        { slotType: 'lunch', hour: 12, minute: 0, notifyEnabled: true, note: '', items: [] },
        { slotType: 'snack', hour: 16, minute: 0, notifyEnabled: true, note: '', items: [] },
        { slotType: 'dinner', hour: 19, minute: 0, notifyEnabled: true, note: '', items: [] }
      ],
      workout: {
        focusTitle: '',
        isRestDay: false,
        remindHour: 18,
        remindMinute: 30,
        remindEnabled: true,
        tasks: []
      }
    };
  }

  function getDayPlan(dateKey) {
    if (!state.days[dateKey]) {
      return createEmptyDay(dateKey);
    }
    const existing = state.days[dateKey];
    return {
      ...createEmptyDay(dateKey),
      ...existing,
      date: dateKey,
      workout: {
        ...createEmptyDay(dateKey).workout,
        ...(existing.workout || {}),
        tasks: Array.isArray(existing.workout?.tasks) ? existing.workout.tasks : []
      }
    };
  }

  function itemMacros(item) {
    const base = Number(item.baseAmount) > 0 ? Number(item.baseAmount) : 1;
    const ratio = Number(item.amount || 0) / base;
    return {
      kcal: Math.round(Number(item.kcalPerBase || 0) * ratio),
      protein: Math.round(Number(item.proteinPerBase || 0) * ratio * 10) / 10,
      carb: Math.round(Number(item.carbPerBase || 0) * ratio * 10) / 10,
      fat: Math.round(Number(item.fatPerBase || 0) * ratio * 10) / 10
    };
  }

  function formatAmount(amount, unit) {
    const num = Number(amount || 0);
    const numTxt = Number.isInteger(num) ? String(num) : String(Math.round(num * 100) / 100);
    const sep = unit === 'g' || unit === 'ml' ? '' : ' ';
    return `${numTxt}${sep}${unit || ''}`;
  }

  function computeBiaMetrics(weightKg, impedanceOhm) {
    const hCm = Number(state.settings.heightCm) || 178;
    const hM = hCm / 100;
    const age = Number(state.settings.age) || 25;
    const isMale = state.settings.isMale !== false;
    const bmi = weightKg / (hM * hM);

    let fatPct;
    if (impedanceOhm && impedanceOhm > 100) {
      const lbm = isMale
        ? 13.8 + 0.34 * ((hCm * hCm) / impedanceOhm) + 0.33 * weightKg - 0.14 * age
        : 9.2 + 0.31 * ((hCm * hCm) / impedanceOhm) + 0.29 * weightKg - 0.11 * age;
      const clampedLbm = Math.max(weightKg * 0.48, Math.min(weightKg * 0.94, lbm));
      fatPct = ((weightKg - clampedLbm) / weightKg) * 100;
    } else {
      fatPct = 1.2 * bmi + 0.23 * age - (isMale ? 16.2 : 5.4);
    }
    fatPct = Math.max(5.0, Math.min(50.0, fatPct));
    const lbmKg = weightKg * (1 - fatPct / 100);
    const waterPct = Math.max(38, Math.min(72, (100 - fatPct) * 0.725));
    const boneKg = Math.max(1.8, Math.min(4.5, lbmKg * 0.048));
    const muscleKg = Math.max(20, lbmKg - boneKg);
    const musclePct = (muscleKg / weightKg) * 100;
    const visceral = Math.max(1, Math.min(25, Math.round((bmi - 18) * 0.85 + fatPct * 0.22)));
    const bmr = Math.round(10 * weightKg + 6.25 * hCm - 5 * age + (isMale ? 5 : -161));
    const proteinPct = Math.max(11, Math.min(24, waterPct * 0.28));
    const bodyAge = Math.max(18, Math.round(age + (fatPct - (isMale ? 16.5 : 24)) * 0.45));
    const score = Math.max(45, Math.min(99, Math.round(92 - Math.abs(bmi - 22) * 2.2 - Math.max(0, fatPct - (isMale ? 17 : 25)) * 1.1)));

    return {
      bmi: bmi.toFixed(1),
      fatPct: fatPct.toFixed(1) + '%',
      muscleKg: muscleKg.toFixed(1) + ' kg',
      musclePct: musclePct.toFixed(1) + '%',
      waterPct: waterPct.toFixed(1) + '%',
      boneKg: boneKg.toFixed(2) + ' kg',
      visceral: String(visceral),
      bmr: `${bmr} kcal`,
      proteinPct: proteinPct.toFixed(1) + '%',
      lbmKg: lbmKg.toFixed(1) + ' kg',
      bodyAge: `${bodyAge} tuổi`,
      score: `${score}/100`
    };
  }

  // ==================== NETWORK, SILENT AUTO-RELOGIN & OUTBOX ====================
  async function fetchWithTimeout(url, options = {}, timeoutMs = 8500) {
    const ctrl = new AbortController();
    const timer = setTimeout(() => ctrl.abort(), timeoutMs);
    try {
      const headers = { ...(options.headers || {}) };
      if (authToken && !headers['Authorization']) {
        headers['Authorization'] = `Bearer ${authToken}`;
      }
      return await fetch(url, { ...options, headers, signal: ctrl.signal });
    } finally {
      clearTimeout(timer);
    }
  }

  async function trySilentAutoLogin() {
    if (!savedUsername || !savedPassword) return false;
    try {
      const res = await fetchWithTimeout(
        `${serverBaseUrl}/api/auth/login`,
        {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ username: savedUsername, password: savedPassword })
        },
        8000
      );
      if (!res.ok) return false;
      const data = await res.json();
      if (data && data.token) {
        authToken = data.token;
        if (data.username) savedUsername = data.username;
        localStorage.setItem(LS_TOKEN, authToken);
        localStorage.setItem(LS_SAVED_USER, savedUsername);
        postNative('saveCredentials', {
          serverBaseURL: serverBaseUrl,
          username: savedUsername,
          password: savedPassword,
          authToken
        });
        return true;
      }
    } catch {}
    return false;
  }

  async function apiRequest(path, options = {}, allowRetry401 = true) {
    const res = await fetchWithTimeout(`${serverBaseUrl}${path}`, options);
    if (res.status === 401 && allowRetry401) {
      const relogged = await trySilentAutoLogin();
      if (relogged) {
        return apiRequest(path, options, false);
      }
    }
    return res;
  }

  async function enqueueOrSendMutation(mutation) {
    // Coalesce identical day PUT or settings PUT in outbox if offline
    try {
      const ok = await executeSingleMutation(mutation);
      if (ok) {
        isServerOnline = true;
        renderSyncBar();
        if (outbox.length > 0) flushOutbox();
        return true;
      }
    } catch {}

    // Offline or Server sleeping -> store safely in Outbox
    isServerOnline = false;
    if (mutation.type === 'putDay') {
      outbox = outbox.filter((m) => !(m.type === 'putDay' && m.date === mutation.date));
    } else if (mutation.type === 'putSettings') {
      outbox = outbox.filter((m) => m.type !== 'putSettings');
    }
    outbox.push({ ...mutation, queuedAt: Date.now() });
    persistOutbox();
    return false;
  }

  async function executeSingleMutation(m) {
    let res;
    if (m.type === 'quickDay') {
      res = await apiRequest(`/api/days/${m.date}/quick`, {
        method: 'PATCH',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(m.body)
      });
    } else if (m.type === 'putDay') {
      res = await apiRequest(`/api/days/${m.date}`, {
        method: 'PUT',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(m.plan)
      });
    } else if (m.type === 'putSettings') {
      res = await apiRequest('/api/settings', {
        method: 'PUT',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(m.settings)
      });
    } else if (m.type === 'reading') {
      res = await apiRequest('/api/readings', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(m.reading)
      });
    } else {
      return true;
    }
    return res && res.ok;
  }

  let flushingOutbox = false;
  async function flushOutbox() {
    if (flushingOutbox || outbox.length === 0) return true;
    flushingOutbox = true;
    try {
      while (outbox.length > 0) {
        const head = outbox[0];
        const ok = await executeSingleMutation(head);
        if (!ok) return false;
        outbox.shift();
        persistOutbox();
      }
      return true;
    } catch {
      return false;
    } finally {
      flushingOutbox = false;
    }
  }

  async function syncWithServer(silent = false) {
    if (isSyncing) return;
    if (!authToken) {
      const autoOk = await trySilentAutoLogin();
      if (!autoOk) {
        isServerOnline = false;
        renderSyncBar('Chạm để đăng nhập đồng bộ Server');
        if (!silent) openSheet('sheetLogin');
        return;
      }
    }

    isSyncing = true;
    if (!silent) renderSyncBar('Đang đồng bộ dữ liệu Server...');

    try {
      // Flush any offline edits/weigh-ins first so server state never overwrites them!
      if (outbox.length > 0) {
        const flushed = await flushOutbox();
        if (!flushed) {
          isServerOnline = false;
          isSyncing = false;
          renderSyncBar();
          return;
        }
      }

      const res = await apiRequest('/api/state');
      if (res.status === 401) {
        isServerOnline = false;
        isSyncing = false;
        renderSyncBar('Cần xác thực lại tài khoản — chạm để đăng nhập');
        if (!silent) openSheet('sheetLogin');
        return;
      }
      if (!res.ok) throw new Error('HTTP ' + res.status);

      const data = await res.json();
      if (data.username) {
        savedUsername = data.username;
        localStorage.setItem(LS_SAVED_USER, savedUsername);
      }
      if (data.settings) state.settings = { ...state.settings, ...data.settings };
      if (Array.isArray(data.foods) && data.foods.length > 0) state.foods = data.foods;
      if (data.days && typeof data.days === 'object') state.days = data.days;
      if (Array.isArray(data.readings)) state.readings = data.readings;

      const t = new Date();
      lastSyncTimeText = `${pad2(t.getHours())}:${pad2(t.getMinutes())}:${pad2(t.getSeconds())}`;
      state.lastSyncedAt = lastSyncTimeText;
      isServerOnline = true;
      persistStateCache();

      // Sync profile & upcoming 5-day notification schedule down to Native iOS
      syncNativeProfileAndNotifications();
      renderAll();
    } catch {
      isServerOnline = false;
      renderSyncBar();
    } finally {
      isSyncing = false;
    }
  }

  function syncNativeProfileAndNotifications() {
    if (!isNativeIos()) return;
    postNative('bleUpdateProfile', {
      isMale: state.settings.isMale !== false,
      age: Number(state.settings.age || 25),
      heightCm: Number(state.settings.heightCm || 178),
      targetWeightKg: Number(state.settings.targetWeightKg || 73)
    });

    // Send only upcoming 7 days to Swift NotificationScheduler to keep bridge payload tiny
    const upcomingDays = {};
    const base = new Date();
    for (let i = 0; i < 7; i++) {
      const d = new Date(base.getFullYear(), base.getMonth(), base.getDate() + i);
      const k = toDateKey(d);
      if (state.days[k]) upcomingDays[k] = state.days[k];
    }
    postNative('syncNativeSchedule', {
      settings: state.settings,
      days: upcomingDays
    });
  }

  // ==================== OTA LIVE UPDATE ENGINE ====================
  async function checkOtaVersion(manual = false) {
    try {
      const res = await fetchWithTimeout(`${serverBaseUrl}/api/ota-version?t=${Date.now()}`, {}, 6000);
      if (!res.ok) throw new Error('Offline');
      const data = await res.json();
      if (!data || !data.otaBuild) return;

      latestOtaBuild = data.otaBuild;
      if (!bootOtaBuild) {
        bootOtaBuild = data.otaBuild;
      }

      const lbl = $('otaVersionLabel');
      if (lbl) {
        lbl.textContent = `OTA v${data.version || '4.0.0'} • Build #${bootOtaBuild.slice(0, 8)}`;
      }

      if (bootOtaBuild && latestOtaBuild !== bootOtaBuild) {
        $('otaUpdateBanner')?.classList.remove('hidden');
        if (manual) {
          applyOtaUpdateNow();
        }
      } else if (manual) {
        showToast('✅ Bạn đang dùng bản OTA mới nhất!');
      }
    } catch {
      if (manual) showToast('⚠️ Không kết nối được Server để kiểm tra OTA');
    }
  }

  async function applyOtaUpdateNow() {
    showToast('⚡ Đang nạp giao diện & tính năng mới...');
    try {
      if ('caches' in window) {
        const keys = await caches.keys();
        await Promise.all(keys.map((k) => caches.delete(k)));
      }
      if ('serviceWorker' in navigator) {
        const regs = await navigator.serviceWorker.getRegistrations();
        await Promise.all(regs.map((r) => r.update().catch(() => {})));
      }
    } catch {}
    const target = new URL(window.location.href);
    target.searchParams.set('ota', String(Date.now()));
    window.location.replace(target.toString());
  }

  // ==================== RENDER FUNCTIONS ====================
  function renderAll() {
    renderSyncBar();
    renderHomeTab();
    renderPlanTab();
    renderSettingsTab();
  }

  function renderSyncBar(customText) {
    const dot = $('syncStatusDot');
    const txt = $('syncStatusText');
    const badge = $('outboxBadge');
    if (!dot || !txt || !badge) return;

    if (isServerOnline) {
      dot.classList.add('online');
      txt.textContent =
        customText || `Đã đồng bộ (${savedUsername}) • ${lastSyncTimeText || 'Trực tuyến'}`;
    } else {
      dot.classList.remove('online');
      txt.textContent =
        customText ||
        (authToken
          ? `Chế độ lưu đệm Offline${lastSyncTimeText ? ' (lần cuối ' + lastSyncTimeText + ')' : ''}`
          : 'Chạm vào đây để đăng nhập Server');
    }

    if (outbox.length > 0) {
      badge.textContent = `⏳ ${outbox.length} chờ gửi`;
    } else {
      badge.textContent = '↻ Đồng bộ';
    }
  }

  // ---------- TAB 1: HOME ----------
  function renderHomeTab() {
    const today = new Date();
    const todayKey = toDateKey(today);
    const tomorrow = new Date(today.getFullYear(), today.getMonth(), today.getDate() + 1);
    const tomorrowKey = toDateKey(tomorrow);

    $('homeDateLabel').textContent = formatVnFullDate(today);

    // 1. Hero Weight & Monthly Chart
    const sortedReadings = [...state.readings].sort(
      (a, b) => new Date(b.timestamp).getTime() - new Date(a.timestamp).getTime()
    );
    const latest = sortedReadings[0] || null;
    const hM = (Number(state.settings.heightCm) || 178) / 100;

    if (latest) {
      const w = Number(latest.weightKg);
      const bmi = w / (hM * hM);
      $('heroWeightVal').textContent = w.toFixed(2);
      $('heroBmiBadge').textContent = `BMI ${bmi.toFixed(1)}`;
    } else {
      $('heroWeightVal').textContent = '--.--';
      $('heroBmiBadge').textContent = 'BMI --';
    }
    $('heroTargetText').textContent = `Mục tiêu: ${Number(state.settings.targetWeightKg || 73).toFixed(1)} kg`;

    renderMonthlyWeightChart(sortedReadings, hM);

    // 2. Tomorrow Carry-to-Work Prep Card + Tonight's "NẤU ĐÔI" Banner
    const todayPlan = getDayPlan(todayKey);
    const tomorrowPlan = getDayPlan(tomorrowKey);

    $('tomorrowPrepHeading').textContent = `💼 CHUẨN BỊ ĐI LÀM NGÀY MAI (${formatShortDow(tomorrow)} ${pad2(tomorrow.getDate())}/${pad2(tomorrow.getMonth() + 1)})`;

    const tonightDinner = (todayPlan.meals || []).find((s) => s.slotType === 'dinner');
    const cookBanner = $('tonightCookDoubleBanner');
    if (tonightDinner && tonightDinner.note && tonightDinner.note.trim()) {
      cookBanner.textContent = `🍳 Tối nay (${pad2(tonightDinner.hour)}:${pad2(tonightDinner.minute)}): ${tonightDinner.note}`;
      cookBanner.classList.remove('hidden');
    } else {
      cookBanner.classList.add('hidden');
    }

    const carrySlots = (tomorrowPlan.meals || []).filter(
      (s) => s.slotType === 'breakfast' || s.slotType === 'lunch'
    );
    let carryKcal = 0;
    let carryProt = 0;
    const slotsHtml = [];
    const aggMap = new Map();

    for (const sl of carrySlots) {
      const meta = SLOT_META[sl.slotType] || { title: sl.slotType };
      const items = sl.items || [];
      let slKcal = 0;
      const lines = items.map((it) => {
        const m = itemMacros(it);
        slKcal += m.kcal;
        carryKcal += m.kcal;
        carryProt += m.protein;

        const aggKey = `${String(it.foodName).toLowerCase()}|${String(it.unit).toLowerCase()}`;
        const prev = aggMap.get(aggKey) || { name: it.foodName, unit: it.unit, total: 0 };
        prev.total += Number(it.amount || 0);
        aggMap.set(aggKey, prev);

        return `<div style="margin-top:4px;color:#e2e8f0">• <strong>${esc(formatAmount(it.amount, it.unit))}</strong> ${esc(it.foodName)} <span class="muted-xs">(${m.kcal} kcal)</span></div>`;
      });

      slotsHtml.push(`
        <div class="sub-slot-box">
          <div class="row-between">
            <strong style="color:#fde68a">${meta.title} (${pad2(sl.hour)}:${pad2(sl.minute)})</strong>
            <span class="mint label-sm">${slKcal} kcal</span>
          </div>
          ${sl.note ? `<div class="muted-xs mt-4" style="color:#fcd34d">${esc(sl.note)}</div>` : ''}
          ${lines.length ? lines.join('') : '<div class="muted-xs mt-4">Chưa lên món cho bữa này</div>'}
        </div>
      `);
    }

    $('tomorrowPrepMeta').textContent = `Khung 7:30 – 18:00 • Tổng mang đi: ${carryKcal} kcal | ${Math.round(carryProt)}g Đạm`;
    $('tomorrowPrepSlots').innerHTML = slotsHtml.join('');

    const aggBox = $('tomorrowAggBox');
    if (aggMap.size > 0) {
      const parts = Array.from(aggMap.values()).map((a) => `${formatAmount(a.total, a.unit)} ${a.name}`);
      aggBox.innerHTML = `<strong>📦 Tổng nguyên liệu Sáng + Trưa mai:</strong><br/>${esc(parts.join(' • '))}`;
      aggBox.classList.remove('hidden');
    } else {
      aggBox.classList.add('hidden');
    }

    const prepBtn = $('btnToggleTomorrowPrep');
    if (tomorrowPlan.prepDone) {
      prepBtn.classList.add('done');
      $('prepCheckIcon').textContent = '☑';
      $('prepCheckLabel').textContent = 'Đã chuẩn bị xong hộp đồ ăn Sáng & Trưa mai!';
    } else {
      prepBtn.classList.remove('done');
      $('prepCheckIcon').textContent = '☐';
      $('prepCheckLabel').textContent = 'Tick khi đã chuẩn bị xong đồ ăn Sáng & Trưa mai';
    }

    // 3. Office Water Tracker
    const waterGoal = Number(state.settings.waterGoalMl) || 2800;
    const curWater = Number(todayPlan.waterMl) || 0;
    $('waterProgressLabel').textContent = `${curWater} / ${waterGoal} ml`;
    $('waterProgressBar').style.width = `${Math.min(100, Math.round((curWater / waterGoal) * 100))}%`;

    // 4. Today's Workout Checklist
    const wk = todayPlan.workout || {};
    const wkTasks = wk.tasks || [];
    if (wk.isRestDay) {
      $('todayWorkoutHeading').textContent = '🧘 Hôm nay: Ngày nghỉ phục hồi';
      $('todayWorkoutCounter').textContent = 'Nghỉ';
      $('todayWorkoutContainer').innerHTML =
        '<div class="muted-xs">Cơ bắp phục hồi & đốt mỡ nền — nhớ uống đủ nước và ngủ sớm!</div>';
    } else {
      const doneCnt = wkTasks.filter((t) => t.done).length;
      $('todayWorkoutHeading').textContent = `🏋️ ${wk.focusTitle ? wk.focusTitle : 'Lịch tập hôm nay'}`;
      $('todayWorkoutCounter').textContent = `${doneCnt}/${wkTasks.length}`;
      if (wkTasks.length === 0) {
        $('todayWorkoutContainer').innerHTML =
          '<div class="muted-xs">Chưa có bài tập cho hôm nay (vào mục Lịch Ngày để thêm).</div>';
      } else {
        $('todayWorkoutContainer').innerHTML = wkTasks
          .map(
            (t) => `
            <div class="tick-row ${t.done ? 'done' : ''}" data-act="toggleWorkoutTask" data-id="${esc(t.id)}">
              <span>${t.done ? '✅' : '⬜'}</span>
              <div class="tick-txt" style="flex:1">
                <strong>${esc(t.title)}</strong>
                ${t.detail ? `<div class="muted-xs">${esc(t.detail)}</div>` : ''}
              </div>
            </div>
          `
          )
          .join('');
      }
    }

    // 5. Today's Diet & Macros Checklist
    let eatenKcal = 0,
      eatenProt = 0,
      eatenCarb = 0,
      eatenFat = 0;
    let plannedKcal = 0;

    for (const sl of todayPlan.meals || []) {
      for (const it of sl.items || []) {
        const m = itemMacros(it);
        plannedKcal += m.kcal;
        if (it.done) {
          eatenKcal += m.kcal;
          eatenProt += m.protein;
          eatenCarb += m.carb;
          eatenFat += m.fat;
        }
      }
    }

    const goalKcal = Number(state.settings.dailyKcal) || plannedKcal || 1900;
    $('todayCalorieRatio').textContent = `${eatenKcal} / ${goalKcal} kcal`;

    $('todayMacrosGrid').innerHTML = `
      <div class="macro-cell">
        <div class="muted-xs">Đạm (Protein)</div>
        <strong class="mint">${Math.round(eatenProt)} / ${state.settings.proteinGrams || 145}g</strong>
      </div>
      <div class="macro-cell">
        <div class="muted-xs">Tinh bột</div>
        <strong class="cyan">${Math.round(eatenCarb)} / ${state.settings.carbGrams || 185}g</strong>
      </div>
      <div class="macro-cell">
        <div class="muted-xs">Chất béo</div>
        <strong style="color:#fbbf24">${Math.round(eatenFat)} / ${state.settings.fatGrams || 58}g</strong>
      </div>
    `;

    $('todayMealSlotsContainer').innerHTML = (todayPlan.meals || [])
      .map((sl) => {
        const meta = SLOT_META[sl.slotType] || { title: sl.slotType };
        const items = sl.items || [];
        const slKcal = items.reduce((acc, it) => acc + itemMacros(it).kcal, 0);
        const allDone = items.length > 0 && items.every((i) => i.done);

        return `
          <div class="sub-slot-box">
            <div class="row-between" style="margin-bottom:6px">
              <div>
                <strong>${meta.title}</strong>
                <span class="muted-xs"> • ${pad2(sl.hour)}:${pad2(sl.minute)} (${slKcal} kcal)</span>
              </div>
              ${
                items.length
                  ? `<button class="pill-badge" data-act="toggleMealSlot" data-slot="${esc(sl.slotType)}">${allDone ? 'Đã ăn ✓' : 'Tick cả bữa'}</button>`
                  : ''
              }
            </div>
            ${sl.note ? `<div class="muted-xs" style="margin-bottom:6px;color:#93c5fd">${esc(sl.note)}</div>` : ''}
            ${
              items.length === 0
                ? '<div class="muted-xs">Chưa có món</div>'
                : items
                    .map((it) => {
                      const m = itemMacros(it);
                      return `
                        <div class="tick-row ${it.done ? 'done' : ''}" data-act="toggleMealItem" data-id="${esc(it.id)}">
                          <span>${it.done ? '✅' : '⬜'}</span>
                          <div class="tick-txt" style="flex:1">
                            <strong>${esc(formatAmount(it.amount, it.unit))}</strong> ${esc(it.foodName)}
                          </div>
                          <span class="muted-xs">${m.kcal} kcal</span>
                        </div>
                      `;
                    })
                    .join('')
            }
          </div>
        `;
      })
      .join('');
  }

  function renderMonthlyWeightChart(sortedReadings, hM) {
    $('chartMonthTitle').textContent = `Biểu đồ ngày • Tháng ${chartMonth + 1} / ${chartYear}`;
    const daysInMonth = new Date(chartYear, chartMonth + 1, 0).getDate();

    // Group latest reading of each calendar day in selected month
    const byDay = new Map();
    for (const r of sortedReadings) {
      const dt = new Date(r.timestamp);
      if (dt.getFullYear() === chartYear && dt.getMonth() === chartMonth) {
        const dayNum = dt.getDate();
        if (!byDay.has(dayNum)) {
          byDay.set(dayNum, Number(r.weightKg));
        }
      }
    }

    const points = Array.from(byDay.entries())
      .sort((a, b) => a[0] - b[0])
      .map(([day, kg]) => ({
        day,
        kg,
        val: chartMode === 'bmi' ? kg / (hM * hM) : kg
      }));

    const deltaEl = $('heroMonthDeltaText');
    if (points.length >= 2) {
      const diff = points[points.length - 1].kg - points[0].kg;
      const sign = diff > 0 ? '+' : '';
      deltaEl.textContent = `Tháng này: ${sign}${diff.toFixed(2)} kg`;
    } else {
      deltaEl.textContent = points.length === 1 ? '1 mốc cân tháng này' : '';
    }

    const wrap = $('monthlyChartSvgWrap');
    const chips = $('monthlyDayChips');

    if (points.length === 0) {
      wrap.innerHTML = `<div class="muted-xs" style="padding:46px 12px;text-align:center">Chưa có dữ liệu cân trong Tháng ${chartMonth + 1}/${chartYear}.<br/>Bước lên cân Bluetooth hoặc bấm ＋ để ghi mốc đầu tiên!</div>`;
      chips.innerHTML = '';
      return;
    }

    const targetVal =
      chartMode === 'bmi'
        ? Number(state.settings.targetWeightKg || 73) / (hM * hM)
        : Number(state.settings.targetWeightKg || 73);

    const allVals = points.map((p) => p.val).concat([targetVal]);
    const minV = Math.min(...allVals) - 0.8;
    const maxV = Math.max(...allVals) + 0.8;
    const spanV = Math.max(1.0, maxV - minV);

    const W = 320;
    const H = 142;
    const padL = 32;
    const padR = 12;
    const padT = 14;
    const padB = 22;
    const plotW = W - padL - padR;
    const plotH = H - padT - padB;

    const xOf = (day) =>
      padL + (daysInMonth <= 1 ? plotW / 2 : ((day - 1) / (daysInMonth - 1)) * plotW);
    const yOf = (v) => padT + plotH - ((v - minV) / spanV) * plotH;

    const polyPts = points.map((p) => `${xOf(p.day).toFixed(1)},${yOf(p.val).toFixed(1)}`).join(' ');
    const firstX = xOf(points[0].day).toFixed(1);
    const lastX = xOf(points[points.length - 1].day).toFixed(1);
    const areaPts = `${firstX},${padT + plotH} ${polyPts} ${lastX},${padT + plotH}`;
    const targetY = yOf(targetVal).toFixed(1);

    wrap.innerHTML = `
      <svg viewBox="0 0 ${W} ${H}" width="100%" height="142" style="display:block">
        <defs>
          <linearGradient id="hbAreaGrad" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" stop-color="#2deba8" stop-opacity="0.38"/>
            <stop offset="100%" stop-color="#2deba8" stop-opacity="0.0"/>
          </linearGradient>
        </defs>
        <line x1="${padL}" y1="${targetY}" x2="${W - padR}" y2="${targetY}" stroke="#38bdf8" stroke-dasharray="4 3" stroke-width="1" opacity="0.7"/>
        <text x="${padL - 4}" y="${padT + 6}" fill="#94a3b8" font-size="9" text-anchor="end">${maxV.toFixed(1)}</text>
        <text x="${padL - 4}" y="${padT + plotH}" fill="#94a3b8" font-size="9" text-anchor="end">${minV.toFixed(1)}</text>
        ${points.length > 1 ? `<polygon points="${areaPts}" fill="url(#hbAreaGrad)"/>` : ''}
        ${points.length > 1 ? `<polyline points="${polyPts}" fill="none" stroke="#2deba8" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/>` : ''}
        ${points
          .map(
            (p) => `
          <circle cx="${xOf(p.day).toFixed(1)}" cy="${yOf(p.val).toFixed(1)}" r="3.8" fill="#2deba8" stroke="#06121c" stroke-width="1.5"/>
          <text x="${xOf(p.day).toFixed(1)}" y="${H - 5}" fill="#94a3b8" font-size="8.5" text-anchor="middle">${p.day}</text>
        `
          )
          .join('')}
      </svg>
    `;

    chips.innerHTML = points
      .slice()
      .reverse()
      .map(
        (p) =>
          `<div class="day-point-chip"><strong>${pad2(p.day)}/${pad2(chartMonth + 1)}:</strong> ${p.val.toFixed(chartMode === 'bmi' ? 1 : 2)} ${chartMode === 'bmi' ? 'BMI' : 'kg'}</div>`
      )
      .join('');
  }

  // ---------- TAB 2: PLAN & GROCERY ----------
  function renderPlanTab() {
    $('planDateInput').value = selectedPlanDate;

    // Build 14-day quick strip centered around selected date / current week
    const selObj = parseDateKey(selectedPlanDate);
    const stripHtml = [];
    for (let offset = -2; offset <= 11; offset++) {
      const d = new Date(selObj.getFullYear(), selObj.getMonth(), selObj.getDate() + offset);
      const k = toDateKey(d);
      const isAct = k === selectedPlanDate;
      stripHtml.push(`
        <button class="date-pill-btn ${isAct ? 'active' : ''}" data-pickdate="${k}">
          <div>${formatShortDow(d)}</div>
          <div style="font-size:13px;font-weight:800">${pad2(d.getDate())}/${pad2(d.getMonth() + 1)}</div>
        </button>
      `);
    }
    $('planQuickDateStrip').innerHTML = stripHtml.join('');

    const showDateCard = activePlanSubTab === 'diet' || activePlanSubTab === 'workout';
    $('planDateSelectorCard').classList.toggle('hidden', !showDateCard);
    $('planSubDiet').classList.toggle('hidden', activePlanSubTab !== 'diet');
    $('planSubWorkout').classList.toggle('hidden', activePlanSubTab !== 'workout');
    $('planSubGrocery').classList.toggle('hidden', activePlanSubTab !== 'grocery');
    $('planSubTargets').classList.toggle('hidden', activePlanSubTab !== 'targets');

    const dayPlan = getDayPlan(selectedPlanDate);

    if (activePlanSubTab === 'diet') {
      renderPlanDietEditor(dayPlan);
    } else if (activePlanSubTab === 'workout') {
      renderPlanWorkoutEditor(dayPlan);
    } else if (activePlanSubTab === 'grocery') {
      renderGroceryAndPortions();
    } else if (activePlanSubTab === 'targets') {
      populateTargetsForm();
    }
  }

  function renderPlanDietEditor(dayPlan) {
    const dt = parseDateKey(dayPlan.date);
    $('planDaySummaryTitle').textContent = `Thực đơn ${formatVnFullDate(dt)}`;

    let totK = 0,
      totP = 0,
      totC = 0,
      totF = 0;
    for (const sl of dayPlan.meals || []) {
      for (const it of sl.items || []) {
        const m = itemMacros(it);
        totK += m.kcal;
        totP += m.protein;
        totC += m.carb;
        totF += m.fat;
      }
    }
    $('planDaySummaryKcal').textContent = `${totK} kcal`;
    $('planDaySummaryMacros').textContent = `Đạm: ${Math.round(totP)}g • Carb: ${Math.round(totC)}g • Béo: ${Math.round(totF)}g`;

    $('planDaySlotsEditor').innerHTML = (dayPlan.meals || [])
      .map((sl) => {
        const meta = SLOT_META[sl.slotType] || { title: sl.slotType, sub: '' };
        const items = sl.items || [];
        const slKcal = items.reduce((a, i) => a + itemMacros(i).kcal, 0);

        return `
          <div class="card">
            <div class="row-between">
              <div>
                <strong>${meta.title}</strong>
                <div class="muted-xs">${meta.sub} • ${slKcal} kcal</div>
              </div>
              <button class="chip-action primary-mint" data-act="openFoodPicker" data-slot="${esc(sl.slotType)}">+ Thêm món</button>
            </div>
            ${sl.note ? `<div class="muted-xs mt-8" style="color:#fde68a">${esc(sl.note)}</div>` : ''}
            <div class="mt-10">
              ${
                items.length === 0
                  ? '<div class="muted-xs">Chưa có món nào trong bữa này.</div>'
                  : items
                      .map((it) => {
                        const m = itemMacros(it);
                        return `
                          <div class="tick-row" style="justify-content:space-between">
                            <div style="flex:1;min-width:0">
                              <div style="font-weight:700;font-size:12.5px">${esc(it.foodName)}</div>
                              <div class="muted-xs">${m.kcal} kcal • ${m.protein}g Đạm</div>
                            </div>
                            <div style="display:flex;align-items:center;gap:6px">
                              <input type="number" step="any" class="dark-input" style="width:68px;padding:6px 8px;font-size:12.5px" value="${it.amount}" data-act="editFoodAmt" data-slot="${esc(sl.slotType)}" data-id="${esc(it.id)}" />
                              <span class="muted-xs">${esc(it.unit)}</span>
                              <button class="text-btn red" data-act="delFoodEntry" data-slot="${esc(sl.slotType)}" data-id="${esc(it.id)}">✕</button>
                            </div>
                          </div>
                        `;
                      })
                      .join('')
              }
            </div>
          </div>
        `;
      })
      .join('');
  }

  function renderPlanWorkoutEditor(dayPlan) {
    const dt = parseDateKey(dayPlan.date);
    $('planWorkoutDayTitle').textContent = `Lịch tập ${formatShortDow(dt)} (${dayPlan.date})`;
    const wk = dayPlan.workout || {};
    $('planRestDayCheck').checked = Boolean(wk.isRestDay);
    $('planWorkoutFields').classList.toggle('hidden', Boolean(wk.isRestDay));
    $('planWorkoutFocusInput').value = wk.focusTitle || '';
    $('planWorkoutRemindCheck').checked = wk.remindEnabled !== false;
    $('planWorkoutTimeInput').value = `${pad2(wk.remindHour ?? 18)}:${pad2(wk.remindMinute ?? 30)}`;

    const tasks = wk.tasks || [];
    $('planWorkoutTasksEditor').innerHTML =
      tasks.length === 0
        ? '<div class="muted-xs">Chưa có bài tập cho ngày này.</div>'
        : tasks
            .map(
              (t) => `
              <div class="tick-row" style="justify-content:space-between">
                <div>
                  <strong>${esc(t.title)}</strong>
                  ${t.detail ? `<div class="muted-xs">${esc(t.detail)}</div>` : ''}
                </div>
                <button class="text-btn red" data-act="delWorkoutTask" data-id="${esc(t.id)}">Xóa</button>
              </div>
            `
            )
            .join('');
  }

  function renderGroceryAndPortions() {
    $('portionGuideList').innerHTML = PORTION_GUIDE.map(
      ([left, right]) => `
        <div class="sub-slot-box">
          <strong style="color:#f8fafc">• ${esc(left)}</strong>
          <div class="muted-xs mt-4">${esc(right)}</div>
        </div>
      `
    ).join('');

    const checkedIds = new Set(loadJson(LS_GROCERY, []));
    $('mobileGroceryGroups').innerHTML = GROCERY_GROUPS.map(
      (grp) => `
        <div style="margin-bottom:12px">
          <div class="label-sm" style="color:#fbbf24;margin-bottom:6px">${esc(grp.heading)}</div>
          ${grp.items
            .map((it) => {
              const done = checkedIds.has(it.id);
              return `
                <div class="tick-row ${done ? 'done' : ''}" data-act="toggleGrocery" data-id="${esc(it.id)}">
                  <span>${done ? '✅' : '⬜'}</span>
                  <div class="tick-txt" style="flex:1">
                    <strong>${esc(it.title)}</strong>
                    <div class="muted-xs">${esc(it.sub)}</div>
                  </div>
                </div>
              `;
            })
            .join('')}
        </div>
      `
    ).join('');
  }

  function populateTargetsForm() {
    const s = state.settings;
    $('targetPhaseInput').value = s.phaseTitle || '';
    $('targetHeightInput').value = s.heightCm ?? 178;
    $('targetWeightInput').value = s.targetWeightKg ?? 73;
    $('targetKcalInput').value = s.dailyKcal ?? 1900;
    $('targetWaterInput').value = s.waterGoalMl ?? 2800;
    $('targetProtInput').value = s.proteinGrams ?? 145;
    $('targetCarbInput').value = s.carbGrams ?? 185;
    $('targetFatInput').value = s.fatGrams ?? 58;
  }

  // ---------- TAB 3: ALARMS, BLE & SETTINGS ----------
  function renderSettingsTab() {
    const s = state.settings;
    $('notifLeaveWorkCheck').checked = s.leaveWorkRemindEnabled !== false;
    $('notifLeaveWorkTime').value = `${pad2(s.leaveWorkHour ?? 17)}:${pad2(s.leaveWorkMinute ?? 50)}`;
    $('notifEveningPrepCheck').checked = s.eveningPrepRemindEnabled !== false;
    $('notifEveningPrepTime').value = `${pad2(s.eveningPrepHour ?? 20)}:${pad2(s.eveningPrepMinute ?? 30)}`;
    $('notifWaterCheck').checked = s.officeWaterRemindEnabled !== false;

    $('accountUserLabel').textContent = savedUsername || 'admin';
    $('accountServerUrlLabel').textContent = serverBaseUrl;

    renderAlarmsAndSounds();
    renderBleUi();
  }

  function renderAlarmsAndSounds() {
    const alarms = nativeAlarmState.alarms || [];
    const sounds = nativeAlarmState.customSounds || [];

    $('alarmsListContainer').innerHTML =
      alarms.length === 0
        ? '<div class="muted-xs">Chưa có báo thức nào.</div>'
        : alarms
            .map((a) => {
              const snd = sounds.find((x) => x.id === a.soundId);
              const repeatTxt = formatRepeatWeekdays(a.repeatWeekdays || []);
              return `
                <div class="sub-slot-box row-between">
                  <div>
                    <div style="font-size:22px;font-weight:800;font-variant-numeric:tabular-nums">${pad2(a.hour)}:${pad2(a.minute)}</div>
                    <div class="label-sm">${esc(a.label || 'Báo thức')}</div>
                    <div class="muted-xs">${esc(repeatTxt)} • 🔔 ${esc(snd ? snd.displayName : 'Chuông mặc định')}</div>
                  </div>
                  <div style="display:flex;align-items:center;gap:10px">
                    <input type="checkbox" ${a.isEnabled ? 'checked' : ''} data-act="toggleAlarm" data-id="${esc(a.id)}" style="width:20px;height:20px" />
                    <button class="text-btn red" data-act="deleteAlarm" data-id="${esc(a.id)}">Xóa</button>
                  </div>
                </div>
              `;
            })
            .join('');

    const recBtn = $('btnRecordVoiceNative');
    if (recBtn) {
      recBtn.textContent = nativeAlarmState.isRecordingVoice
        ? `⏹ Dừng & Lưu ghi âm (${nativeAlarmState.recordingSeconds || 0}s)`
        : '🎙️ Thu âm trực tiếp';
    }

    $('customSoundsList').innerHTML =
      sounds.length === 0
        ? '<div class="muted-xs">Đang dùng chuông báo thức mặc định. Bạn có thể chọn file .mp3 hoặc tự thu âm giọng nói!</div>'
        : sounds
            .map(
              (s) => `
              <div class="tick-row" style="justify-content:space-between">
                <div style="flex:1;min-width:0">
                  <strong style="font-size:12.5px">${esc(s.displayName)}</strong>
                  <div class="muted-xs">${Math.round(Number(s.durationSeconds || 0))} giây</div>
                </div>
                <div style="display:flex;gap:8px">
                  <button class="chip-action primary-cyan" data-act="previewSound" data-id="${esc(s.id)}">
                    ${nativeAlarmState.previewingSoundId === s.id ? '⏹ Dừng' : '▶ Nghe'}
                  </button>
                  <button class="text-btn red" data-act="deleteSound" data-id="${esc(s.id)}">✕</button>
                </div>
              </div>
            `
            )
            .join('');

    const sel = $('alarmSoundSelect');
    if (sel) {
      sel.innerHTML =
        `<option value="">Chuông báo thức mặc định (24s)</option>` +
        sounds.map((s) => `<option value="${esc(s.id)}">${esc(s.displayName)}</option>`).join('');
    }
  }

  function formatRepeatWeekdays(arr) {
    if (!arr || arr.length === 0) return 'Một lần';
    if (arr.length === 7) return 'Mỗi ngày';
    const map = { 2: 'T2', 3: 'T3', 4: 'T4', 5: 'T5', 6: 'T6', 7: 'T7', 1: 'CN' };
    return WEEKDAYS_ORDER.filter((w) => arr.includes(w.id))
      .map((w) => map[w.id])
      .join(', ');
  }

  function renderBleUi() {
    const hasBound = Boolean(bleState.boundHardwareMac || bleState.boundPeripheralUUID);
    $('bleBoundBadge').textContent = hasBound
      ? `Đã khóa: ${bleState.boundDisplayName || bleState.boundHardwareMac}`
      : 'Tự động dò';
    $('bleStatusDetailText').textContent = bleState.statusMessage || 'Sẵn sàng nhận tín hiệu cân BLE';

    // Measure sheet
    const ring = $('bleDialRing');
    if (ring) ring.classList.toggle('locked', Boolean(bleState.isWeightLocked));
    $('bleLiveStateText').textContent = bleState.isWeightLocked
      ? '✅ ĐÃ CHỐT SỐ CÂN & ĐỒNG BỘ'
      : bleState.liveWeightKg > 0
      ? 'ĐANG ĐO TRỰC TIẾP...'
      : 'BƯỚC CHÂN TRẦN LÊN CÂN';
    $('bleLiveKgText').textContent = Number(bleState.liveWeightKg || 0).toFixed(2);
    $('bleLiveOhmText').textContent = bleState.liveImpedanceOhm
      ? `Trở kháng BIA: ${Math.round(bleState.liveImpedanceOhm)} Ω`
      : bleState.statusMessage;

    const hexBox = $('bleRawHexBox');
    if (bleState.activeRawHex) {
      hexBox.textContent = `HEX: ${bleState.activeRawHex}`;
      hexBox.classList.remove('hidden');
    } else {
      hexBox.classList.add('hidden');
    }

    const metricWeight =
      bleState.liveWeightKg > 0
        ? bleState.liveWeightKg
        : state.readings[0]
        ? Number(state.readings[0].weightKg)
        : 0;
    const metricOhm =
      bleState.liveWeightKg > 0
        ? bleState.liveImpedanceOhm
        : state.readings[0]
        ? state.readings[0].impedanceOhm
        : null;

    if (metricWeight > 0) {
      const m = computeBiaMetrics(metricWeight, metricOhm);
      const tiles = [
        ['Chỉ số BMI', m.bmi],
        ['Tỷ lệ Mỡ (Fat)', m.fatPct],
        ['Khối lượng Cơ', m.muscleKg],
        ['Tỷ lệ Cơ bắp', m.musclePct],
        ['Tỷ lệ Nước', m.waterPct],
        ['Mỡ nội tạng', m.visceral],
        ['Chuyển hóa BMR', m.bmr],
        ['Khối lượng Xương', m.boneKg],
        ['Đạm cơ thể', m.proteinPct],
        ['Khối nạc LBM', m.lbmKg],
        ['Tuổi sinh học', m.bodyAge],
        ['Điểm hình thể', m.score]
      ];
      $('bleBiaMetricsGrid').innerHTML = tiles
        .map(
          ([lbl, val]) => `
          <div class="bia-tile">
            <div class="muted-xs">${esc(lbl)}</div>
            <strong class="mint" style="font-size:15px">${esc(val)}</strong>
          </div>
        `
        )
        .join('');
    } else {
      $('bleBiaMetricsGrid').innerHTML = '';
    }

    // Sniffer sheet
    $('bleShowAllToggle').checked = Boolean(bleState.showAllBleDevices);
    $('btnUnbindBleScale').classList.toggle('hidden', !hasBound);

    const devs = bleState.devices || [];
    $('bleDevicesList').innerHTML =
      devs.length === 0
        ? '<div class="muted-xs">Đang quét sóng Bluetooth BLE quanh iPhone... Hãy bước nhẹ lên mặt cân để đánh thức cân.</div>'
        : devs
            .map(
              (d) => `
              <div class="sub-slot-box">
                <div class="row-between">
                  <strong>${esc(d.name)} <span class="cyan">(${d.rssi} dBm)</span></strong>
                  <div style="display:flex;gap:6px">
                    <button class="chip-action primary-mint" data-act="bindBleDevice" data-id="${esc(d.id)}">Khóa cân này</button>
                    <button class="chip-action primary-cyan" data-act="connectBleGatt" data-id="${esc(d.id)}">GATT</button>
                  </div>
                </div>
                <div class="muted-xs mt-4">MAC/ID: ${esc(d.embeddedMac || d.id.slice(0, 8))} • Gói tin: ${d.packetCount}</div>
                ${d.manufacturerHex ? `<div class="muted-xs mt-4" style="color:#7dd3fc">HEX: ${esc(d.manufacturerHex)}</div>` : ''}
              </div>
            `
            )
            .join('');

    const logs = bleState.packetLogs || [];
    $('bleLogsConsole').textContent = logs.length ? logs.join('\n') : 'Chưa có gói tin BLE...';
  }

  // ==================== SHEETS & MODALS ====================
  function openSheet(id) {
    $(id)?.classList.remove('hidden');
    if (id === 'sheetBleMeasure' || id === 'sheetBleSniffer') {
      postNative('bleStartScan');
      postNative('bleGetSnapshot');
    } else if (id === 'sheetManualWeight') {
      $('manualWeightDateInput').value = toDateKey(new Date());
      const cur = state.readings[0] ? Number(state.readings[0].weightKg) : 80.0;
      $('manualWeightKgInput').value = cur.toFixed(2);
    } else if (id === 'sheetFoodPicker') {
      renderFoodPickerList('');
      $('foodPickerSearch').value = '';
    } else if (id === 'sheetAlarmEditor') {
      renderAlarmWeekdayChips();
    } else if (id === 'sheetLogin') {
      $('loginServerUrl').value = serverBaseUrl;
      $('loginUser').value = savedUsername || 'admin';
      $('loginPass').value = savedPassword || '';
      $('mobileLoginErr').classList.add('hidden');
    }
  }

  function closeSheet(id) {
    $(id)?.classList.add('hidden');
  }

  function renderFoodPickerList(query) {
    const q = String(query || '').trim().toLowerCase();
    const list = state.foods.filter((f) => !q || f.name.toLowerCase().includes(q));
    const slotTitle = (SLOT_META[pickerTargetSlot] || {}).title || pickerTargetSlot;
    $('foodPickerHeading').textContent = `Thêm vào ${slotTitle}`;

    $('foodPickerList').innerHTML =
      list.length === 0
        ? '<div class="muted-xs">Không tìm thấy món phù hợp.</div>'
        : list
            .map(
              (f) => `
              <div class="sub-slot-box row-between">
                <div style="flex:1;min-width:0">
                  <strong>${esc(f.name)}</strong>
                  <div class="muted-xs">${f.baseAmount} ${esc(f.unit)} • ${f.kcal} kcal • ${f.protein}g Đạm</div>
                </div>
                <button class="chip-action primary-mint" data-act="pickFoodItem" data-id="${esc(f.id)}">+ Chọn</button>
              </div>
            `
            )
            .join('');
  }

  function renderAlarmWeekdayChips() {
    $('alarmWeekdayChips').innerHTML = WEEKDAYS_ORDER.map(
      (w) =>
        `<button type="button" class="wd-chip ${editingAlarmWeekdays.includes(w.id) ? 'active' : ''}" data-wd="${w.id}">${w.short}</button>`
    ).join('');
  }

  // ==================== RECEIVE EVENTS FROM NATIVE SWIFT ====================
  window.onHealthyBarNativeEvent = function (type, data) {
    if (!data) return;
    if (type === 'bleSnapshot') {
      bleState = { ...bleState, ...data };
      renderBleUi();
    } else if (type === 'bleReadingLocked' && data.reading) {
      const r = data.reading;
      state.readings = [r, ...state.readings.filter((x) => x.id !== r.id)];
      persistStateCache();
      renderHomeTab();
      renderBleUi();
      showToast(`✅ Đã chốt cân: ${Number(r.weightKg).toFixed(2)} kg!`);
      enqueueOrSendMutation({ type: 'reading', reading: r });
    } else if (type === 'nativeAlarmsState') {
      nativeAlarmState = { ...nativeAlarmState, ...data };
      renderAlarmsAndSounds();
    } else if (type === 'capturedPhoto') {
      if (typeof window.__hbPhotoCallback === 'function') {
        window.__hbPhotoCallback(data);
      }
    } else if (type === 'toast' && data.message) {
      showToast(data.message);
    }
  };

  // ==================== BROWSER SIMULATION FALLBACK ====================
  function runBrowserBleSimulation() {
    let step = 0;
    const samples = [45.2, 68.4, 78.95, 78.6, 78.6];
    bleState.isWeightLocked = false;
    const iv = setInterval(() => {
      if (step < samples.length - 1) {
        bleState.liveWeightKg = samples[step];
        bleState.statusMessage = 'Đang cân mô phỏng... Giữ yên trên mặt cân';
        bleState.activeRawHex = 'C0 11 1E B4 00 00 00 04 AA BB CC DD EE FF';
        renderBleUi();
        step++;
      } else {
        clearInterval(iv);
        const finalKg = samples[samples.length - 1];
        bleState.liveWeightKg = finalKg;
        bleState.liveImpedanceOhm = 495;
        bleState.isWeightLocked = true;
        bleState.statusMessage = `Đã chốt thành công: ${finalKg.toFixed(2)} kg (495 Ω)`;
        bleState.activeRawHex = 'C0 11 1E B4 01 EF 00 05 AA BB CC DD EE FF';
        const reading = {
          id: uuid(),
          timestamp: new Date().toISOString(),
          weightKg: finalKg,
          impedanceOhm: 495,
          protocolVariant: 'Mô phỏng (Demo)',
          deviceName: 'OKOK Demo Scale',
          hardwareId: 'DEMO',
          rawHex: bleState.activeRawHex
        };
        window.onHealthyBarNativeEvent('bleReadingLocked', { reading });
      }
    }, 420);
  }

  // ==================== DOM EVENT WIRING ====================
  function bindEvents() {
    // OTA Banner & Manual Check
    $('applyOtaNowBtn')?.addEventListener('click', () => applyOtaUpdateNow());
    $('btnCheckOtaManual')?.addEventListener('click', () => {
      haptic('light');
      checkOtaVersion(true);
    });

    // Bottom Tab Bar
    document.querySelectorAll('.tabbar-btn[data-tab]').forEach((btn) => {
      btn.addEventListener('click', () => {
        haptic('light');
        activeTab = btn.dataset.tab;
        document.querySelectorAll('.tabbar-btn').forEach((b) => b.classList.toggle('active', b === btn));
        document.querySelectorAll('.tab-page').forEach((p) => p.classList.toggle('active', p.id === `tab-${activeTab}`));
        $('appScroll').scrollTop = 0;
      });
    });

    // Close bottom sheets
    document.querySelectorAll('[data-close]').forEach((el) => {
      el.addEventListener('click', () => closeSheet(el.dataset.close));
    });

    // Top Header & Sync Bar
    $('btnOpenManualWeight')?.addEventListener('click', () => openSheet('sheetManualWeight'));
    $('btnOpenBleMeasure')?.addEventListener('click', () => openSheet('sheetBleMeasure'));
    $('btnOpenBleFromSettings')?.addEventListener('click', () => openSheet('sheetBleMeasure'));
    $('btnOpenBleSniffer')?.addEventListener('click', () => openSheet('sheetBleSniffer'));
    $('btnOpenLoginModal')?.addEventListener('click', () => openSheet('sheetLogin'));

    $('btnSyncBar')?.addEventListener('click', () => {
      haptic('light');
      if (!authToken && !savedPassword) {
        openSheet('sheetLogin');
      } else {
        syncWithServer(false);
      }
    });

    // Chart mode & month switcher
    document.querySelectorAll('.seg-mini-btn[data-chartmode]').forEach((btn) => {
      btn.addEventListener('click', () => {
        chartMode = btn.dataset.chartmode;
        document.querySelectorAll('.seg-mini-btn').forEach((b) => b.classList.toggle('active', b === btn));
        renderHomeTab();
      });
    });

    $('btnPrevChartMonth')?.addEventListener('click', () => {
      chartMonth--;
      if (chartMonth < 0) {
        chartMonth = 11;
        chartYear--;
      }
      renderHomeTab();
    });

    $('btnNextChartMonth')?.addEventListener('click', () => {
      chartMonth++;
      if (chartMonth > 11) {
        chartMonth = 0;
        chartYear++;
      }
      renderHomeTab();
    });

    // Tomorrow Prep Done Toggle
    $('btnToggleTomorrowPrep')?.addEventListener('click', () => {
      haptic('medium');
      const tmr = new Date();
      tmr.setDate(tmr.getDate() + 1);
      const key = toDateKey(tmr);
      const plan = getDayPlan(key);
      plan.prepDone = !plan.prepDone;
      state.days[key] = plan;
      persistStateCache();
      syncNativeProfileAndNotifications();
      renderHomeTab();
      enqueueOrSendMutation({
        type: 'quickDay',
        date: key,
        body: { action: 'setPrepDone', prepDone: plan.prepDone }
      });
    });

    // Water buttons
    document.querySelectorAll('[data-water]').forEach((btn) => {
      btn.addEventListener('click', () => {
        haptic('light');
        const delta = Number(btn.dataset.water || 0);
        const key = toDateKey(new Date());
        const plan = getDayPlan(key);
        plan.waterMl = Math.max(0, Math.min(8000, Number(plan.waterMl || 0) + delta));
        state.days[key] = plan;
        persistStateCache();
        renderHomeTab();
        enqueueOrSendMutation({
          type: 'quickDay',
          date: key,
          body: { action: 'setWaterMl', waterMl: plan.waterMl }
        });
      });
    });

    // Plan 4 sub-tabs
    document.querySelectorAll('.seg4-btn[data-plantab]').forEach((btn) => {
      btn.addEventListener('click', () => {
        haptic('light');
        activePlanSubTab = btn.dataset.plantab;
        document.querySelectorAll('.seg4-btn').forEach((b) => b.classList.toggle('active', b === btn));
        renderPlanTab();
      });
    });

    $('planDateInput')?.addEventListener('change', (e) => {
      if (e.target.value) {
        selectedPlanDate = e.target.value;
        renderPlanTab();
      }
    });

    $('planQuickDateStrip')?.addEventListener('click', (e) => {
      const btn = e.target.closest('[data-pickdate]');
      if (!btn) return;
      haptic('light');
      selectedPlanDate = btn.dataset.pickdate;
      renderPlanTab();
    });

    // Workout plan form edits
    const saveCurrentWorkoutEdits = () => {
      const plan = getDayPlan(selectedPlanDate);
      plan.workout.isRestDay = $('planRestDayCheck').checked;
      plan.workout.focusTitle = $('planWorkoutFocusInput').value.trim();
      plan.workout.remindEnabled = $('planWorkoutRemindCheck').checked;
      const [hh, mm] = String($('planWorkoutTimeInput').value || '18:30').split(':').map(Number);
      plan.workout.remindHour = Number.isFinite(hh) ? hh : 18;
      plan.workout.remindMinute = Number.isFinite(mm) ? mm : 30;
      state.days[selectedPlanDate] = plan;
      persistStateCache();
      syncNativeProfileAndNotifications();
      renderPlanTab();
      renderHomeTab();
      enqueueOrSendMutation({ type: 'putDay', date: selectedPlanDate, plan });
    };

    $('planRestDayCheck')?.addEventListener('change', saveCurrentWorkoutEdits);
    $('planWorkoutFocusInput')?.addEventListener('change', saveCurrentWorkoutEdits);
    $('planWorkoutRemindCheck')?.addEventListener('change', saveCurrentWorkoutEdits);
    $('planWorkoutTimeInput')?.addEventListener('change', saveCurrentWorkoutEdits);

    $('btnOpenAddWorkoutTask')?.addEventListener('click', () => {
      const title = window.prompt('Tên bài tập (VD: Đẩy ngực tạ đơn / Squat):');
      if (!title || !title.trim()) return;
      const detail = window.prompt('Số hiệp & lần (VD: 4 hiệp × 10 lần):', '4 hiệp × 10 lần') || '';
      const plan = getDayPlan(selectedPlanDate);
      plan.workout.tasks.push({ id: uuid(), title: title.trim(), detail: detail.trim(), done: false });
      state.days[selectedPlanDate] = plan;
      persistStateCache();
      renderPlanTab();
      renderHomeTab();
      enqueueOrSendMutation({ type: 'putDay', date: selectedPlanDate, plan });
    });

    // Grocery reset
    $('btnResetMobileGrocery')?.addEventListener('click', () => {
      saveJson(LS_GROCERY, []);
      renderGroceryAndPortions();
      showToast('Đã làm mới danh sách đi chợ tuần mới');
    });

    // Save Targets
    $('btnSaveTargets')?.addEventListener('click', () => {
      haptic('medium');
      state.settings = {
        ...state.settings,
        phaseTitle: $('targetPhaseInput').value.trim(),
        heightCm: Number($('targetHeightInput').value) || 178,
        targetWeightKg: Number($('targetWeightInput').value) || 73,
        dailyKcal: Number($('targetKcalInput').value) || 1900,
        waterGoalMl: Number($('targetWaterInput').value) || 2800,
        proteinGrams: Number($('targetProtInput').value) || 145,
        carbGrams: Number($('targetCarbInput').value) || 185,
        fatGrams: Number($('targetFatInput').value) || 58
      };
      persistStateCache();
      syncNativeProfileAndNotifications();
      renderAll();
      enqueueOrSendMutation({ type: 'putSettings', settings: state.settings });
      showToast('✅ Đã lưu mục tiêu dinh dưỡng!');
    });

    // Smart Workday Notification Toggles
    const saveNotifPrefs = () => {
      const [lh, lm] = String($('notifLeaveWorkTime').value || '17:50').split(':').map(Number);
      const [eh, em] = String($('notifEveningPrepTime').value || '20:30').split(':').map(Number);
      state.settings = {
        ...state.settings,
        leaveWorkRemindEnabled: $('notifLeaveWorkCheck').checked,
        leaveWorkHour: Number.isFinite(lh) ? lh : 17,
        leaveWorkMinute: Number.isFinite(lm) ? lm : 50,
        eveningPrepRemindEnabled: $('notifEveningPrepCheck').checked,
        eveningPrepHour: Number.isFinite(eh) ? eh : 20,
        eveningPrepMinute: Number.isFinite(em) ? em : 30,
        officeWaterRemindEnabled: $('notifWaterCheck').checked
      };
      persistStateCache();
      syncNativeProfileAndNotifications();
      enqueueOrSendMutation({ type: 'putSettings', settings: state.settings });
      showToast('🔔 Đã cập nhật lịch nhắc thông minh trên iPhone');
    };
    ['notifLeaveWorkCheck', 'notifLeaveWorkTime', 'notifEveningPrepCheck', 'notifEveningPrepTime', 'notifWaterCheck'].forEach((id) => {
      $(id)?.addEventListener('change', saveNotifPrefs);
    });

    // Food Picker Search
    $('foodPickerSearch')?.addEventListener('input', (e) => renderFoodPickerList(e.target.value));

    // Manual Weight Save
    $('btnSaveManualWeight')?.addEventListener('click', () => {
      const kg = Number($('manualWeightKgInput').value);
      if (!Number.isFinite(kg) || kg < 20 || kg > 250) {
        showToast('Số cân không hợp lệ');
        return;
      }
      const dtStr = $('manualWeightDateInput').value || toDateKey(new Date());
      const nowTime = new Date();
      const [yy, mm, dd] = dtStr.split('-').map(Number);
      const ts = new Date(yy, mm - 1, dd, nowTime.getHours(), nowTime.getMinutes(), nowTime.getSeconds()).toISOString();

      const reading = {
        id: uuid(),
        timestamp: ts,
        weightKg: Math.round(kg * 100) / 100,
        impedanceOhm: null,
        protocolVariant: 'Nhập thủ công',
        deviceName: 'Nhập tay',
        hardwareId: 'MANUAL',
        rawHex: ''
      };
      state.readings = [reading, ...state.readings];
      persistStateCache();
      closeSheet('sheetManualWeight');
      renderHomeTab();
      haptic('success');
      showToast(`✅ Đã lưu mốc cân ${reading.weightKg.toFixed(2)} kg`);
      enqueueOrSendMutation({ type: 'reading', reading });
    });

    // BLE Controls
    $('btnResetBleSession')?.addEventListener('click', () => {
      haptic('light');
      if (!postNative('bleResetSession')) {
        bleState.liveWeightKg = 0;
        bleState.isWeightLocked = false;
        bleState.activeRawHex = '';
        renderBleUi();
      }
    });

    $('btnSimulateBle')?.addEventListener('click', () => {
      haptic('medium');
      if (!postNative('bleSimulate')) {
        runBrowserBleSimulation();
      }
    });

    $('bleShowAllToggle')?.addEventListener('change', (e) => {
      bleState.showAllBleDevices = e.target.checked;
      postNative('bleSetShowAll', { showAll: e.target.checked });
    });

    $('btnUnbindBleScale')?.addEventListener('click', () => {
      postNative('bleUnbind');
      showToast('Đã gỡ khóa MAC cân cố định');
    });

    $('btnCopyBleLogs')?.addEventListener('click', () => {
      const txt = (bleState.packetLogs || []).join('\n');
      if (!postNative('copyClipboard', { text: txt })) {
        navigator.clipboard?.writeText(txt).catch(() => {});
      }
      showToast('📋 Đã sao chép nhật ký BLE');
    });

    // Alarms & Custom Audio
    $('btnOpenAddAlarm')?.addEventListener('click', () => {
      editingAlarmWeekdays = [2, 3, 4, 5, 6, 7];
      openSheet('sheetAlarmEditor');
    });

    $('alarmWeekdayChips')?.addEventListener('click', (e) => {
      const btn = e.target.closest('[data-wd]');
      if (!btn) return;
      const wd = Number(btn.dataset.wd);
      if (editingAlarmWeekdays.includes(wd)) {
        editingAlarmWeekdays = editingAlarmWeekdays.filter((x) => x !== wd);
      } else {
        editingAlarmWeekdays.push(wd);
      }
      renderAlarmWeekdayChips();
    });

    $('btnSaveAlarm')?.addEventListener('click', () => {
      const [hh, mm] = String($('alarmTimeInput').value || '06:15').split(':').map(Number);
      const newAlarm = {
        id: uuid(),
        hour: Number.isFinite(hh) ? hh : 6,
        minute: Number.isFinite(mm) ? mm : 15,
        label: $('alarmLabelInput').value.trim() || 'Báo thức HealthyBar',
        repeatWeekdays: [...editingAlarmWeekdays],
        isEnabled: true,
        soundId: $('alarmSoundSelect').value || null,
        snoozeEnabled: true
      };
      nativeAlarmState.alarms = [...(nativeAlarmState.alarms || []), newAlarm];
      if (!postNative('saveAlarms', { alarms: nativeAlarmState.alarms })) {
        saveJson(LS_WEB_ALARMS, nativeAlarmState.alarms);
      }
      renderAlarmsAndSounds();
      closeSheet('sheetAlarmEditor');
      showToast(`⏰ Đã đặt báo thức ${pad2(newAlarm.hour)}:${pad2(newAlarm.minute)}`);
    });

    $('btnImportMp3Native')?.addEventListener('click', () => {
      if (!postNative('pickCustomAudio')) {
        showToast('Tính năng nạp chuông .mp3 hoạt động trực tiếp trên App iPhone!');
      }
    });

    $('btnRecordVoiceNative')?.addEventListener('click', () => {
      if (!isNativeIos()) {
        showToast('Tính năng thu âm chuông hoạt động trực tiếp trên App iPhone!');
        return;
      }
      if (nativeAlarmState.isRecordingVoice) {
        const title = window.prompt('Đặt tên bản ghi âm báo thức:', 'Ghi âm đánh thức sáng') || 'Ghi âm báo thức';
        postNative('finishVoiceRecord', { title });
      } else {
        postNative('startVoiceRecord');
      }
    });

    // Login Form
    $('mobileLoginForm')?.addEventListener('submit', async (e) => {
      e.preventDefault();
      const errBox = $('mobileLoginErr');
      errBox.classList.add('hidden');
      const nextUrl = cleanUrl($('loginServerUrl').value);
      const user = $('loginUser').value.trim();
      const pass = $('loginPass').value;

      try {
        const res = await fetchWithTimeout(
          `${nextUrl}/api/auth/login`,
          {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ username: user, password: pass })
          },
          9000
        );
        const data = await res.json().catch(() => ({}));
        if (!res.ok || !data.token) {
          errBox.textContent = data.error || 'Sai tài khoản hoặc mật khẩu';
          errBox.classList.remove('hidden');
          return;
        }

        serverBaseUrl = nextUrl;
        authToken = data.token;
        savedUsername = data.username || user;
        savedPassword = pass;

        localStorage.setItem(LS_SERVER_URL, serverBaseUrl);
        localStorage.setItem(LS_TOKEN, authToken);
        localStorage.setItem(LS_SAVED_USER, savedUsername);
        localStorage.setItem(LS_SAVED_PASS, savedPassword);

        postNative('saveCredentials', {
          serverBaseURL: serverBaseUrl,
          username: savedUsername,
          password: savedPassword,
          authToken
        });

        closeSheet('sheetLogin');
        showToast('✅ Đăng nhập & kích hoạt tự động đồng bộ thành công!');
        await syncWithServer(false);
      } catch (err) {
        errBox.textContent = 'Không kết nối được tới Server: hãy kiểm tra mạng hoặc tên miền.';
        errBox.classList.remove('hidden');
      }
    });

    // Delegated Click Actions across dynamic lists
    document.body.addEventListener('click', (e) => {
      const actEl = e.target.closest('[data-act]');
      if (!actEl) return;
      const act = actEl.dataset.act;

      if (act === 'toggleMealItem') {
        haptic('light');
        const todayKey = toDateKey(new Date());
        const plan = getDayPlan(todayKey);
        let nextDone = false;
        for (const sl of plan.meals || []) {
          for (const it of sl.items || []) {
            if (it.id === actEl.dataset.id) {
              it.done = !it.done;
              nextDone = it.done;
            }
          }
        }
        state.days[todayKey] = plan;
        persistStateCache();
        renderHomeTab();
        enqueueOrSendMutation({
          type: 'quickDay',
          date: todayKey,
          body: { action: 'toggleMealItem', itemId: actEl.dataset.id, done: nextDone }
        });
      } else if (act === 'toggleMealSlot') {
        haptic('medium');
        const todayKey = toDateKey(new Date());
        const plan = getDayPlan(todayKey);
        const slot = (plan.meals || []).find((s) => s.slotType === actEl.dataset.slot);
        if (!slot || !slot.items.length) return;
        const nextDone = !slot.items.every((i) => i.done);
        slot.items.forEach((i) => (i.done = nextDone));
        state.days[todayKey] = plan;
        persistStateCache();
        renderHomeTab();
        enqueueOrSendMutation({
          type: 'quickDay',
          date: todayKey,
          body: { action: 'toggleMealSlot', slotType: slot.slotType, done: nextDone }
        });
      } else if (act === 'toggleWorkoutTask') {
        haptic('light');
        const todayKey = toDateKey(new Date());
        const plan = getDayPlan(todayKey);
        let nextDone = false;
        for (const t of plan.workout?.tasks || []) {
          if (t.id === actEl.dataset.id) {
            t.done = !t.done;
            nextDone = t.done;
          }
        }
        state.days[todayKey] = plan;
        persistStateCache();
        renderHomeTab();
        enqueueOrSendMutation({
          type: 'quickDay',
          date: todayKey,
          body: { action: 'toggleWorkoutTask', taskId: actEl.dataset.id, done: nextDone }
        });
      } else if (act === 'openFoodPicker') {
        pickerTargetSlot = actEl.dataset.slot || 'breakfast';
        openSheet('sheetFoodPicker');
      } else if (act === 'pickFoodItem') {
        const food = state.foods.find((f) => f.id === actEl.dataset.id);
        if (!food) return;
        const plan = getDayPlan(selectedPlanDate);
        const slot = (plan.meals || []).find((s) => s.slotType === pickerTargetSlot);
        if (!slot) return;
        slot.items.push({
          id: uuid(),
          foodId: food.id,
          foodName: food.name,
          unit: food.unit,
          baseAmount: food.baseAmount,
          amount: food.baseAmount,
          kcalPerBase: food.kcal,
          proteinPerBase: food.protein,
          carbPerBase: food.carb,
          fatPerBase: food.fat,
          done: false
        });
        state.days[selectedPlanDate] = plan;
        persistStateCache();
        syncNativeProfileAndNotifications();
        closeSheet('sheetFoodPicker');
        renderPlanTab();
        renderHomeTab();
        showToast(`+ Đã thêm ${food.name}`);
        enqueueOrSendMutation({ type: 'putDay', date: selectedPlanDate, plan });
      } else if (act === 'delFoodEntry') {
        const plan = getDayPlan(selectedPlanDate);
        const slot = (plan.meals || []).find((s) => s.slotType === actEl.dataset.slot);
        if (!slot) return;
        slot.items = slot.items.filter((i) => i.id !== actEl.dataset.id);
        state.days[selectedPlanDate] = plan;
        persistStateCache();
        syncNativeProfileAndNotifications();
        renderPlanTab();
        renderHomeTab();
        enqueueOrSendMutation({ type: 'putDay', date: selectedPlanDate, plan });
      } else if (act === 'delWorkoutTask') {
        const plan = getDayPlan(selectedPlanDate);
        plan.workout.tasks = (plan.workout.tasks || []).filter((t) => t.id !== actEl.dataset.id);
        state.days[selectedPlanDate] = plan;
        persistStateCache();
        renderPlanTab();
        renderHomeTab();
        enqueueOrSendMutation({ type: 'putDay', date: selectedPlanDate, plan });
      } else if (act === 'toggleGrocery') {
        haptic('light');
        const arr = new Set(loadJson(LS_GROCERY, []));
        if (arr.has(actEl.dataset.id)) arr.delete(actEl.dataset.id);
        else arr.add(actEl.dataset.id);
        saveJson(LS_GROCERY, Array.from(arr));
        renderGroceryAndPortions();
      } else if (act === 'toggleAlarm') {
        const id = actEl.dataset.id;
        nativeAlarmState.alarms = (nativeAlarmState.alarms || []).map((a) =>
          a.id === id ? { ...a, isEnabled: Boolean(actEl.checked) } : a
        );
        if (!postNative('saveAlarms', { alarms: nativeAlarmState.alarms })) {
          saveJson(LS_WEB_ALARMS, nativeAlarmState.alarms);
        }
      } else if (act === 'deleteAlarm') {
        const id = actEl.dataset.id;
        nativeAlarmState.alarms = (nativeAlarmState.alarms || []).filter((a) => a.id !== id);
        if (!postNative('saveAlarms', { alarms: nativeAlarmState.alarms })) {
          saveJson(LS_WEB_ALARMS, nativeAlarmState.alarms);
        }
        renderAlarmsAndSounds();
      } else if (act === 'previewSound') {
        postNative('previewSound', { id: actEl.dataset.id });
      } else if (act === 'deleteSound') {
        postNative('deleteSound', { id: actEl.dataset.id });
      } else if (act === 'bindBleDevice') {
        postNative('bleBindDevice', { id: actEl.dataset.id });
        showToast('🔒 Đã khóa cố định chiếc cân này');
      } else if (act === 'connectBleGatt') {
        postNative('bleConnectGatt', { id: actEl.dataset.id });
      }
    });

    // Food amount input change
    document.body.addEventListener('change', (e) => {
      const inp = e.target;
      if (inp && inp.dataset && inp.dataset.act === 'editFoodAmt') {
        const val = Number(inp.value);
        if (!Number.isFinite(val) || val <= 0) return;
        const plan = getDayPlan(selectedPlanDate);
        const slot = (plan.meals || []).find((s) => s.slotType === inp.dataset.slot);
        const item = slot && slot.items.find((i) => i.id === inp.dataset.id);
        if (!item) return;
        item.amount = val;
        state.days[selectedPlanDate] = plan;
        persistStateCache();
        renderPlanTab();
        renderHomeTab();
        enqueueOrSendMutation({ type: 'putDay', date: selectedPlanDate, plan });
      }
    });
  }

  // ==================== BOOTSTRAP ====================
  function init() {
    if ('serviceWorker' in navigator && /^https?:/.test(window.location.protocol)) {
      navigator.serviceWorker.register('/mobile/sw.js', { scope: '/mobile/' }).catch(() => {});
    }

    bindEvents();
    renderAll();

    // Ask native iOS shell for initial BLE & Alarm/Sound state
    if (isNativeIos()) {
      postNative('getAlarmsAndSounds');
      postNative('bleGetSnapshot');
    }

    // Immediate OTA check + Server sync
    checkOtaVersion(false);
    syncWithServer(true);

    // Periodic background sync & OTA live-update watcher
    setInterval(() => {
      if (document.visibilityState === 'visible') {
        syncWithServer(true);
        checkOtaVersion(false);
      }
    }, 22000);

    document.addEventListener('visibilitychange', () => {
      if (document.visibilityState === 'visible') {
        syncWithServer(true);
        checkOtaVersion(false);
      }
    });

    window.addEventListener('online', () => {
      syncWithServer(true);
      checkOtaVersion(false);
    });
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }
})();
