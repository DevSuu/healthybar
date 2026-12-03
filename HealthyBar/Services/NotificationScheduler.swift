import Foundation
import UserNotifications

final class NotificationScheduler: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationScheduler()

    @Published var permissionGranted: Bool = false
    @Published var ringingAlarmLabel: String? = nil
    @Published var ringingSoundId: UUID? = nil

    private var cachedSounds: [CustomSoundItem] = []

    override private init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
        refreshAuthorizationStatus()
    }

    func requestPermissionIfNeeded() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { [weak self] granted, _ in
            DispatchQueue.main.async {
                self?.permissionGranted = granted
            }
        }
    }

    func refreshAuthorizationStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            DispatchQueue.main.async {
                self?.permissionGranted = (settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional)
            }
        }
    }

    // MARK: - Master Reschedule (Respects iOS 64-Notification Limit)
    func rescheduleAll(store: PersonalHubStore) {
        cachedSounds = store.customSounds
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()

        var requests: [UNNotificationRequest] = []

        // 1. User Alarms (Highest Priority — chained bursts for continuous ringing)
        for alarm in store.alarms where alarm.isEnabled {
            let wavFile = store.customSounds.first(where: { $0.id == alarm.soundId })?.notificationWavName
                ?? AlarmAudioManager.defaultNotificationSoundName
            let soundObj = UNNotificationSound(named: UNNotificationSoundName(rawValue: wavFile))

            if alarm.repeatWeekdays.isEmpty {
                // One-time alarm: schedule 4 consecutive 30s bursts (2 full minutes)
                if let nextDate = nextOccurrence(hour: alarm.hour, minute: alarm.minute) {
                    for burst in 0..<4 {
                        let fireDate = nextDate.addingTimeInterval(Double(burst * 30))
                        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fireDate)
                        let content = makeAlarmContent(alarm: alarm, sound: soundObj)
                        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                        requests.append(UNNotificationRequest(identifier: "alarm_\(alarm.id.uuidString)_once_\(burst)", content: content, trigger: trigger))
                    }
                }
            } else {
                // Repeating weekday alarm: schedule :00 and :30 on each chosen day
                for day in alarm.repeatWeekdays {
                    for sec in [0, 30] {
                        var comps = DateComponents()
                        comps.weekday = day.rawValue
                        comps.hour = alarm.hour
                        comps.minute = alarm.minute
                        comps.second = sec
                        let content = makeAlarmContent(alarm: alarm, sound: soundObj)
                        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
                        requests.append(UNNotificationRequest(identifier: "alarm_\(alarm.id.uuidString)_\(day.rawValue)_\(sec)", content: content, trigger: trigger))
                    }
                }
            }
        }

        // 2. Smart 17:50 Leave-Work Grocery / Prep Reminder
        if store.reminderSettings.leaveWorkRemindEnabled {
            let ingredients = store.tomorrowPrepAggregatedIngredients()
            let summary = ingredients.isEmpty
                ? "Kiểm tra thực đơn Sáng & Trưa ngày mai trước khi về nhà nhé!"
                : "Sáng & Trưa mai cần: \(ingredients.prefix(4).joined(separator: ", "))\(ingredients.count > 4 ? "..." : ""). Ghé mua nếu tủ lạnh thiếu nhé!"

            for workday in [Weekday.monday, .tuesday, .wednesday, .thursday, .friday, .saturday] {
                var comps = DateComponents()
                comps.weekday = workday.rawValue
                comps.hour = store.reminderSettings.leaveWorkHour
                comps.minute = store.reminderSettings.leaveWorkMinute
                let content = UNMutableNotificationContent()
                content.title = "Sắp tan làm 18:00 • Thực đơn ngày mai"
                content.body = summary
                content.sound = .default
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
                requests.append(UNNotificationRequest(identifier: "smart_leavework_\(workday.rawValue)", content: content, trigger: trigger))
            }
        }

        // 3. Smart 20:30 Evening Meal-Prep Reminder (Skipped tonight if user already ticked Prep Done!)
        if store.reminderSettings.eveningPrepRemindEnabled && !store.isTomorrowPrepDone {
            if let tonightFire = specificTodayDate(hour: store.reminderSettings.eveningPrepHour, minute: store.reminderSettings.eveningPrepMinute),
               tonightFire > Date() {
                let ingredients = store.tomorrowPrepAggregatedIngredients()
                let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: tonightFire)
                let content = UNMutableNotificationContent()
                content.title = "Chuẩn bị hộp cơm đi làm sáng mai (7:30)"
                content.body = ingredients.isEmpty
                    ? "Nhớ chuẩn bị bữa Sáng & Trưa ngày mai rồi vào app tick hoàn thành nhé!"
                    : "Sơ chế sẵn tối nay: \(ingredients.joined(separator: ", "))."
                content.sound = .default
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                requests.append(UNNotificationRequest(identifier: "smart_prep_tonight", content: content, trigger: trigger))
            }
        }

        // 4. Today & Tomorrow Meal Slot Notifications
        for slot in store.todayMealSlots() where slot.notifyEnabled && !slot.items.isEmpty {
            var comps = DateComponents()
            comps.hour = slot.hour
            comps.minute = slot.minute
            let dishNames = slot.items.map { "\($0.formattedAmount) \($0.foodName)" }.joined(separator: ", ")
            let content = UNMutableNotificationContent()
            content.title = "Đến giờ \(slot.slotType.rawValue) (\(slot.totalKcal) kcal)"
            content.body = dishNames
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
            requests.append(UNNotificationRequest(identifier: "meal_daily_\(slot.slotType.rawValue)", content: content, trigger: trigger))
        }

        // 5. Weekly Workout Reminders
        for day in Weekday.orderedWeek {
            let plan = store.workoutPlan(for: day)
            guard !plan.isRestDay && plan.remindEnabled && !plan.tasks.isEmpty else { continue }
            var comps = DateComponents()
            comps.weekday = day.rawValue
            comps.hour = plan.remindHour
            comps.minute = plan.remindMinute
            let content = UNMutableNotificationContent()
            content.title = "Lịch tập hôm nay: \(plan.focusTitle)"
            content.body = "Gồm \(plan.tasks.count) bài tập đang chờ bạn hoàn thành và tick trong HealthyBar!"
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
            requests.append(UNNotificationRequest(identifier: "workout_\(day.rawValue)", content: content, trigger: trigger))
        }

        // 6. Office Hours Water Reminders (09:30, 11:00, 14:30, 16:30)
        if store.reminderSettings.officeWaterRemindEnabled {
            let slots = [(9, 30), (11, 0), (14, 30), (16, 30)]
            for (h, m) in slots {
                var comps = DateComponents()
                comps.hour = h
                comps.minute = m
                let content = UNMutableNotificationContent()
                content.title = "Nhắc uống nước tại văn phòng 💧"
                content.body = "Uống 1 cốc nước 250ml để giữ trao đổi chất tốt nhé!"
                content.sound = .default
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
                requests.append(UNNotificationRequest(identifier: "water_\(h)_\(m)", content: content, trigger: trigger))
            }
        }

        // Enforce iOS 64 pending request cap safely
        for req in requests.prefix(62) {
            center.add(req, withCompletionHandler: nil)
        }
    }

    func snoozeRingingAlarm5Minutes() {
        let label = ringingAlarmLabel ?? "Báo thức HealthyBar"
        let soundItem = cachedSounds.first(where: { $0.id == ringingSoundId })
        let wavName = soundItem?.notificationWavName ?? AlarmAudioManager.defaultNotificationSoundName
        let soundObj = UNNotificationSound(named: UNNotificationSoundName(rawValue: wavName))

        for offset in [300.0, 330.0] {
            let content = UNMutableNotificationContent()
            content.title = "⏰ \(label) (Báo lại)"
            content.body = "Đã hết 5 phút báo lại — chạm để tắt báo thức."
            content.sound = soundObj
            content.userInfo = [
                "isAlarm": true,
                "label": label,
                "soundId": ringingSoundId?.uuidString ?? ""
            ]
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: offset, repeats: false)
            let req = UNNotificationRequest(identifier: "snooze_\(Int(offset))", content: content, trigger: trigger)
            UNUserNotificationCenter.current().add(req, withCompletionHandler: nil)
        }
        dismissRingingAlarm()
    }

    func dismissRingingAlarm() {
        AlarmAudioManager.shared.stopPlayback()
        ringingAlarmLabel = nil
        ringingSoundId = nil
    }

    // MARK: - UNUserNotificationCenterDelegate
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let info = notification.request.content.userInfo
        if (info["isAlarm"] as? Bool) == true {
            activateInAppRinging(from: info)
            completionHandler([.banner, .list])
        } else {
            completionHandler([.banner, .list, .sound])
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let info = response.notification.request.content.userInfo
        if (info["isAlarm"] as? Bool) == true {
            activateInAppRinging(from: info)
        }
        completionHandler()
    }

    private func activateInAppRinging(from info: [AnyHashable: Any]) {
        let label = (info["label"] as? String) ?? "Báo thức"
        let soundUUID = (info["soundId"] as? String).flatMap { UUID(uuidString: $0) }
        DispatchQueue.main.async {
            self.ringingAlarmLabel = label
            self.ringingSoundId = soundUUID
            let matched = self.cachedSounds.first(where: { $0.id == soundUUID })
            AlarmAudioManager.shared.playAlarmLoop(sound: matched)
        }
    }

    private func makeAlarmContent(alarm: AlarmItem, sound: UNNotificationSound) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "⏰ \(alarm.label.isEmpty ? "Báo thức" : alarm.label)"
        content.body = "Báo thức lúc \(alarm.timeString) — chạm mở để tắt hoặc báo lại 5 phút."
        content.sound = sound
        content.userInfo = [
            "isAlarm": true,
            "label": alarm.label.isEmpty ? "Báo thức" : alarm.label,
            "soundId": alarm.soundId?.uuidString ?? ""
        ]
        return content
    }

    private func nextOccurrence(hour: Int, minute: Int) -> Date? {
        let now = Date()
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: now)
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        guard let candidate = Calendar.current.date(from: comps) else { return nil }
        if candidate > now { return candidate }
        return Calendar.current.date(byAdding: .day, value: 1, to: candidate)
    }

    private func specificTodayDate(hour: Int, minute: Int) -> Date? {
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        return Calendar.current.date(from: comps)
    }
}
