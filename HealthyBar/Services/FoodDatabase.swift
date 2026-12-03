import Foundation

enum FoodDatabase {
    static let builtInFoods: [FoodItem] = [
        // MARK: - Đạm (Protein)
        FoodItem(id: uuid(1), name: "Ức gà áp chảo / luộc", category: .protein, baseAmount: 100, unit: "g", kcal: 165, protein: 31.0, carb: 0.0, fat: 3.6),
        FoodItem(id: uuid(2), name: "Thịt bò thăn nạc", category: .protein, baseAmount: 100, unit: "g", kcal: 185, protein: 27.0, carb: 0.0, fat: 8.0),
        FoodItem(id: uuid(3), name: "Thịt heo thăn luộc / áp chảo", category: .protein, baseAmount: 100, unit: "g", kcal: 145, protein: 26.0, carb: 0.0, fat: 4.0),
        FoodItem(id: uuid(4), name: "Đùi gà bỏ da", category: .protein, baseAmount: 100, unit: "g", kcal: 175, protein: 24.0, carb: 0.0, fat: 8.2),
        FoodItem(id: uuid(5), name: "Cá hồi áp chảo", category: .protein, baseAmount: 100, unit: "g", kcal: 208, protein: 20.4, carb: 0.0, fat: 13.4),
        FoodItem(id: uuid(6), name: "Cá rô phi / Cá basa hấp", category: .protein, baseAmount: 100, unit: "g", kcal: 128, protein: 24.0, carb: 0.0, fat: 3.0),
        FoodItem(id: uuid(7), name: "Tôm hấp bóc vỏ", category: .protein, baseAmount: 100, unit: "g", kcal: 99, protein: 24.0, carb: 0.2, fat: 0.3),
        FoodItem(id: uuid(8), name: "Trứng gà luộc", category: .protein, baseAmount: 1, unit: "quả", kcal: 72, protein: 6.3, carb: 0.4, fat: 4.8),
        FoodItem(id: uuid(9), name: "Lòng trắng trứng", category: .protein, baseAmount: 1, unit: "quả", kcal: 17, protein: 3.6, carb: 0.2, fat: 0.1),
        FoodItem(id: uuid(10), name: "Đậu hũ trắng luộc", category: .protein, baseAmount: 100, unit: "g", kcal: 76, protein: 8.0, carb: 1.9, fat: 4.8),
        FoodItem(id: uuid(11), name: "Whey Protein Isolate", category: .protein, baseAmount: 1, unit: "muỗng", kcal: 120, protein: 25.0, carb: 2.0, fat: 1.0),
        FoodItem(id: uuid(12), name: "Cá ngừ ngâm nước", category: .protein, baseAmount: 100, unit: "g", kcal: 116, protein: 25.5, carb: 0.0, fat: 0.8),

        // MARK: - Tinh bột (Carb)
        FoodItem(id: uuid(20), name: "Cơm gạo lứt nấu chín", category: .carb, baseAmount: 100, unit: "g", kcal: 112, protein: 2.6, carb: 23.5, fat: 0.9),
        FoodItem(id: uuid(21), name: "Cơm trắng nấu chín", category: .carb, baseAmount: 100, unit: "g", kcal: 130, protein: 2.7, carb: 28.2, fat: 0.3),
        FoodItem(id: uuid(22), name: "Khoai lang luộc / nướng", category: .carb, baseAmount: 100, unit: "g", kcal: 86, protein: 1.6, carb: 20.1, fat: 0.1),
        FoodItem(id: uuid(23), name: "Yến mạch cán dẹt (Oats)", category: .carb, baseAmount: 50, unit: "g", kcal: 190, protein: 6.5, carb: 33.0, fat: 3.5),
        FoodItem(id: uuid(24), name: "Bánh mì nguyên cám / đen", category: .carb, baseAmount: 2, unit: "lát", kcal: 140, protein: 6.0, carb: 24.0, fat: 2.0),
        FoodItem(id: uuid(25), name: "Bún tươi trụng", category: .carb, baseAmount: 100, unit: "g", kcal: 110, protein: 1.8, carb: 25.0, fat: 0.2),
        FoodItem(id: uuid(26), name: "Ngô ngọt luộc", category: .carb, baseAmount: 1, unit: "bắp", kcal: 135, protein: 4.5, carb: 29.0, fat: 1.8),
        FoodItem(id: uuid(27), name: "Khoai tây luộc / nghiền", category: .carb, baseAmount: 100, unit: "g", kcal: 87, protein: 1.9, carb: 20.0, fat: 0.1),

        // MARK: - Rau củ & Xơ
        FoodItem(id: uuid(30), name: "Bông cải xanh luộc (Súp lơ)", category: .veggie, baseAmount: 100, unit: "g", kcal: 35, protein: 2.8, carb: 7.0, fat: 0.4),
        FoodItem(id: uuid(31), name: "Rau muống / Cải ngọt luộc", category: .veggie, baseAmount: 100, unit: "g", kcal: 22, protein: 2.1, carb: 3.6, fat: 0.2),
        FoodItem(id: uuid(32), name: "Dưa leo & Cà chua bi", category: .veggie, baseAmount: 100, unit: "g", kcal: 18, protein: 0.8, carb: 3.9, fat: 0.2),
        FoodItem(id: uuid(33), name: "Salad rau xà lách trộn", category: .veggie, baseAmount: 100, unit: "g", kcal: 25, protein: 1.4, carb: 4.2, fat: 0.3),
        FoodItem(id: uuid(34), name: "Nấm đùi gà / kim châm hấp", category: .veggie, baseAmount: 100, unit: "g", kcal: 35, protein: 3.1, carb: 6.5, fat: 0.4),
        FoodItem(id: uuid(35), name: "Đậu cô ve / Cà rốt luộc", category: .veggie, baseAmount: 100, unit: "g", kcal: 36, protein: 1.8, carb: 7.8, fat: 0.2),

        // MARK: - Chất béo tốt & Hạt
        FoodItem(id: uuid(40), name: "Quả bơ sáp", category: .healthyFat, baseAmount: 100, unit: "g", kcal: 160, protein: 2.0, carb: 8.5, fat: 14.7),
        FoodItem(id: uuid(41), name: "Hạt hạnh nhân / Óc chó / Điều", category: .healthyFat, baseAmount: 25, unit: "g", kcal: 148, protein: 5.2, carb: 5.0, fat: 12.8),
        FoodItem(id: uuid(42), name: "Bơ đậu phộng không đường", category: .healthyFat, baseAmount: 15, unit: "g", kcal: 90, protein: 4.0, carb: 3.0, fat: 7.5),
        FoodItem(id: uuid(43), name: "Dầu ô liu nguyên chất", category: .healthyFat, baseAmount: 1, unit: "thìa", kcal: 88, protein: 0.0, carb: 0.0, fat: 10.0),

        // MARK: - Trái cây & Sữa
        FoodItem(id: uuid(50), name: "Sữa chua Hy Lạp / Không đường", category: .fruitDrink, baseAmount: 1, unit: "hộp", kcal: 95, protein: 8.5, carb: 6.0, fat: 3.2),
        FoodItem(id: uuid(51), name: "Chuối chín", category: .fruitDrink, baseAmount: 1, unit: "quả", kcal: 95, protein: 1.2, carb: 24.0, fat: 0.3),
        FoodItem(id: uuid(52), name: "Táo đỏ / Ổi giòn", category: .fruitDrink, baseAmount: 1, unit: "quả", kcal: 80, protein: 0.8, carb: 20.0, fat: 0.2),
        FoodItem(id: uuid(53), name: "Sữa tươi không đường", category: .fruitDrink, baseAmount: 220, unit: "ml", kcal: 132, protein: 6.8, carb: 9.8, fat: 7.2),
        FoodItem(id: uuid(54), name: "Sữa đậu nành không đường", category: .fruitDrink, baseAmount: 200, unit: "ml", kcal: 88, protein: 7.0, carb: 4.0, fat: 4.2),
        FoodItem(id: uuid(55), name: "Cà phê đen đá không đường", category: .fruitDrink, baseAmount: 1, unit: "ly", kcal: 10, protein: 0.2, carb: 2.0, fat: 0.0),

        // MARK: - Món Việt nhanh
        FoodItem(id: uuid(60), name: "Phở bò tái (ít bánh, nước trong)", category: .vnDish, baseAmount: 1, unit: "tô", kcal: 420, protein: 26.0, carb: 56.0, fat: 9.5),
        FoodItem(id: uuid(61), name: "Bánh mì kẹp ức gà / trứng", category: .vnDish, baseAmount: 1, unit: "ổ", kcal: 365, protein: 22.0, carb: 44.0, fat: 10.5),
        FoodItem(id: uuid(62), name: "Gỏi cuốn tôm thịt", category: .vnDish, baseAmount: 2, unit: "cuốn", kcal: 150, protein: 11.0, carb: 20.0, fat: 2.8),
        FoodItem(id: uuid(63), name: "Bún thịt nướng nạc (ít mỡ)", category: .vnDish, baseAmount: 1, unit: "tô", kcal: 460, protein: 24.0, carb: 62.0, fat: 12.0),
        FoodItem(id: uuid(64), name: "Cháo yến mạch ức gà bằm", category: .vnDish, baseAmount: 1, unit: "tô", kcal: 310, protein: 27.0, carb: 36.0, fat: 5.5)
    ]

    static func defaultDietWeek() -> [Weekday: [DayMealSlot]] {
        let chicken = builtInFoods[0]
        let beef = builtInFoods[1]
        let egg = builtInFoods[7]
        let brownRice = builtInFoods[12]
        let sweetPotato = builtInFoods[14]
        let oats = builtInFoods[15]
        let bread = builtInFoods[16]
        let broccoli = builtInFoods[20]
        let greens = builtInFoods[21]
        let yogurt = builtInFoods[30]
        let banana = builtInFoods[31]

        var map: [Weekday: [DayMealSlot]] = [:]
        for day in Weekday.orderedWeek {
            let useAlt = (day == .tuesday || day == .thursday || day == .saturday)
            let breakfastItems: [PlannedMealEntry] = useAlt
                ? [.from(food: bread, amount: 2), .from(food: egg, amount: 2)]
                : [.from(food: oats, amount: 50), .from(food: egg, amount: 2), .from(food: banana, amount: 1)]

            let lunchItems: [PlannedMealEntry] = useAlt
                ? [.from(food: beef, amount: 150), .from(food: sweetPotato, amount: 180), .from(food: greens, amount: 150)]
                : [.from(food: chicken, amount: 180), .from(food: brownRice, amount: 150), .from(food: broccoli, amount: 150)]

            let snackItems: [PlannedMealEntry] = [.from(food: yogurt, amount: 1)]

            let dinnerItems: [PlannedMealEntry] = [
                .from(food: chicken, amount: 150),
                .from(food: brownRice, amount: 120),
                .from(food: greens, amount: 150)
            ]

            map[day] = [
                DayMealSlot(slotType: .breakfast, hour: 7, minute: 15, notifyEnabled: true, items: breakfastItems),
                DayMealSlot(slotType: .lunch, hour: 12, minute: 0, notifyEnabled: true, items: lunchItems),
                DayMealSlot(slotType: .snack, hour: 15, minute: 30, notifyEnabled: false, items: snackItems),
                DayMealSlot(slotType: .dinner, hour: 19, minute: 0, notifyEnabled: true, items: dinnerItems)
            ]
        }
        return map
    }

    static func defaultWorkoutWeek() -> [Weekday: DayWorkoutPlan] {
        [
            .monday: DayWorkoutPlan(
                weekday: .monday,
                focusTitle: "Ngực & Tay sau",
                isRestDay: false,
                tasks: [
                    WorkoutTaskItem(title: "Đẩy ngực phẳng (Bench Press)", detail: "4 hiệp × 10 lần"),
                    WorkoutTaskItem(title: "Đẩy ngực dốc lên tạ đơn", detail: "3 hiệp × 12 lần"),
                    WorkoutTaskItem(title: "Kéo cáp tay sau (Triceps Pushdown)", detail: "3 hiệp × 12 lần"),
                    WorkoutTaskItem(title: "Đi bộ dốc sau tập", detail: "15 phút")
                ]
            ),
            .tuesday: DayWorkoutPlan(
                weekday: .tuesday,
                focusTitle: "Lưng Xô & Tay trước",
                isRestDay: false,
                tasks: [
                    WorkoutTaskItem(title: "Kéo xô rộng tay (Lat Pulldown)", detail: "4 hiệp × 10 lần"),
                    WorkoutTaskItem(title: "Chèo cáp ngồi (Seated Row)", detail: "4 hiệp × 12 lần"),
                    WorkoutTaskItem(title: "Cuốn tạ đôi tay trước", detail: "3 hiệp × 12 lần"),
                    WorkoutTaskItem(title: "Plank siết bụng", detail: "3 hiệp × 60 giây")
                ]
            ),
            .wednesday: DayWorkoutPlan(
                weekday: .wednesday,
                focusTitle: "Nghỉ phục hồi / Giãn cơ",
                isRestDay: true,
                remindEnabled: false,
                tasks: []
            ),
            .thursday: DayWorkoutPlan(
                weekday: .thursday,
                focusTitle: "Chân & Mông Đùi",
                isRestDay: false,
                tasks: [
                    WorkoutTaskItem(title: "Squat / Đạp đùi (Leg Press)", detail: "4 hiệp × 10 lần"),
                    WorkoutTaskItem(title: "Romanian Deadlift (Đùi sau)", detail: "3 hiệp × 12 lần"),
                    WorkoutTaskItem(title: "Chùng chân bước (Lunges)", detail: "3 hiệp × 10 bước/chân"),
                    WorkoutTaskItem(title: "Nhón bắp chân", detail: "4 hiệp × 15 lần")
                ]
            ),
            .friday: DayWorkoutPlan(
                weekday: .friday,
                focusTitle: "Vai & Bụng",
                isRestDay: false,
                tasks: [
                    WorkoutTaskItem(title: "Đẩy vai tạ đơn (Shoulder Press)", detail: "4 hiệp × 10 lần"),
                    WorkoutTaskItem(title: "Bay vai ngang (Lateral Raise)", detail: "4 hiệp × 15 lần"),
                    WorkoutTaskItem(title: "Kéo cáp vai sau (Face Pull)", detail: "3 hiệp × 15 lần"),
                    WorkoutTaskItem(title: "Gập bụng treo người / Crunches", detail: "3 hiệp × 15 lần")
                ]
            ),
            .saturday: DayWorkoutPlan(
                weekday: .saturday,
                focusTitle: "Cardio / Thể thao cuối tuần",
                isRestDay: false,
                remindHour: 17,
                remindMinute: 0,
                tasks: [
                    WorkoutTaskItem(title: "Chạy bộ / Đạp xe đốt mỡ", detail: "30 – 40 phút"),
                    WorkoutTaskItem(title: "Giãn cơ toàn thân", detail: "10 phút")
                ]
            ),
            .sunday: DayWorkoutPlan(
                weekday: .sunday,
                focusTitle: "Nghỉ ngơi & Đi chợ tuần mới",
                isRestDay: true,
                remindEnabled: false,
                tasks: []
            )
        ]
    }

    private static func uuid(_ seed: Int) -> UUID {
        UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", seed)) ?? UUID()
    }
}
