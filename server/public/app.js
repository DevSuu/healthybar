const state = {
  settings: {},
  foods: [],
  days: {},
  readings: [],
  lanInterfaces: [],
  port: 3456,
  viewYear: new Date().getFullYear(),
  viewMonth: new Date().getMonth(), // 0-11
  selectedDate: formatDateKey(new Date(Date.now() + 86400000)), // Default select Tomorrow so prepping workday meals is instant!
  activeModalSlot: null
};

const SLOT_META = {
  breakfast: { title: '🌅 Bữa Sáng (Mang đi làm)', sub: 'Ăn trước / mang đi lúc 7:30', carry: true },
  lunch: { title: '🍱 Bữa Trưa (Hộp cơm văn phòng)', sub: 'Khung nghỉ trưa tại công ty', carry: true },
  snack: { title: '🍎 Bữa Phụ Chiều', sub: 'Bữa nhẹ buổi chiều', carry: false },
  dinner: { title: '🌙 Bữa Tối (Sau 18:00 về nhà)', sub: 'Bữa tối phục hồi tại nhà', carry: false }
};

function formatDateKey(d) {
  const y = d.getFullYear();
  const m = String(d.getMonth() + 1).padStart(2, '0');
  const day = String(d.getDate()).padStart(2, '0');
  return `${y}-${m}-${day}`;
}

function parseDateKey(str) {
  const [y, m, d] = str.split('-').map(Number);
  return new Date(y, m - 1, d);
}

function formatHumanDate(str) {
  const d = parseDateKey(str);
  const names = ['Chủ Nhật', 'Thứ 2', 'Thứ 3', 'Thứ 4', 'Thứ 5', 'Thứ 6', 'Thứ 7'];
  const dd = String(d.getDate()).padStart(2, '0');
  const mm = String(d.getMonth() + 1).padStart(2, '0');
  return `${names[d.getDay()]}, ${dd}/${mm}/${d.getFullYear()}`;
}

function showToast(msg) {
  const el = document.getElementById('toastBanner');
  el.textContent = msg;
  el.classList.remove('hidden');
  clearTimeout(showToast._t);
  showToast._t = setTimeout(() => el.classList.add('hidden'), 2400);
}

function ensureLocalDayPlan(dateStr) {
  if (!state.days[dateStr]) {
    state.days[dateStr] = {
      date: dateStr,
      prepDone: false,
      waterMl: 0,
      meals: [
        { slotType: 'breakfast', hour: 7, minute: 15, notifyEnabled: true, items: [] },
        { slotType: 'lunch', hour: 12, minute: 0, notifyEnabled: true, items: [] },
        { slotType: 'snack', hour: 15, minute: 30, notifyEnabled: false, items: [] },
        { slotType: 'dinner', hour: 19, minute: 0, notifyEnabled: true, items: [] }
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
  return state.days[dateStr];
}

async function apiFetch(url, options = {}) {
  const token = localStorage.getItem('hb_auth_token') || '';
  const res = await fetch(url, {
    ...options,
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
      ...(options.headers || {})
    }
  });
  if (res.status === 401) {
    document.getElementById('loginOverlay')?.classList.remove('hidden');
    throw new Error('Unauthorized');
  }
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  return res.json();
}

async function loadAllState() {
  try {
    const data = await apiFetch('/api/state');
    document.getElementById('loginOverlay')?.classList.add('hidden');
    state.username = data.username || 'admin';
    state.settings = data.settings || {};
    state.foods = data.foods || [];
    state.days = data.days || {};
    state.readings = data.readings || [];
    state.lanInterfaces = data.lanInterfaces || [];
    state.port = data.port || 3456;

    renderServerIpPill();
    renderCalendar();
    renderDayEditor();
    renderFoodsTable();
    renderSettingsAndReadings();
  } catch (err) {
    if (err.message !== 'Unauthorized') {
      console.error(err);
    }
  }
}

function renderServerIpPill() {
  const currentOrigin = window.location.origin;
  const label = document.getElementById('serverIpLabel');
  label.textContent = `${state.username || 'admin'} @ ${currentOrigin}`;
  document.getElementById('serverEndpointPill').onclick = () => {
    navigator.clipboard?.writeText(currentOrigin);
    showToast(`Đã copy địa chỉ Server: ${currentOrigin}`);
  };
}

// MARK: - Calendar Rendering
function renderCalendar() {
  const y = state.viewYear;
  const m = state.viewMonth;
  document.getElementById('calendarMonthTitle').textContent = `Tháng ${String(m + 1).padStart(2, '0')} / ${y}`;

  const firstDay = new Date(y, m, 1);
  const startOffset = (firstDay.getDay() + 6) % 7; // Monday = 0
  const daysInMonth = new Date(y, m + 1, 0).getDate();

  const todayKey = formatDateKey(new Date());
  const tomorrowKey = formatDateKey(new Date(Date.now() + 86400000));

  // Map latest weight by date
  const weightByDate = {};
  for (const r of state.readings) {
    const dk = r.timestamp.slice(0, 10);
    if (weightByDate[dk] === undefined) weightByDate[dk] = r.weightKg;
  }

  const grid = document.getElementById('calendarGrid');
  grid.innerHTML = '';

  const totalCells = Math.ceil((startOffset + daysInMonth) / 7) * 7;
  for (let i = 0; i < totalCells; i++) {
    const cellDate = new Date(y, m, 1 - startOffset + i);
    const key = formatDateKey(cellDate);
    const inMonth = cellDate.getMonth() === m;
    const plan = state.days[key];

    const div = document.createElement('div');
    div.className = 'cal-cell'
      + (inMonth ? '' : ' muted')
      + (key === todayKey ? ' today' : '')
      + (key === state.selectedDate ? ' selected' : '');

    let mealKcal = 0;
    if (plan?.meals) {
      for (const s of plan.meals) {
        for (const it of s.items || []) {
          mealKcal += Math.round((it.kcalPerBase || 0) * ((it.amount || 0) / (it.baseAmount || 1)));
        }
      }
    }

    const prepBadge = plan?.prepDone ? '📦' : '';
    const dayBadge = key === todayKey ? 'Hôm nay' : (key === tomorrowKey ? 'Mai' : '');

    let tagsHtml = '';
    if (mealKcal > 0) {
      tagsHtml += `<div class="cal-tag meal">${prepBadge} ${mealKcal} kcal</div>`;
    }
    if (plan?.workout) {
      if (plan.workout.isRestDay) {
        tagsHtml += `<div class="cal-tag workout">🛌 Nghỉ</div>`;
      } else if (plan.workout.focusTitle || (plan.workout.tasks && plan.workout.tasks.length > 0)) {
        const tasks = plan.workout.tasks || [];
        const doneCnt = tasks.filter((t) => t.done).length;
        const suffix = tasks.length > 0 ? ` (${doneCnt}/${tasks.length})` : '';
        tagsHtml += `<div class="cal-tag workout">🏋️ ${escapeHtml(plan.workout.focusTitle || 'Tập')}${suffix}</div>`;
      }
    }
    if (weightByDate[key] !== undefined) {
      tagsHtml += `<div class="cal-tag weight">⚖️ ${Number(weightByDate[key]).toFixed(1)}kg</div>`;
    }

    div.title = `${formatHumanDate(key)}${mealKcal ? ` • ${mealKcal} kcal` : ''}${plan?.workout?.focusTitle ? ` • ${plan.workout.focusTitle}` : ''}`;
    div.innerHTML = `
      <div class="cal-day-num">
        <span>${cellDate.getDate()}</span>
        <span style="font-size:9px;color:#38bdf8">${dayBadge}</span>
      </div>
      ${tagsHtml}
    `;

    div.onclick = () => {
      state.selectedDate = key;
      if (!inMonth) {
        state.viewYear = cellDate.getFullYear();
        state.viewMonth = cellDate.getMonth();
      }
      renderCalendar();
      renderDayEditor();
    };
    grid.appendChild(div);
  }
}

// MARK: - Day Detail Editor
async function saveCurrentDay() {
  const statusEl = document.getElementById('saveStatusText');
  statusEl.textContent = '⏳ Đang lưu lên Server...';
  const plan = ensureLocalDayPlan(state.selectedDate);
  const res = await apiFetch(`/api/days/${state.selectedDate}`, {
    method: 'PUT',
    body: JSON.stringify(plan)
  });
  state.days[state.selectedDate] = res.day;
  statusEl.textContent = '✓ Đã lưu & đồng bộ Server';
  renderCalendar();
}

function renderDayEditor() {
  const dateStr = state.selectedDate;
  const plan = ensureLocalDayPlan(dateStr);

  const todayKey = formatDateKey(new Date());
  const tomorrowKey = formatDateKey(new Date(Date.now() + 86400000));
  const badgeEl = document.getElementById('selectedDayBadge');
  badgeEl.textContent = dateStr === todayKey
    ? 'HÔM NAY'
    : (dateStr === tomorrowKey ? 'NGÀY MAI (CHUẨN BỊ ĐI LÀM 7:30 – 18:00)' : 'LỊCH THEO NGÀY');

  document.getElementById('selectedDateHeading').textContent = formatHumanDate(dateStr);

  // Default bulk copy range = next 5 days
  const nextWeekEnd = parseDateKey(dateStr);
  nextWeekEnd.setDate(nextWeekEnd.getDate() + 5);
  document.getElementById('copyStartDate').value = dateStr;
  document.getElementById('copyEndDate').value = formatDateKey(nextWeekEnd);

  // Workout bindings
  const w = plan.workout || { focusTitle: '', isRestDay: false, remindHour: 18, remindMinute: 30, remindEnabled: true, tasks: [] };
  const restToggle = document.getElementById('dayRestToggle');
  restToggle.checked = Boolean(w.isRestDay);
  document.getElementById('workoutEditorBody').style.opacity = w.isRestDay ? '0.45' : '1';

  const focusInput = document.getElementById('workoutFocusInput');
  focusInput.value = w.focusTitle || '';
  document.getElementById('workoutTimeInput').value = `${String(w.remindHour ?? 18).padStart(2, '0')}:${String(w.remindMinute ?? 30).padStart(2, '0')}`;
  document.getElementById('workoutRemindCheck').checked = w.remindEnabled !== false;

  const taskList = document.getElementById('workoutTasksList');
  taskList.innerHTML = '';
  for (const task of w.tasks || []) {
    const row = document.createElement('div');
    row.className = 'task-item' + (task.done ? ' done' : '');
    row.innerHTML = `
      <label class="toggle-inline" style="flex:1">
        <input type="checkbox" ${task.done ? 'checked' : ''} />
        <span class="title">${escapeHtml(task.title)} <small style="color:#94a3b8">${task.detail ? '• ' + escapeHtml(task.detail) : ''}</small></span>
      </label>
      <button class="btn danger-sm">Xóa</button>
    `;
    row.querySelector('input').onchange = (e) => {
      task.done = e.target.checked;
      saveCurrentDay().then(renderDayEditor);
    };
    row.querySelector('button').onclick = () => {
      w.tasks = w.tasks.filter((x) => x.id !== task.id);
      saveCurrentDay().then(renderDayEditor);
    };
    taskList.appendChild(row);
  }

  // Diet Plan bindings
  document.getElementById('dayPrepDoneCheck').checked = Boolean(plan.prepDone);
  renderDayDietSection(plan);
}

function calcEntryTotals(it) {
  const ratio = (it.baseAmount || 1) > 0 ? (it.amount / it.baseAmount) : 1;
  return {
    kcal: Math.round((it.kcalPerBase || 0) * ratio),
    prot: Math.round((it.proteinPerBase || 0) * ratio * 10) / 10,
    carb: Math.round((it.carbPerBase || 0) * ratio * 10) / 10,
    fat: Math.round((it.fatPerBase || 0) * ratio * 10) / 10
  };
}

function renderDayDietSection(plan) {
  let totKcal = 0, totP = 0, totC = 0, totF = 0;
  const aggMap = new Map();

  for (const slot of plan.meals || []) {
    const isCarry = slot.slotType === 'breakfast' || slot.slotType === 'lunch';
    for (const it of slot.items || []) {
      const m = calcEntryTotals(it);
      totKcal += m.kcal;
      totP += m.prot;
      totC += m.carb;
      totF += m.fat;

      if (isCarry) {
        const k = `${it.foodName}|${it.unit}`;
        aggMap.set(k, {
          name: it.foodName,
          unit: it.unit,
          amount: (aggMap.get(k)?.amount || 0) + Number(it.amount || 0)
        });
      }
    }
  }

  const s = state.settings;
  document.getElementById('dayMacroSummaryText').textContent =
    `Tổng kế hoạch ngày: ${totKcal} / ${s.dailyKcal || 1900} kcal • Đạm ${Math.round(totP)}g • Carb ${Math.round(totC)}g • Béo ${Math.round(totF)}g`;

  const barsEl = document.getElementById('dayMacroBars');
  barsEl.innerHTML = [
    { label: 'Calo', val: totKcal, goal: s.dailyKcal || 1900, unit: 'kcal', color: '#2deba8' },
    { label: 'Đạm', val: Math.round(totP), goal: s.proteinGrams || 145, unit: 'g', color: '#38bdf8' },
    { label: 'Carb', val: Math.round(totC), goal: s.carbGrams || 185, unit: 'g', color: '#a78bfa' },
    { label: 'Béo', val: Math.round(totF), goal: s.fatGrams || 55, unit: 'g', color: '#fbbf24' }
  ].map((b) => {
    const pct = Math.min(100, Math.round((b.val / Math.max(1, b.goal)) * 100));
    return `
      <div class="macro-box">
        <div class="row"><span>${b.label}</span><strong>${b.val}/${b.goal}${b.unit}</strong></div>
        <div class="bar-track"><div class="bar-fill" style="width:${pct}%;background:${b.color}"></div></div>
      </div>
    `;
  }).join('');

  const prepBanner = document.getElementById('prepIngredientsBanner');
  if (aggMap.size > 0) {
    const listStr = Array.from(aggMap.values())
      .map((x) => `${x.amount}${x.unit === 'g' || x.unit === 'ml' ? x.unit : ' ' + x.unit} ${x.name}`)
      .join('  •  ');
    prepBanner.innerHTML = `<strong>🍱 Tổng nguyên liệu mang đi làm (Bữa Sáng + Bữa Trưa):</strong><br/>${escapeHtml(listStr)}`;
    prepBanner.classList.remove('hidden');
  } else {
    prepBanner.classList.add('hidden');
  }

  const container = document.getElementById('mealSlotsContainer');
  container.innerHTML = '';

  for (const slot of plan.meals || []) {
    const meta = SLOT_META[slot.slotType] || { title: slot.slotType, sub: '', carry: false };
    const slotKcal = (slot.items || []).reduce((acc, i) => acc + calcEntryTotals(i).kcal, 0);
    const timeVal = `${String(slot.hour ?? 7).padStart(2, '0')}:${String(slot.minute ?? 0).padStart(2, '0')}`;

    const card = document.createElement('div');
    card.className = 'slot-card' + (meta.carry ? ' carry' : '');
    const isCookDouble = (slot.note || '').includes('NẤU ĐÔI');
    const noteHtml = slot.note
      ? `<div class="slot-note ${isCookDouble ? 'cook-double' : ''}">${escapeHtml(slot.note)}</div>`
      : '';
    card.innerHTML = `
      <div class="slot-header">
        <div>
          <div class="slot-title">${meta.title}</div>
          <div class="slot-sub">${meta.sub} • <strong>${slotKcal} kcal</strong></div>
        </div>
        <input type="time" class="slot-time-input" value="${timeVal}" title="Giờ ăn & nhắc thông báo" />
      </div>
      ${noteHtml}
      <div class="slot-items"></div>
      <button class="btn ghost add-slot-food-btn">+ Thêm món vào bữa này</button>
    `;

    card.querySelector('.slot-time-input').onchange = (e) => {
      const [hh, mm] = e.target.value.split(':').map(Number);
      slot.hour = hh || 0;
      slot.minute = mm || 0;
      saveCurrentDay();
    };

    const itemsWrap = card.querySelector('.slot-items');
    for (const entry of slot.items || []) {
      const m = calcEntryTotals(entry);
      const row = document.createElement('div');
      row.className = 'food-entry-row';
      row.innerHTML = `
        <label class="toggle-inline" style="flex:1">
          <input type="checkbox" ${entry.done ? 'checked' : ''} />
          <span style="${entry.done ? 'text-decoration:line-through;opacity:0.55' : ''}">
            ${escapeHtml(entry.foodName)} <small style="color:#94a3b8">(${m.kcal} kcal • ${m.prot}g P)</small>
          </span>
        </label>
        <input type="number" class="amt-input" value="${entry.amount}" step="${entry.unit === 'g' || entry.unit === 'ml' ? 10 : 0.5}" min="0.5" />
        <span style="font-size:11px;color:#94a3b8">${escapeHtml(entry.unit)}</span>
        <button class="btn danger-sm">✕</button>
      `;

      row.querySelector('input[type="checkbox"]').onchange = (e) => {
        entry.done = e.target.checked;
        saveCurrentDay().then(renderDayEditor);
      };
      row.querySelector('.amt-input').onchange = (e) => {
        entry.amount = Math.max(0.5, Number(e.target.value || entry.baseAmount));
        saveCurrentDay().then(renderDayEditor);
      };
      row.querySelector('button').onclick = () => {
        slot.items = slot.items.filter((x) => x.id !== entry.id);
        saveCurrentDay().then(renderDayEditor);
      };
      itemsWrap.appendChild(row);
    }

    card.querySelector('.add-slot-food-btn').onclick = () => openFoodModal(slot.slotType);
    container.appendChild(card);
  }
}

// MARK: - Food Modal
function openFoodModal(slotType) {
  state.activeModalSlot = slotType;
  document.getElementById('modalSlotTitle').textContent = `Thêm món vào ${SLOT_META[slotType]?.title || slotType}`;
  document.getElementById('foodPickerModal').classList.remove('hidden');
  document.getElementById('modalFoodSearch').value = '';
  renderModalFoodList();
  document.getElementById('modalFoodSearch').focus();
}

function renderModalFoodList() {
  const q = document.getElementById('modalFoodSearch').value.trim().toLowerCase();
  const cat = document.getElementById('modalFoodCatFilter').value;
  const listEl = document.getElementById('modalFoodList');
  listEl.innerHTML = '';

  const filtered = state.foods.filter((f) => {
    const matchCat = !cat || f.category === cat;
    const matchQ = !q || f.name.toLowerCase().includes(q);
    return matchCat && matchQ;
  });

  for (const f of filtered) {
    const div = document.createElement('div');
    div.className = 'modal-food-item';
    div.innerHTML = `
      <div>
        <strong>${escapeHtml(f.name)}</strong>
        <div class="subtext">Mỗi ${f.baseAmount}${f.unit}: ${f.kcal} kcal • ${f.protein}g Đạm • ${f.carb}g Carb • ${f.fat}g Béo</div>
      </div>
      <div style="display:flex;align-items:center;gap:6px">
        <input type="number" value="${f.baseAmount}" step="${f.unit === 'g' || f.unit === 'ml' ? 25 : 0.5}" min="0.5" style="width:78px" />
        <span style="font-size:12px;color:#94a3b8">${escapeHtml(f.unit)}</span>
        <button class="btn primary">+ Chọn</button>
      </div>
    `;
    const amtInput = div.querySelector('input');
    div.querySelector('button').onclick = () => {
      const plan = ensureLocalDayPlan(state.selectedDate);
      const slot = plan.meals.find((s) => s.slotType === state.activeModalSlot);
      if (slot) {
        slot.items.push({
          id: crypto.randomUUID ? crypto.randomUUID() : String(Date.now() + Math.random()),
          foodId: f.id,
          foodName: f.name,
          unit: f.unit,
          baseAmount: f.baseAmount,
          amount: Math.max(0.5, Number(amtInput.value || f.baseAmount)),
          kcalPerBase: f.kcal,
          proteinPerBase: f.protein,
          carbPerBase: f.carb,
          fatPerBase: f.fat,
          done: false
        });
        document.getElementById('foodPickerModal').classList.add('hidden');
        saveCurrentDay().then(() => {
          renderDayEditor();
          showToast(`Đã thêm ${f.name}`);
        });
      }
    };
    listEl.appendChild(div);
  }
}

// MARK: - Tab 2: Foods Management
function renderFoodsTable() {
  document.getElementById('foodTotalCount').textContent = state.foods.length;
  const q = (document.getElementById('foodTableSearch').value || '').trim().toLowerCase();
  const tbody = document.getElementById('foodsTableBody');
  tbody.innerHTML = '';

  for (const f of state.foods.filter((x) => !q || x.name.toLowerCase().includes(q))) {
    const tr = document.createElement('tr');
    tr.innerHTML = `
      <td><strong>${escapeHtml(f.name)}</strong></td>
      <td>${f.baseAmount} ${escapeHtml(f.unit)}</td>
      <td>${f.kcal} kcal</td>
      <td>${f.protein}g P • ${f.carb}g C • ${f.fat}g F</td>
      <td style="display:flex;gap:6px">
        <button class="btn ghost edit-btn" style="padding:5px 9px;font-size:11px">Sửa</button>
        <button class="btn danger-sm del-btn">Xóa</button>
      </td>
    `;
    tr.querySelector('.edit-btn').onclick = () => {
      document.getElementById('editFoodId').value = f.id;
      document.getElementById('foodNameInput').value = f.name;
      document.getElementById('foodCatSelect').value = f.category;
      document.getElementById('foodBaseAmtInput').value = f.baseAmount;
      document.getElementById('foodUnitInput').value = f.unit;
      document.getElementById('foodKcalInput').value = f.kcal;
      document.getElementById('foodProtInput').value = f.protein;
      document.getElementById('foodCarbInput').value = f.carb;
      document.getElementById('foodFatInput').value = f.fat;
      document.getElementById('foodFormHeading').textContent = `✏️ Đang sửa: ${f.name}`;
    };
    tr.querySelector('.del-btn').onclick = async () => {
      const res = await apiFetch(`/api/foods/${encodeURIComponent(f.id)}`, { method: 'DELETE' });
      state.foods = res.foods;
      renderFoodsTable();
      showToast('Đã xóa món ăn');
    };
    tbody.appendChild(tr);
  }
}

// MARK: - Tab 3: Weight SVG Chart & Settings
function renderSettingsAndReadings() {
  const s = state.settings;
  document.getElementById('setGender').value = s.isMale === false ? 'female' : 'male';
  document.getElementById('setAge').value = s.age ?? 25;
  document.getElementById('setHeight').value = s.heightCm ?? 170;
  document.getElementById('setTargetWeight').value = s.targetWeightKg ?? 65;
  document.getElementById('setPhaseTitle').value = s.phaseTitle || 'Siết mỡ giữ cơ';
  document.getElementById('setDailyKcal').value = s.dailyKcal ?? 1900;
  document.getElementById('setProt').value = s.proteinGrams ?? 145;
  document.getElementById('setCarb').value = s.carbGrams ?? 185;
  document.getElementById('setFat').value = s.fatGrams ?? 55;
  document.getElementById('setWaterGoal').value = s.waterGoalMl ?? 2500;

  document.getElementById('setLeaveWorkEnabled').checked = s.leaveWorkRemindEnabled !== false;
  document.getElementById('setLeaveWorkTime').value = `${String(s.leaveWorkHour ?? 17).padStart(2, '0')}:${String(s.leaveWorkMinute ?? 50).padStart(2, '0')}`;
  document.getElementById('setPrepRemindEnabled').checked = s.eveningPrepRemindEnabled !== false;
  document.getElementById('setPrepRemindTime').value = `${String(s.eveningPrepHour ?? 20).padStart(2, '0')}:${String(s.eveningPrepMinute ?? 30).padStart(2, '0')}`;
  document.getElementById('setWaterRemindEnabled').checked = s.officeWaterRemindEnabled !== false;

  document.getElementById('manualWeightDate').value = formatDateKey(new Date());

  const hm = Math.max(1.0, (s.heightCm || 170) / 100);
  const tbody = document.getElementById('readingsTableBody');
  tbody.innerHTML = '';

  for (const r of state.readings) {
    const bmi = (r.weightKg / (hm * hm)).toFixed(1);
    const dt = new Date(r.timestamp);
    const tr = document.createElement('tr');
    tr.innerHTML = `
      <td>${dt.toLocaleDateString('vi-VN')} ${dt.toLocaleTimeString('vi-VN', { hour: '2-digit', minute: '2-digit' })}</td>
      <td><strong style="color:#2deba8">${Number(r.weightKg).toFixed(2)} kg</strong></td>
      <td>${bmi}</td>
      <td>${r.impedanceOhm ? `${Math.round(r.impedanceOhm)} Ω` : '—'}</td>
      <td>${escapeHtml(r.protocolVariant || '')}</td>
      <td><button class="btn danger-sm">Xóa</button></td>
    `;
    tr.querySelector('button').onclick = async () => {
      const res = await apiFetch(`/api/readings/${encodeURIComponent(r.id)}`, { method: 'DELETE' });
      state.readings = res.readings;
      renderSettingsAndReadings();
      renderCalendar();
    };
    tbody.appendChild(tr);
  }

  renderSvgWeightChart();
}

function renderSvgWeightChart() {
  const box = document.getElementById('webWeightChartBox');
  const sorted = [...state.readings].sort((a, b) => a.timestamp.localeCompare(b.timestamp)).slice(-30);
  if (sorted.length === 0) {
    box.innerHTML = `<p style="color:#94a3b8;text-align:center;padding:65px 0">Chưa có dữ liệu cân nặng. Khi bạn bước lên cân Bluetooth với iPhone (hoặc nhập nhanh ở trên), biểu đồ sẽ tự vẽ tại đây!</p>`;
    return;
  }

  const target = Number(state.settings.targetWeightKg || 65);
  const vals = sorted.map((x) => x.weightKg).concat([target]);
  const minW = Math.min(...vals) - 1.5;
  const maxW = Math.max(...vals) + 1.5;
  const W = 640, H = 200, padL = 44, padR = 20, padT = 18, padB = 28;

  const xOf = (i) => sorted.length === 1 ? (W / 2) : padL + (i / (sorted.length - 1)) * (W - padL - padR);
  const yOf = (w) => padT + (1 - (w - minW) / Math.max(0.5, maxW - minW)) * (H - padT - padB);

  const pts = sorted.map((r, i) => `${xOf(i).toFixed(1)},${yOf(r.weightKg).toFixed(1)}`).join(' ');
  const targetY = yOf(target).toFixed(1);

  const circles = sorted.map((r, i) => `
    <circle cx="${xOf(i).toFixed(1)}" cy="${yOf(r.weightKg).toFixed(1)}" r="4.5" fill="#ffffff" stroke="#2deba8" stroke-width="2">
      <title>${r.timestamp.slice(0, 10)}: ${r.weightKg} kg</title>
    </circle>
  `).join('');

  box.innerHTML = `
    <svg viewBox="0 0 ${W} ${H}" style="width:100%;height:auto">
      <line x1="${padL}" y1="${targetY}" x2="${W - padR}" y2="${targetY}" stroke="#38bdf8" stroke-dasharray="5,4" stroke-width="1.5" />
      <text x="${padL + 4}" y="${targetY - 5}" fill="#38bdf8" font-size="10">Mục tiêu ${target} kg</text>
      <polyline fill="none" stroke="#2deba8" stroke-width="2.8" points="${pts}" />
      ${circles}
      <text x="4" y="${padT + 8}" fill="#94a3b8" font-size="10">${maxW.toFixed(1)}kg</text>
      <text x="4" y="${H - padB}" fill="#94a3b8" font-size="10">${minW.toFixed(1)}kg</text>
    </svg>
  `;
}

function escapeHtml(s) {
  return String(s || '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

// MARK: - Event Listeners Setup
document.querySelectorAll('.nav-btn').forEach((btn) => {
  btn.onclick = () => {
    document.querySelectorAll('.nav-btn').forEach((b) => b.classList.remove('active'));
    document.querySelectorAll('.tab-panel').forEach((p) => p.classList.remove('active'));
    btn.classList.add('active');
    document.getElementById(`tab-${btn.dataset.tab}`).classList.add('active');
  };
});

document.getElementById('prevMonthBtn').onclick = () => {
  state.viewMonth--;
  if (state.viewMonth < 0) { state.viewMonth = 11; state.viewYear--; }
  renderCalendar();
};

document.getElementById('nextMonthBtn').onclick = () => {
  state.viewMonth++;
  if (state.viewMonth > 11) { state.viewMonth = 0; state.viewYear++; }
  renderCalendar();
};

document.getElementById('jumpTodayBtn').onclick = () => {
  const now = new Date();
  state.viewYear = now.getFullYear();
  state.viewMonth = now.getMonth();
  state.selectedDate = formatDateKey(now);
  renderCalendar();
  renderDayEditor();
};

document.getElementById('jumpTomorrowBtn').onclick = () => {
  const tmr = new Date(Date.now() + 86400000);
  state.viewYear = tmr.getFullYear();
  state.viewMonth = tmr.getMonth();
  state.selectedDate = formatDateKey(tmr);
  renderCalendar();
  renderDayEditor();
};

// Workout listeners
document.getElementById('dayRestToggle').onchange = (e) => {
  const plan = ensureLocalDayPlan(state.selectedDate);
  plan.workout.isRestDay = e.target.checked;
  saveCurrentDay().then(renderDayEditor);
};

document.getElementById('workoutFocusInput').onchange = (e) => {
  const plan = ensureLocalDayPlan(state.selectedDate);
  plan.workout.focusTitle = e.target.value;
  saveCurrentDay();
};

document.getElementById('workoutTimeInput').onchange = (e) => {
  const plan = ensureLocalDayPlan(state.selectedDate);
  const [hh, mm] = e.target.value.split(':').map(Number);
  plan.workout.remindHour = hh || 18;
  plan.workout.remindMinute = mm || 30;
  saveCurrentDay();
};

document.getElementById('workoutRemindCheck').onchange = (e) => {
  const plan = ensureLocalDayPlan(state.selectedDate);
  plan.workout.remindEnabled = e.target.checked;
  saveCurrentDay();
};

document.getElementById('addWorkoutTaskForm').onsubmit = (e) => {
  e.preventDefault();
  const titleEl = document.getElementById('newTaskTitle');
  const detailEl = document.getElementById('newTaskDetail');
  const title = titleEl.value.trim();
  if (!title) return;
  const plan = ensureLocalDayPlan(state.selectedDate);
  plan.workout.tasks.push({
    id: crypto.randomUUID ? crypto.randomUUID() : String(Date.now()),
    title,
    detail: detailEl.value.trim(),
    done: false
  });
  titleEl.value = '';
  detailEl.value = '';
  saveCurrentDay().then(renderDayEditor);
};

document.getElementById('dayPrepDoneCheck').onchange = (e) => {
  const plan = ensureLocalDayPlan(state.selectedDate);
  plan.prepDone = e.target.checked;
  saveCurrentDay();
};

// Bulk Copy
document.getElementById('applyBulkCopyBtn').onclick = async () => {
  const startStr = document.getElementById('copyStartDate').value;
  const endStr = document.getElementById('copyEndDate').value;
  const copyMeals = document.getElementById('copyMealsCheck').checked;
  const copyWorkout = document.getElementById('copyWorkoutCheck').checked;
  const skipSunday = document.getElementById('copySkipSundayCheck').checked;
  if (!startStr || !endStr || endStr < startStr) return showToast('Khoảng ngày chưa hợp lệ');

  await saveCurrentDay();

  const targets = [];
  let cur = parseDateKey(startStr);
  const end = parseDateKey(endStr);
  while (cur <= end) {
    if (!(skipSunday && cur.getDay() === 0)) {
      targets.push(formatDateKey(cur));
    }
    cur.setDate(cur.getDate() + 1);
  }

  const res = await apiFetch('/api/days/copy', {
    method: 'POST',
    body: JSON.stringify({
      sourceDate: state.selectedDate,
      targetDates: targets,
      copyMeals,
      copyWorkout
    })
  });
  Object.assign(state.days, res.updatedDays || {});
  renderCalendar();
  showToast(`Đã sao chép lịch sang ${res.updatedCount} ngày!`);
};

// Modal events
document.getElementById('closeFoodModalBtn').onclick = () => document.getElementById('foodPickerModal').classList.add('hidden');
document.getElementById('closeFoodModalBackdrop').onclick = () => document.getElementById('foodPickerModal').classList.add('hidden');
document.getElementById('modalFoodSearch').oninput = renderModalFoodList;
document.getElementById('modalFoodCatFilter').onchange = renderModalFoodList;

// Food Editor Form
document.getElementById('foodTableSearch').oninput = renderFoodsTable;
document.getElementById('resetFoodFormBtn').onclick = () => {
  document.getElementById('editFoodId').value = '';
  document.getElementById('foodEditorForm').reset();
  document.getElementById('foodFormHeading').textContent = '➕ Thêm / Chỉnh sửa Món Ăn';
};

document.getElementById('foodEditorForm').onsubmit = async (e) => {
  e.preventDefault();
  const payload = {
    id: document.getElementById('editFoodId').value || undefined,
    name: document.getElementById('foodNameInput').value,
    category: document.getElementById('foodCatSelect').value,
    baseAmount: Number(document.getElementById('foodBaseAmtInput').value),
    unit: document.getElementById('foodUnitInput').value,
    kcal: Number(document.getElementById('foodKcalInput').value),
    protein: Number(document.getElementById('foodProtInput').value),
    carb: Number(document.getElementById('foodCarbInput').value),
    fat: Number(document.getElementById('foodFatInput').value),
    isCustom: true
  };
  const res = await apiFetch('/api/foods', { method: 'POST', body: JSON.stringify(payload) });
  state.foods = res.foods;
  document.getElementById('resetFoodFormBtn').click();
  renderFoodsTable();
  showToast('Đã lưu vào Kho thực phẩm!');
};

// Weight Manual Add & Settings Form
document.getElementById('quickAddWeightForm').onsubmit = async (e) => {
  e.preventDefault();
  const dStr = document.getElementById('manualWeightDate').value;
  const kg = Number(document.getElementById('manualWeightKg').value);
  if (!dStr || !kg) return;
  const ts = new Date(`${dStr}T07:00:00`).toISOString();
  const res = await apiFetch('/api/readings', {
    method: 'POST',
    body: JSON.stringify({
      timestamp: ts,
      weightKg: kg,
      protocolVariant: 'Nhập trên Web Admin',
      deviceName: 'Web Admin'
    })
  });
  state.readings = res.readings;
  document.getElementById('manualWeightKg').value = '';
  renderSettingsAndReadings();
  renderCalendar();
  showToast('Đã ghi cân nặng lên Server!');
};

document.getElementById('settingsForm').onsubmit = async (e) => {
  e.preventDefault();
  const [lh, lm] = document.getElementById('setLeaveWorkTime').value.split(':').map(Number);
  const [ph, pm] = document.getElementById('setPrepRemindTime').value.split(':').map(Number);

  const next = {
    isMale: document.getElementById('setGender').value === 'male',
    age: Number(document.getElementById('setAge').value),
    heightCm: Number(document.getElementById('setHeight').value),
    targetWeightKg: Number(document.getElementById('setTargetWeight').value),
    phaseTitle: document.getElementById('setPhaseTitle').value,
    dailyKcal: Number(document.getElementById('setDailyKcal').value),
    proteinGrams: Number(document.getElementById('setProt').value),
    carbGrams: Number(document.getElementById('setCarb').value),
    fatGrams: Number(document.getElementById('setFat').value),
    waterGoalMl: Number(document.getElementById('setWaterGoal').value),
    leaveWorkRemindEnabled: document.getElementById('setLeaveWorkEnabled').checked,
    leaveWorkHour: lh ?? 17,
    leaveWorkMinute: lm ?? 50,
    eveningPrepRemindEnabled: document.getElementById('setPrepRemindEnabled').checked,
    eveningPrepHour: ph ?? 20,
    eveningPrepMinute: pm ?? 30,
    officeWaterRemindEnabled: document.getElementById('setWaterRemindEnabled').checked
  };
  const res = await apiFetch('/api/settings', { method: 'PUT', body: JSON.stringify(next) });
  state.settings = res.settings;
  renderSettingsAndReadings();
  renderDayEditor();
  showToast('Đã lưu Hồ sơ & Mục tiêu lên Server!');
};

// Auto-refresh every 12s to reflect live ticks/weigh-ins arriving from iPhone!
setInterval(async () => {
  try {
    const data = await apiFetch('/api/state');
    state.readings = data.readings || [];
    state.days = data.days || {};
    renderCalendar();
  } catch {}
}, 12000);

// MARK: - Weekly Grocery Checklist
const GROCERY_GROUPS = [
  {
    title: '🥩 Thịt & Trứng (~400.000 – 465.000đ)',
    items: [
      { id: 'g1', text: 'Ức gà phi lê: 1,4 kg (~110–125k)', sub: 'Nhờ chia sẵn 3 túi: 400g xay/băm (làm chả), 600g thái miếng (xào sả ớt 3 bữa), 360g thái lát (áp chảo 2 bữa)' },
      { id: 'g2', text: 'Thịt đùi gà lọc xương bỏ da: 600g (~55–70k)', sub: 'Hoặc mua 900g–1kg đùi góc tư tự lọc (nướng nồi chiên 3 bữa)' },
      { id: 'g3', text: 'Thịt heo thăn / nạc vai ít mỡ: 400g (~55–65k)', sub: 'Chia 360g thái lát áp chảo (2 bữa) + 40g băm nấu canh bí đỏ' },
      { id: 'g4', text: 'Thịt bò thăn: 350g (~95–110k)', sub: 'Dùng cho 2 bữa xào đậu cô ve (Tối T6 & Trưa T7)' },
      { id: 'g5', text: 'Trứng gà: 30 quả / 3 chục (~85–95k)', sub: 'Dùng 27 quả trong tuần, dư 3 quả dự phòng' }
    ]
  },
  {
    title: '🥛 Đậu phụ & Sữa (~120.000 – 138.000đ)',
    items: [
      { id: 'g6', text: 'Đậu phụ trắng: 6 bìa vừa (~24–30k)', sub: 'Hoặc 3 hộp đậu vỉ 300g siêu thị cất ngăn mát được cả tuần' },
      { id: 'g7', text: 'Sữa chua không đường: 3 lốc / 12 hộp (~75–80k)', sub: 'Dùng 10 hộp, dư 2 hộp dự phòng' },
      { id: 'g8', text: 'Sữa đậu nành không đường 200ml: 1 lốc 4–6 hộp (~20–28k)', sub: 'Dùng 4 hộp cho bữa sáng & phụ chiều' }
    ]
  },
  {
    title: '🌾 Tinh bột (~117.000 – 140.000đ)',
    items: [
      { id: 'g9', text: 'Gạo lứt (đỏ hoặc tím than): 1 kg (~32–38k)', sub: 'Dùng nối sang cả tuần sau' },
      { id: 'g10', text: 'Gạo trắng sẵn ở nhà: ~500g (~10–12k)', sub: 'Nấu luân phiên hoặc trộn 50/50 cùng gạo lứt' },
      { id: 'g11', text: 'Bánh mì gạo lứt gối cắt lát: 1 túi (~35–45k)', sub: 'Dùng 4 lát/tuần (Sáng T4 & CN), phần dư bọc kín cất ngăn đông' },
      { id: 'g12', text: 'Khoai lang: 1 kg / 3–4 củ vừa (~20–25k)', sub: 'Đủ cho 5 bữa sáng và tối' },
      { id: 'g13', text: 'Yến mạch cán dẹt: 1 túi 500g (~50k/túi)', sub: 'Dùng 180g/tuần cho 3 bữa sáng ngâm qua đêm' }
    ]
  },
  {
    title: '🥦 Rau củ, Trái cây & Gia vị (~135.000 – 175.000đ)',
    items: [
      { id: 'g14', text: 'Đậu cô ve: 1,4 – 1,5 kg (~35–42k)', sub: 'Luộc & xào thịt bò' },
      { id: 'g15', text: 'Dưa chuột: 7 – 8 quả / ~1,2 kg (~18–24k)', sub: 'Ăn tươi mang đi làm cực gọn' },
      { id: 'g16', text: 'Bí đỏ (hoặc bí đao): 1 miếng ~400g (~8–12k) + Cà chua bi 300g (~8–12k)', sub: 'Nấu canh & ăn kèm bữa trưa' },
      { id: 'g17', text: '50g nấm hương khô + 1 mớ ngải cứu + 1 nải chuối 8–10 quả (~38–50k)', sub: 'Làm chả ức gà, trứng ngải cứu & bữa phụ' },
      { id: 'g18', text: 'Gia vị: Sả, ớt, tỏi, hành, gừng, mắm, tiêu, tương ớt, dầu ô liu xịt (~30–35k)', sub: 'Lưu ý: Cắt hoàn toàn đường!' }
    ]
  }
];

function renderGroceryChecklist() {
  const wrap = document.getElementById('groceryChecklistContainer');
  if (!wrap) return;
  const checked = JSON.parse(localStorage.getItem('hb_grocery_checked') || '{}');
  wrap.innerHTML = '';

  for (const grp of GROCERY_GROUPS) {
    const box = document.createElement('div');
    box.className = 'grocery-group';
    box.innerHTML = `<h4>${grp.title}</h4>`;

    for (const item of grp.items) {
      const done = Boolean(checked[item.id]);
      const row = document.createElement('div');
      row.className = 'task-item' + (done ? ' done' : '');
      row.style.marginBottom = '6px';
      row.innerHTML = `
        <label class="toggle-inline" style="flex:1;align-items:flex-start">
          <input type="checkbox" ${done ? 'checked' : ''} style="margin-top:3px" />
          <span class="title">
            <strong>${escapeHtml(item.text)}</strong><br/>
            <small style="color:#94a3b8">${escapeHtml(item.sub)}</small>
          </span>
        </label>
      `;
      row.querySelector('input').onchange = (e) => {
        checked[item.id] = e.target.checked;
        localStorage.setItem('hb_grocery_checked', JSON.stringify(checked));
        renderGroceryChecklist();
      };
      box.appendChild(row);
    }
    wrap.appendChild(box);
  }
}

const resetGrocBtn = document.getElementById('resetGroceryBtn');
if (resetGrocBtn) {
  resetGrocBtn.onclick = () => {
    localStorage.removeItem('hb_grocery_checked');
    renderGroceryChecklist();
    showToast('Đã làm mới danh sách đi chợ tuần mới!');
  };
}

renderGroceryChecklist();

// Auth Login & Account Change Handlers
document.getElementById('loginForm')?.addEventListener('submit', async (e) => {
  e.preventDefault();
  const username = document.getElementById('loginUsername').value.trim();
  const password = document.getElementById('loginPassword').value;
  const errEl = document.getElementById('loginErrorMsg');
  errEl.classList.add('hidden');

  try {
    const res = await fetch('/api/auth/login', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ username, password })
    });
    const data = await res.json();
    if (!res.ok || !data.token) {
      errEl.textContent = data.error || 'Đăng nhập thất bại';
      errEl.classList.remove('hidden');
      return;
    }
    localStorage.setItem('hb_auth_token', data.token);
    document.getElementById('loginOverlay').classList.add('hidden');
    showToast(`Xin chào ${data.username}!`);
    loadAllState();
  } catch {
    errEl.textContent = 'Không thể kết nối tới Server';
    errEl.classList.remove('hidden');
  }
});

document.getElementById('openAccountModalBtn')?.addEventListener('click', () => {
  document.getElementById('newAccUsername').value = state.username || 'admin';
  document.getElementById('newAccPassword').value = '';
  document.getElementById('accountModal').classList.remove('hidden');
});
document.getElementById('closeAccountModalBtn')?.addEventListener('click', () => {
  document.getElementById('accountModal').classList.add('hidden');
});
document.getElementById('closeAccountBackdrop')?.addEventListener('click', () => {
  document.getElementById('accountModal').classList.add('hidden');
});

document.getElementById('changePassForm')?.addEventListener('submit', async (e) => {
  e.preventDefault();
  const newUsername = document.getElementById('newAccUsername').value.trim();
  const newPassword = document.getElementById('newAccPassword').value;
  const res = await apiFetch('/api/auth/change-password', {
    method: 'POST',
    body: JSON.stringify({ newUsername, newPassword })
  });
  if (res.token) {
    localStorage.setItem('hb_auth_token', res.token);
    state.username = res.username;
    renderServerIpPill();
    document.getElementById('accountModal').classList.add('hidden');
    showToast('Đã cập nhật mật khẩu thành công!');
  }
});

document.getElementById('logoutBtn')?.addEventListener('click', () => {
  localStorage.removeItem('hb_auth_token');
  document.getElementById('accountModal').classList.add('hidden');
  document.getElementById('loginOverlay').classList.remove('hidden');
});

loadAllState();
