import Foundation

enum Weekday: Int, Codable, CaseIterable, Identifiable {
    case monday = 2
    case tuesday = 3
    case wednesday = 4
    case thursday = 5
    case friday = 6
    case saturday = 7
    case sunday = 1

    var id: Int { rawValue }

    static let orderedWeek: [Weekday] = [
        .monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday
    ]

    var shortLabel: String {
        switch self {
        case .monday: return "T2"
        case .tuesday: return "T3"
        case .wednesday: return "T4"
        case .thursday: return "T5"
        case .friday: return "T6"
        case .saturday: return "T7"
        case .sunday: return "CN"
        }
    }

    var fullLabel: String {
        switch self {
        case .monday: return "Thứ 2"
        case .tuesday: return "Thứ 3"
        case .wednesday: return "Thứ 4"
        case .thursday: return "Thứ 5"
        case .friday: return "Thứ 6"
        case .saturday: return "Thứ 7"
        case .sunday: return "Chủ Nhật"
        }
    }

    var isWorkdayDefault: Bool {
        self != .sunday
    }

    static func from(date: Date, calendar: Calendar = .current) -> Weekday {
        let code = calendar.component(.weekday, from: date)
        return Weekday(rawValue: code) ?? .monday
    }
}

enum FoodCategory: String, Codable, CaseIterable, Identifiable {
    case protein = "Đạm (Protein)"
    case carb = "Tinh bột (Carb)"
    case veggie = "Rau củ & Xơ"
    case healthyFat = "Chất béo & Hạt"
    case fruitDrink = "Trái cây & Sữa"
    case vnDish = "Món Việt nhanh"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .protein: return "fish.fill"
        case .carb: return "takeoutbag.and.cup.and.straw.fill"
        case .veggie: return "leaf.fill"
        case .healthyFat: return "drop.circle.fill"
        case .fruitDrink: return "cup.and.saucer.fill"
        case .vnDish: return "fork.knife"
        }
    }
}

struct FoodItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var category: FoodCategory
    var baseAmount: Double
    var unit: String
    var kcal: Int
    var protein: Double
    var carb: Double
    var fat: Double
    var isCustom: Bool = false
}

enum MealSlotType: String, Codable, CaseIterable, Identifiable {
    case breakfast = "Bữa Sáng"
    case lunch = "Bữa Trưa"
    case snack = "Bữa Phụ Chiều"
    case dinner = "Bữa Tối"

    var id: String { rawValue }

    var workSubtitle: String {
        switch self {
        case .breakfast: return "Mang đi làm / Ăn trước 7:30"
        case .lunch: return "Hộp cơm trưa văn phòng"
        case .snack: return "Ăn nhẹ chiều ở công ty"
        case .dinner: return "Sau 18:00 tan làm về nhà"
        }
    }

    var isCarryToWork: Bool {
        self == .breakfast || self == .lunch
    }

    var defaultHour: Int {
        switch self {
        case .breakfast: return 7
        case .lunch: return 12
        case .snack: return 15
        case .dinner: return 19
        }
    }

    var defaultMinute: Int {
        switch self {
        case .breakfast: return 15
        case .lunch: return 0
        case .snack: return 30
        case .dinner: return 0
        }
    }

    var icon: String {
        switch self {
        case .breakfast: return "sunrise.fill"
        case .lunch: return "shippingbox.fill"
        case .snack: return "apple.logo"
        case .dinner: return "moon.stars.fill"
        }
    }
}

struct PlannedMealEntry: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var foodId: UUID
    var foodName: String
    var unit: String
    var baseAmount: Double
    var amount: Double
    var kcalPerBase: Int
    var proteinPerBase: Double
    var carbPerBase: Double
    var fatPerBase: Double

    var ratio: Double {
        guard baseAmount > 0 else { return 1.0 }
        return amount / baseAmount
    }

    var totalKcal: Int {
        Int((Double(kcalPerBase) * ratio).rounded())
    }

    var totalProtein: Double {
        ((proteinPerBase * ratio) * 10.0).rounded() / 10.0
    }

    var totalCarb: Double {
        ((carbPerBase * ratio) * 10.0).rounded() / 10.0
    }

    var totalFat: Double {
        ((fatPerBase * ratio) * 10.0).rounded() / 10.0
    }

    var formattedAmount: String {
        if amount.truncatingRemainder(dividingBy: 1) == 0 {
            return "\(Int(amount))\(unit == "g" || unit == "ml" ? unit : " " + unit)"
        }
        return String(format: "%.1f %@", amount, unit)
    }

    static func from(food: FoodItem, amount: Double? = nil) -> PlannedMealEntry {
        PlannedMealEntry(
            foodId: food.id,
            foodName: food.name,
            unit: food.unit,
            baseAmount: food.baseAmount,
            amount: amount ?? food.baseAmount,
            kcalPerBase: food.kcal,
            proteinPerBase: food.protein,
            carbPerBase: food.carb,
            fatPerBase: food.fat
        )
    }
}

struct DayMealSlot: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var slotType: MealSlotType
    var hour: Int
    var minute: Int
    var notifyEnabled: Bool = true
    var items: [PlannedMealEntry] = []

    var totalKcal: Int {
        items.reduce(0) { $0 + $1.totalKcal }
    }

    var totalProtein: Double {
        items.reduce(0.0) { $0 + $1.totalProtein }
    }

    var totalCarb: Double {
        items.reduce(0.0) { $0 + $1.totalCarb }
    }

    var totalFat: Double {
        items.reduce(0.0) { $0 + $1.totalFat }
    }

    var timeString: String {
        String(format: "%02d:%02d", hour, minute)
    }
}

struct NutritionTargets: Codable, Equatable {
    var phaseTitle: String = "Siết mỡ giữ cơ"
    var dailyKcal: Int = 1900
    var proteinGrams: Int = 145
    var carbGrams: Int = 185
    var fatGrams: Int = 55
    var waterGoalMl: Int = 2500
}

struct WorkoutTaskItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var detail: String
}

struct DayWorkoutPlan: Codable, Equatable {
    var weekday: Weekday
    var focusTitle: String
    var isRestDay: Bool
    var remindHour: Int = 18
    var remindMinute: Int = 30
    var remindEnabled: Bool = true
    var tasks: [WorkoutTaskItem] = []

    var timeString: String {
        String(format: "%02d:%02d", remindHour, remindMinute)
    }
}

struct SmartReminderSettings: Codable, Equatable {
    var leaveWorkRemindEnabled: Bool = true
    var leaveWorkHour: Int = 17
    var leaveWorkMinute: Int = 50

    var eveningPrepRemindEnabled: Bool = true
    var eveningPrepHour: Int = 20
    var eveningPrepMinute: Int = 30

    var officeWaterRemindEnabled: Bool = true
}

struct CustomSoundItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var displayName: String
    var originalFileName: String
    var notificationWavName: String
    var durationSeconds: Double
    var createdAt: Date = Date()
}

struct AlarmItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var hour: Int
    var minute: Int
    var label: String
    var repeatWeekdays: [Weekday]
    var isEnabled: Bool = true
    var soundId: UUID? = nil
    var snoozeEnabled: Bool = true

    var timeString: String {
        String(format: "%02d:%02d", hour, minute)
    }

    var repeatSummary: String {
        if repeatWeekdays.isEmpty { return "Một lần" }
        if repeatWeekdays.count == 7 { return "Mỗi ngày" }
        let workdays: Set<Weekday> = [.monday, .tuesday, .wednesday, .thursday, .friday]
        if Set(repeatWeekdays) == workdays { return "Thứ 2 – Thứ 6" }
        let sorted = Weekday.orderedWeek.filter { repeatWeekdays.contains($0) }
        return sorted.map { $0.shortLabel }.joined(separator: ", ")
    }
}
