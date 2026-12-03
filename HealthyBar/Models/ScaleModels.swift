import Foundation

struct UserProfile: Codable, Equatable {
    var name: String = "Tôi"
    var isMale: Bool = true
    var age: Int = 25
    var heightCm: Double = 170.0
    var targetWeightKg: Double = 65.0

    static let storageKey = "healthybar.user_profile.v1"

    static func load() -> UserProfile {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let profile = try? JSONDecoder().decode(UserProfile.self, from: data) else {
            return UserProfile()
        }
        return profile
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }
}

enum ScaleProtocolVariant: String, Codable, CaseIterable {
    case okokC0 = "OKOK C0 (Broadcast)"
    case okokV20 = "OKOK V20 (Broadcast)"
    case okokV11 = "OKOK V11 (Broadcast)"
    case okokVF0 = "OKOK VF0 (Broadcast)"
    case okokCA20Short = "OKOK CA20 (Broadcast)"
    case chipseaBleGatt = "Chipsea-BLE (GATT 0xFFF0)"
    case standardWeightGatt = "BLE Weight Scale (0x181D)"
    case customOffset = "Tùy chỉnh Byte"
    case manualEntry = "Nhập thủ công"
    case simulated = "Mô phỏng (Demo)"
}

enum MetricLevel: String, Codable {
    case low = "Thấp"
    case standard = "Tiêu chuẩn"
    case high = "Cao"
    case veryHigh = "Rất cao"
}

struct BodyComposition: Codable, Equatable {
    var bmi: Double
    var bodyFatPercent: Double?
    var musclePercent: Double?
    var muscleMassKg: Double?
    var waterPercent: Double?
    var boneMassKg: Double?
    var visceralFat: Double?
    var bmrKcal: Int
    var proteinPercent: Double?
    var leanBodyMassKg: Double?
    var bodyAge: Int?
    var bodyScore: Int?

    var bmiLevel: MetricLevel {
        if bmi < 18.5 { return .low }
        if bmi < 24.0 { return .standard }
        if bmi < 28.0 { return .high }
        return .veryHigh
    }

    func fatLevel(isMale: Bool) -> MetricLevel? {
        guard let fat = bodyFatPercent else { return nil }
        if isMale {
            if fat < 11.0 { return .low }
            if fat < 22.0 { return .standard }
            if fat < 27.0 { return .high }
            return .veryHigh
        } else {
            if fat < 21.0 { return .low }
            if fat < 34.0 { return .standard }
            if fat < 39.0 { return .high }
            return .veryHigh
        }
    }
}

struct ScaleReading: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var timestamp: Date = Date()
    var weightKg: Double
    var impedanceOhm: Double?
    var isLocked: Bool
    var protocolVariant: ScaleProtocolVariant
    var deviceName: String
    var hardwareId: String
    var rawHex: String
    var composition: BodyComposition?
}

struct DiscoveredBleDevice: Identifiable, Equatable {
    let id: UUID
    var name: String
    var rssi: Int
    var lastSeen: Date
    var packetCount: Int
    var manufacturerHex: String
    var serviceUUIDs: [String]
    var serviceDataHex: String
    var detectedVariant: ScaleProtocolVariant?
    var embeddedMac: String?
    var latestWeightPreview: Double?
    var isLikelyScale: Bool
}

extension Data {
    var hexSpacedString: String {
        map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}

extension Array where Element == UInt8 {
    var hexSpacedString: String {
        map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}
