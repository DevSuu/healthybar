import Foundation
import UIKit

final class PersonalHubStore: ObservableObject {
    // MARK: - Server Connection & Auth State
    @Published var serverBaseURL: String = UserDefaults.standard.string(forKey: "healthybar.server_url") ?? "https://healthybar.i4t.pro.vn" {
        didSet {
            var cleaned = serverBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "/+$", with: "", options: .regularExpression)
            if !cleaned.isEmpty && !cleaned.lowercased().hasPrefix("http://") && !cleaned.lowercased().hasPrefix("https://") {
                cleaned = "https://" + cleaned
            }
            if cleaned != serverBaseURL {
                serverBaseURL = cleaned
                return
            }
            UserDefaults.standard.set(cleaned, forKey: "healthybar.server_url")
        }
    }
    @Published var serverUsername: String = UserDefaults.standard.string(forKey: "healthybar.server_user") ?? "admin" {
        didSet { UserDefaults.standard.set(serverUsername, forKey: "healthybar.server_user") }
    }
    @Published var authToken: String = UserDefaults.standard.string(forKey: "healthybar.auth_token") ?? "" {
        didSet { UserDefaults.standard.set(authToken, forKey: "healthybar.auth_token") }
    }
    @Published var authErrorMessage: String? = nil
    @Published var isServerOnline: Bool = false
    @Published var isSyncing: Bool = false
    @Published var syncStatusText: String = "Bấm để đăng nhập & đồng bộ Server"

    var isAuthenticated: Bool { !authToken.isEmpty }

    // MARK: - Server-Backed Data (Mirrored Locally for Instant Startup)
    @Published var settings: ServerGlobalSettings {
        didSet { persistCache(); rescheduleNotifications() }
    }
    @Published var foods: [FoodItem] {
        didSet { persistCache() }
    }
    @Published var daysByDate: [String: DailyPlanRecord] {
        didSet { persistCache(); rescheduleNotifications() }
    }

    // MARK: - Device-Local Alarm & Custom Ringtone Data
    @Published var alarms: [AlarmItem] {
        didSet { persistCache(); rescheduleNotifications() }
    }
    @Published var customSounds: [CustomSoundItem] {
        didSet { persistCache() }
    }

    private struct LocalMirrorCache: Codable {
        var settings: ServerGlobalSettings
        var foods: [FoodItem]
        var daysByDate: [String: DailyPlanRecord]
        var alarms: [AlarmItem]
        var customSounds: [CustomSoundItem]
    }

    private let cacheURL: URL = {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docs.appendingPathComponent("server_mirror_v3.json")
    }()

    private var isBootstrapping = true
    weak var attachedBleManager: ScaleBluetoothManager?
    private var pollTimer: Timer?

    init() {
        if UserDefaults.standard.string(forKey: "healthybar.server_url") == "http://192.168.110.251:3456" {
            UserDefaults.standard.set("https://healthybar.i4t.pro.vn", forKey: "healthybar.server_url")
            self.serverBaseURL = "https://healthybar.i4t.pro.vn"
        }
        if let data = try? Data(contentsOf: cacheURL),
           let cached = try? JSONDecoder().decode(LocalMirrorCache.self, from: data) {
            self.settings = cached.settings
            self.foods = cached.foods.isEmpty ? FoodDatabase.builtInFoods : cached.foods
            self.daysByDate = cached.daysByDate
            self.alarms = cached.alarms
            self.customSounds = cached.customSounds
        } else {
            self.settings = ServerGlobalSettings()
            self.foods = FoodDatabase.builtInFoods
            self.daysByDate = [:]
            self.alarms = [
                AlarmItem(
                    hour: 6,
                    minute: 15,
                    label: "Thức dậy cân sáng & Đi làm",
                    repeatWeekdays: [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday],
                    isEnabled: false
                )
            ]
            self.customSounds = []
        }
        isBootstrapping = false
    }

    func attachAndStartAutoSync(ble: ScaleBluetoothManager) {
        self.attachedBleManager = ble
        ble.onNewReadingCaptured = { [weak self] reading in
            self?.pushReadingToServer(reading)
        }
        syncWithServer()

        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 15.0, repeats: true) { [weak self] _ in
            self?.syncWithServer(silent: true)
        }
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

    func dayPlan(for date: Date) -> DailyPlanRecord {
        let key = Self.dateKey(date)
        return daysByDate[key] ?? DailyPlanRecord.empty(for: key)
    }

    func dayPlan(forKey key: String) -> DailyPlanRecord {
        daysByDate[key] ?? DailyPlanRecord.empty(for: key)
    }

    var todayPlan: DailyPlanRecord { dayPlan(for: todayDate) }
    var tomorrowPlan: DailyPlanRecord { dayPlan(for: tomorrowDate) }

    func tomorrowCarrySlots() -> [DayMealSlot] {
        tomorrowPlan.meals.filter { $0.slotType.isCarryToWork }
    }

    func tomorrowPrepAggregatedIngredients() -> [String] {
        struct Agg { var name: String; var unit: String; var total: Double }
        var map: [String: Agg] = [:]
        var order: [String] = []
        for slot in tomorrowCarrySlots() {
            for item in slot.items {
                let k = "\(item.foodName.lowercased())|\(item.unit.lowercased())"
                if var ex = map[k] {
                    ex.total += item.amount
                    map[k] = ex
                } else {
                    map[k] = Agg(name: item.foodName, unit: item.unit, total: item.amount)
                    order.append(k)
                }
            }
        }
        return order.compactMap { k in
            guard let agg = map[k] else { return nil }
            let amt = agg.total.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(agg.total))" : String(format: "%.1f", agg.total)
            let sep = (agg.unit == "g" || agg.unit == "ml") ? "" : " "
            return "\(amt)\(sep)\(agg.unit) \(agg.name)"
        }
    }

    func todayConsumedMacros() -> (kcal: Int, protein: Double, carb: Double, fat: Double) {
        var k = 0, p = 0.0, c = 0.0, f = 0.0
        for slot in todayPlan.meals {
            for item in slot.items where item.done {
                k += item.totalKcal
                p += item.totalProtein
                c += item.totalCarb
                f += item.totalFat
            }
        }
        return (k, p, c, f)
    }

    // MARK: - Day Actions (Optimistic UI + Direct Server Sync)
    func toggleMealItemDone(date: Date = Date(), entryId: String) {
        let key = Self.dateKey(date)
        var plan = dayPlan(forKey: key)
        var newDone = false
        for sIdx in plan.meals.indices {
            for iIdx in plan.meals[sIdx].items.indices where plan.meals[sIdx].items[iIdx].id == entryId {
                plan.meals[sIdx].items[iIdx].done.toggle()
                newDone = plan.meals[sIdx].items[iIdx].done
            }
        }
        daysByDate[key] = plan
        lightHaptic()
        sendQuickPatch(dateKey: key, body: ["action": "toggleMealItem", "itemId": entryId, "done": newDone])
    }

    func isEntireSlotDone(_ slot: DayMealSlot) -> Bool {
        !slot.items.isEmpty && slot.items.allSatisfy { $0.done }
    }

    func toggleEntireSlot(date: Date = Date(), slotType: MealSlotType) {
        let key = Self.dateKey(date)
        var plan = dayPlan(forKey: key)
        guard let idx = plan.meals.firstIndex(where: { $0.slotType == slotType }),
              !plan.meals[idx].items.isEmpty else { return }
        let nextDone = !plan.meals[idx].items.allSatisfy { $0.done }
        for iIdx in plan.meals[idx].items.indices {
            plan.meals[idx].items[iIdx].done = nextDone
        }
        daysByDate[key] = plan
        lightHaptic()
        sendQuickPatch(dateKey: key, body: ["action": "toggleMealSlot", "slotType": slotType.rawValue, "done": nextDone])
    }

    func toggleWorkoutTask(date: Date = Date(), taskId: String) {
        let key = Self.dateKey(date)
        var plan = dayPlan(forKey: key)
        var newDone = false
        for idx in plan.workout.tasks.indices where plan.workout.tasks[idx].id == taskId {
            plan.workout.tasks[idx].done.toggle()
            newDone = plan.workout.tasks[idx].done
        }
        daysByDate[key] = plan
        lightHaptic()
        sendQuickPatch(dateKey: key, body: ["action": "toggleWorkoutTask", "taskId": taskId, "done": newDone])
    }

    func toggleTomorrowPrepDone() {
        let key = Self.dateKey(tomorrowDate)
        var plan = dayPlan(forKey: key)
        plan.prepDone.toggle()
        daysByDate[key] = plan
        lightHaptic()
        sendQuickPatch(dateKey: key, body: ["action": "setPrepDone", "prepDone": plan.prepDone])
    }

    func adjustTodayWater(by deltaMl: Int) {
        let key = Self.dateKey(todayDate)
        var plan = dayPlan(forKey: key)
        plan.waterMl = max(0, min(8000, plan.waterMl + deltaMl))
        daysByDate[key] = plan
        lightHaptic()
        sendQuickPatch(dateKey: key, body: ["action": "setWaterMl", "waterMl": plan.waterMl])
    }

    // MARK: - Full Date Plan Editing (Synced with Server)
    func saveDayPlan(_ updated: DailyPlanRecord) {
        daysByDate[updated.date] = updated
        guard let url = makeURL("/api/days/\(updated.date)"),
              let body = try? JSONEncoder().encode(updated) else { return }
        sendJsonRequest(url: url, method: "PUT", body: body) { [weak self] ok, _ in
            DispatchQueue.main.async {
                if ok { self?.isServerOnline = true }
            }
        }
    }

    func addFoodToDate(date: Date, slotType: MealSlotType, food: FoodItem, amount: Double) {
        let key = Self.dateKey(date)
        var plan = dayPlan(forKey: key)
        if let idx = plan.meals.firstIndex(where: { $0.slotType == slotType }) {
            plan.meals[idx].items.append(PlannedMealEntry.from(food: food, amount: amount))
        }
        saveDayPlan(plan)
    }

    func removeFoodFromDate(date: Date, slotType: MealSlotType, entryId: String) {
        let key = Self.dateKey(date)
        var plan = dayPlan(forKey: key)
        if let idx = plan.meals.firstIndex(where: { $0.slotType == slotType }) {
            plan.meals[idx].items.removeAll { $0.id == entryId }
        }
        saveDayPlan(plan)
    }

    func copyDatePlanToRange(sourceDate: Date, startDate: Date, endDate: Date, copyMeals: Bool, copyWorkout: Bool, skipSunday: Bool) {
        let srcKey = Self.dateKey(sourceDate)
        var targets: [String] = []
        var cur = Calendar.current.startOfDay(for: startDate)
        let end = Calendar.current.startOfDay(for: endDate)
        while cur <= end {
            let wd = Weekday.from(date: cur)
            if !(skipSunday && wd == .sunday) {
                targets.append(Self.dateKey(cur))
            }
            guard let next = Calendar.current.date(byAdding: .day, value: 1, to: cur) else { break }
            cur = next
        }
        guard !targets.isEmpty, let url = makeURL("/api/days/copy") else { return }
        let payload: [String: Any] = [
            "sourceDate": srcKey,
            "targetDates": targets,
            "copyMeals": copyMeals,
            "copyWorkout": copyWorkout
        ]
        guard let body = try? JSONSerialization.data(withJSONObject: payload) else { return }
        sendJsonRequest(url: url, method: "POST", body: body) { [weak self] ok, _ in
            if ok {
                DispatchQueue.main.async { self?.syncWithServer(silent: true) }
            }
        }
    }

    func pushSettingsToServer() {
        if let ble = attachedBleManager {
            ble.userProfile.isMale = settings.isMale
            ble.userProfile.age = settings.age
            ble.userProfile.heightCm = settings.heightCm
            ble.userProfile.targetWeightKg = settings.targetWeightKg
        }
        guard let url = makeURL("/api/settings"),
              let body = try? JSONEncoder().encode(settings) else { return }
        sendJsonRequest(url: url, method: "PUT", body: body) { [weak self] ok, _ in
            DispatchQueue.main.async {
                if ok { self?.isServerOnline = true }
            }
        }
    }

    func addCustomFood(_ food: FoodItem) {
        var item = food
        item.isCustom = true
        foods.insert(item, at: 0)
        guard let url = makeURL("/api/foods"),
              let body = try? JSONEncoder().encode(item) else { return }
        sendJsonRequest(url: url, method: "POST", body: body) { [weak self] ok, _ in
            if ok {
                DispatchQueue.main.async { self?.syncWithServer(silent: true) }
            }
        }
    }

    func pushReadingToServer(_ reading: ScaleReading) {
        guard let url = makeURL("/api/readings") else { return }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let dto = ServerReadingDTO(
            id: reading.id.uuidString,
            timestamp: iso.string(from: reading.timestamp),
            weightKg: reading.weightKg,
            impedanceOhm: reading.impedanceOhm,
            protocolVariant: reading.protocolVariant.rawValue,
            deviceName: reading.deviceName,
            hardwareId: reading.hardwareId,
            rawHex: reading.rawHex
        )
        guard let body = try? JSONEncoder().encode(dto) else { return }
        sendJsonRequest(url: url, method: "POST", body: body) { [weak self] ok, _ in
            DispatchQueue.main.async {
                if ok { self?.isServerOnline = true }
            }
        }
    }

    // MARK: - Login & Master Server Pull
    func loginToServer(password: String, completion: ((Bool) -> Void)? = nil) {
        authErrorMessage = nil
        guard let url = makeURL("/api/auth/login") else {
            authErrorMessage = "Địa chỉ tên miền Server không hợp lệ"
            completion?(false)
            return
        }
        isSyncing = true
        let payload: [String: String] = [
            "username": serverUsername.trimmingCharacters(in: .whitespacesAndNewlines),
            "password": password
        ]
        guard let body = try? JSONEncoder().encode(payload) else {
            isSyncing = false
            completion?(false)
            return
        }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 8.0
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = body

        struct LoginResp: Decodable {
            var ok: Bool?
            var username: String?
            var token: String?
            var error: String?
        }

        URLSession.shared.dataTask(with: req) { [weak self] data, response, err in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isSyncing = false
                if let err = err {
                    self.authErrorMessage = "Không kết nối được Server: \(err.localizedDescription)"
                    completion?(false)
                    return
                }
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                let parsed = data.flatMap { try? JSONDecoder().decode(LoginResp.self, from: $0) }
                guard code == 200, let token = parsed?.token, !token.isEmpty else {
                    self.authErrorMessage = parsed?.error ?? "Sai tài khoản hoặc mật khẩu"
                    completion?(false)
                    return
                }
                if let u = parsed?.username { self.serverUsername = u }
                self.authToken = token
                self.authErrorMessage = nil
                self.syncWithServer()
                completion?(true)
            }
        }.resume()
    }

    func logoutServer() {
        authToken = ""
        isServerOnline = false
        syncStatusText = "Đã đăng xuất khỏi Server"
    }

    func syncWithServer(silent: Bool = false) {
        guard !authToken.isEmpty else {
            isServerOnline = false
            syncStatusText = "Bấm để đăng nhập Server đồng bộ dữ liệu"
            return
        }
        guard let url = makeURL("/api/state") else {
            isServerOnline = false
            syncStatusText = "URL Server chưa hợp lệ"
            return
        }
        if !silent {
            isSyncing = true
            syncStatusText = "Đang đồng bộ với Server..."
        }

        var req = URLRequest(url: url)
        req.timeoutInterval = 6.0
        req.setValue("Bearer \(authToken)", forHTTPHeaderField: "Authorization")

        URLSession.shared.dataTask(with: req) { [weak self] data, response, error in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isSyncing = false

                let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
                if statusCode == 401 {
                    self.isServerOnline = false
                    self.authToken = ""
                    self.syncStatusText = "Phiên đăng nhập hết hạn — bấm để đăng nhập lại"
                    return
                }

                guard error == nil,
                      statusCode == 200,
                      let data = data,
                      let decoded = try? JSONDecoder().decode(ServerFullStateResponse.self, from: data) else {
                    self.isServerOnline = false
                    self.syncStatusText = "Đang dùng bản lưu đệm (Chưa kết nối được Server)"
                    return
                }

                self.isServerOnline = true
                let fmt = DateFormatter()
                fmt.dateFormat = "HH:mm:ss"
                self.syncStatusText = "Đã đồng bộ (\(self.serverUsername)) lúc \(fmt.string(from: Date()))"

                self.settings = decoded.settings
                if !decoded.foods.isEmpty {
                    self.foods = decoded.foods
                }
                self.daysByDate = decoded.days

                if let ble = self.attachedBleManager {
                    ble.userProfile.isMale = decoded.settings.isMale
                    ble.userProfile.age = decoded.settings.age
                    ble.userProfile.heightCm = decoded.settings.heightCm
                    ble.userProfile.targetWeightKg = decoded.settings.targetWeightKg

                    let serverIds = Set(decoded.readings.map { $0.id.lowercased() })
                    let unsynced = ble.savedReadings.filter { !serverIds.contains($0.id.uuidString.lowercased()) }
                    for r in unsynced {
                        self.pushReadingToServer(r)
                    }
                    ble.mergeServerReadings(decoded.readings, profile: ble.userProfile)
                }
            }
        }.resume()
    }

    // MARK: - Networking Helpers
    private func makeURL(_ path: String) -> URL? {
        let base = serverBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty else { return nil }
        return URL(string: base + path)
    }

    private func sendQuickPatch(dateKey: String, body: [String: Any]) {
        guard !authToken.isEmpty,
              let url = makeURL("/api/days/\(dateKey)/quick"),
              let data = try? JSONSerialization.data(withJSONObject: body) else { return }
        sendJsonRequest(url: url, method: "PATCH", body: data) { [weak self] ok, _ in
            DispatchQueue.main.async {
                if ok { self?.isServerOnline = true }
            }
        }
    }

    private func sendJsonRequest(url: URL, method: String, body: Data, completion: @escaping (Bool, Data?) -> Void) {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 7.0
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !authToken.isEmpty {
            req.setValue("Bearer \(authToken)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = body

        URLSession.shared.dataTask(with: req) { data, response, err in
            let ok = (err == nil) && ((response as? HTTPURLResponse)?.statusCode == 200)
            completion(ok, data)
        }.resume()
    }

    private func persistCache() {
        guard !isBootstrapping else { return }
        let snap = LocalMirrorCache(
            settings: settings,
            foods: foods,
            daysByDate: daysByDate,
            alarms: alarms,
            customSounds: customSounds
        )
        if let data = try? JSONEncoder().encode(snap) {
            try? data.write(to: cacheURL, options: .atomic)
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
