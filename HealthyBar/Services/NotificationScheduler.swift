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

    // MARK: - Reschedule From Exact Date Plans Synced From PC Server
    func rescheduleAll(store: PersonalHubStore) {
        cachedSounds = store.customSounds
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()

        var requests: [UNNotificationRequest] = []

        // 1. User Alarms (Chained bursts for continuous ringing)
        for alarm in store.alarms where alarm.isEnabled {
            let wavFile = store.customSounds.first(where: { $0.id == alarm.soundId })?.notificationWavName
                ?? AlarmAudioManager.defaultNotificationSoundName
            let soundObj = UNNotificationSound(named: UNNotificationSoundName(rawValue: wavFile))

            if alarm.repeatWeekdays.isEmpty {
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

        // 2. Upcoming 5 Exact Calendar Days: Leave-Work (17:50), Prep (20:30), Meals & Workouts!
        let now = Date()
        for dayOffset in 0..<5 {
            guard let targetDate = Calendar.current.date(byAdding: .day, value: dayOffset, to: now) else { continue }
            let dateKey = PersonalHubStore.dateKey(targetDate)
            let dayPlan = store.dayPlan(forKey: dateKey)

            // Meal notifications for this specific calendar date
            for slot in dayPlan.meals where slot.notifyEnabled && !slot.items.isEmpty {
                if let fire = dateAtTime(base: targetDate, hour: slot.hour, minute: slot.minute), fire > now {
                    let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                    let content = UNMutableNotificationContent()
                    content.title = "Đến giờ \(slot.slotType.displayTitle) (\(slot.totalKcal) kcal)"
                    content.body = slot.items.map { "\($0.formattedAmount) \($0.foodName)" }.joined(separator: ", ")
                    content.sound = .default
                    requests.append(UNNotificationRequest(
                        identifier: "meal_\(dateKey)_\(slot.slotType.rawValue)",
                        content: content,
                        trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                    ))
                }
            }

            // Workout notification for this specific calendar date
            let w = dayPlan.workout
            if !w.isRestDay && w.remindEnabled && !w.tasks.isEmpty {
                if let fire = dateAtTime(base: targetDate, hour: w.remindHour, minute: w.remindMinute), fire > now {
                    let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                    let content = UNMutableNotificationContent()
                    content.title = "Lịch tập hôm nay: \(w.focusTitle.isEmpty ? "Buổi tập" : w.focusTitle)"
                    content.body = w.tasks.map { $0.title }.prefix(3).joined(separator: " • ")
                    content.sound = .default
                    requests.append(UNNotificationRequest(
                        identifier: "workout_\(dateKey)",
                        content: content,
                        trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                    ))
                }
            }

            // Next-day carry-to-work notifications (17:50 leave work + 20:30 evening prep)
            if let nextDayDate = Calendar.current.date(byAdding: .day, value: 1, to: targetDate) {
                let nextKey = PersonalHubStore.dateKey(nextDayDate)
                let nextPlan = store.dayPlan(forKey: nextKey)
                let carryItems = nextPlan.meals.filter { $0.slotType.isCarryToWork }.flatMap { $0.items }

                if store.settings.leaveWorkRemindEnabled && !carryItems.isEmpty {
                    if let fire = dateAtTime(base: targetDate, hour: store.settings.leaveWorkHour, minute: store.settings.leaveWorkMinute), fire > now {
                        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                        let content = UNMutableNotificationContent()
                        content.title = "Sắp tan làm 18:00 • Đồ ăn Sáng & Trưa mai"
                        content.body = carryItems.map { "\($0.formattedAmount) \($0.foodName)" }.prefix(4).joined(separator: ", ")
                        content.sound = .default
                        requests.append(UNNotificationRequest(
                            identifier: "leavework_\(dateKey)",
                            content: content,
                            trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                        ))
                    }
                }

                if store.settings.eveningPrepRemindEnabled && !nextPlan.prepDone && !carryItems.isEmpty {
                    if let fire = dateAtTime(base: targetDate, hour: store.settings.eveningPrepHour, minute: store.settings.eveningPrepMinute), fire > now {
                        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                        let content = UNMutableNotificationContent()
                        content.title = "Chuẩn bị hộp cơm đi làm sáng mai (7:30)"
                        content.body = "Sơ chế tối nay: " + carryItems.map { "\($0.formattedAmount) \($0.foodName)" }.joined(separator: ", ")
                        content.sound = .default
                        requests.append(UNNotificationRequest(
                            identifier: "prep_\(dateKey)",
                            content: content,
                            trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                        ))
                    }
                }
            }
        }

        // 3. Office Water Reminders
        if store.settings.officeWaterRemindEnabled {
            for (h, m) in [(9, 30), (11, 0), (14, 30), (16, 30)] {
                var comps = DateComponents()
                comps.hour = h
                comps.minute = m
                let content = UNMutableNotificationContent()
                content.title = "Nhắc uống nước tại văn phòng 💧"
                content.body = "Uống 1 cốc nước 250ml để duy trì năng lượng làm việc nhé!"
                content.sound = .default
                requests.append(UNNotificationRequest(
                    identifier: "water_\(h)_\(m)",
                    content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
                ))
            }
        }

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
            content.userInfo = ["isAlarm": true, "label": label, "soundId": ringingSoundId?.uuidString ?? ""]
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: offset, repeats: false)
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "snooze_\(Int(offset))", content: content, trigger: trigger), withCompletionHandler: nil)
        }
        dismissRingingAlarm()
    }

    func dismissRingingAlarm() {
        AlarmAudioManager.shared.stopPlayback()
        ringingAlarmLabel = nil
        ringingSoundId = nil
    }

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
        content.userInfo = ["isAlarm": true, "label": alarm.label.isEmpty ? "Báo thức" : alarm.label, "soundId": alarm.soundId?.uuidString ?? ""]
        return content
    }

    private func nextOccurrence(hour: Int, minute: Int) -> Date? {
        let now = Date()
        guard let candidate = dateAtTime(base: now, hour: hour, minute: minute) else { return nil }
        return candidate > now ? candidate : Calendar.current.date(byAdding: .day, value: 1, to: candidate)
    }

    private func dateAtTime(base: Date, hour: Int, minute: Int) -> Date? {
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: base)
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        return Calendar.current.date(from: comps)
    }
}
