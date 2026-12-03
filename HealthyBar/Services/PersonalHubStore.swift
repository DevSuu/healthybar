import Foundation
import UIKit

final class PersonalHubStore: ObservableObject {
    @Published var targets: NutritionTargets {
        didSet { persist(); rescheduleNotifications() }
    }
    @Published var customFoods: [FoodItem] {
        didSet { persist() }
    }
    @Published var weeklyDiet: [Weekday: [DayMealSlot]] {
        didSet { persist(); rescheduleNotifications() }
    }
    @Published var weeklyWorkout: [Weekday: DayWorkoutPlan] {
        didSet { persist(); rescheduleNotifications() }
    }
    @Published var reminderSettings: SmartReminderSettings {
        didSet { persist(); rescheduleNotifications() }
    }
    @Published var alarms: [AlarmItem] {
        didSet { persist(); rescheduleNotifications() }
    }
    @Published var customSounds: [CustomSoundItem] {
        didSet { persist() }
    }

    // Daily tracking keyed by yyyy-MM-dd
    @Published var completedMealItemsByDate: [String: [String]] {
        didSet { persist() }
    }
    @Published var completedWorkoutTasksByDate: [String: [String]] {
        didSet { persist() }
    }
    @Published var prepCompletedTargetDates: [String] {
        didSet { persist(); rescheduleNotifications() }
    }
    @Published var waterIntakeByDate: [String: Int] {
        didSet { persist() }
    }

    private struct Snapshot: Codable {
        var targets: NutritionTargets
        var customFoods: [FoodItem]
        var weeklyDiet: [Weekday: [DayMealSlot]]
        var weeklyWorkout: [Weekday: DayWorkoutPlan]
        var reminderSettings: SmartReminderSettings
        var alarms: [AlarmItem]
        var customSounds: [CustomSoundItem]
        var completedMealItemsByDate: [String: [String]]
        var completedWorkoutTasksByDate: [String: [String]]
        var prepCompletedTargetDates: [String]
        var waterIntakeByDate: [String: Int]
    }

    private let storeURL: URL = {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docs.appendingPathComponent("personal_hub_v2.json")
    }()

    private var isBootstrapping = true

    init() {
        if let data = try? Data(contentsOf: storeURL),
           let snap = try? JSONDecoder().decode(Snapshot.self, from: data) {
            self.targets = snap.targets
            self.customFoods = snap.customFoods
            self.weeklyDiet = snap.weeklyDiet
            self.weeklyWorkout = snap.weeklyWorkout
            self.reminderSettings = snap.reminderSettings
            self.alarms = snap.alarms
            self.customSounds = snap.customSounds
            self.completedMealItemsByDate = snap.completedMealItemsByDate
            self.completedWorkoutTasksByDate = snap.completedWorkoutTasksByDate
            self.prepCompletedTargetDates = snap.prepCompletedTargetDates
            self.waterIntakeByDate = snap.waterIntakeByDate
        } else {
            self.targets = NutritionTargets()
            self.customFoods = []
            self.weeklyDiet = FoodDatabase.defaultDietWeek()
            self.weeklyWorkout = FoodDatabase.defaultWorkoutWeek()
            self.reminderSettings = SmartReminderSettings()
            self.alarms = [
                AlarmItem(
                    hour: 6,
                    minute: 15,
                    label: "Thức dậy cân sáng & Chuẩn bị đi làm",
                    repeatWeekdays: [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday],
                    isEnabled: false
                )
            ]
            self.customSounds = []
            self.completedMealItemsByDate = [:]
            self.completedWorkoutTasksByDate = [:]
            self.prepCompletedTargetDates = []
            self.waterIntakeByDate = [:]
        }
        isBootstrapping = false
    }

    var allFoods: [FoodItem] {
        customFoods + FoodDatabase.builtInFoods
    }

    // MARK: - Date Helpers
    static func dateKey(_ date: Date = Date()) -> String {
        let fmt = DateFormatter()
        fmt.calendar = Calendar(identifier: .gregorian)
        fmt.dateFormat = "yyyy-MM-dd"
        return fmt.string(from: date)
    }

    var todayDate: Date { Date() }
    var tomorrowDate: Date {
        Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
    }

    // MARK: - Diet Queries & Tickboxes
    func mealSlots(for weekday: Weekday) -> [DayMealSlot] {
        weeklyDiet[weekday] ?? FoodDatabase.defaultDietWeek()[weekday] ?? []
    }

    func todayMealSlots() -> [DayMealSlot] {
        mealSlots(for: Weekday.from(date: todayDate))
    }

    func tomorrowCarrySlots() -> [DayMealSlot] {
        let tmrWeekday = Weekday.from(date: tomorrowDate)
        return mealSlots(for: tmrWeekday).filter { $0.slotType.isCarryToWork }
    }

    /// Aggregates duplicate ingredients across tomorrow's Breakfast + Lunch so the user knows exact total grams to prep tonight!
    func tomorrowPrepAggregatedIngredients() -> [String] {
        struct Agg {
            var name: String
            var unit: String
            var total: Double
        }
        var map: [String: Agg] = [:]
        var order: [String] = []
        for slot in tomorrowCarrySlots() {
            for item in slot.items {
                let key = "\(item.foodName.lowercased())|\(item.unit.lowercased())"
                if var existing = map[key] {
                    existing.total += item.amount
                    map[key] = existing
                } else {
                    map[key] = Agg(name: item.foodName, unit: item.unit, total: item.amount)
                    order.append(key)
                }
            }
        }
        return order.compactMap { key in
            guard let agg = map[key] else { return nil }
            let amtStr = agg.total.truncatingRemainder(dividingBy: 1) == 0
                ? "\(Int(agg.total))"
                : String(format: "%.1f", agg.total)
            let sep = (agg.unit == "g" || agg.unit == "ml") ? "" : " "
            return "\(amtStr)\(sep)\(agg.unit) \(agg.name)"
        }
    }

    func isMealItemDone(_ entryId: UUID, on date: Date = Date()) -> Bool {
        let key = Self.dateKey(date)
        return completedMealItemsByDate[key]?.contains(entryId.uuidString) ?? false
    }

    func toggleMealItemDone(_ entryId: UUID, on date: Date = Date()) {
        let key = Self.dateKey(date)
        var arr = completedMealItemsByDate[key] ?? []
        if let idx = arr.firstIndex(of: entryId.uuidString) {
            arr.remove(at: idx)
        } else {
            arr.append(entryId.uuidString)
            lightHaptic()
        }
        completedMealItemsByDate[key] = arr
    }

    func isEntireSlotDone(_ slot: DayMealSlot, on date: Date = Date()) -> Bool {
        guard !slot.items.isEmpty else { return false }
        return slot.items.allSatisfy { isMealItemDone($0.id, on: date) }
    }

    func toggleEntireSlot(_ slot: DayMealSlot, on date: Date = Date()) {
        let key = Self.dateKey(date)
        var arr = completedMealItemsByDate[key] ?? []
        let allDone = isEntireSlotDone(slot, on: date)
        for item in slot.items {
            arr.removeAll { $0 == item.id.uuidString }
            if !allDone {
                arr.append(item.id.uuidString)
            }
        }
        if !allDone { lightHaptic() }
        completedMealItemsByDate[key] = arr
    }

    func todayConsumedMacros() -> (kcal: Int, protein: Double, carb: Double, fat: Double) {
        var k = 0
        var p = 0.0
        var c = 0.0
        var f = 0.0
        for slot in todayMealSlots() {
            for item in slot.items where isMealItemDone(item.id, on: todayDate) {
                k += item.totalKcal
                p += item.totalProtein
                c += item.totalCarb
                f += item.totalFat
            }
        }
        return (k, p, c, f)
    }

    func todayPlannedMacros() -> (kcal: Int, protein: Double, carb: Double, fat: Double) {
        var k = 0
        var p = 0.0
        var c = 0.0
        var f = 0.0
        for slot in todayMealSlots() {
            k += slot.totalKcal
            p += slot.totalProtein
            c += slot.totalCarb
            f += slot.totalFat
        }
        return (k, p, c, f)
    }

    // MARK: - Tomorrow Meal Prep Tickbox
    var isTomorrowPrepDone: Bool {
        let key = Self.dateKey(tomorrowDate)
        return prepCompletedTargetDates.contains(key)
    }

    func toggleTomorrowPrepDone() {
        let key = Self.dateKey(tomorrowDate)
        if let idx = prepCompletedTargetDates.firstIndex(of: key) {
            prepCompletedTargetDates.remove(at: idx)
        } else {
            prepCompletedTargetDates.append(key)
            lightHaptic()
        }
    }

    // MARK: - Diet Editing
    func addFoodToSlot(weekday: Weekday, slotType: MealSlotType, food: FoodItem, amount: Double) {
        var slots = mealSlots(for: weekday)
        if let idx = slots.firstIndex(where: { $0.slotType == slotType }) {
            slots[idx].items.append(PlannedMealEntry.from(food: food, amount: amount))
        }
        weeklyDiet[weekday] = slots
    }

    func removeFoodFromSlot(weekday: Weekday, slotType: MealSlotType, entryId: UUID) {
        var slots = mealSlots(for: weekday)
        if let idx = slots.firstIndex(where: { $0.slotType == slotType }) {
            slots[idx].items.removeAll { $0.id == entryId }
        }
        weeklyDiet[weekday] = slots
    }

    func updateSlotTime(weekday: Weekday, slotType: MealSlotType, hour: Int, minute: Int, notify: Bool) {
        var slots = mealSlots(for: weekday)
        if let idx = slots.firstIndex(where: { $0.slotType == slotType }) {
            slots[idx].hour = hour
            slots[idx].minute = minute
            slots[idx].notifyEnabled = notify
        }
        weeklyDiet[weekday] = slots
    }

    func copyDayDietToWorkweek(from sourceDay: Weekday) {
        let sourceSlots = mealSlots(for: sourceDay)
        for targetDay in [Weekday.monday, .tuesday, .wednesday, .thursday, .friday, .saturday] where targetDay != sourceDay {
            let cloned = sourceSlots.map { slot in
                DayMealSlot(
                    slotType: slot.slotType,
                    hour: slot.hour,
                    minute: slot.minute,
                    notifyEnabled: slot.notifyEnabled,
                    items: slot.items.map { item in
                        var copy = item
                        copy.id = UUID()
                        return copy
                    }
                )
            }
            weeklyDiet[targetDay] = cloned
        }
        lightHaptic()
    }

    func addCustomFood(_ food: FoodItem) {
        var item = food
        item.isCustom = true
        customFoods.insert(item, at: 0)
    }

    // MARK: - Workout Queries & Tickboxes
    func workoutPlan(for weekday: Weekday) -> DayWorkoutPlan {
        weeklyWorkout[weekday] ?? DayWorkoutPlan(weekday: weekday, focusTitle: "Tập luyện", isRestDay: false)
    }

    func todayWorkoutPlan() -> DayWorkoutPlan {
        workoutPlan(for: Weekday.from(date: todayDate))
    }

    func isWorkoutTaskDone(_ taskId: UUID, on date: Date = Date()) -> Bool {
        let key = Self.dateKey(date)
        return completedWorkoutTasksByDate[key]?.contains(taskId.uuidString) ?? false
    }

    func toggleWorkoutTask(_ taskId: UUID, on date: Date = Date()) {
        let key = Self.dateKey(date)
        var arr = completedWorkoutTasksByDate[key] ?? []
        if let idx = arr.firstIndex(of: taskId.uuidString) {
            arr.remove(at: idx)
        } else {
            arr.append(taskId.uuidString)
            lightHaptic()
        }
        completedWorkoutTasksByDate[key] = arr
    }

    func updateWorkoutPlan(_ plan: DayWorkoutPlan) {
        weeklyWorkout[plan.weekday] = plan
    }

    // MARK: - Water Intake
    var todayWaterMl: Int {
        waterIntakeByDate[Self.dateKey(todayDate)] ?? 0
    }

    func adjustTodayWater(by deltaMl: Int) {
        let key = Self.dateKey(todayDate)
        let current = waterIntakeByDate[key] ?? 0
        waterIntakeByDate[key] = max(0, min(6000, current + deltaMl))
        lightHaptic()
    }

    // MARK: - Persistence & Notification Trigger
    private func persist() {
        guard !isBootstrapping else { return }
        let snap = Snapshot(
            targets: targets,
            customFoods: customFoods,
            weeklyDiet: weeklyDiet,
            weeklyWorkout: weeklyWorkout,
            reminderSettings: reminderSettings,
            alarms: alarms,
            customSounds: customSounds,
            completedMealItemsByDate: completedMealItemsByDate,
            completedWorkoutTasksByDate: completedWorkoutTasksByDate,
            prepCompletedTargetDates: prepCompletedTargetDates,
            waterIntakeByDate: waterIntakeByDate
        )
        if let data = try? JSONEncoder().encode(snap) {
            try? data.write(to: storeURL, options: .atomic)
        }
    }

    func rescheduleNotifications() {
        guard !isBootstrapping else { return }
        NotificationScheduler.shared.rescheduleAll(store: self)
    }

    private func lightHaptic() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}
