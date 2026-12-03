const crypto = require('node:crypto');

const DEFAULT_SETTINGS = {
  isMale: true,
  age: 25,
  heightCm: 170,
  targetWeightKg: 65.0,
  phaseTitle: 'Siết mỡ giữ cơ',
  dailyKcal: 1900,
  proteinGrams: 145,
  carbGrams: 185,
  fatGrams: 55,
  waterGoalMl: 2500,
  leaveWorkRemindEnabled: true,
  leaveWorkHour: 17,
  leaveWorkMinute: 50,
  eveningPrepRemindEnabled: true,
  eveningPrepHour: 20,
  eveningPrepMinute: 30,
  officeWaterRemindEnabled: true
};

const SEED_FOODS = [
  // Protein
  { id: 'f-prot-01', name: 'Ức gà áp chảo / luộc', category: 'protein', baseAmount: 100, unit: 'g', kcal: 165, protein: 31.0, carb: 0.0, fat: 3.6, isCustom: false },
  { id: 'f-prot-02', name: 'Thịt bò thăn nạc', category: 'protein', baseAmount: 100, unit: 'g', kcal: 185, protein: 27.0, carb: 0.0, fat: 8.0, isCustom: false },
  { id: 'f-prot-03', name: 'Thịt heo thăn nạc luộc', category: 'protein', baseAmount: 100, unit: 'g', kcal: 145, protein: 26.0, carb: 0.0, fat: 4.0, isCustom: false },
  { id: 'f-prot-04', name: 'Đùi gà bỏ da áp chảo', category: 'protein', baseAmount: 100, unit: 'g', kcal: 175, protein: 24.0, carb: 0.0, fat: 8.2, isCustom: false },
  { id: 'f-prot-05', name: 'Cá hồi áp chảo', category: 'protein', baseAmount: 100, unit: 'g', kcal: 208, protein: 20.4, carb: 0.0, fat: 13.4, isCustom: false },
  { id: 'f-prot-06', name: 'Cá rô phi / Cá basa hấp', category: 'protein', baseAmount: 100, unit: 'g', kcal: 128, protein: 24.0, carb: 0.0, fat: 3.0, isCustom: false },
  { id: 'f-prot-07', name: 'Tôm hấp bóc vỏ', category: 'protein', baseAmount: 100, unit: 'g', kcal: 99, protein: 24.0, carb: 0.2, fat: 0.3, isCustom: false },
  { id: 'f-prot-08', name: 'Trứng gà luộc', category: 'protein', baseAmount: 1, unit: 'quả', kcal: 72, protein: 6.3, carb: 0.4, fat: 4.8, isCustom: false },
  { id: 'f-prot-09', name: 'Lòng trắng trứng', category: 'protein', baseAmount: 1, unit: 'quả', kcal: 17, protein: 3.6, carb: 0.2, fat: 0.1, isCustom: false },
  { id: 'f-prot-10', name: 'Đậu hũ trắng luộc', category: 'protein', baseAmount: 100, unit: 'g', kcal: 76, protein: 8.0, carb: 1.9, fat: 4.8, isCustom: false },
  { id: 'f-prot-11', name: 'Whey Protein Isolate', category: 'protein', baseAmount: 1, unit: 'muỗng', kcal: 120, protein: 25.0, carb: 2.0, fat: 1.0, isCustom: false },
  { id: 'f-prot-12', name: 'Cá ngừ ngâm nước', category: 'protein', baseAmount: 100, unit: 'g', kcal: 116, protein: 25.5, carb: 0.0, fat: 0.8, isCustom: false },

  // Carb
  { id: 'f-carb-01', name: 'Cơm gạo lứt nấu chín', category: 'carb', baseAmount: 100, unit: 'g', kcal: 112, protein: 2.6, carb: 23.5, fat: 0.9, isCustom: false },
  { id: 'f-carb-02', name: 'Cơm trắng nấu chín', category: 'carb', baseAmount: 100, unit: 'g', kcal: 130, protein: 2.7, carb: 28.2, fat: 0.3, isCustom: false },
  { id: 'f-carb-03', name: 'Khoai lang luộc / nướng', category: 'carb', baseAmount: 100, unit: 'g', kcal: 86, protein: 1.6, carb: 20.1, fat: 0.1, isCustom: false },
  { id: 'f-carb-04', name: 'Yến mạch cán dẹt (Oats)', category: 'carb', baseAmount: 50, unit: 'g', kcal: 190, protein: 6.5, carb: 33.0, fat: 3.5, isCustom: false },
  { id: 'f-carb-05', name: 'Bánh mì nguyên cám / đen', category: 'carb', baseAmount: 2, unit: 'lát', kcal: 140, protein: 6.0, carb: 24.0, fat: 2.0, isCustom: false },
  { id: 'f-carb-06', name: 'Bún tươi trụng', category: 'carb', baseAmount: 100, unit: 'g', kcal: 110, protein: 1.8, carb: 25.0, fat: 0.2, isCustom: false },
  { id: 'f-carb-07', name: 'Ngô ngọt luộc', category: 'carb', baseAmount: 1, unit: 'bắp', kcal: 135, protein: 4.5, carb: 29.0, fat: 1.8, isCustom: false },
  { id: 'f-carb-08', name: 'Khoai tây luộc / nghiền', category: 'carb', baseAmount: 100, unit: 'g', kcal: 87, protein: 1.9, carb: 20.0, fat: 0.1, isCustom: false },

  // Veggie
  { id: 'f-veg-01', name: 'Bông cải xanh luộc (Súp lơ)', category: 'veggie', baseAmount: 100, unit: 'g', kcal: 35, protein: 2.8, carb: 7.0, fat: 0.4, isCustom: false },
  { id: 'f-veg-02', name: 'Rau muống / Cải ngọt luộc', category: 'veggie', baseAmount: 100, unit: 'g', kcal: 22, protein: 2.1, carb: 3.6, fat: 0.2, isCustom: false },
  { id: 'f-veg-03', name: 'Dưa leo & Cà chua bi', category: 'veggie', baseAmount: 100, unit: 'g', kcal: 18, protein: 0.8, carb: 3.9, fat: 0.2, isCustom: false },
  { id: 'f-veg-04', name: 'Salad rau xà lách trộn', category: 'veggie', baseAmount: 100, unit: 'g', kcal: 25, protein: 1.4, carb: 4.2, fat: 0.3, isCustom: false },
  { id: 'f-veg-05', name: 'Nấm đùi gà / kim châm hấp', category: 'veggie', baseAmount: 100, unit: 'g', kcal: 35, protein: 3.1, carb: 6.5, fat: 0.4, isCustom: false },
  { id: 'f-veg-06', name: 'Đậu cô ve / Cà rốt luộc', category: 'veggie', baseAmount: 100, unit: 'g', kcal: 36, protein: 1.8, carb: 7.8, fat: 0.2, isCustom: false },

  // Healthy Fat
  { id: 'f-fat-01', name: 'Quả bơ sáp', category: 'healthyFat', baseAmount: 100, unit: 'g', kcal: 160, protein: 2.0, carb: 8.5, fat: 14.7, isCustom: false },
  { id: 'f-fat-02', name: 'Hạt hạnh nhân / Óc chó / Điều', category: 'healthyFat', baseAmount: 25, unit: 'g', kcal: 148, protein: 5.2, carb: 5.0, fat: 12.8, isCustom: false },
  { id: 'f-fat-03', name: 'Bơ đậu phộng không đường', category: 'healthyFat', baseAmount: 15, unit: 'g', kcal: 90, protein: 4.0, carb: 3.0, fat: 7.5, isCustom: false },
  { id: 'f-fat-04', name: 'Dầu ô liu nguyên chất', category: 'healthyFat', baseAmount: 1, unit: 'thìa', kcal: 88, protein: 0.0, carb: 0.0, fat: 10.0, isCustom: false },

  // Fruit & Drink
  { id: 'f-frt-01', name: 'Sữa chua Hy Lạp / Không đường', category: 'fruitDrink', baseAmount: 1, unit: 'hộp', kcal: 95, protein: 8.5, carb: 6.0, fat: 3.2, isCustom: false },
  { id: 'f-frt-02', name: 'Chuối chín', category: 'fruitDrink', baseAmount: 1, unit: 'quả', kcal: 95, protein: 1.2, carb: 24.0, fat: 0.3, isCustom: false },
  { id: 'f-frt-03', name: 'Táo đỏ / Ổi giòn', category: 'fruitDrink', baseAmount: 1, unit: 'quả', kcal: 80, protein: 0.8, carb: 20.0, fat: 0.2, isCustom: false },
  { id: 'f-frt-04', name: 'Sữa tươi không đường', category: 'fruitDrink', baseAmount: 220, unit: 'ml', kcal: 132, protein: 6.8, carb: 9.8, fat: 7.2, isCustom: false },
  { id: 'f-frt-05', name: 'Sữa đậu nành không đường', category: 'fruitDrink', baseAmount: 200, unit: 'ml', kcal: 88, protein: 7.0, carb: 4.0, fat: 4.2, isCustom: false },
  { id: 'f-frt-06', name: 'Cà phê đen đá không đường', category: 'fruitDrink', baseAmount: 1, unit: 'ly', kcal: 10, protein: 0.2, carb: 2.0, fat: 0.0, isCustom: false },

  // VN Dish
  { id: 'f-vnd-01', name: 'Phở bò tái (ít bánh, nước trong)', category: 'vnDish', baseAmount: 1, unit: 'tô', kcal: 420, protein: 26.0, carb: 56.0, fat: 9.5, isCustom: false },
  { id: 'f-vnd-02', name: 'Bánh mì kẹp ức gà / trứng', category: 'vnDish', baseAmount: 1, unit: 'ổ', kcal: 365, protein: 22.0, carb: 44.0, fat: 10.5, isCustom: false },
  { id: 'f-vnd-03', name: 'Gỏi cuốn tôm thịt', category: 'vnDish', baseAmount: 2, unit: 'cuốn', kcal: 150, protein: 11.0, carb: 20.0, fat: 2.8, isCustom: false },
  { id: 'f-vnd-04', name: 'Bún thịt nướng nạc (ít mỡ)', category: 'vnDish', baseAmount: 1, unit: 'tô', kcal: 460, protein: 24.0, carb: 62.0, fat: 12.0, isCustom: false },
  { id: 'f-vnd-05', name: 'Cháo yến mạch ức gà bằm', category: 'vnDish', baseAmount: 1, unit: 'tô', kcal: 310, protein: 27.0, carb: 36.0, fat: 5.5, isCustom: false }
];

function createEmptyDayPlan(dateStr) {
  return {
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
      focusTitle: 'Chưa đặt lịch tập',
      isRestDay: false,
      remindHour: 18,
      remindMinute: 30,
      remindEnabled: true,
      tasks: []
    }
  };
}

function makeFoodEntry(foodId, amount) {
  const f = SEED_FOODS.find((x) => x.id === foodId);
  if (!f) return null;
  return {
    id: crypto.randomUUID(),
    foodId: f.id,
    foodName: f.name,
    unit: f.unit,
    baseAmount: f.baseAmount,
    amount,
    kcalPerBase: f.kcal,
    proteinPerBase: f.protein,
    carbPerBase: f.carb,
    fatPerBase: f.fat,
    done: false
  };
}

function buildStarterDayPlan(dateStr) {
  const d = new Date(`${dateStr}T00:00:00`);
  const dow = d.getDay(); // 0=Sun, 1=Mon...
  const isSunday = dow === 0;
  const isWed = dow === 3;
  const useBeefDay = dow === 2 || dow === 4 || dow === 6;

  const workoutsByDow = {
    1: {
      focusTitle: 'Ngực & Tay sau',
      isRestDay: false,
      tasks: [
        { id: crypto.randomUUID(), title: 'Đẩy ngực phẳng (Bench Press)', detail: '4 hiệp × 10 lần', done: false },
        { id: crypto.randomUUID(), title: 'Đẩy ngực dốc lên tạ đơn', detail: '3 hiệp × 12 lần', done: false },
        { id: crypto.randomUUID(), title: 'Kéo cáp tay sau', detail: '3 hiệp × 12 lần', done: false }
      ]
    },
    2: {
      focusTitle: 'Lưng Xô & Tay trước',
      isRestDay: false,
      tasks: [
        { id: crypto.randomUUID(), title: 'Kéo xô rộng tay (Lat Pulldown)', detail: '4 hiệp × 10 lần', done: false },
        { id: crypto.randomUUID(), title: 'Chèo cáp ngồi (Seated Row)', detail: '4 hiệp × 12 lần', done: false },
        { id: crypto.randomUUID(), title: 'Cuốn tạ đôi tay trước', detail: '3 hiệp × 12 lần', done: false }
      ]
    },
    3: { focusTitle: 'Nghỉ phục hồi cơ', isRestDay: true, tasks: [] },
    4: {
      focusTitle: 'Chân & Đùi Mông',
      isRestDay: false,
      tasks: [
        { id: crypto.randomUUID(), title: 'Squat / Đạp đùi (Leg Press)', detail: '4 hiệp × 10 lần', done: false },
        { id: crypto.randomUUID(), title: 'Romanian Deadlift', detail: '3 hiệp × 12 lần', done: false },
        { id: crypto.randomUUID(), title: 'Nhón bắp chân', detail: '4 hiệp × 15 lần', done: false }
      ]
    },
    5: {
      focusTitle: 'Vai & Bụng',
      isRestDay: false,
      tasks: [
        { id: crypto.randomUUID(), title: 'Đẩy vai tạ đơn (Shoulder Press)', detail: '4 hiệp × 10 lần', done: false },
        { id: crypto.randomUUID(), title: 'Bay vai ngang (Lateral Raise)', detail: '4 hiệp × 15 lần', done: false },
        { id: crypto.randomUUID(), title: 'Plank siết bụng', detail: '3 hiệp × 60 giây', done: false }
      ]
    },
    6: {
      focusTitle: 'Cardio đốt mỡ cuối tuần',
      isRestDay: false,
      tasks: [
        { id: crypto.randomUUID(), title: 'Chạy bộ / Đạp xe', detail: '30 phút', done: false },
        { id: crypto.randomUUID(), title: 'Giãn cơ toàn thân', detail: '10 phút', done: false }
      ]
    },
    0: { focusTitle: 'Chủ Nhật nghỉ ngơi & Đi chợ', isRestDay: true, tasks: [] }
  };

  const w = workoutsByDow[dow] || workoutsByDow[1];

  return {
    date: dateStr,
    prepDone: false,
    waterMl: 0,
    meals: [
      {
        slotType: 'breakfast',
        hour: 7,
        minute: 15,
        notifyEnabled: true,
        items: useBeefDay
          ? [makeFoodEntry('f-carb-05', 2), makeFoodEntry('f-prot-08', 2)].filter(Boolean)
          : [makeFoodEntry('f-carb-04', 50), makeFoodEntry('f-prot-08', 2), makeFoodEntry('f-frt-02', 1)].filter(Boolean)
      },
      {
        slotType: 'lunch',
        hour: 12,
        minute: 0,
        notifyEnabled: true,
        items: useBeefDay
          ? [makeFoodEntry('f-prot-02', 160), makeFoodEntry('f-carb-03', 180), makeFoodEntry('f-veg-02', 150)].filter(Boolean)
          : [makeFoodEntry('f-prot-01', 180), makeFoodEntry('f-carb-01', 150), makeFoodEntry('f-veg-01', 150)].filter(Boolean)
      },
      {
        slotType: 'snack',
        hour: 15,
        minute: 30,
        notifyEnabled: false,
        items: [makeFoodEntry('f-frt-01', 1)].filter(Boolean)
      },
      {
        slotType: 'dinner',
        hour: 19,
        minute: 0,
        notifyEnabled: true,
        items: [makeFoodEntry('f-prot-06', 160), makeFoodEntry('f-carb-01', 120), makeFoodEntry('f-veg-03', 150)].filter(Boolean)
      }
    ],
    workout: {
      focusTitle: w.focusTitle,
      isRestDay: isSunday || isWed ? true : w.isRestDay,
      remindHour: 18,
      remindMinute: 30,
      remindEnabled: !(isSunday || isWed),
      tasks: w.tasks
    }
  };
}

module.exports = {
  DEFAULT_SETTINGS,
  SEED_FOODS,
  createEmptyDayPlan,
  buildStarterDayPlan
};
