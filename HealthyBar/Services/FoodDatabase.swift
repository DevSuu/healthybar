import Foundation

enum FoodDatabase {
    static let builtInFoods: [FoodItem] = [
        FoodItem(id: "f-prot-01", name: "Ức gà áp chảo / luộc", category: .protein, baseAmount: 100, unit: "g", kcal: 165, protein: 31.0, carb: 0.0, fat: 3.6),
        FoodItem(id: "f-prot-02", name: "Thịt bò thăn nạc", category: .protein, baseAmount: 100, unit: "g", kcal: 185, protein: 27.0, carb: 0.0, fat: 8.0),
        FoodItem(id: "f-prot-03", name: "Thịt heo thăn nạc luộc", category: .protein, baseAmount: 100, unit: "g", kcal: 145, protein: 26.0, carb: 0.0, fat: 4.0),
        FoodItem(id: "f-prot-05", name: "Cá hồi áp chảo", category: .protein, baseAmount: 100, unit: "g", kcal: 208, protein: 20.4, carb: 0.0, fat: 13.4),
        FoodItem(id: "f-prot-06", name: "Cá rô phi / Cá basa hấp", category: .protein, baseAmount: 100, unit: "g", kcal: 128, protein: 24.0, carb: 0.0, fat: 3.0),
        FoodItem(id: "f-prot-07", name: "Tôm hấp bóc vỏ", category: .protein, baseAmount: 100, unit: "g", kcal: 99, protein: 24.0, carb: 0.2, fat: 0.3),
        FoodItem(id: "f-prot-08", name: "Trứng gà luộc", category: .protein, baseAmount: 1, unit: "quả", kcal: 72, protein: 6.3, carb: 0.4, fat: 4.8),
        FoodItem(id: "f-prot-11", name: "Whey Protein Isolate", category: .protein, baseAmount: 1, unit: "muỗng", kcal: 120, protein: 25.0, carb: 2.0, fat: 1.0),
        FoodItem(id: "f-carb-01", name: "Cơm gạo lứt nấu chín", category: .carb, baseAmount: 100, unit: "g", kcal: 112, protein: 2.6, carb: 23.5, fat: 0.9),
        FoodItem(id: "f-carb-02", name: "Cơm trắng nấu chín", category: .carb, baseAmount: 100, unit: "g", kcal: 130, protein: 2.7, carb: 28.2, fat: 0.3),
        FoodItem(id: "f-carb-03", name: "Khoai lang luộc / nướng", category: .carb, baseAmount: 100, unit: "g", kcal: 86, protein: 1.6, carb: 20.1, fat: 0.1),
        FoodItem(id: "f-carb-04", name: "Yến mạch cán dẹt (Oats)", category: .carb, baseAmount: 50, unit: "g", kcal: 190, protein: 6.5, carb: 33.0, fat: 3.5),
        FoodItem(id: "f-carb-05", name: "Bánh mì nguyên cám / đen", category: .carb, baseAmount: 2, unit: "lát", kcal: 140, protein: 6.0, carb: 24.0, fat: 2.0),
        FoodItem(id: "f-veg-01", name: "Bông cải xanh luộc (Súp lơ)", category: .veggie, baseAmount: 100, unit: "g", kcal: 35, protein: 2.8, carb: 7.0, fat: 0.4),
        FoodItem(id: "f-veg-02", name: "Rau muống / Cải ngọt luộc", category: .veggie, baseAmount: 100, unit: "g", kcal: 22, protein: 2.1, carb: 3.6, fat: 0.2),
        FoodItem(id: "f-frt-01", name: "Sữa chua Hy Lạp / Không đường", category: .fruitDrink, baseAmount: 1, unit: "hộp", kcal: 95, protein: 8.5, carb: 6.0, fat: 3.2),
        FoodItem(id: "f-frt-02", name: "Chuối chín", category: .fruitDrink, baseAmount: 1, unit: "quả", kcal: 95, protein: 1.2, carb: 24.0, fat: 0.3),
        FoodItem(id: "f-vnd-01", name: "Phở bò tái (ít bánh, nước trong)", category: .vnDish, baseAmount: 1, unit: "tô", kcal: 420, protein: 26.0, carb: 56.0, fat: 9.5),
        FoodItem(id: "f-vnd-02", name: "Bánh mì kẹp ức gà / trứng", category: .vnDish, baseAmount: 1, unit: "ổ", kcal: 365, protein: 22.0, carb: 44.0, fat: 10.5)
    ]
}
