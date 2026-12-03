import SwiftUI
import UniformTypeIdentifiers

struct AlarmsAndSettingsView: View {
    @EnvironmentObject var hub: PersonalHubStore
    @EnvironmentObject var ble: ScaleBluetoothManager
    @EnvironmentObject var notif: NotificationScheduler
    @EnvironmentObject var audio: AlarmAudioManager

    @State private var showAddAlarmSheet: Bool = false
    @State private var editingAlarm: AlarmItem? = nil
    @State private var showSoundLibrarySheet: Bool = false
    @State private var showMeasureSheet: Bool = false
    @State private var showScannerSheet: Bool = false
    @State private var showProfileHistorySheet: Bool = false
    @State private var showServerLoginSheet: Bool = false

    var body: some View {
        NavigationStack {
            List {
                // MARK: - 1. PC Server & Cloudflare Tunnel Account
                Section(
                    header: Text("Tài khoản & Máy chủ Cloudflare Tunnel"),
                    footer: Text("Nhập tên miền Cloudflare Tunnel trỏ về Docker Server của bạn và đăng nhập tài khoản để đồng bộ lịch 24/7 qua cả 4G lẫn Wi-Fi.")
                ) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(hub.isServerOnline ? Color.mint : Color.orange)
                            .frame(width: 9, height: 9)
                        Text(hub.syncStatusText)
                            .font(.caption)
                            .foregroundColor(hub.isServerOnline ? .mint : .orange)
                    }

                    HStack {
                        Text("Server")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Spacer()
                        Text(hub.serverBaseURL)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(.primary)
                            .lineLimit(1)
                    }

                    Button {
                        showServerLoginSheet = true
                    } label: {
                        Label(hub.isAuthenticated ? "Đổi tên miền / Đăng nhập lại (\(hub.serverUsername))" : "Đăng nhập tài khoản Server...", systemImage: "person.badge.key.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.mint)
                    }

                    if hub.isAuthenticated {
                        Button {
                            hub.syncWithServer()
                        } label: {
                            Label("Đồng bộ dữ liệu ngay", systemImage: "arrow.triangle.2.circlepath.circle.fill")
                                .foregroundColor(.cyan)
                        }
                    }
                }

                // MARK: - 2. Phone-Style Alarms + Custom MP3 / Voice
                Section(
                    header: HStack {
                        Text("Báo thức hẹn giờ")
                        Spacer()
                        Button {
                            showAddAlarmSheet = true
                        } label: {
                            Label("Thêm báo thức", systemImage: "plus.circle.fill")
                                .font(.caption.weight(.bold))
                        }
                    },
                    footer: Text("Nhạc chuông .mp3 hoặc bản ghi âm tải lên sẽ tự động chuyển chuẩn âm thanh hệ thống để reo cả khi khóa màn hình.")
                ) {
                    if hub.alarms.isEmpty {
                        Text("Chưa có báo thức nào. Bấm 'Thêm báo thức' để tạo mới.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(hub.alarms) { alarm in
                            alarmRow(alarm)
                        }
                        .onDelete { offsets in
                            hub.alarms.remove(atOffsets: offsets)
                        }
                    }

                    Button {
                        showSoundLibrarySheet = true
                    } label: {
                        HStack {
                            Label("Kho nhạc chuông (.mp3 / Ghi âm)", systemImage: "music.quarternote.3")
                                .foregroundColor(.mint)
                            Spacer()
                            Text("\(hub.customSounds.count) bản riêng")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                }

                // MARK: - 3. Workday Smart Notifications (Synced With Server)
                Section(header: Text("Thông báo thông minh giờ đi làm (7:30 – 18:00)")) {
                    if !notif.permissionGranted {
                        Button {
                            notif.requestPermissionIfNeeded()
                        } label: {
                            Label("Cấp quyền nhận Thông báo & Chuông trên iPhone", systemImage: "bell.badge.fill")
                                .foregroundColor(.orange)
                        }
                    }

                    HStack {
                        Toggle("Nhắc tan làm kiểm tra đồ mai", isOn: Binding(
                            get: { hub.settings.leaveWorkRemindEnabled },
                            set: { v in hub.settings.leaveWorkRemindEnabled = v; hub.pushSettingsToServer() }
                        ))
                        DatePicker("", selection: Binding(
                            get: { timeDate(h: hub.settings.leaveWorkHour, m: hub.settings.leaveWorkMinute) },
                            set: { d in
                                hub.settings.leaveWorkHour = Calendar.current.component(.hour, from: d)
                                hub.settings.leaveWorkMinute = Calendar.current.component(.minute, from: d)
                                hub.pushSettingsToServer()
                            }
                        ), displayedComponents: .hourAndMinute)
                        .labelsHidden()
                    }

                    HStack {
                        Toggle("Nhắc tối sơ chế hộp cơm mai", isOn: Binding(
                            get: { hub.settings.eveningPrepRemindEnabled },
                            set: { v in hub.settings.eveningPrepRemindEnabled = v; hub.pushSettingsToServer() }
                        ))
                        DatePicker("", selection: Binding(
                            get: { timeDate(h: hub.settings.eveningPrepHour, m: hub.settings.eveningPrepMinute) },
                            set: { d in
                                hub.settings.eveningPrepHour = Calendar.current.component(.hour, from: d)
                                hub.settings.eveningPrepMinute = Calendar.current.component(.minute, from: d)
                                hub.pushSettingsToServer()
                            }
                        ), displayedComponents: .hourAndMinute)
                        .labelsHidden()
                    }

                    Toggle("Nhắc uống nước giờ văn phòng", isOn: Binding(
                        get: { hub.settings.officeWaterRemindEnabled },
                        set: { v in hub.settings.officeWaterRemindEnabled = v; hub.pushSettingsToServer() }
                    ))
                }

                // MARK: - 4. Scale Bluetooth & Body Profile Tools
                Section(header: Text("Cân thông minh Bluetooth & Hồ sơ cơ thể")) {
                    Button {
                        showMeasureSheet = true
                    } label: {
                        Label("Đồng hồ Đo Cân & 12 Chỉ số BIA", systemImage: "scalemass.fill")
                            .foregroundColor(.primary)
                    }

                    Button {
                        showScannerSheet = true
                    } label: {
                        HStack {
                            Label("Dò sóng cân BLE & Khóa MAC", systemImage: "antenna.radiowaves.left.and.right")
                                .foregroundColor(.primary)
                            Spacer()
                            Text(ble.hasBoundScale ? "Đã khóa" : "Tự động")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }

                    Button {
                        showProfileHistorySheet = true
                    } label: {
                        HStack {
                            Label("Chiều cao, Tuổi & Lịch sử số cân", systemImage: "person.text.rectangle")
                                .foregroundColor(.primary)
                            Spacer()
                            Text("\(Int(hub.settings.heightCm))cm • \(hub.settings.age)t")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Báo Thức & Cài Đặt")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showAddAlarmSheet) {
                AlarmEditorSheet(existingAlarm: nil)
                    .environmentObject(hub)
                    .environmentObject(audio)
            }
            .sheet(item: $editingAlarm) { item in
                AlarmEditorSheet(existingAlarm: item)
                    .environmentObject(hub)
                    .environmentObject(audio)
            }
            .sheet(isPresented: $showSoundLibrarySheet) {
                CustomSoundManagerSheet()
                    .environmentObject(hub)
                    .environmentObject(audio)
            }
            .sheet(isPresented: $showMeasureSheet) {
                MeasureView()
                    .environmentObject(ble)
                    .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showScannerSheet) {
                BleScannerView()
                    .environmentObject(ble)
                    .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showProfileHistorySheet) {
                HistoryProfileView()
                    .environmentObject(ble)
                    .environmentObject(hub)
                    .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showServerLoginSheet) {
                ServerAccountLoginSheet()
                    .environmentObject(hub)
            }
        }
    }

    private func alarmRow(_ alarm: AlarmItem) -> some View {
        let soundName = hub.customSounds.first(where: { $0.id == alarm.soundId })?.displayName ?? "Chuông báo thức mặc định"
        return HStack {
            Button {
                editingAlarm = alarm
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(alarm.timeString)
                        .font(.system(size: 34, weight: .light, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(alarm.isEnabled ? .white : .gray)
                    Text("\(alarm.label.isEmpty ? "Báo thức" : alarm.label) • \(alarm.repeatSummary)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text("🎵 \(soundName)")
                        .font(.caption2)
                        .foregroundColor(.mint.opacity(0.85))
                }
            }
            .buttonStyle(.plain)
            Spacer()
            Toggle("", isOn: Binding(
                get: { alarm.isEnabled },
                set: { newVal in
                    if let idx = hub.alarms.firstIndex(where: { $0.id == alarm.id }) {
                        hub.alarms[idx].isEnabled = newVal
                    }
                }
            ))
            .labelsHidden()
        }
        .padding(.vertical, 4)
    }

    private func timeDate(h: Int, m: Int) -> Date {
        var c = DateComponents()
        c.hour = h
        c.minute = m
        return Calendar.current.date(from: c) ?? Date()
    }
}

struct AlarmEditorSheet: View {
    @EnvironmentObject var hub: PersonalHubStore
    @EnvironmentObject var audio: AlarmAudioManager
    @Environment(\.dismiss) private var dismiss

    let existingAlarm: AlarmItem?

    @State private var pickedTime: Date = Date()
    @State private var label: String = "Báo thức"
    @State private var selectedDays: Set<Weekday> = []
    @State private var selectedSoundId: UUID? = nil
    @State private var showSoundManager: Bool = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Giờ báo thức", selection: $pickedTime, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                }

                Section(header: Text("Tùy chọn báo thức")) {
                    TextField("Nhãn báo thức (vd: Dậy cân sáng)", text: $label)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Lặp lại vào các ngày")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        HStack(spacing: 6) {
                            ForEach(Weekday.orderedWeek) { day in
                                let active = selectedDays.contains(day)
                                Button {
                                    if active { selectedDays.remove(day) } else { selectedDays.insert(day) }
                                } label: {
                                    Text(day.shortLabel)
                                        .font(.caption.weight(.bold))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                        .background(active ? Color.mint : Color.secondary.opacity(0.18), in: RoundedRectangle(cornerRadius: 8))
                                        .foregroundColor(active ? .black : .primary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section(header: Text("Nhạc chuông báo thức")) {
                    Picker("Chọn nhạc chuông", selection: $selectedSoundId) {
                        Text("Chuông báo thức mặc định").tag(UUID?.none)
                        ForEach(hub.customSounds) { s in
                            Text(s.displayName).tag(UUID?.some(s.id))
                        }
                    }

                    Button {
                        let matched = hub.customSounds.first(where: { $0.id == selectedSoundId })
                        audio.togglePreview(sound: matched)
                    } label: {
                        Label(audio.isPlayingPreview ? "Dừng nghe thử" : "Nghe thử nhạc chuông đang chọn", systemImage: audio.isPlayingPreview ? "stop.circle.fill" : "play.circle.fill")
                            .foregroundColor(.cyan)
                    }

                    Button {
                        showSoundManager = true
                    } label: {
                        Label("Tải file .mp3 / Ghi âm nhạc chuông mới...", systemImage: "folder.badge.plus")
                            .foregroundColor(.mint)
                    }
                }
            }
            .navigationTitle(existingAlarm == nil ? "Thêm Báo Thức" : "Sửa Báo Thức")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if let ex = existingAlarm {
                    var c = DateComponents()
                    c.hour = ex.hour
                    c.minute = ex.minute
                    pickedTime = Calendar.current.date(from: c) ?? Date()
                    label = ex.label
                    selectedDays = Set(ex.repeatWeekdays)
                    selectedSoundId = ex.soundId
                }
            }
            .onDisappear { audio.stopPlayback() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        let h = Calendar.current.component(.hour, from: pickedTime)
                        let m = Calendar.current.component(.minute, from: pickedTime)
                        let orderedSelected = Weekday.orderedWeek.filter { selectedDays.contains($0) }
                        if let ex = existingAlarm, let idx = hub.alarms.firstIndex(where: { $0.id == ex.id }) {
                            hub.alarms[idx].hour = h
                            hub.alarms[idx].minute = m
                            hub.alarms[idx].label = label
                            hub.alarms[idx].repeatWeekdays = orderedSelected
                            hub.alarms[idx].soundId = selectedSoundId
                            hub.alarms[idx].isEnabled = true
                        } else {
                            hub.alarms.append(AlarmItem(
                                hour: h,
                                minute: m,
                                label: label,
                                repeatWeekdays: orderedSelected,
                                isEnabled: true,
                                soundId: selectedSoundId
                            ))
                        }
                        NotificationScheduler.shared.requestPermissionIfNeeded()
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $showSoundManager) {
                CustomSoundManagerSheet()
                    .environmentObject(hub)
                    .environmentObject(audio)
            }
        }
    }
}

struct CustomSoundManagerSheet: View {
    @EnvironmentObject var hub: PersonalHubStore
    @EnvironmentObject var audio: AlarmAudioManager
    @Environment(\.dismiss) private var dismiss

    @State private var showFileImporter: Bool = false
    @State private var recordingTitle: String = "Ghi âm báo thức của tôi"
    @State private var errorMessage: String? = nil

    var body: some View {
        NavigationStack {
            List {
                Section(
                    header: Text("Tải file âm thanh từ điện thoại"),
                    footer: Text("Hỗ trợ các file .mp3, .m4a (từ ứng dụng Ghi âm của iPhone), .wav lưu trong ứng dụng Tệp (Files).")
                ) {
                    Button {
                        showFileImporter = true
                    } label: {
                        Label("Chọn file .mp3 / bản ghi âm từ máy", systemImage: "square.and.arrow.down.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(.mint)
                    }
                }

                Section(header: Text("Hoặc thu âm giọng nói trực tiếp")) {
                    TextField("Tên bản ghi âm", text: $recordingTitle)

                    if audio.isRecordingVoice {
                        Button(role: .destructive) {
                            if let created = audio.finishVoiceRecording(customTitle: recordingTitle) {
                                hub.customSounds.insert(created, at: 0)
                            }
                        } label: {
                            Label("Dừng & Lưu bản ghi (\(audio.recordingSeconds)s / 28s)", systemImage: "stop.circle.fill")
                                .font(.subheadline.weight(.bold))
                        }
                    } else {
                        Button {
                            audio.startVoiceRecording { ok in
                                if !ok {
                                    errorMessage = "Không thể mở Micro — hãy kiểm tra quyền Micro trong Cài đặt iPhone."
                                }
                            }
                        } label: {
                            Label("Bấm để bắt đầu thu âm mới", systemImage: "mic.circle.fill")
                                .foregroundColor(.cyan)
                        }
                    }
                }

                if let err = errorMessage {
                    Section {
                        Text(err).font(.caption).foregroundColor(.red)
                    }
                }

                Section(header: Text("Nhạc chuông đã lưu (\(hub.customSounds.count))")) {
                    if hub.customSounds.isEmpty {
                        Text("Chưa có nhạc chuông tải lên nào.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(hub.customSounds) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.displayName)
                                        .font(.subheadline.weight(.semibold))
                                    Text(item.durationSeconds > 0 ? String(format: "Độ dài gốc: %.1f giây", item.durationSeconds) : "Đã sẵn sàng làm chuông")
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                Button {
                                    audio.togglePreview(sound: item)
                                } label: {
                                    Image(systemName: (audio.isPlayingPreview && audio.previewingSoundId == item.id) ? "stop.circle.fill" : "play.circle.fill")
                                        .font(.title2)
                                        .foregroundColor(.mint)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .onDelete { offsets in
                            let toRemove = offsets.map { hub.customSounds[$0] }
                            toRemove.forEach { audio.deleteSoundFiles($0) }
                            hub.customSounds.remove(atOffsets: offsets)
                        }
                    }
                }
            }
            .navigationTitle("Kho Nhạc Chuông")
            .navigationBarTitleDisplayMode(.inline)
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.audio],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let first = urls.first else { return }
                    do {
                        let created = try audio.importAudioFile(from: first)
                        hub.customSounds.insert(created, at: 0)
                        errorMessage = nil
                    } catch {
                        errorMessage = "Lỗi đọc file nhạc: \(error.localizedDescription)"
                    }
                case .failure(let err):
                    errorMessage = "Không mở được tệp: \(err.localizedDescription)"
                }
            }
            .onDisappear { audio.stopPlayback() }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                }
            }
        }
    }
}
