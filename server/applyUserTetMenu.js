const crypto = require('node:crypto');
const path = require('node:path');
const { DatabaseSync } = require('node:sqlite');

const dataDir = process.env.DATA_DIR || path.join(__dirname, 'data');
const dbPath = path.join(dataDir, 'healthybar.sqlite');
const db = new DatabaseSync(dbPath);
const nowIso = new Date().toISOString();

// 1. Calibrated Foods matching user's exact household estimations & cooked macros
const USER_MENU_FOODS = [
  // Protein & Cooked Meat Dishes (calibrated with olive oil spray & seasonings)
  { id: 'u-cha-uc-ga', name: 'Chả ức gà nấm hương nướng', category: 'protein', baseAmount: 200, unit: 'g', kcal: 315, protein: 44.0, carb: 3.5, fat: 13.5 },
  { id: 'u-uc-ga-sa-ot', name: 'Ức gà xào sả ớt (xịt dầu ô liu)', category: 'protein', baseAmount: 200, unit: 'g', kcal: 333, protein: 46.0, carb: 3.0, fat: 14.5 },
  { id: 'u-uc-ga-tieu-den', name: 'Ức gà áp chảo tiêu đen', category: 'protein', baseAmount: 180, unit: 'g', kcal: 298, protein: 41.5, carb: 1.5, fat: 13.0 },
  { id: 'u-dui-ga-nc', name: 'Thịt đùi gà bỏ da nướng nồi chiên', category: 'protein', baseAmount: 200, unit: 'g', kcal: 340, protein: 39.0, carb: 1.0, fat: 19.5 },
  { id: 'u-heo-than-ap-chao', name: 'Thịt heo thăn áp chảo tỏi tiêu', category: 'protein', baseAmount: 180, unit: 'g', kcal: 303, protein: 41.0, carb: 1.5, fat: 14.0 },
  { id: 'u-bo-xao-dau', name: 'Thịt bò thăn xào đậu cô ve (kèm 1 bát đậu)', category: 'protein', baseAmount: 170, unit: 'g bò', kcal: 328, protein: 41.0, carb: 8.0, fat: 14.0 },
  { id: 'u-trung-luoc', name: 'Trứng gà luộc sẵn', category: 'protein', baseAmount: 1, unit: 'quả', kcal: 70, protein: 6.2, carb: 0.5, fat: 4.8 },
  { id: 'u-trung-op-la', name: 'Trứng ốp la / xào cà chua (xịt dầu)', category: 'protein', baseAmount: 1, unit: 'quả', kcal: 80, protein: 6.2, carb: 0.8, fat: 5.8 },
  { id: 'u-trung-ngai-cuu', name: 'Trứng hấp ngải cứu', category: 'protein', baseAmount: 2, unit: 'quả', kcal: 152, protein: 13.0, carb: 2.5, fat: 10.0 },
  { id: 'u-dau-phu', name: 'Đậu phụ trắng (luộc / hấp / áp chảo)', category: 'protein', baseAmount: 1, unit: 'bìa vừa', kcal: 95, protein: 9.5, carb: 2.2, fat: 5.2 },

  // Dairy & Plant Milk
  { id: 'u-sua-chua-kd', name: 'Sữa chua không đường (100g)', category: 'fruitDrink', baseAmount: 1, unit: 'hộp', kcal: 60, protein: 4.0, carb: 4.5, fat: 3.0 },
  { id: 'u-sua-dau-nanh-kd', name: 'Sữa đậu nành không đường (200ml)', category: 'fruitDrink', baseAmount: 1, unit: 'hộp', kcal: 68, protein: 6.8, carb: 3.5, fat: 3.0 },
  { id: 'u-chuoi-vua', name: 'Chuối chín cỡ vừa', category: 'fruitDrink', baseAmount: 1, unit: 'quả', kcal: 90, protein: 1.1, carb: 22.8, fat: 0.3 },

  // Carbs (Household bowl / spoon estimations)
  { id: 'u-com-lut', name: 'Cơm gạo lứt chín (3/4 bát đầy ~170g)', category: 'carb', baseAmount: 0.75, unit: 'bát', kcal: 195, protein: 4.5, carb: 41.0, fat: 1.5 },
  { id: 'u-com-trang', name: 'Cơm trắng chín (3/4 bát hơi vơi ~155g)', category: 'carb', baseAmount: 0.75, unit: 'bát', kcal: 200, protein: 4.2, carb: 44.0, fat: 0.5 },
  { id: 'u-banh-mi-lut', name: 'Bánh mì gạo lứt cắt lát', category: 'carb', baseAmount: 2, unit: 'lát', kcal: 205, protein: 6.8, carb: 38.0, fat: 2.8 },
  { id: 'u-khoai-lang', name: 'Khoai lang chín (2/3 củ vừa ~170g)', category: 'carb', baseAmount: 1, unit: 'phần (2/3 củ)', kcal: 175, protein: 2.6, carb: 40.0, fat: 0.3 },
  { id: 'u-yen-mach', name: 'Yến mạch cán dẹt ngâm qua đêm (5–6 thìa canh)', category: 'carb', baseAmount: 60, unit: 'g', kcal: 215, protein: 7.8, carb: 39.0, fat: 3.8 },

  // Veggies & Soup
  { id: 'u-dau-cove', name: 'Đậu cô ve luộc (1 bát con đầy)', category: 'veggie', baseAmount: 1, unit: 'bát con', kcal: 35, protein: 2.5, carb: 7.0, fat: 0.3 },
  { id: 'u-bi-do-luoc', name: 'Bí đỏ / Bí đao luộc (1 bát con)', category: 'veggie', baseAmount: 1, unit: 'bát con', kcal: 35, protein: 1.5, carb: 8.0, fat: 0.2 },
  { id: 'u-canh-bi-thit', name: 'Canh bí đỏ nấu thịt băm nhỏ', category: 'veggie', baseAmount: 1, unit: 'bát', kcal: 62, protein: 5.0, carb: 7.5, fat: 1.5 },
  { id: 'u-dua-chuot', name: 'Dưa chuột tươi', category: 'veggie', baseAmount: 1, unit: 'quả vừa', kcal: 20, protein: 0.8, carb: 4.0, fat: 0.1 },
  { id: 'u-ca-chua-bi', name: 'Cà chua bi tươi (6–8 quả)', category: 'veggie', baseAmount: 7, unit: 'quả', kcal: 20, protein: 0.8, carb: 4.2, fat: 0.2 }
];

const upsertFood = db.prepare(`
  INSERT INTO foods (id, name, category, base_amount, unit, kcal, protein, carb, fat, is_custom, updated_at)
  VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 1, ?)
  ON CONFLICT(id) DO UPDATE SET
    name = excluded.name,
    category = excluded.category,
    base_amount = excluded.base_amount,
    unit = excluded.unit,
    kcal = excluded.kcal,
    protein = excluded.protein,
    carb = excluded.carb,
    fat = excluded.fat,
    is_custom = 1,
    updated_at = excluded.updated_at
`);

for (const f of USER_MENU_FOODS) {
  upsertFood.run(f.id, f.name, f.category, f.baseAmount, f.unit, f.kcal, f.protein, f.carb, f.fat, nowIso);
}

const foodMap = Object.fromEntries(USER_MENU_FOODS.map((f) => [f.id, f]));

function entry(id, amount) {
  const f = foodMap[id];
  if (!f) throw new Error('Missing food: ' + id);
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

// 2. Update Settings to match Phase 1 (1,900 kcal | 145g Protein | 2,800ml Water | 178cm | 80kg -> 73kg)
const nextSettings = {
  isMale: true,
  age: 25,
  heightCm: 178,
  targetWeightKg: 73.0,
  phaseTitle: 'GĐ1 (07/12–03/01): ~1,900 kcal | GĐ2 (04/01–05/02): Bỏ chuối 16h',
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
};

db.prepare(`
  INSERT INTO kv_store (key, value_json, updated_at)
  VALUES ('settings', ?, ?)
  ON CONFLICT(key) DO UPDATE SET value_json = excluded.value_json, updated_at = excluded.updated_at
`).run(JSON.stringify(nextSettings), nowIso);

// 3. Build Exact 7-Day Schedule with Phase 2 rule (04/01/2027 - 05/02/2027: drop 16:00 banana)
function buildMealsForDay(dow, isPhase2) {
  const snackNoteP2 = isPhase2 ? '✂️ Giai đoạn 2 (sát Tết): Đã tự động bỏ 1 quả chuối chiều (~1,830 kcal)' : 'Ăn nhẹ tại văn phòng lúc 16h00';

  switch (dow) {
    case 1: // Thứ 2 (~1,900 kcal | 143g Đạm)
      return [
        {
          slotType: 'breakfast', hour: 7, minute: 15, notifyEnabled: true,
          note: '⏱ 5 phút: Trộn hũ yến mạch ngâm từ tối qua + chuối + bóc 2 trứng luộc sẵn',
          items: [entry('u-yen-mach', 60), entry('u-sua-chua-kd', 1), entry('u-chuoi-vua', 1), entry('u-trung-luoc', 2)]
        },
        {
          slotType: 'lunch', hour: 12, minute: 0, notifyEnabled: true,
          note: '🍱 Hộp cất sẵn từ tối Chủ Nhật — quay nóng 10–15 phút',
          items: [entry('u-cha-uc-ga', 200), entry('u-com-lut', 0.75), entry('u-dau-cove', 1)]
        },
        {
          slotType: 'snack', hour: 16, minute: 0, notifyEnabled: true,
          note: snackNoteP2,
          items: isPhase2 ? [entry('u-sua-chua-kd', 1)] : [entry('u-sua-chua-kd', 1), entry('u-chuoi-vua', 1)]
        },
        {
          slotType: 'dinner', hour: 19, minute: 0, notifyEnabled: true,
          note: '🔥 NẤU ĐÔI 400g ức gà xào sả ớt + cắm 1 cốc gạo: Ăn 1 nửa tối T2, cất hộp 1 nửa cho Trưa T3!',
          items: [entry('u-uc-ga-sa-ot', 200), entry('u-com-lut', 0.75), entry('u-dau-cove', 1), entry('u-dau-phu', 1)]
        }
      ];

    case 2: // Thứ 3 (~1,920 kcal | 145g Đạm)
      return [
        {
          slotType: 'breakfast', hour: 7, minute: 15, notifyEnabled: true,
          note: '⏱ 3 phút: Khoai lang & 3 trứng luộc sẵn + sữa đậu nành + chuối',
          items: [entry('u-khoai-lang', 1), entry('u-trung-luoc', 3), entry('u-sua-dau-nanh-kd', 1), entry('u-chuoi-vua', 1)]
        },
        {
          slotType: 'lunch', hour: 12, minute: 0, notifyEnabled: true,
          note: '🍱 Hộp ức gà xào sả ớt từ tối Thứ 2',
          items: [entry('u-uc-ga-sa-ot', 200), entry('u-com-lut', 0.75), entry('u-dau-cove', 1), entry('u-dua-chuot', 1)]
        },
        {
          slotType: 'snack', hour: 16, minute: 0, notifyEnabled: true,
          note: 'Giữ nguyên cả GĐ1 & GĐ2 (không có chuối)',
          items: [entry('u-sua-chua-kd', 1), entry('u-trung-luoc', 1)]
        },
        {
          slotType: 'dinner', hour: 19, minute: 0, notifyEnabled: true,
          note: '🔥 NẤU ĐÔI 400g đùi gà bỏ da + nướng 2 phần khoai lang bằng nồi chiên không dầu cho Tối T3 & Trưa T4!',
          items: [entry('u-dui-ga-nc', 200), entry('u-khoai-lang', 1), entry('u-dau-cove', 1), entry('u-dau-phu', 1)]
        }
      ];

    case 3: // Thứ 4 (~1,920 kcal | 146g Đạm)
      return [
        {
          slotType: 'breakfast', hour: 7, minute: 15, notifyEnabled: true,
          note: '⏱ 5 phút: Nướng 2 lát bánh mì gạo lứt 2 phút + ốp 2 trứng + 1 trứng luộc + sữa chua + chuối',
          items: [entry('u-banh-mi-lut', 2), entry('u-trung-op-la', 2), entry('u-trung-luoc', 1), entry('u-sua-chua-kd', 1), entry('u-chuoi-vua', 1)]
        },
        {
          slotType: 'lunch', hour: 12, minute: 0, notifyEnabled: true,
          note: '🍱 Hộp đùi gà nướng & khoai lang từ tối Thứ 3',
          items: [entry('u-dui-ga-nc', 200), entry('u-khoai-lang', 1), entry('u-dua-chuot', 1), entry('u-ca-chua-bi', 7)]
        },
        {
          slotType: 'snack', hour: 16, minute: 0, notifyEnabled: true,
          note: 'Sữa đậu nành không đường + 1 trứng luộc sẵn',
          items: [entry('u-sua-dau-nanh-kd', 1), entry('u-trung-luoc', 1)]
        },
        {
          slotType: 'dinner', hour: 19, minute: 0, notifyEnabled: true,
          note: '🔥 NẤU ĐÔI 360g thịt heo thăn áp chảo tỏi tiêu + cắm 1 cốc gạo cho Tối T4 & Trưa T5!',
          items: [entry('u-heo-than-ap-chao', 180), entry('u-com-lut', 0.75), entry('u-canh-bi-thit', 1), entry('u-dau-phu', 1)]
        }
      ];

    case 4: // Thứ 5 (~1,905 kcal | 143g Đạm)
      return [
        {
          slotType: 'breakfast', hour: 7, minute: 15, notifyEnabled: true,
          note: '⏱ 5 phút: Yến mạch ngâm qua đêm cùng sữa chua + 2 trứng luộc sẵn',
          items: [entry('u-yen-mach', 60), entry('u-sua-chua-kd', 1), entry('u-trung-luoc', 2)]
        },
        {
          slotType: 'lunch', hour: 12, minute: 0, notifyEnabled: true,
          note: '🍱 Hộp thịt heo thăn áp chảo tỏi tiêu từ tối Thứ 4',
          items: [entry('u-heo-than-ap-chao', 180), entry('u-com-lut', 0.75), entry('u-bi-do-luoc', 1), entry('u-dua-chuot', 1)]
        },
        {
          slotType: 'snack', hour: 16, minute: 0, notifyEnabled: true,
          note: snackNoteP2,
          items: isPhase2 ? [entry('u-sua-chua-kd', 1), entry('u-trung-luoc', 1)] : [entry('u-sua-chua-kd', 1), entry('u-chuoi-vua', 1), entry('u-trung-luoc', 1)]
        },
        {
          slotType: 'dinner', hour: 19, minute: 0, notifyEnabled: true,
          note: '🔥 NẤU ĐÔI 360g ức gà áp chảo tiêu đen + 4 quả trứng hấp ngải cứu cho Tối T5 & Trưa T6!',
          items: [entry('u-uc-ga-tieu-den', 180), entry('u-trung-ngai-cuu', 2), entry('u-com-lut', 0.75), entry('u-dau-cove', 1)]
        }
      ];

    case 5: // Thứ 6 (~1,910 kcal | 149g Đạm)
      return [
        {
          slotType: 'breakfast', hour: 7, minute: 15, notifyEnabled: true,
          note: '⏱ 3 phút: Khoai lang luộc/nướng sẵn + 3 trứng luộc + sữa chua KĐ',
          items: [entry('u-khoai-lang', 1), entry('u-trung-luoc', 3), entry('u-sua-chua-kd', 1)]
        },
        {
          slotType: 'lunch', hour: 12, minute: 0, notifyEnabled: true,
          note: '🍱 Hộp ức gà tiêu đen & trứng ngải cứu từ tối Thứ 5',
          items: [entry('u-uc-ga-tieu-den', 180), entry('u-trung-ngai-cuu', 2), entry('u-com-lut', 0.75), entry('u-dua-chuot', 1)]
        },
        {
          slotType: 'snack', hour: 16, minute: 0, notifyEnabled: true,
          note: snackNoteP2,
          items: isPhase2 ? [entry('u-sua-dau-nanh-kd', 1)] : [entry('u-sua-dau-nanh-kd', 1), entry('u-chuoi-vua', 1)]
        },
        {
          slotType: 'dinner', hour: 19, minute: 0, notifyEnabled: true,
          note: '🔥 NẤU ĐÔI 340g bò thăn xào đậu cô ve + cắm 1 cốc gạo cho Tối T6 & Trưa T7!',
          items: [entry('u-bo-xao-dau', 170), entry('u-com-lut', 0.75), entry('u-dau-phu', 1)]
        }
      ];

    case 6: // Thứ 7 (~1,865 kcal | 142g Đạm)
      return [
        {
          slotType: 'breakfast', hour: 7, minute: 15, notifyEnabled: true,
          note: '⏱ 5 phút: Yến mạch ngâm qua đêm + sữa chua + chuối + 2 trứng luộc (Nhớ ngâm 60g yến mạch tối T6)',
          items: [entry('u-yen-mach', 60), entry('u-sua-chua-kd', 1), entry('u-chuoi-vua', 1), entry('u-trung-luoc', 2)]
        },
        {
          slotType: 'lunch', hour: 12, minute: 0, notifyEnabled: true,
          note: '🍱 Hộp bò thăn xào đậu cô ve từ tối Thứ 6',
          items: [entry('u-bo-xao-dau', 170), entry('u-com-lut', 0.75), entry('u-dua-chuot', 1)]
        },
        {
          slotType: 'snack', hour: 16, minute: 0, notifyEnabled: true,
          note: 'Sữa chua không đường + 1 trứng luộc sẵn',
          items: [entry('u-sua-chua-kd', 1), entry('u-trung-luoc', 1)]
        },
        {
          slotType: 'dinner', hour: 19, minute: 0, notifyEnabled: true,
          note: '✨ Đổi vị tối cuối tuần (nấu 1 bữa đơn 200g ức gà xào sả ớt + cơm trắng)',
          items: [entry('u-uc-ga-sa-ot', 200), entry('u-com-trang', 0.75), entry('u-dua-chuot', 1), entry('u-dau-phu', 1)]
        }
      ];

    default: // Chủ Nhật (~1,890 kcal | 148g Đạm)
      return [
        {
          slotType: 'breakfast', hour: 8, minute: 0, notifyEnabled: true,
          note: 'Thảnh thơi cuối tuần: 2 lát bánh mì gạo lứt kẹp 3 trứng ốp la/xào cà chua + sữa đậu nành',
          items: [entry('u-banh-mi-lut', 2), entry('u-trung-op-la', 3), entry('u-sua-dau-nanh-kd', 1)]
        },
        {
          slotType: 'lunch', hour: 12, minute: 15, notifyEnabled: true,
          note: 'Nướng 200g đùi gà bỏ da + 2/3 củ khoai lang bằng nồi chiên không dầu',
          items: [entry('u-dui-ga-nc', 200), entry('u-khoai-lang', 1), entry('u-dau-cove', 1)]
        },
        {
          slotType: 'snack', hour: 16, minute: 0, notifyEnabled: false,
          note: snackNoteP2,
          items: isPhase2 ? [entry('u-sua-chua-kd', 1)] : [entry('u-sua-chua-kd', 1), entry('u-chuoi-vua', 1)]
        },
        {
          slotType: 'dinner', hour: 19, minute: 0, notifyEnabled: true,
          note: '🔥 NẤU ĐÔI 400g chả ức gà nấm hương nướng cho Tối CN & Hộp Trưa Thứ 2! (Ngâm sẵn hũ 60g yến mạch cho sáng mai)',
          items: [entry('u-cha-uc-ga', 200), entry('u-com-lut', 0.75), entry('u-dau-cove', 1), entry('u-dau-phu', 1), entry('u-trung-luoc', 1)]
        }
      ];
  }
}

// Clear all daily plans before Monday next week (2026-12-07) and synthetic placeholder readings
db.exec("DELETE FROM daily_plans WHERE date < '2026-12-07';");
db.exec("DELETE FROM scale_readings WHERE protocol_variant LIKE 'Mốc xuất phát%';");

const getExisting = db.prepare('SELECT plan_json FROM daily_plans WHERE date = ?');
const savePlan = db.prepare(`
  INSERT INTO daily_plans (date, plan_json, updated_at)
  VALUES (?, ?, ?)
  ON CONFLICT(date) DO UPDATE SET plan_json = excluded.plan_json, updated_at = excluded.updated_at
`);

let cur = new Date(2026, 11, 7); // Thứ 2 tuần sau: 07/12/2026
const end = new Date(2027, 1, 5); // 05/02/2027 (29 Tết Giao Thừa)
let totalDays = 0;

while (cur <= end) {
  const y = cur.getFullYear();
  const m = String(cur.getMonth() + 1).padStart(2, '0');
  const d = String(cur.getDate()).padStart(2, '0');
  const key = `${y}-${m}-${d}`;
  const isPhase2 = key >= '2027-01-04';

  const row = getExisting.get(key);
  let plan = row ? JSON.parse(row.plan_json) : {
    date: key,
    prepDone: false,
    waterMl: 0,
    workout: {
      focusTitle: '',
      isRestDay: false,
      remindHour: 18,
      remindMinute: 30,
      remindEnabled: true,
      tasks: []
    }
  };

  plan.meals = buildMealsForDay(cur.getDay(), isPhase2);
  if (key === '2026-12-07') {
    const lunchSlot = plan.meals.find((s) => s.slotType === 'lunch');
    if (lunchSlot) {
      lunchSlot.note = '🍱 Ngày đầu ra quân (07/12): Tối CN 06/12 nhớ nướng sẵn 200g chả ức gà nấm hương + ngâm 60g yến mạch qua đêm!';
    }
  }
  savePlan.run(key, JSON.stringify(plan), nowIso);
  totalDays++;
  cur.setDate(cur.getDate() + 1);
}

console.log(`✅ Đã nạp thành công thực đơn vào ${totalDays} ngày (bắt đầu từ Thứ 2 07/12/2026 -> 05/02/2027)!`);
for (const testDate of ['2026-12-07', '2026-12-08', '2026-12-09', '2026-12-10', '2026-12-11', '2026-12-12', '2026-12-13', '2027-01-04']) {
  const p = JSON.parse(getExisting.get(testDate).plan_json);
  let kc = 0, pr = 0;
  for (const sl of p.meals) {
    for (const it of sl.items) {
      const r = it.amount / it.baseAmount;
      kc += Math.round(it.kcalPerBase * r);
      pr += it.proteinPerBase * r;
    }
  }
  console.log(`  ${testDate}: ${kc} kcal | ${Math.round(pr)}g Đạm`);
}
