import SwiftUI
import WebKit
import Combine
import UniformTypeIdentifiers
import UIKit

// MARK: - Weak WKScriptMessageHandler Proxy (Prevents Retain Cycles)
private final class WeakScriptMessageProxy: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(target: WKScriptMessageHandler) {
        self.target = target
    }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}

// MARK: - Codable Bridge Payloads
private struct NativeBootPayload: Codable {
    var serverBaseURL: String
    var username: String
    var password: String
    var authToken: String
}

private struct BleDeviceBridgeDTO: Codable {
    var id: String
    var name: String
    var rssi: Int
    var packetCount: Int
    var manufacturerHex: String
    var embeddedMac: String?
}

private struct BleSnapshotBridgePayload: Codable {
    var statusMessage: String
    var isScanning: Bool
    var liveWeightKg: Double
    var liveImpedanceOhm: Double?
    var isWeightLocked: Bool
    var activeRawHex: String
    var boundDisplayName: String
    var boundHardwareMac: String
    var boundPeripheralUUID: String
    var showAllBleDevices: Bool
    var devices: [BleDeviceBridgeDTO]
    var packetLogs: [String]
}

private struct BleLockedEventBridgePayload: Codable {
    var reading: ServerReadingDTO
}

private struct AlarmBridgeDTO: Codable {
    var id: String
    var hour: Int
    var minute: Int
    var label: String
    var repeatWeekdays: [Int]
    var isEnabled: Bool
    var soundId: String?
    var snoozeEnabled: Bool
}

private struct CustomSoundBridgeDTO: Codable {
    var id: String
    var displayName: String
    var durationSeconds: Double
}

private struct NativeAlarmsBridgePayload: Codable {
    var alarms: [AlarmBridgeDTO]
    var customSounds: [CustomSoundBridgeDTO]
    var isRecordingVoice: Bool
    var recordingSeconds: Int
    var previewingSoundId: String?
}

// MARK: - Main Hybrid WebView + Native Hardware Bridge Controller
final class OtaWebBridgeController: NSObject, ObservableObject {
    @Published var isInitialLoading: Bool = true
    @Published var showOfflineFallback: Bool = false
    @Published var lastErrorText: String = ""
    @Published var showNativeEmergencyTabs: Bool = false

    private(set) var webView: WKWebView!
    private var cancellables = Set<AnyCancellable>()
    private var isAttached = false
    private var triedCacheFallback = false

    weak var bleManager: ScaleBluetoothManager?
    weak var hubStore: PersonalHubStore?
    weak var audioManager: AlarmAudioManager?
    weak var notifScheduler: NotificationScheduler?

    override init() {
        super.init()
        configureWebView()
    }

    private func configureWebView() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []

        let contentController = WKUserContentController()
        contentController.add(WeakScriptMessageProxy(target: self), name: "healthyBar")

        let bootScript = WKUserScript(
            source: buildBootInjectionJs(),
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        )
        contentController.addUserScript(bootScript)
        config.userContentController = contentController

        let wv = WKWebView(frame: .zero, configuration: config)
        let darkBg = UIColor(red: 0.024, green: 0.043, blue: 0.067, alpha: 1.0)
        wv.isOpaque = false
        wv.backgroundColor = darkBg
        wv.scrollView.backgroundColor = darkBg
        wv.scrollView.contentInsetAdjustmentBehavior = .never
        wv.scrollView.bounces = false
        wv.navigationDelegate = self
        wv.uiDelegate = self
        self.webView = wv
    }

    private func buildBootInjectionJs() -> String {
        let serverUrl = UserDefaults.standard.string(forKey: "healthybar.server_url") ?? "https://healthybar.i4t.pro.vn"
        let username = UserDefaults.standard.string(forKey: "healthybar.server_user") ?? "admin"
        let password = UserDefaults.standard.string(forKey: "healthybar.server_pass") ?? ""
        let token = UserDefaults.standard.string(forKey: "healthybar.auth_token") ?? ""

        let payload = NativeBootPayload(
            serverBaseURL: serverUrl,
            username: username,
            password: password,
            authToken: token
        )
        let jsonStr: String = {
            if let data = try? JSONEncoder().encode(payload),
               let str = String(data: data, encoding: .utf8) {
                return str
            }
            return "{}"
        }()

        return """
        window.__HEALTHYBAR_IOS_NATIVE__ = true;
        window.__HB_NATIVE_BOOT__ = \(jsonStr);
        """
    }

    func attach(
        ble: ScaleBluetoothManager,
        store: PersonalHubStore,
        audio: AlarmAudioManager,
        notif: NotificationScheduler
    ) {
        guard !isAttached else { return }
        isAttached = true
        self.bleManager = ble
        self.hubStore = store
        self.audioManager = audio
        self.notifScheduler = notif

        // Forward newly locked Bluetooth scale readings immediately to OTA JS + Server
        ble.onNewReadingCaptured = { [weak self] reading in
            guard let self = self else { return }
            self.pushLockedReadingToJs(reading)
            if self.showOfflineFallback {
                self.hubStore?.pushReadingToServer(reading)
            }
        }

        // Stream live BLE changes (weight jumping on dial, discovered devices, hex packets) to OTA UI
        ble.objectWillChange
            .throttle(for: .milliseconds(120), scheduler: RunLoop.main, latest: true)
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    self?.pushBleSnapshot()
                }
            }
            .store(in: &cancellables)

        // Stream voice recording timer & preview playback status to OTA UI
        audio.objectWillChange
            .throttle(for: .milliseconds(200), scheduler: RunLoop.main, latest: true)
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    self?.pushNativeAlarmsState()
                }
            }
            .store(in: &cancellables)

        loadMobileOtaApp(useCacheOnly: false)
    }

    func loadMobileOtaApp(useCacheOnly: Bool = false) {
        let base = (hubStore?.serverBaseURL ?? UserDefaults.standard.string(forKey: "healthybar.server_url") ?? "https://healthybar.i4t.pro.vn")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/+$", with: "", options: .regularExpression)

        guard let targetURL = URL(string: "\(base)/mobile/") else {
            lastErrorText = "Địa chỉ Server không hợp lệ: \(base)"
            showOfflineFallback = true
            isInitialLoading = false
            return
        }

        if !useCacheOnly {
            triedCacheFallback = false
            showOfflineFallback = false
        }

        // Refresh boot script so updated credentials are always injected
        webView.configuration.userContentController.removeAllUserScripts()
        webView.configuration.userContentController.addUserScript(
            WKUserScript(source: buildBootInjectionJs(), injectionTime: .atDocumentStart, forMainFrameOnly: true)
        )

        let policy: URLRequest.CachePolicy = useCacheOnly ? .returnCacheDataDontLoad : .useProtocolCachePolicy
        let req = URLRequest(url: targetURL, cachePolicy: policy, timeoutInterval: useCacheOnly ? 5.0 : 11.0)
        webView.load(req)
    }

    // MARK: - Swift -> JS Event Emitter
    func sendCodableEventToJs<T: Encodable>(type: String, payload: T) {
        guard let data = try? JSONEncoder().encode(payload),
              let jsonStr = String(data: data, encoding: .utf8) else { return }
        let js = "window.onHealthyBarNativeEvent && window.onHealthyBarNativeEvent('\(type)', \(jsonStr));"
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    func sendDictEventToJs(type: String, dict: [String: Any]) {
        guard JSONSerialization.isValidJSONObject(dict),
              let data = try? JSONSerialization.data(withJSONObject: dict),
              let jsonStr = String(data: data, encoding: .utf8) else { return }
        let js = "window.onHealthyBarNativeEvent && window.onHealthyBarNativeEvent('\(type)', \(jsonStr));"
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    func pushBleSnapshot() {
        guard let ble = bleManager else { return }
        let devDTOs = ble.filteredDevices.prefix(30).map { d in
            BleDeviceBridgeDTO(
                id: d.id.uuidString.lowercased(),
                name: d.name,
                rssi: d.rssi,
                packetCount: d.packetCount,
                manufacturerHex: d.manufacturerHex,
                embeddedMac: d.embeddedMac
            )
        }
        let snap = BleSnapshotBridgePayload(
            statusMessage: ble.statusMessage,
            isScanning: ble.isScanning,
            liveWeightKg: ble.liveWeightKg,
            liveImpedanceOhm: ble.liveImpedanceOhm,
            isWeightLocked: ble.isWeightLocked,
            activeRawHex: ble.activeRawHex,
            boundDisplayName: ble.boundDisplayName,
            boundHardwareMac: ble.boundHardwareMac,
            boundPeripheralUUID: ble.boundPeripheralUUID,
            showAllBleDevices: ble.showAllBleDevices,
            devices: Array(devDTOs),
            packetLogs: Array(ble.packetLogs.prefix(60))
        )
        sendCodableEventToJs(type: "bleSnapshot", payload: snap)
    }

    private func pushLockedReadingToJs(_ reading: ScaleReading) {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let dto = ServerReadingDTO(
            id: reading.id.uuidString.lowercased(),
            timestamp: iso.string(from: reading.timestamp),
            weightKg: reading.weightKg,
            impedanceOhm: reading.impedanceOhm,
            protocolVariant: reading.protocolVariant.rawValue,
            deviceName: reading.deviceName,
            hardwareId: reading.hardwareId,
            rawHex: reading.rawHex
        )
        sendCodableEventToJs(type: "bleReadingLocked", payload: BleLockedEventBridgePayload(reading: dto))
    }

    func pushNativeAlarmsState() {
        guard let store = hubStore, let audio = audioManager else { return }
        let alarmDTOs = store.alarms.map { a in
            AlarmBridgeDTO(
                id: a.id.uuidString.lowercased(),
                hour: a.hour,
                minute: a.minute,
                label: a.label,
                repeatWeekdays: a.repeatWeekdays.map { $0.rawValue },
                isEnabled: a.isEnabled,
                soundId: a.soundId?.uuidString.lowercased(),
                snoozeEnabled: a.snoozeEnabled
            )
        }
        let soundDTOs = store.customSounds.map { s in
            CustomSoundBridgeDTO(
                id: s.id.uuidString.lowercased(),
                displayName: s.displayName,
                durationSeconds: s.durationSeconds
            )
        }
        let payload = NativeAlarmsBridgePayload(
            alarms: alarmDTOs,
            customSounds: soundDTOs,
            isRecordingVoice: audio.isRecordingVoice,
            recordingSeconds: audio.recordingSeconds,
            previewingSoundId: audio.isPlayingPreview ? audio.previewingSoundId?.uuidString.lowercased() : nil
        )
        sendCodableEventToJs(type: "nativeAlarmsState", payload: payload)
    }

    // MARK: - Top ViewController Helper for Pickers & Alerts
    fileprivate func topMostViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let activeScene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
        guard let root = activeScene?.windows.first(where: { $0.isKeyWindow })?.rootViewController
            ?? activeScene?.windows.first?.rootViewController else {
            return nil
        }
        var current = root
        while let presented = current.presentedViewController {
            current = presented
        }
        return current
    }
}

// MARK: - JS -> Swift Message Handler
extension OtaWebBridgeController: WKScriptMessageHandler {
    private func intVal(_ raw: Any?) -> Int? {
        if let i = raw as? Int { return i }
        if let d = raw as? Double { return Int(d) }
        if let n = raw as? NSNumber { return n.intValue }
        return nil
    }

    private func doubleVal(_ raw: Any?) -> Double? {
        if let d = raw as? Double { return d }
        if let i = raw as? Int { return Double(i) }
        if let n = raw as? NSNumber { return n.doubleValue }
        return nil
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "healthyBar",
              let body = message.body as? [String: Any],
              let action = body["action"] as? String else { return }
        let payload = (body["payload"] as? [String: Any]) ?? [:]

        switch action {
        case "haptic":
            let style = (payload["style"] as? String) ?? "light"
            if style == "success" {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } else if style == "medium" {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            } else {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }

        case "copyClipboard":
            if let text = payload["text"] as? String {
                UIPasteboard.general.string = text
            }

        case "saveCredentials":
            if let url = payload["serverBaseURL"] as? String, !url.isEmpty {
                hubStore?.serverBaseURL = url
            }
            if let user = payload["username"] as? String, !user.isEmpty {
                hubStore?.serverUsername = user
            }
            if let pass = payload["password"] as? String {
                UserDefaults.standard.set(pass, forKey: "healthybar.server_pass")
            }
            if let token = payload["authToken"] as? String {
                hubStore?.authToken = token
            }

        // ---- CoreBluetooth Smart Scale Bridge ----
        case "bleStartScan":
            bleManager?.startScanning()
            pushBleSnapshot()

        case "bleStopScan":
            bleManager?.stopScanning()
            pushBleSnapshot()

        case "bleResetSession":
            bleManager?.resetLiveSession()
            pushBleSnapshot()

        case "bleSimulate":
            bleManager?.runSimulatedMeasurement()

        case "bleSetShowAll":
            if let showAll = payload["showAll"] as? Bool {
                bleManager?.showAllBleDevices = showAll
                pushBleSnapshot()
            }

        case "bleBindDevice":
            if let idStr = payload["id"] as? String,
               let dev = bleManager?.discoveredDevices.first(where: { $0.id.uuidString.caseInsensitiveCompare(idStr) == .orderedSame }) {
                bleManager?.bindDevice(dev)
                pushBleSnapshot()
            }

        case "bleUnbind":
            bleManager?.unbindScale()
            pushBleSnapshot()

        case "bleConnectGatt":
            if let idStr = payload["id"] as? String, let uuid = UUID(uuidString: idStr) {
                bleManager?.connectGattManually(deviceId: uuid)
            }

        case "bleUpdateProfile":
            guard let ble = bleManager else { break }
            if let isMale = payload["isMale"] as? Bool { ble.userProfile.isMale = isMale }
            if let age = intVal(payload["age"]) { ble.userProfile.age = age }
            if let h = doubleVal(payload["heightCm"]), h > 80 { ble.userProfile.heightCm = h }
            if let tw = doubleVal(payload["targetWeightKg"]), tw > 25 { ble.userProfile.targetWeightKg = tw }

        case "bleGetSnapshot":
            pushBleSnapshot()

        // ---- Native Alarms, Custom MP3/Voice & Local Notifications Bridge ----
        case "getAlarmsAndSounds":
            pushNativeAlarmsState()

        case "saveAlarms":
            guard let store = hubStore,
                  let rawList = payload["alarms"] as? [[String: Any]] else { break }
            var nextAlarms: [AlarmItem] = []
            for item in rawList {
                let id = (item["id"] as? String).flatMap(UUID.init(uuidString:)) ?? UUID()
                let hour = intVal(item["hour"]) ?? 6
                let minute = intVal(item["minute"]) ?? 15
                let label = (item["label"] as? String) ?? "Báo thức"
                let wdNums = (item["repeatWeekdays"] as? [Any])?.compactMap { intVal($0) } ?? []
                let weekdays = wdNums.compactMap { Weekday(rawValue: $0) }
                let isEnabled = (item["isEnabled"] as? Bool) ?? true
                let soundId = (item["soundId"] as? String).flatMap(UUID.init(uuidString:))
                let snooze = (item["snoozeEnabled"] as? Bool) ?? true
                nextAlarms.append(
                    AlarmItem(
                        id: id,
                        hour: hour,
                        minute: minute,
                        label: label,
                        repeatWeekdays: weekdays,
                        isEnabled: isEnabled,
                        soundId: soundId,
                        snoozeEnabled: snooze
                    )
                )
            }
            store.alarms = nextAlarms
            pushNativeAlarmsState()

        case "pickCustomAudio":
            guard let topVC = topMostViewController() else { break }
            let picker = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.audio], asCopy: true)
            picker.delegate = self
            picker.allowsMultipleSelection = false
            topVC.present(picker, animated: true)

        case "startVoiceRecord":
            audioManager?.startVoiceRecording { [weak self] granted in
                guard let self = self else { return }
                self.pushNativeAlarmsState()
                if !granted {
                    self.sendDictEventToJs(type: "toast", dict: ["message": "⚠️ Hãy bật quyền Micro cho HealthyBar trong Cài đặt"])
                }
            }

        case "finishVoiceRecord":
            let title = (payload["title"] as? String) ?? "Ghi âm báo thức"
            if let newSound = audioManager?.finishVoiceRecording(customTitle: title) {
                hubStore?.customSounds.insert(newSound, at: 0)
                sendDictEventToJs(type: "toast", dict: ["message": "🎙️ Đã lưu bản ghi âm làm nhạc chuông!"])
            }
            pushNativeAlarmsState()

        case "previewSound":
            let idStr = payload["id"] as? String
            let matched = hubStore?.customSounds.first(where: {
                guard let idStr = idStr else { return false }
                return $0.id.uuidString.caseInsensitiveCompare(idStr) == .orderedSame
            })
            audioManager?.togglePreview(sound: matched)
            pushNativeAlarmsState()

        case "deleteSound":
            guard let store = hubStore,
                  let idStr = payload["id"] as? String,
                  let item = store.customSounds.first(where: { $0.id.uuidString.caseInsensitiveCompare(idStr) == .orderedSame }) else { break }
            audioManager?.deleteSoundFiles(item)
            store.customSounds.removeAll { $0.id == item.id }
            for idx in store.alarms.indices where store.alarms[idx].soundId == item.id {
                store.alarms[idx].soundId = nil
            }
            pushNativeAlarmsState()

        case "syncNativeSchedule":
            guard let store = hubStore else { break }
            if let settingsDict = payload["settings"],
               JSONSerialization.isValidJSONObject(settingsDict),
               let sData = try? JSONSerialization.data(withJSONObject: settingsDict),
               let decodedSettings = try? JSONDecoder().decode(ServerGlobalSettings.self, from: sData) {
                store.settings = decodedSettings
            }
            if let daysDict = payload["days"],
               JSONSerialization.isValidJSONObject(daysDict),
               let dData = try? JSONSerialization.data(withJSONObject: daysDict),
               let decodedDays = try? JSONDecoder().decode([String: DailyPlanRecord].self, from: dData) {
                var merged = store.daysByDate
                for (k, v) in decodedDays { merged[k] = v }
                store.daysByDate = merged
            }

        // ---- Camera & Photo Library Bridge (Ready for Future OTA AI Calorie Scanner!) ----
        case "capturePhoto":
            presentPhotoPicker(source: (payload["source"] as? String) ?? "camera")

        default:
            break
        }
    }
}

// MARK: - Document Picker (Import Custom MP3/WAV/M4A Ringtone) & Camera/Photo Picker
extension OtaWebBridgeController: UIDocumentPickerDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first, let audio = audioManager, let store = hubStore else { return }
        do {
            let item = try audio.importAudioFile(from: url)
            store.customSounds.insert(item, at: 0)
            pushNativeAlarmsState()
            sendDictEventToJs(type: "toast", dict: ["message": "🎵 Đã nạp nhạc chuông: \(item.displayName)"])
        } catch {
            sendDictEventToJs(type: "toast", dict: ["message": "⚠️ Không thể đọc file âm thanh này"])
        }
    }

    fileprivate func presentPhotoPicker(source: String) {
        guard let topVC = topMostViewController() else { return }
        let picker = UIImagePickerController()
        if source == "camera" && UIImagePickerController.isSourceTypeAvailable(.camera) {
            picker.sourceType = .camera
        } else {
            picker.sourceType = .photoLibrary
        }
        picker.allowsEditing = false
        picker.delegate = self
        topVC.present(picker, animated: true)
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true) { [weak self] in
            self?.sendDictEventToJs(type: "capturedPhoto", dict: ["error": "Cancelled"])
        }
    }

    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        let img = (info[.editedImage] as? UIImage) ?? (info[.originalImage] as? UIImage)
        picker.dismiss(animated: true) { [weak self] in
            guard let self = self, let rawImage = img else {
                self?.sendDictEventToJs(type: "capturedPhoto", dict: ["error": "NoImage"])
                return
            }
            let resized = self.resizeImage(rawImage, maxDimension: 1024)
            guard let jpeg = resized.jpegData(compressionQuality: 0.78) else {
                self.sendDictEventToJs(type: "capturedPhoto", dict: ["error": "EncodeError"])
                return
            }
            let b64 = "data:image/jpeg;base64," + jpeg.base64EncodedString()
            self.sendDictEventToJs(
                type: "capturedPhoto",
                dict: [
                    "dataUrl": b64,
                    "width": Int(resized.size.width),
                    "height": Int(resized.size.height)
                ]
            )
        }
    }

    private func resizeImage(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return image }
        let maxSide = max(size.width, size.height)
        if maxSide <= maxDimension { return image }
        let scale = maxDimension / maxSide
        let newSize = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        return UIGraphicsImageRenderer(size: newSize, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}

// MARK: - WKNavigationDelegate & WKUIDelegate (Offline Cache Fallback & Native Alerts/Prompts)
extension OtaWebBridgeController: WKNavigationDelegate, WKUIDelegate {
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        DispatchQueue.main.async {
            self.isInitialLoading = false
            self.showOfflineFallback = false
            self.pushBleSnapshot()
            self.pushNativeAlarmsState()
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handleLoadFailure(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handleLoadFailure(error)
    }

    private func handleLoadFailure(_ error: Error) {
        let nsErr = error as NSError
        if nsErr.domain == NSURLErrorDomain && nsErr.code == NSURLErrorCancelled {
            return
        }
        DispatchQueue.main.async {
            if !self.triedCacheFallback {
                self.triedCacheFallback = true
                self.loadMobileOtaApp(useCacheOnly: true)
            } else {
                self.isInitialLoading = false
                self.lastErrorText = error.localizedDescription
                self.showOfflineFallback = true
            }
        }
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping () -> Void
    ) {
        guard let topVC = topMostViewController() else {
            completionHandler()
            return
        }
        let alert = UIAlertController(title: "HealthyBar", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Đóng", style: .default) { _ in completionHandler() })
        topVC.present(alert, animated: true)
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (Bool) -> Void
    ) {
        guard let topVC = topMostViewController() else {
            completionHandler(false)
            return
        }
        let alert = UIAlertController(title: "Xác nhận", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Hủy", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "Đồng ý", style: .default) { _ in completionHandler(true) })
        topVC.present(alert, animated: true)
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptTextInputPanelWithPrompt prompt: String,
        defaultText: String?,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (String?) -> Void
    ) {
        guard let topVC = topMostViewController() else {
            completionHandler(nil)
            return
        }
        let alert = UIAlertController(title: prompt, message: nil, preferredStyle: .alert)
        alert.addTextField { tf in
            tf.text = defaultText
        }
        alert.addAction(UIAlertAction(title: "Hủy", style: .cancel) { _ in completionHandler(nil) })
        alert.addAction(UIAlertAction(title: "Lưu", style: .default) { _ in
            completionHandler(alert.textFields?.first?.text)
        })
        topVC.present(alert, animated: true)
    }
}

// MARK: - SwiftUI Representable & Root OTA Shell View
private struct HostedOtaWebView: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

struct OtaHybridShellView: View {
    @EnvironmentObject var bleManager: ScaleBluetoothManager
    @EnvironmentObject var hubStore: PersonalHubStore
    @EnvironmentObject var notifScheduler: NotificationScheduler
    @EnvironmentObject var audioManager: AlarmAudioManager
    @StateObject private var bridge = OtaWebBridgeController()

    var body: some View {
        ZStack {
            Color(red: 0.024, green: 0.043, blue: 0.067)
                .ignoresSafeArea()

            if bridge.showNativeEmergencyTabs {
                ZStack(alignment: .topTrailing) {
                    MainTabView()
                    Button {
                        bridge.showNativeEmergencyTabs = false
                        bridge.loadMobileOtaApp(useCacheOnly: false)
                    } label: {
                        Text("↻ Quay lại giao diện OTA")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Color.mint, in: Capsule())
                            .foregroundColor(.black)
                    }
                    .padding(.top, 8)
                    .padding(.trailing, 14)
                }
            } else {
                HostedOtaWebView(webView: bridge.webView)
                    .ignoresSafeArea()
            }

            if bridge.isInitialLoading && !bridge.showNativeEmergencyTabs {
                VStack(spacing: 14) {
                    ProgressView()
                        .tint(.mint)
                        .scaleEffect(1.25)
                    Text("Đang khởi động HealthyBar OTA...")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white.opacity(0.85))
                }
                .padding(24)
                .background(Color.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 20))
            }

            if bridge.showOfflineFallback && !bridge.showNativeEmergencyTabs {
                VStack(spacing: 16) {
                    Image(systemName: "icloud.slash.fill")
                        .font(.system(size: 46))
                        .foregroundColor(.mint)

                    Text("Chưa kết nối được tới Server")
                        .font(.title3.weight(.bold))
                        .foregroundColor(.white)

                    Text("Hãy kiểm tra mạng hoặc đảm bảo máy tính Server đang bật (không ở chế độ Sleep).")
                        .font(.footnote)
                        .foregroundColor(.white.opacity(0.75))
                        .multilineTextAlignment(.center)

                    TextField("Tên miền Server", text: $hubStore.serverBaseURL)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                        .padding(12)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                        .foregroundColor(.white)

                    Button {
                        bridge.isInitialLoading = true
                        bridge.loadMobileOtaApp(useCacheOnly: false)
                    } label: {
                        Text("Thử kết nối lại ngay")
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(Color.mint, in: RoundedRectangle(cornerRadius: 12))
                            .foregroundColor(.black)
                    }

                    Button {
                        bridge.showNativeEmergencyTabs = true
                    } label: {
                        Text("Dùng tạm chế độ Cân BLE & Báo thức Offline")
                            .font(.footnote.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                            .foregroundColor(.white)
                    }
                }
                .padding(24)
                .background(Color(red: 0.05, green: 0.11, blue: 0.16), in: RoundedRectangle(cornerRadius: 24))
                .overlay(
                    RoundedRectangle(cornerRadius: 24)
                        .stroke(Color.mint.opacity(0.35), lineWidth: 1)
                )
                .padding(.horizontal, 24)
            }

            if let alarmTitle = notifScheduler.ringingAlarmLabel {
                RingingAlarmFullOverlay(title: alarmTitle)
                    .transition(.opacity)
                    .zIndex(99)
            }
        }
        .onAppear {
            bridge.attach(
                ble: bleManager,
                store: hubStore,
                audio: audioManager,
                notif: notifScheduler
            )
        }
    }
}
