import Foundation
import CoreBluetooth
import UIKit

final class ScaleBluetoothManager: NSObject, ObservableObject {
    // MARK: - Published UI State
    @Published var bluetoothState: CBManagerState = .unknown
    @Published var isScanning: Bool = false
    @Published var statusMessage: String = "Đang khởi tạo Bluetooth..."

    @Published var liveWeightKg: Double = 0.0
    @Published var liveImpedanceOhm: Double? = nil
    @Published var isWeightLocked: Bool = false
    @Published var activeScaleName: String? = nil
    @Published var activeProtocol: ScaleProtocolVariant? = nil
    @Published var activeRawHex: String = ""

    @Published var latestReading: ScaleReading? = nil
    @Published var savedReadings: [ScaleReading] = []
    @Published var discoveredDevices: [DiscoveredBleDevice] = []
    @Published var packetLogs: [String] = []

    @Published var userProfile: UserProfile = UserProfile.load() {
        didSet { userProfile.save() }
    }

    @Published var customParser: CustomByteParserConfig = CustomByteParserConfig.load() {
        didSet { customParser.save() }
    }

    @Published var showAllBleDevices: Bool = false
    var onNewReadingCaptured: ((ScaleReading) -> Void)? = nil

    // Bound scale preferences
    @Published var boundPeripheralUUID: String = UserDefaults.standard.string(forKey: "healthybar.bound_uuid") ?? "" {
        didSet { UserDefaults.standard.set(boundPeripheralUUID, forKey: "healthybar.bound_uuid") }
    }
    @Published var boundHardwareMac: String = UserDefaults.standard.string(forKey: "healthybar.bound_mac") ?? "" {
        didSet { UserDefaults.standard.set(boundHardwareMac, forKey: "healthybar.bound_mac") }
    }
    @Published var boundDisplayName: String = UserDefaults.standard.string(forKey: "healthybar.bound_name") ?? "" {
        didSet { UserDefaults.standard.set(boundDisplayName, forKey: "healthybar.bound_name") }
    }

    // MARK: - Private BLE Properties
    private var centralManager: CBCentralManager!
    private var peripheralsById: [UUID: CBPeripheral] = [:]
    private var connectedPeripheral: CBPeripheral?
    private let gattParser = ScaleGattParser()

    // GATT UUIDs
    private let chipseaServiceUUID = CBUUID(string: "FFF0")
    private let chipseaNotifyUUID = CBUUID(string: "FFF1")
    private let chipseaWriteUUID = CBUUID(string: "FFF2")
    private let weightScaleServiceUUID = CBUUID(string: "181D")
    private let weightMeasurementCharUUID = CBUUID(string: "2A9D")

    // Stability & Duplicate Lock Debouncing
    private var lastSavedTimestamp: Date = .distantPast
    private var lastSavedWeight: Double = -1.0
    private var consecutiveSameWeightCount: Int = 0
    private var lastCandidateWeight: Double = -1.0
    private var demoTimer: Timer?

    private let historyFileURL: URL = {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docs.appendingPathComponent("scale_readings_v1.json")
    }()

    override init() {
        super.init()
        loadHistory()
        latestReading = savedReadings.first
        centralManager = CBCentralManager(delegate: self, queue: .main)
    }

    // MARK: - Public Controls
    var hasBoundScale: Bool {
        !boundPeripheralUUID.isEmpty || !boundHardwareMac.isEmpty
    }

    var filteredDevices: [DiscoveredBleDevice] {
        let list = showAllBleDevices ? discoveredDevices : discoveredDevices.filter { $0.isLikelyScale }
        return list.sorted { lhs, rhs in
            if lhs.isLikelyScale != rhs.isLikelyScale { return lhs.isLikelyScale }
            return lhs.rssi > rhs.rssi
        }
    }

    func startScanning() {
        guard centralManager.state == .poweredOn else {
            statusMessage = bluetoothStateDescription(centralManager.state)
            return
        }
        centralManager.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )
        isScanning = true
        statusMessage = hasBoundScale
            ? "Đang chờ tín hiệu từ \(boundDisplayName.isEmpty ? "cân đã liên kết" : boundDisplayName)... Hãy bước lên cân."
            : "Đang quét tự động mọi cân OKOK/Chipsea... Hãy bước chân trần lên cân."
        appendLog("Bắt đầu quét BLE (allowDuplicates = true)")
    }

    func stopScanning() {
        centralManager.stopScan()
        isScanning = false
        statusMessage = "Đã tạm dừng quét Bluetooth."
        appendLog("Đã dừng quét BLE")
    }

    func resetLiveSession() {
        isWeightLocked = false
        liveWeightKg = 0.0
        liveImpedanceOhm = nil
        activeRawHex = ""
        consecutiveSameWeightCount = 0
        if !isScanning && centralManager.state == .poweredOn {
            startScanning()
        } else {
            statusMessage = "Sẵn sàng đo lượt mới — hãy bước lên cân."
        }
    }

    func bindDevice(_ device: DiscoveredBleDevice) {
        boundPeripheralUUID = device.id.uuidString
        boundHardwareMac = device.embeddedMac ?? ""
        boundDisplayName = device.name
        appendLog("Đã khóa liên kết cân: \(device.name) [\(device.embeddedMac ?? device.id.uuidString.prefix(8).description)]")
        statusMessage = "Đã liên kết với \(device.name). Bước lên cân để nhận dữ liệu."
        triggerImpactHaptic()
    }

    func unbindScale() {
        boundPeripheralUUID = ""
        boundHardwareMac = ""
        boundDisplayName = ""
        if let p = connectedPeripheral {
            centralManager.cancelPeripheralConnection(p)
            connectedPeripheral = nil
        }
        statusMessage = "Đã hủy liên kết cố định. Đang tự động dò mọi cân quanh bạn."
        appendLog("Đã xóa liên kết cân cố định")
    }

    func connectGattManually(deviceId: UUID) {
        guard let peripheral = peripheralsById[deviceId] else { return }
        connectToGattScale(peripheral)
    }

    func deleteReading(_ reading: ScaleReading) {
        savedReadings.removeAll { $0.id == reading.id }
        latestReading = savedReadings.first
        saveHistory()
    }

    func addManualReading(weightKg: Double, date: Date = Date()) {
        let rounded = (weightKg * 100.0).rounded() / 100.0
        guard rounded >= 10.0 && rounded <= 280.0 else { return }
        let comp = OkOkBodyCompositionCalculator.compute(
            weightKg: rounded,
            impedanceOhm: nil,
            profile: userProfile
        )
        let entry = ScaleReading(
            timestamp: date,
            weightKg: rounded,
            impedanceOhm: nil,
            isLocked: true,
            protocolVariant: .manualEntry,
            deviceName: "Nhập tay",
            hardwareId: "MANUAL",
            rawHex: "",
            composition: comp
        )
        savedReadings.append(entry)
        savedReadings.sort { $0.timestamp > $1.timestamp }
        latestReading = savedReadings.first
        saveHistory()
        onNewReadingCaptured?(entry)
        triggerSuccessHaptic()
    }

    func mergeServerReadings(_ serverList: [ServerReadingDTO], profile: UserProfile) {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoFallback = ISO8601DateFormatter()

        var byId: [String: ScaleReading] = [:]
        for local in savedReadings {
            byId[local.id.uuidString.lowercased()] = local
        }

        for dto in serverList {
            let uuid = UUID(uuidString: dto.id) ?? UUID()
            let key = uuid.uuidString.lowercased()
            let parsedDate = iso.date(from: dto.timestamp) ?? isoFallback.date(from: dto.timestamp) ?? Date()
            let variant = ScaleProtocolVariant(rawValue: dto.protocolVariant) ?? .manualEntry
            let comp = OkOkBodyCompositionCalculator.compute(
                weightKg: dto.weightKg,
                impedanceOhm: dto.impedanceOhm,
                profile: profile
            )
            byId[key] = ScaleReading(
                id: uuid,
                timestamp: parsedDate,
                weightKg: dto.weightKg,
                impedanceOhm: dto.impedanceOhm,
                isLocked: true,
                protocolVariant: variant,
                deviceName: dto.deviceName,
                hardwareId: dto.hardwareId,
                rawHex: dto.rawHex,
                composition: comp
            )
        }

        let merged = Array(byId.values).sorted { $0.timestamp > $1.timestamp }
        savedReadings = merged
        latestReading = merged.first
        saveHistory()
    }

    func clearLogs() {
        packetLogs.removeAll()
    }

    func clearHistory() {
        savedReadings.removeAll()
        latestReading = nil
        saveHistory()
    }

    /// Simulates stepping on an OKOK scale so user can verify UI & calculations anytime.
    func runSimulatedMeasurement() {
        demoTimer?.invalidate()
        isWeightLocked = false
        activeScaleName = "OKOK C0 Demo"
        activeProtocol = .simulated
        statusMessage = "Đang mô phỏng quá trình bước lên cân..."
        let target = 66.45
        let samples = [42.10, 58.80, 66.90, 66.35, 66.45, 66.45]
        var step = 0

        demoTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: true) { [weak self] timer in
            guard let self = self else { timer.invalidate(); return }
            if step < samples.count - 1 {
                self.liveWeightKg = samples[step]
                self.activeRawHex = String(format: "C0 11 %02X %02X 00 00 00 04 A1 B2 C3 D4 E5 F6", Int(samples[step] * 100) >> 8, Int(samples[step] * 100) & 0xFF)
                self.statusMessage = "Đang cân... Giữ yên tư thế trên mặt cân"
                step += 1
            } else {
                timer.invalidate()
                let hex = "C0 11 19 F5 01 F4 00 05 A1 B2 C3 D4 E5 F6"
                self.liveWeightKg = target
                self.liveImpedanceOhm = 500.0
                self.activeRawHex = hex
                let comp = OkOkBodyCompositionCalculator.compute(
                    weightKg: target,
                    impedanceOhm: 500.0,
                    profile: self.userProfile
                )
                self.finalizeReading(
                    weightKg: target,
                    impedanceOhm: 500.0,
                    variant: .simulated,
                    deviceName: "OKOK Demo Scale",
                    hardwareId: "A1:B2:C3:D4:E5:F6",
                    rawHex: hex,
                    composition: comp
                )
            }
        }
    }

    // MARK: - Internal Processing
    private func matchesBoundFilter(peripheralId: UUID, embeddedMac: String?) -> Bool {
        guard hasBoundScale else { return true }
        if !boundHardwareMac.isEmpty, let mac = embeddedMac, mac.caseInsensitiveCompare(boundHardwareMac) == .orderedSame {
            return true
        }
        if !boundPeripheralUUID.isEmpty, peripheralId.uuidString.caseInsensitiveCompare(boundPeripheralUUID) == .orderedSame {
            return true
        }
        return false
    }

    private func handleDecodedBroadcast(
        _ packet: DecodedBroadcastPacket,
        peripheral: CBPeripheral,
        displayName: String,
        rawHex: String
    ) {
        guard matchesBoundFilter(peripheralId: peripheral.identifier, embeddedMac: packet.embeddedMac) else {
            return
        }

        activeScaleName = displayName
        activeProtocol = packet.variant
        activeRawHex = rawHex

        // Auto-stability check for VF0 or custom parsers lacking an explicit lock bit
        var lockedNow = packet.isLocked
        if !packet.hasExplicitLockBit && packet.weightKg >= 2.0 {
            if abs(packet.weightKg - lastCandidateWeight) <= 0.05 {
                consecutiveSameWeightCount += 1
            } else {
                lastCandidateWeight = packet.weightKg
                consecutiveSameWeightCount = 1
            }
            if consecutiveSameWeightCount >= 7 {
                lockedNow = true
            }
        }

        if !lockedNow {
            if isWeightLocked && abs(packet.weightKg - liveWeightKg) > 1.0 {
                isWeightLocked = false
            }
            if !isWeightLocked {
                if liveWeightKg == 0.0 { triggerImpactHaptic() }
                liveWeightKg = packet.weightKg
                liveImpedanceOhm = packet.impedanceOhm
                statusMessage = "Đang nhận số cân trực tiếp (\(packet.variant.rawValue))..."
            }
            return
        }

        // Locked final measurement!
        liveWeightKg = packet.weightKg
        liveImpedanceOhm = packet.impedanceOhm

        let composition = OkOkBodyCompositionCalculator.compute(
            weightKg: packet.weightKg,
            impedanceOhm: packet.impedanceOhm,
            profile: userProfile
        )
        let hwId = packet.embeddedMac ?? String(peripheral.identifier.uuidString.prefix(8))

        finalizeReading(
            weightKg: packet.weightKg,
            impedanceOhm: packet.impedanceOhm,
            variant: packet.variant,
            deviceName: displayName,
            hardwareId: hwId,
            rawHex: rawHex,
            composition: composition
        )
    }

    private func finalizeReading(
        weightKg: Double,
        impedanceOhm: Double?,
        variant: ScaleProtocolVariant,
        deviceName: String,
        hardwareId: String,
        rawHex: String,
        composition: BodyComposition
    ) {
        let now = Date()
        // Prevent duplicate saves from repeated broadcast packets of the same weigh-in
        if now.timeIntervalSince(lastSavedTimestamp) < 10.0 && abs(weightKg - lastSavedWeight) < 0.15 {
            isWeightLocked = true
            return
        }

        lastSavedTimestamp = now
        lastSavedWeight = weightKg
        isWeightLocked = true
        consecutiveSameWeightCount = 0

        let reading = ScaleReading(
            timestamp: now,
            weightKg: weightKg,
            impedanceOhm: impedanceOhm,
            isLocked: true,
            protocolVariant: variant,
            deviceName: deviceName,
            hardwareId: hardwareId,
            rawHex: rawHex,
            composition: composition
        )

        latestReading = reading
        savedReadings.insert(reading, at: 0)
        if savedReadings.count > 200 {
            savedReadings = Array(savedReadings.prefix(200))
        }
        saveHistory()

        let zText = impedanceOhm.map { String(format: "%.0f Ω", $0) } ?? "Không có Ω"
        statusMessage = String(format: "Đã chốt thành công: %.2f kg (%@)", weightKg, zText)
        appendLog(String(format: "✅ CHỐT SỐ: %.2f kg | %@ | %@ | Hex: %@", weightKg, zText, variant.rawValue, rawHex))
        onNewReadingCaptured?(reading)
        triggerSuccessHaptic()
    }

    private func connectToGattScale(_ peripheral: CBPeripheral) {
        if connectedPeripheral?.identifier == peripheral.identifier && peripheral.state == .connected {
            return
        }
        connectedPeripheral = peripheral
        peripheral.delegate = self
        statusMessage = "Đang mở kênh GATT tới \(peripheral.name ?? "Cân Bluetooth")..."
        appendLog("Đang kết nối GATT tới \(peripheral.name ?? peripheral.identifier.uuidString)")
        centralManager.connect(peripheral, options: nil)
    }

    // MARK: - Persistence & Logging
    func appendLog(_ line: String) {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        let entry = "[\(formatter.string(from: Date()))] \(line)"
        packetLogs.insert(entry, at: 0)
        if packetLogs.count > 150 {
            packetLogs.removeLast(packetLogs.count - 150)
        }
    }

    private func loadHistory() {
        guard let data = try? Data(contentsOf: historyFileURL),
              let items = try? JSONDecoder().decode([ScaleReading].self, from: data) else {
            return
        }
        savedReadings = items
    }

    private func saveHistory() {
        if let data = try? JSONEncoder().encode(savedReadings) {
            try? data.write(to: historyFileURL, options: .atomic)
        }
    }

    private func triggerImpactHaptic() {
        let gen = UIImpactFeedbackGenerator(style: .medium)
        gen.impactOccurred()
    }

    private func triggerSuccessHaptic() {
        let gen = UINotificationFeedbackGenerator()
        gen.notificationOccurred(.success)
    }

    private func bluetoothStateDescription(_ state: CBManagerState) -> String {
        switch state {
        case .poweredOn: return "Bluetooth đã sẵn sàng"
        case .poweredOff: return "Bluetooth đang tắt — hãy bật Bluetooth trên iPhone"
        case .unauthorized: return "Chưa cấp quyền Bluetooth — hãy bật trong Cài đặt > HealthyBar"
        case .unsupported: return "Thiết bị này không hỗ trợ Bluetooth BLE"
        case .resetting: return "Bluetooth đang khởi động lại..."
        default: return "Đang kiểm tra trạng thái Bluetooth..."
        }
    }
}

// MARK: - CBCentralManagerDelegate
extension ScaleBluetoothManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        bluetoothState = central.state
        statusMessage = bluetoothStateDescription(central.state)
        appendLog("Trạng thái Bluetooth: \(statusMessage)")

        if central.state == .poweredOn {
            startScanning()
        } else {
            isScanning = false
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let rssiInt = RSSI.intValue
        guard rssiInt < 0 && rssiInt > -105 else { return }

        peripheralsById[peripheral.identifier] = peripheral

        let advName = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name ?? ""
        let manufData = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data
        let serviceUUIDs = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID])?.map { $0.uuidString } ?? []
        let serviceDataMap = advertisementData[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data] ?? [:]

        let manufHex = manufData?.hexSpacedString ?? ""
        let serviceHex = serviceDataMap.map { "\($0.key.uuidString): \($0.value.hexSpacedString)" }.joined(separator: " | ")

        // Try decoding broadcast payload from Manufacturer Data (or Service Data fallback)
        var decoded: DecodedBroadcastPacket? = nil
        var sourceHex = manufHex

        if let mData = manufData {
            decoded = OkOkPacketDecoder.decode(
                manufacturerData: mData,
                deviceName: advName,
                customConfig: customParser
            )
        }
        if decoded == nil {
            for (_, sData) in serviceDataMap {
                if let d = OkOkPacketDecoder.decode(
                    manufacturerData: sData,
                    deviceName: advName,
                    customConfig: customParser
                ) {
                    decoded = d
                    sourceHex = sData.hexSpacedString
                    break
                }
            }
        }

        let resolvedName: String = {
            if !advName.isEmpty { return advName }
            if let v = decoded?.variant { return v.rawValue }
            if let m = manufData, m.first == 0xC0 { return "OKOK C0 Scale" }
            return "BLE Không tên"
        }()

        let likelyScale = decoded != nil || OkOkPacketDecoder.isLikelyScaleDevice(
            name: resolvedName,
            manufacturerData: manufData,
            serviceUUIDs: serviceUUIDs
        )

        // Update discovered device list
        if let idx = discoveredDevices.firstIndex(where: { $0.id == peripheral.identifier }) {
            let prevHex = discoveredDevices[idx].manufacturerHex
            discoveredDevices[idx].name = resolvedName
            discoveredDevices[idx].rssi = rssiInt
            discoveredDevices[idx].lastSeen = Date()
            discoveredDevices[idx].packetCount += 1
            if !manufHex.isEmpty { discoveredDevices[idx].manufacturerHex = manufHex }
            if !serviceUUIDs.isEmpty { discoveredDevices[idx].serviceUUIDs = serviceUUIDs }
            if !serviceHex.isEmpty { discoveredDevices[idx].serviceDataHex = serviceHex }
            if let d = decoded {
                discoveredDevices[idx].detectedVariant = d.variant
                discoveredDevices[idx].latestWeightPreview = d.weightKg
                if let mac = d.embeddedMac { discoveredDevices[idx].embeddedMac = mac }
            }
            if likelyScale { discoveredDevices[idx].isLikelyScale = true }

            if likelyScale && !manufHex.isEmpty && manufHex != prevHex {
                let wInfo = decoded.map { String(format: " -> %.2f kg (%@)", $0.weightKg, $0.isLocked ? "Chốt" : "Đang đo") } ?? ""
                appendLog("\(resolvedName) [\(rssiInt)dBm]: \(manufHex)\(wInfo)")
            }
        } else {
            let newDev = DiscoveredBleDevice(
                id: peripheral.identifier,
                name: resolvedName,
                rssi: rssiInt,
                lastSeen: Date(),
                packetCount: 1,
                manufacturerHex: manufHex,
                serviceUUIDs: serviceUUIDs,
                serviceDataHex: serviceHex,
                detectedVariant: decoded?.variant,
                embeddedMac: decoded?.embeddedMac,
                latestWeightPreview: decoded?.weightKg,
                isLikelyScale: likelyScale
            )
            discoveredDevices.append(newDev)
            if likelyScale {
                appendLog("Phát hiện thiết bị cân: \(resolvedName) [\(rssiInt)dBm] \(manufHex)")
            }
        }

        // Process broadcast weight if decoded
        if let packet = decoded {
            handleDecodedBroadcast(
                packet,
                peripheral: peripheral,
                displayName: resolvedName,
                rawHex: sourceHex
            )
            return
        }

        // Auto-connect GATT if it's a "Chipsea-BLE" GATT-mode scale (and matches filter)
        let trimmedLower = advName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let isGattChipsea = trimmedLower == "chipsea-ble" || trimmedLower == "qn-scale" || trimmedLower == "electronic scale"
        if isGattChipsea && matchesBoundFilter(peripheralId: peripheral.identifier, embeddedMac: nil) {
            if connectedPeripheral == nil || connectedPeripheral?.state == .disconnected {
                connectToGattScale(peripheral)
            }
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        appendLog("Đã kết nối GATT với \(peripheral.name ?? peripheral.identifier.uuidString)")
        statusMessage = "Đã kết nối \(peripheral.name ?? "cân") — hãy giữ chân trần trên mặt cân..."
        peripheral.discoverServices([chipseaServiceUUID, weightScaleServiceUUID])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        appendLog("Lỗi kết nối GATT: \(error?.localizedDescription ?? "Không rõ")")
        connectedPeripheral = nil
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        appendLog("Đã ngắt kênh GATT với \(peripheral.name ?? "cân")")
        if connectedPeripheral?.identifier == peripheral.identifier {
            connectedPeripheral = nil
        }
    }
}

// MARK: - CBPeripheralDelegate
extension ScaleBluetoothManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let services = peripheral.services else { return }
        for service in services {
            if service.uuid == chipseaServiceUUID {
                peripheral.discoverCharacteristics([chipseaNotifyUUID, chipseaWriteUUID], for: service)
            } else if service.uuid == weightScaleServiceUUID {
                peripheral.discoverCharacteristics([weightMeasurementCharUUID], for: service)
            } else {
                peripheral.discoverCharacteristics(nil, for: service)
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let chars = service.characteristics else { return }
        for ch in chars {
            if ch.uuid == chipseaNotifyUUID || ch.uuid == weightMeasurementCharUUID || ch.properties.contains(.notify) || ch.properties.contains(.indicate) {
                peripheral.setNotifyValue(true, for: ch)
            }
            if ch.uuid == chipseaWriteUUID {
                let syncData = ScaleGattParser.createProfileSyncPacket(profile: userProfile)
                let writeType: CBCharacteristicWriteType = ch.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
                peripheral.writeValue(syncData, for: ch, type: writeType)
                appendLog("Đã gửi gói đồng bộ hồ sơ (0xFFF2): \(syncData.hexSpacedString)")
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let data = characteristic.value, !data.isEmpty else { return }
        let hex = data.hexSpacedString
        let devName = peripheral.name ?? "Chipsea-BLE"
        appendLog("GATT [\(characteristic.uuid.uuidString)]: \(hex)")

        var parsed: GattScaleFrameResult? = nil
        if characteristic.uuid == weightMeasurementCharUUID {
            parsed = ScaleGattParser.parseStandardWeightMeasurement(data)
        } else {
            parsed = gattParser.parseUartNotification(data)
        }

        guard let result = parsed else { return }
        activeScaleName = devName
        activeProtocol = result.variant
        activeRawHex = hex

        if !result.isFinal {
            isWeightLocked = false
            liveWeightKg = result.weightKg
            statusMessage = "Đang cân qua GATT: \(String(format: "%.2f kg", result.weightKg))..."
            return
        }

        liveWeightKg = result.weightKg
        let comp = OkOkBodyCompositionCalculator.compute(
            weightKg: result.weightKg,
            impedanceOhm: nil,
            profile: userProfile,
            directFatPercent: result.fatPercent,
            directWaterPercent: result.waterPercent,
            directMusclePercent: result.musclePercent,
            directBmrKcal: result.bmrKcal,
            directVisceralFat: result.visceralIndex,
            directBoneKg: result.boneMassKg
        )

        finalizeReading(
            weightKg: result.weightKg,
            impedanceOhm: nil,
            variant: result.variant,
            deviceName: devName,
            hardwareId: String(peripheral.identifier.uuidString.prefix(8)),
            rawHex: hex,
            composition: comp
        )
    }
}
