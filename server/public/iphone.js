if (new URLSearchParams(window.location.search).get('embed') === '1') {
  document.body.classList.add('embedded');
}

const sim = {
  settings: {},
  foods: [],
  days: {},
  readings: [],
  chartYear: new Date().getFullYear(),
  chartMonth: new Date().getMonth(),
  chartMode: 'kg',
  planSelectedDate: fmtKey(new Date(Date.now() + 86400000)),
  alarms: [
    { id: 'a1', time: '06:15', label: 'Dậy cân sáng & Đi làm', days: 'T2 – T7', enabled: true }
  ],
  customAudioUrl: null,
  audioCtx: null,
  playingAudio: null
};

function fmtKey(d) {
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
}

function parseKey(s) {
  const [y, m, d] = s.split('-').map(Number);
  return new Date(y, m - 1, d);
}

function weekdayVN(d) {
  return ['Chủ Nhật', 'Thứ 2', 'Thứ 3', 'Thứ 4', 'Thứ 5', 'Thứ 6', 'Thứ 7'][d.getDay()];
}

function shortWeekdayVN(d) {
  return ['CN', 'T2', 'T3', 'T4', 'T5', 'T6', 'T7'][d.getDay()];
}

async function api(url, opts = {}) {
  const token = localStorage.getItem('hb_auth_token') || '';
  const r = await fetch(url, {
    ...opts,
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
      ...(opts.headers || {})
    }
  });
  if (r.status === 401) {
    throw new Error('Unauthorized');
  }
  return r.json();
}

function getDay(dateKey) {
  if (!sim.days[dateKey]) {
    sim.days[dateKey] = {
      date: dateKey,
      prepDone: false,
      waterMl: 0,
      meals: [
        { slotType: 'breakfast', hour: 7, minute: 15, notifyEnabled: true, items: [] },
        { slotType: 'lunch', hour: 12, minute: 0, notifyEnabled: true, items: [] },
        { slotType: 'snack', hour: 15, minute: 30, notifyEnabled: false, items: [] },
        { slotType: 'dinner', hour: 19, minute: 0, notifyEnabled: true, items: [] }
      ],
      workout: { focusTitle: '', isRestDay: false, remindHour: 18, remindMinute: 30, remindEnabled: true, tasks: [] }
    };
  }
  return sim.days[dateKey];
}

async function syncFromServer() {
  try {
    const data = await api('/api/state');
    sim.settings = data.settings || {};
    sim.foods = data.foods || [];
    sim.days = data.days || {};
    sim.readings = data.readings || [];
    const now = new Date();
    document.getElementById('iosSyncLabel').textContent =
      `Đã đồng bộ Server lúc ${now.toLocaleTimeString('vi-VN')}`;
    renderAll();
  } catch {
    document.getElementById('iosSyncLabel').textContent = 'Mất kết nối Server';
  }
}

function renderAll() {
  const now = new Date();
  document.getElementById('iosClock').textContent =
    now.toLocaleTimeString('vi-VN', { hour: '2-digit', minute: '2-digit' });
  document.getElementById('homeDateSub').textContent =
    `${weekdayVN(now)}, ${now.toLocaleDateString('vi-VN')}`;

  renderHomeChart();
  renderHomeTomorrowPrep();
  renderHomeWater();
  renderHomeWorkout();
  renderHomeDiet();
  renderPlanTab();
  renderAlarmsTab();
}

// 1. Monthly Chart
function renderHomeChart() {
  const s = sim.settings;
  const hm = Math.max(1.0, (s.heightCm || 170) / 100);
  const latest = sim.readings[0];
  document.getElementById('homeCurrentWeight').textContent = latest ? Number(latest.weightKg).toFixed(2) : '--.--';

  if (latest) {
    const bmi = (latest.weightKg / (hm * hm)).toFixed(1);
    const cat = bmi < 18.5 ? 'Thiếu cân' : (bmi < 23 ? 'Chuẩn đẹp' : 'Thừa cân');
    document.getElementById('homeBmiBadge').textContent = `BMI ${bmi} • ${cat}`;
  } else {
    document.getElementById('homeBmiBadge').textContent = 'BMI --';
  }

  document.getElementById('homeTargetLabel').textContent = `Mục tiêu: ${Number(s.targetWeightKg || 65).toFixed(1)} kg`;

  const y = sim.chartYear;
  const m = sim.chartMonth;
  document.getElementById('iosChartMonthLabel').textContent =
    `Biểu đồ ngày • Tháng ${String(m + 1).padStart(2, '0')} / ${y}`;

  const byDay = {};
  for (const r of sim.readings) {
    const dt = new Date(r.timestamp);
    if (dt.getFullYear() === y && dt.getMonth() === m) {
      const day = dt.getDate();
      if (!byDay[day]) byDay[day] = r;
    }
  }

  const days = Object.keys(byDay).map(Number).sort((a, b) => a - b);
  const pts = days.map((d) => ({
    day: d,
    kg: byDay[d].weightKg,
    bmi: Math.round((byDay[d].weightKg / (hm * hm)) * 10) / 10
  }));

  const deltaEl = document.getElementById('homeDeltaLabel');
  if (pts.length >= 2) {
    const diff = (pts[pts.length - 1].kg - pts[0].kg).toFixed(2);
    deltaEl.textContent = `Trong tháng: ${diff > 0 ? '+' : ''}${diff} kg`;
  } else {
    deltaEl.textContent = '';
  }

  const area = document.getElementById('iosMonthlyChartArea');
  const chips = document.getElementById('iosDailyChips');
  chips.innerHTML = '';

  if (pts.length === 0) {
    area.innerHTML = `<div style="text-align:center;padding:38px 8px;font-size:11.5px;color:#94a3b8">Chưa có dữ liệu cân trong tháng này.<br/>Bấm <strong>⚖️ Cân BLE</strong> hoặc <strong>＋</strong> để test ngay!</div>`;
    return;
  }

  const targetVal = sim.chartMode === 'bmi'
    ? Math.round(((s.targetWeightKg || 65) / (hm * hm)) * 10) / 10
    : Number(s.targetWeightKg || 65);

  const vals = pts.map((p) => sim.chartMode === 'bmi' ? p.bmi : p.kg).concat([targetVal]);
  const minY = Math.min(...vals) - 1.2;
  const maxY = Math.max(...vals) + 1.2;
  const W = 320, H = 120, padL = 32, padR = 10, padT = 12, padB = 20;

  const xOf = (day) => padL + ((day - 1) / 30) * (W - padL - padR);
  const yOf = (v) => padT + (1 - (v - minY) / Math.max(0.5, maxY - minY)) * (H - padT - padB);

  const poly = pts.map((p) => `${xOf(p.day).toFixed(1)},${yOf(sim.chartMode === 'bmi' ? p.bmi : p.kg).toFixed(1)}`).join(' ');
  const ty = yOf(targetVal).toFixed(1);

  area.innerHTML = `
    <svg viewBox="0 0 ${W} ${H}" style="width:100%;height:auto">
      <line x1="${padL}" y1="${ty}" x2="${W - padR}" y2="${ty}" stroke="#38bdf8" stroke-dasharray="4,3" stroke-width="1.2"/>
      <polyline fill="none" stroke="#2deba8" stroke-width="2.4" points="${poly}" />
      ${pts.map((p) => `<circle cx="${xOf(p.day).toFixed(1)}" cy="${yOf(sim.chartMode === 'bmi' ? p.bmi : p.kg).toFixed(1)}" r="3.8" fill="#fff" stroke="#2deba8" stroke-width="2"/>`).join('')}
      <text x="2" y="${padT + 6}" fill="#94a3b8" font-size="9">${maxY.toFixed(1)}</text>
      <text x="2" y="${H - padB}" fill="#94a3b8" font-size="9">${minY.toFixed(1)}</text>
      <text x="${padL}" y="${H - 4}" fill="#64748b" font-size="8.5">Ng 1</text>
      <text x="${W / 2}" y="${H - 4}" fill="#64748b" font-size="8.5">Ng 15</text>
      <text x="${W - 30}" y="${H - 4}" fill="#64748b" font-size="8.5">Ng 30</text>
    </svg>
  `;

  for (const p of [...pts].reverse()) {
    const sp = document.createElement('span');
    sp.className = 'day-chip';
    sp.textContent = `Ng ${String(p.day).padStart(2, '0')}: ${p.kg.toFixed(2)}kg (BMI ${p.bmi})`;
    chips.appendChild(sp);
  }
}

// 2. Tomorrow Prep Card
function renderHomeTomorrowPrep() {
  const tmr = new Date(Date.now() + 86400000);
  const tmrKey = fmtKey(tmr);
  const plan = getDay(tmrKey);
  const carry = (plan.meals || []).filter((s) => s.slotType === 'breakfast' || s.slotType === 'lunch');

  let kcal = 0, prot = 0;
  const agg = new Map();
  for (const sl of carry) {
    for (const it of sl.items || []) {
      const r = (it.amount || 0) / (it.baseAmount || 1);
      kcal += Math.round((it.kcalPerBase || 0) * r);
      prot += (it.proteinPerBase || 0) * r;
      const k = `${it.foodName}|${it.unit}`;
      agg.set(k, { name: it.foodName, unit: it.unit, amt: (agg.get(k)?.amt || 0) + Number(it.amount) });
    }
  }

  document.getElementById('homePrepHeading').textContent =
    `💼 CHUẨN BỊ ĐI LÀM NGÀY MAI (${weekdayVN(tmr).toUpperCase()} ${String(tmr.getDate()).padStart(2, '0')}/${String(tmr.getMonth() + 1).padStart(2, '0')})`;
  document.getElementById('homePrepSub').textContent =
    `Khung 7:30 sáng – 18:00 chiều • ${kcal} kcal • ${Math.round(prot)}g Đạm`;

  const slotsEl = document.getElementById('homePrepSlots');
  const todayPlan = getDay(fmtKey(new Date()));
  const tonightDinnerNote = (todayPlan.meals || []).find((s) => s.slotType === 'dinner')?.note || '';
  const tonightBanner = tonightDinnerNote.includes('NẤU ĐÔI')
    ? `<div class="agg-box" style="background:rgba(251,191,36,0.18);color:#fde68a;margin-bottom:6px">${esc(tonightDinnerNote)}</div>`
    : '';

  slotsEl.innerHTML = tonightBanner + carry.map((sl) => {
    const title = sl.slotType === 'breakfast' ? '🌅 Bữa Sáng' : '🍱 Bữa Trưa';
    const time = `${String(sl.hour).padStart(2, '0')}:${String(sl.minute).padStart(2, '0')}`;
    const noteLine = sl.note ? `<div style="font-size:10.5px;color:#38bdf8;margin-top:2px">${esc(sl.note)}</div>` : '';
    const body = (sl.items || []).length === 0
      ? `<span style="color:#64748b">Chưa đặt món cho ngày mai</span>`
      : sl.items.map((i) => `• ${i.amount}${i.unit === 'g' || i.unit === 'ml' ? i.unit : ' ' + i.unit} ${esc(i.foodName)}`).join('<br/>');
    return `<div class="prep-slot-box"><strong>${title} (${time})</strong>${noteLine}<div style="margin-top:4px;color:#e2e8f0">${body}</div></div>`;
  }).join('');

  const aggEl = document.getElementById('homePrepAggregated');
  if (agg.size > 0) {
    aggEl.classList.remove('hidden');
    aggEl.innerHTML = `<strong>Tổng sơ chế tối nay:</strong> ` +
      Array.from(agg.values()).map((a) => `${a.amt}${a.unit === 'g' || a.unit === 'ml' ? a.unit : ' ' + a.unit} ${esc(a.name)}`).join(' • ');
  } else {
    aggEl.classList.add('hidden');
  }

  const btn = document.getElementById('homePrepTickBtn');
  btn.className = 'prep-tick-btn' + (plan.prepDone ? ' done' : '');
  document.getElementById('homePrepCheckIcon').textContent = plan.prepDone ? '☑' : '☐';
  document.getElementById('homePrepCheckText').textContent = plan.prepDone
    ? 'Đã chuẩn bị xong hộp ăn ngày mai (7:30 xách đi!)'
    : 'Tick khi đã chuẩn bị xong đồ ăn Sáng & Trưa mai';

  btn.onclick = async () => {
    await api(`/api/days/${tmrKey}/quick`, {
      method: 'PATCH',
      body: JSON.stringify({ action: 'setPrepDone', prepDone: !plan.prepDone })
    });
    syncFromServer();
  };
}

// 3. Water
function renderHomeWater() {
  const todayKey = fmtKey(new Date());
  const plan = getDay(todayKey);
  const goal = sim.settings.waterGoalMl || 2500;
  document.getElementById('homeWaterText').textContent = `${plan.waterMl || 0} / ${goal} ml`;
  document.getElementById('homeWaterBar').style.width = `${Math.min(100, ((plan.waterMl || 0) / goal) * 100)}%`;
}

document.querySelectorAll('.w-btn[data-water]').forEach((b) => {
  b.onclick = async () => {
    const todayKey = fmtKey(new Date());
    const plan = getDay(todayKey);
    const next = Math.max(0, (plan.waterMl || 0) + Number(b.dataset.water));
    await api(`/api/days/${todayKey}/quick`, {
      method: 'PATCH',
      body: JSON.stringify({ action: 'setWaterMl', waterMl: next })
    });
    syncFromServer();
  };
});

// 4. Today's Workout
function renderHomeWorkout() {
  const todayKey = fmtKey(new Date());
  const w = getDay(todayKey).workout || { tasks: [] };
  const tasks = w.tasks || [];
  const doneCnt = tasks.filter((t) => t.done).length;
  document.getElementById('homeWorkoutProgress').textContent = w.isRestDay ? 'Nghỉ' : `${doneCnt}/${tasks.length}`;

  const body = document.getElementById('homeWorkoutBody');
  if (w.isRestDay) {
    body.innerHTML = `<div style="font-size:12px;color:#2deba8">🛌 ${esc(w.focusTitle || 'Ngày nghỉ phục hồi cơ')}</div>`;
    return;
  }
  if (tasks.length === 0) {
    body.innerHTML = `<div class="sub-caption">Chưa có bài tập cho hôm nay (${todayKey}).</div>`;
    return;
  }

  body.innerHTML = `<div style="font-size:11.5px;color:#2deba8;margin-bottom:6px">Chủ đề: ${esc(w.focusTitle || 'Tập luyện')}</div>`;
  for (const t of tasks) {
    const row = document.createElement('div');
    row.className = 'check-row' + (t.done ? ' done' : '');
    row.innerHTML = `<span>${t.done ? '✅' : '⚪'}</span><span class="txt"><strong>${esc(t.title)}</strong> <small style="color:#94a3b8">${esc(t.detail || '')}</small></span>`;
    row.onclick = async () => {
      await api(`/api/days/${todayKey}/quick`, {
        method: 'PATCH',
        body: JSON.stringify({ action: 'toggleWorkoutTask', taskId: t.id })
      });
      syncFromServer();
    };
    body.appendChild(row);
  }
}

// 5. Today's Diet
function renderHomeDiet() {
  const todayKey = fmtKey(new Date());
  const plan = getDay(todayKey);
  let cKcal = 0, cP = 0, cC = 0, cF = 0;

  for (const sl of plan.meals || []) {
    for (const it of sl.items || []) {
      if (it.done) {
        const r = (it.amount || 0) / (it.baseAmount || 1);
        cKcal += Math.round((it.kcalPerBase || 0) * r);
        cP += (it.proteinPerBase || 0) * r;
        cC += (it.carbPerBase || 0) * r;
        cF += (it.fatPerBase || 0) * r;
      }
    }
  }

  const s = sim.settings;
  document.getElementById('homeDietHeading').textContent = `🍴 Thực đơn hôm nay (${s.phaseTitle || 'Diet'})`;
  document.getElementById('homeDietKcal').textContent = `${cKcal} / ${s.dailyKcal || 1900} kcal`;

  document.getElementById('homeMacroMiniGrid').innerHTML = `
    <div class="macro-mini-cell">Đạm: <strong>${Math.round(cP)}/${s.proteinGrams || 145}g</strong></div>
    <div class="macro-mini-cell">Carb: <strong>${Math.round(cC)}/${s.carbGrams || 185}g</strong></div>
    <div class="macro-mini-cell">Béo: <strong>${Math.round(cF)}/${s.fatGrams || 55}g</strong></div>
  `;

  const wrap = document.getElementById('homeDietSlots');
  wrap.innerHTML = '';
  const titles = { breakfast: 'Bữa Sáng', lunch: 'Bữa Trưa', snack: 'Bữa Phụ', dinner: 'Bữa Tối' };

  for (const sl of plan.meals || []) {
    const box = document.createElement('div');
    box.className = 'prep-slot-box';
    const time = `${String(sl.hour).padStart(2, '0')}:${String(sl.minute).padStart(2, '0')}`;
    const noteHtml = sl.note
      ? `<div style="font-size:10.5px;color:${sl.note.includes('NẤU ĐÔI') ? '#fbbf24' : '#38bdf8'};margin-bottom:5px">${esc(sl.note)}</div>`
      : '';
    box.innerHTML = `<div class="row-between" style="margin-bottom:4px"><strong>${titles[sl.slotType] || sl.slotType} • ${time}</strong></div>${noteHtml}`;

    for (const it of sl.items || []) {
      const r = document.createElement('div');
      r.className = 'check-row' + (it.done ? ' done' : '');
      const kcal = Math.round((it.kcalPerBase || 0) * ((it.amount || 0) / (it.baseAmount || 1)));
      r.innerHTML = `<span>${it.done ? '✅' : '⚪'}</span><span class="txt" style="flex:1">${it.amount}${it.unit === 'g' || it.unit === 'ml' ? it.unit : ' ' + it.unit} ${esc(it.foodName)}</span><small style="color:#94a3b8">${kcal} kcal</small>`;
      r.onclick = async () => {
        await api(`/api/days/${todayKey}/quick`, {
          method: 'PATCH',
          body: JSON.stringify({ action: 'toggleMealItem', itemId: it.id })
        });
        syncFromServer();
      };
      box.appendChild(r);
    }
    wrap.appendChild(box);
  }
}

// Tab 2: Date Plan View
function renderPlanTab() {
  document.getElementById('iosPlanDatePicker').value = sim.planSelectedDate;
  const strip = document.getElementById('iosDateStrip');
  strip.innerHTML = '';

  for (let off = -1; off <= 8; off++) {
    const d = new Date(Date.now() + off * 86400000);
    const k = fmtKey(d);
    const btn = document.createElement('button');
    btn.className = 'd-pill' + (k === sim.planSelectedDate ? ' active' : '');
    const lbl = off === 0 ? 'Nay' : (off === 1 ? 'Mai' : shortWeekdayVN(d));
    btn.innerHTML = `<div>${lbl}</div><div style="font-size:13px;font-weight:800">${d.getDate()}</div>`;
    btn.onclick = () => {
      sim.planSelectedDate = k;
      renderPlanTab();
    };
    strip.appendChild(btn);
  }

  const plan = getDay(sim.planSelectedDate);
  let kcal = 0;
  for (const sl of plan.meals || []) {
    for (const it of sl.items || []) {
      kcal += Math.round((it.kcalPerBase || 0) * ((it.amount || 0) / (it.baseAmount || 1)));
    }
  }
  document.getElementById('iosPlanDayTitle').textContent = `Thực đơn ${sim.planSelectedDate}`;
  document.getElementById('iosPlanDayKcal').textContent = `${kcal} kcal`;

  const titles = { breakfast: '🌅 Bữa Sáng', lunch: '🍱 Bữa Trưa', snack: '🍎 Bữa Phụ', dinner: '🌙 Bữa Tối' };
  document.getElementById('iosPlanMealsList').innerHTML = (plan.meals || []).map((sl) => `
    <div class="prep-slot-box">
      <strong>${titles[sl.slotType] || sl.slotType}</strong>
      <div style="margin-top:4px;color:#cbd5e1">
        ${(sl.items || []).length === 0 ? '<small style="color:#64748b">Trống</small>' : sl.items.map((i) => `• ${i.amount}${i.unit} ${esc(i.foodName)}`).join('<br/>')}
      </div>
    </div>
  `).join('');

  document.getElementById('iosPlanRestToggle').checked = Boolean(plan.workout?.isRestDay);
  const wList = document.getElementById('iosPlanWorkoutList');
  if (plan.workout?.isRestDay) {
    wList.innerHTML = `<div style="color:#fbbf24;font-size:12px">Ngày nghỉ phục hồi</div>`;
  } else {
    wList.innerHTML = `
      <div style="color:#2deba8;font-size:12px;margin-bottom:5px">${esc(plan.workout?.focusTitle || 'Chưa đặt tiêu đề')}</div>
      ${(plan.workout?.tasks || []).map((t) => `<div class="prep-slot-box">• ${esc(t.title)} <small style="color:#94a3b8">${esc(t.detail || '')}</small></div>`).join('')}
    `;
  }
}

document.getElementById('iosPlanDatePicker').onchange = (e) => {
  if (e.target.value) {
    sim.planSelectedDate = e.target.value;
    renderPlanTab();
  }
};

document.getElementById('iosPlanRestToggle').onchange = async (e) => {
  const plan = getDay(sim.planSelectedDate);
  plan.workout.isRestDay = e.target.checked;
  await api(`/api/days/${sim.planSelectedDate}`, { method: 'PUT', body: JSON.stringify(plan) });
  syncFromServer();
};

// Tab 3: Alarms & Audio Preview
function renderAlarmsTab() {
  const list = document.getElementById('iosAlarmsList');
  list.innerHTML = sim.alarms.map((a) => `
    <div class="prep-slot-box row-between">
      <div>
        <div style="font-size:24px;font-weight:300">${a.time}</div>
        <div style="font-size:11px;color:#94a3b8">${esc(a.label)} • ${a.days}</div>
      </div>
      <input type="checkbox" ${a.enabled ? 'checked' : ''} />
    </div>
  `).join('');

  const s = sim.settings;
  document.getElementById('iosSetLeaveTime').textContent =
    `${String(s.leaveWorkHour ?? 17).padStart(2, '0')}:${String(s.leaveWorkMinute ?? 50).padStart(2, '0')}`;
  document.getElementById('iosSetPrepTime').textContent =
    `${String(s.eveningPrepHour ?? 20).padStart(2, '0')}:${String(s.eveningPrepMinute ?? 30).padStart(2, '0')}`;
}

document.getElementById('iosAddAlarmBtn').onclick = () => {
  const t = prompt('Nhập giờ báo thức (HH:MM):', '06:30');
  if (!t) return;
  const lbl = prompt('Nhãn báo thức:', 'Dậy đi tập / Đi làm') || 'Báo thức';
  sim.alarms.push({ id: String(Date.now()), time: t, label: lbl, days: 'Mỗi ngày', enabled: true });
  renderAlarmsTab();
};

document.getElementById('iosSoundFileInput').onchange = (e) => {
  const file = e.target.files?.[0];
  if (!file) return;
  if (sim.customAudioUrl) URL.revokeObjectURL(sim.customAudioUrl);
  sim.customAudioUrl = URL.createObjectURL(file);
  document.getElementById('iosCustomSoundName').textContent = `Đã tải nhạc riêng: ${file.name}`;
};

function playAlarmTone() {
  stopAlarmTone();
  if (sim.customAudioUrl) {
    sim.playingAudio = new Audio(sim.customAudioUrl);
    sim.playingAudio.loop = true;
    sim.playingAudio.play();
    return;
  }
  const AudioContextClass = window.AudioContext || window.webkitAudioContext;
  sim.audioCtx = new AudioContextClass();
  const osc = sim.audioCtx.createOscillator();
  const gain = sim.audioCtx.createGain();
  osc.type = 'sine';
  osc.frequency.setValueAtTime(880, sim.audioCtx.currentTime);
  gain.gain.setValueAtTime(0.18, sim.audioCtx.currentTime);
  osc.connect(gain);
  gain.connect(sim.audioCtx.destination);
  osc.start();
  sim.playingAudio = { stop: () => { try { osc.stop(); sim.audioCtx.close(); } catch {} } };
}

function stopAlarmTone() {
  if (sim.playingAudio) {
    if (sim.playingAudio.pause) { sim.playingAudio.pause(); }
    if (sim.playingAudio.stop) { sim.playingAudio.stop(); }
    sim.playingAudio = null;
  }
}

document.getElementById('iosPreviewSoundBtn').onclick = () => {
  if (sim.playingAudio) {
    stopAlarmTone();
    document.getElementById('iosPreviewSoundBtn').textContent = '▶ Nghe thử chuông báo thức';
  } else {
    playAlarmTone();
    document.getElementById('iosPreviewSoundBtn').textContent = '⏹ Dừng nghe thử';
  }
};

// Simulate Hardware BLE Scale Weigh-In!
function simulateBleScaleSession() {
  document.getElementById('iosBleSheet').classList.remove('hidden');
  const stEl = document.getElementById('bleGaugeState');
  const kgEl = document.getElementById('bleGaugeKg');
  const ohmEl = document.getElementById('bleGaugeOhm');
  const grid = document.getElementById('bleBiaGrid');
  grid.innerHTML = '';

  const base = sim.readings[0]?.weightKg ? Number(sim.readings[0].weightKg) - 0.15 : 66.35;
  const finalKg = Math.round(base * 100) / 100;
  const seq = [38.4, 59.2, finalKg + 0.35, finalKg - 0.05, finalKg];
  let idx = 0;

  stEl.textContent = 'ĐANG NHẬN SÓNG CÂN OKOK C0...';
  ohmEl.textContent = 'Giữ chân trần trên 4 điện cực...';

  const timer = setInterval(async () => {
    kgEl.textContent = seq[idx].toFixed(2);
    idx++;
    if (idx >= seq.length) {
      clearInterval(timer);
      stEl.textContent = '✅ ĐÃ CHỐT KẾT QUẢ TỪ CÂN';
      ohmEl.textContent = 'Trở kháng: 498 Ω • Đã lưu lên Server!';
      const hm = Math.max(1.0, (sim.settings.heightCm || 170) / 100);
      const bmi = (finalKg / (hm * hm)).toFixed(1);
      grid.innerHTML = `
        <div class="bia-cell">BMI: <strong>${bmi}</strong></div>
        <div class="bia-cell">Mỡ cơ thể: <strong>17.8%</strong></div>
        <div class="bia-cell">Tỷ lệ Cơ: <strong>44.2%</strong></div>
        <div class="bia-cell">Nước: <strong>58.4%</strong></div>
      `;
      await api('/api/readings', {
        method: 'POST',
        body: JSON.stringify({
          timestamp: new Date().toISOString(),
          weightKg: finalKg,
          impedanceOhm: 498,
          protocolVariant: 'OKOK C0 (Mô phỏng PC)',
          deviceName: 'OKOK Scale Simulator'
        })
      });
      syncFromServer();
    }
  }, 420);
}

function showPushBanner(title, body) {
  const b = document.getElementById('iosPushBanner');
  document.getElementById('bannerTitle').textContent = title;
  document.getElementById('bannerBody').textContent = body;
  b.classList.remove('hidden');
  clearTimeout(showPushBanner._t);
  showPushBanner._t = setTimeout(() => b.classList.add('hidden'), 5000);
}

// Navigation & Buttons
document.querySelectorAll('.tab-item').forEach((btn) => {
  btn.onclick = () => {
    document.querySelectorAll('.tab-item').forEach((b) => b.classList.remove('active'));
    document.querySelectorAll('.ios-tab').forEach((p) => p.classList.remove('active'));
    btn.classList.add('active');
    document.getElementById(`ios-tab-${btn.dataset.target}`).classList.add('active');
  };
});

document.querySelectorAll('.seg-btn').forEach((b) => {
  b.onclick = () => {
    document.querySelectorAll('.seg-btn').forEach((x) => x.classList.remove('active'));
    b.classList.add('active');
    sim.chartMode = b.dataset.mode;
    renderHomeChart();
  };
});

document.getElementById('iosPrevMonth').onclick = () => {
  sim.chartMonth--;
  if (sim.chartMonth < 0) { sim.chartMonth = 11; sim.chartYear--; }
  renderHomeChart();
};
document.getElementById('iosNextMonth').onclick = () => {
  sim.chartMonth++;
  if (sim.chartMonth > 11) { sim.chartMonth = 0; sim.chartYear++; }
  renderHomeChart();
};

document.getElementById('iosSyncStrip').onclick = syncFromServer;
document.getElementById('openBleModalBtn').onclick = () => document.getElementById('iosBleSheet').classList.remove('hidden');
document.getElementById('closeBleSheetBtn').onclick = () => document.getElementById('iosBleSheet').classList.add('hidden');
document.getElementById('sheetSimulateScaleBtn').onclick = simulateBleScaleSession;
document.getElementById('simScaleStepBtn').onclick = simulateBleScaleSession;

document.getElementById('openManualWeightBtn').onclick = () => {
  document.getElementById('iosManualDate').value = fmtKey(new Date());
  document.getElementById('iosManualWeightSheet').classList.remove('hidden');
};
document.getElementById('closeManualSheetBtn').onclick = () => document.getElementById('iosManualWeightSheet').classList.add('hidden');
document.getElementById('saveManualWeightBtn').onclick = async () => {
  const d = document.getElementById('iosManualDate').value;
  const kg = Number(document.getElementById('iosManualKg').value);
  if (!d || !kg) return;
  await api('/api/readings', {
    method: 'POST',
    body: JSON.stringify({
      timestamp: new Date(`${d}T07:00:00`).toISOString(),
      weightKg: kg,
      protocolVariant: 'Nhập tay (Simulator)'
    })
  });
  document.getElementById('iosManualWeightSheet').classList.add('hidden');
  syncFromServer();
};

document.getElementById('simRingAlarmBtn').onclick = () => {
  document.getElementById('iosRingingOverlay').classList.remove('hidden');
  playAlarmTone();
};
document.getElementById('ringStopBtn').onclick = () => {
  stopAlarmTone();
  document.getElementById('iosRingingOverlay').classList.add('hidden');
};
document.getElementById('ringSnoozeBtn').onclick = () => {
  stopAlarmTone();
  document.getElementById('iosRingingOverlay').classList.add('hidden');
  showPushBanner('⏰ Đã hẹn báo lại 5 phút', 'Chuông báo thức sẽ đổ lại sau 5 phút nữa.');
};

document.getElementById('simLeaveWorkNotifBtn').onclick = () => {
  const tmr = new Date(Date.now() + 86400000);
  const plan = getDay(fmtKey(tmr));
  const items = (plan.meals || [])
    .filter((s) => s.slotType === 'breakfast' || s.slotType === 'lunch')
    .flatMap((s) => s.items || [])
    .map((i) => `${i.amount}${i.unit} ${i.foodName}`);
  showPushBanner(
    'Sắp tan làm 18:00 • Đồ ăn Sáng & Trưa mai',
    items.length ? items.slice(0, 4).join(', ') : 'Kiểm tra thực đơn ngày mai trước khi về nhé!'
  );
};

function esc(s) {
  return String(s || '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
}

// Auto-poll every 3 seconds so changes in Web Admin reflect almost instantaneously!
setInterval(syncFromServer, 3000);
syncFromServer();
