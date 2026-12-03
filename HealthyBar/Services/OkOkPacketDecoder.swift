import Foundation

struct DecodedBroadcastPacket {
    let weightKg: Double
    let impedanceOhm: Double?
    let isLocked: Bool
    let hasExplicitLockBit: Bool
    let variant: ScaleProtocolVariant
    let embeddedMac: String?
}

struct CustomByteParserConfig: Codable, Equatable {
    var isEnabled: Bool = false
    var weightOffset: Int = 2
    var isBigEndian: Bool = true
    var divider: Double = 100.0
    var impedanceOffset: Int = -1
    var lockByteOffset: Int = -1
    var lockBitMask: Int = 1

    static let storageKey = "healthybar.custom_parser.v1"

    static func load() -> CustomByteParserConfig {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let cfg = try? JSONDecoder().decode(CustomByteParserConfig.self, from: data) else {
            return CustomByteParserConfig()
        }
        return cfg
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }
}

enum OkOkPacketDecoder {
    private static let lbToKg = 0.45359237
    private static let stoneToKg = 6.35029318

    /// Decodes iOS CoreBluetooth Manufacturer Specific Data (starts with 2-byte Little-Endian Company ID, followed by payload).
    static func decode(
        manufacturerData: Data,
        deviceName: String,
        customConfig: CustomByteParserConfig
    ) -> DecodedBroadcastPacket? {
        let bytes = [UInt8](manufacturerData)
        guard bytes.count >= 4 else { return nil }

        // Optional manual byte override from diagnostic tab
        if customConfig.isEnabled, let custom = parseCustom(bytes: bytes, config: customConfig) {
            return custom
        }

        // 1. OKOK V20: bytes[0] == 0xCA, bytes[1] == 0x20 (Android manufacturerId 0x20CA)
        if bytes[0] == 0xCA && bytes[1] == 0x20 {
            if let v20 = parseV20(bytes: bytes) {
                return v20
            }
            if let ca20Short = parseCA20Short(bytes: bytes) {
                return ca20Short
            }
        }

        // 2. OKOK V11: bytes[0] == 0xCA, bytes[1] == 0x11 (Android manufacturerId 0x11CA)
        if bytes[0] == 0xCA && bytes[1] == 0x11 {
            if let v11 = parseV11(bytes: bytes) {
                return v11
            }
        }

        // 3. OKOK VF0: bytes[0] == 0xFF, bytes[1] == 0xF0 (Android manufacturerId 0xF0FF)
        if bytes[0] == 0xFF && bytes[1] == 0xF0 {
            if let vf0 = parseVF0(bytes: bytes) {
                return vf0
            }
        }

        // 4. OKOK C0: bytes[0] == 0xC0 (Android low byte of manufacturerId == 0xC0, payload = bytes[2...])
        if bytes[0] == 0xC0 {
            if let c0 = parseC0(bytes: bytes) {
                return c0
            }
        }

        // 5. Fallback: Some Chipsea modules prepend a 2-byte vendor ID BEFORE 0xCA / 0xC0
        if bytes.count >= 16 {
            let trimmed = Array(bytes.dropFirst(2))
            if trimmed[0] == 0xCA && trimmed[1] == 0x20, let v20 = parseV20(bytes: trimmed) {
                return v20
            }
            if trimmed[0] == 0xCA && trimmed[1] == 0x11, let v11 = parseV11(bytes: trimmed) {
                return v11
            }
            if trimmed[0] == 0xC0, let c0 = parseC0(bytes: trimmed) {
                return c0
            }
        }

        return nil
    }

    // MARK: - OKOK V20 (21 bytes total on iOS: 2 header + 19 payload)
    private static func parseV20(bytes: [UInt8]) -> DecodedBroadcastPacket? {
        let payload = Array(bytes.dropFirst(2))
        guard payload.count == 19 else { return nil }

        var checksum: UInt8 = 0x20
        for i in 0..<12 {
            checksum ^= payload[i]
        }
        guard payload[12] == checksum else { return nil }

        let flags = payload[6]
        let isLocked = (flags & 0x01) != 0
        let divider = (flags & 0x04) != 0 ? 100.0 : 10.0

        let weightRaw = u16be(payload[8], payload[9])
        let weightKg = round2(Double(weightRaw) / divider)
        guard isValidWeight(weightKg) else { return nil }

        let impRaw = Double(u16be(payload[10], payload[11])) / 10.0
        let impedance = (impRaw >= 50.0 && impRaw <= 3000.0) ? round1(impRaw) : nil
        let mac = formatMac(Array(payload[13..<19]))

        return DecodedBroadcastPacket(
            weightKg: weightKg,
            impedanceOhm: impedance,
            isLocked: isLocked,
            hasExplicitLockBit: true,
            variant: .okokV20,
            embeddedMac: mac
        )
    }

    // MARK: - OKOK CA20 Short Variant (14 bytes total: 0xCA 0x20 0x0B ...)
    private static func parseCA20Short(bytes: [UInt8]) -> DecodedBroadcastPacket? {
        guard bytes.count >= 14, bytes[2] == 0x0B else { return nil }
        let isLocked = (bytes[8] & 0x01) != 0
        let prop = bytes[7]
        let divider = (prop & 0x04) != 0 ? 100.0 : 10.0
        let rawLE = u16le(bytes[10], bytes[11])
        let weightKg = round2(Double(rawLE) / divider)
        guard isValidWeight(weightKg) else { return nil }

        let impRaw = Double(u16le(bytes[12], bytes[13]))
        let impedance = (impRaw >= 50.0 && impRaw <= 3000.0) ? impRaw : nil

        return DecodedBroadcastPacket(
            weightKg: weightKg,
            impedanceOhm: impedance,
            isLocked: isLocked,
            hasExplicitLockBit: true,
            variant: .okokCA20Short,
            embeddedMac: nil
        )
    }

    // MARK: - OKOK V11 (25 bytes total on iOS: 2 header + 23 payload)
    private static func parseV11(bytes: [UInt8]) -> DecodedBroadcastPacket? {
        let payload = Array(bytes.dropFirst(2))
        guard payload.count == 23 else { return nil }

        var checksum: UInt8 = 0xCA ^ 0x11
        for i in 0..<16 {
            checksum ^= payload[i]
        }
        guard payload[16] == checksum else { return nil }

        let props = payload[9]
        let isLocked = (props & 0x01) != 0
        guard let weightKg = decodePropertyWeight(msb: payload[3], lsb: payload[4], props: props),
              isValidWeight(weightKg) else {
            return nil
        }

        let impRaw = Double(u16be(payload[5], payload[6])) / 10.0
        let impedance = (impRaw >= 50.0 && impRaw <= 3000.0) ? round1(impRaw) : nil
        let mac = formatMac(Array(payload[17..<23]))

        return DecodedBroadcastPacket(
            weightKg: round2(weightKg),
            impedanceOhm: impedance,
            isLocked: isLocked,
            hasExplicitLockBit: true,
            variant: .okokV11,
            embeddedMac: mac
        )
    }

    // MARK: - OKOK VF0 (6+ bytes total on iOS: 0xFF 0xF0 + 4+ payload)
    private static func parseVF0(bytes: [UInt8]) -> DecodedBroadcastPacket? {
        let payload = Array(bytes.dropFirst(2))
        guard payload.count >= 4 else { return nil }
        let raw = u16be(payload[3], payload[2])
        let weightKg = round2(Double(raw) / 10.0)
        guard isValidWeight(weightKg) else { return nil }

        return DecodedBroadcastPacket(
            weightKg: weightKg,
            impedanceOhm: nil,
            isLocked: false,
            hasExplicitLockBit: false,
            variant: .okokVF0,
            embeddedMac: payload.count >= 10 ? formatMac(Array(payload[4..<10])) : nil
        )
    }

    // MARK: - OKOK C0 (15+ bytes total on iOS: 0xC0 <ver> + 13 payload)
    private static func parseC0(bytes: [UInt8]) -> DecodedBroadcastPacket? {
        let payload = Array(bytes.dropFirst(2))
        guard payload.count >= 13 else { return nil }

        let attrib = payload[6]
        let isLocked = (attrib & 0x01) != 0

        guard let weightKg = decodePropertyWeight(msb: payload[0], lsb: payload[1], props: attrib),
              isValidWeight(weightKg) else {
            return nil
        }

        let impRaw = Double(u16be(payload[2], payload[3])) / 10.0
        let impedance = (impRaw >= 50.0 && impRaw <= 3000.0) ? round1(impRaw) : nil
        let mac = formatMac(Array(payload[7..<13]))

        return DecodedBroadcastPacket(
            weightKg: round2(weightKg),
            impedanceOhm: impedance,
            isLocked: isLocked,
            hasExplicitLockBit: true,
            variant: .okokC0,
            embeddedMac: mac
        )
    }

    // MARK: - Custom Byte Offset Parser
    private static func parseCustom(bytes: [UInt8], config: CustomByteParserConfig) -> DecodedBroadcastPacket? {
        let wIdx = config.weightOffset
        guard wIdx >= 0, wIdx + 1 < bytes.count else { return nil }
        let div = config.divider > 0 ? config.divider : 100.0
        let raw = config.isBigEndian ? u16be(bytes[wIdx], bytes[wIdx + 1]) : u16le(bytes[wIdx], bytes[wIdx + 1])
        let weightKg = round2(Double(raw) / div)
        guard isValidWeight(weightKg) else { return nil }

        var impedance: Double? = nil
        let zIdx = config.impedanceOffset
        if zIdx >= 0, zIdx + 1 < bytes.count {
            let zRaw = config.isBigEndian ? u16be(bytes[zIdx], bytes[zIdx + 1]) : u16le(bytes[zIdx], bytes[zIdx + 1])
            let zVal = Double(zRaw) > 3000 ? Double(zRaw) / 10.0 : Double(zRaw)
            if zVal >= 50 && zVal <= 3000 {
                impedance = round1(zVal)
            }
        }

        let hasLockBit = config.lockByteOffset >= 0 && config.lockByteOffset < bytes.count
        let isLocked: Bool = {
            if hasLockBit {
                return (Int(bytes[config.lockByteOffset]) & config.lockBitMask) != 0
            }
            return false
        }()

        return DecodedBroadcastPacket(
            weightKg: weightKg,
            impedanceOhm: impedance,
            isLocked: isLocked,
            hasExplicitLockBit: hasLockBit,
            variant: .customOffset,
            embeddedMac: nil
        )
    }

    // MARK: - Helpers
    static func isLikelyScaleDevice(name: String, manufacturerData: Data?, serviceUUIDs: [String]) -> Bool {
        let lowered = name.lowercased()
        let knownNames = ["chipsea", "okok", "yoda", "adv", "qn-scale", "electronic scale", "scale", "omiya", "leaone", "health"]
        if knownNames.contains(where: { lowered.contains($0) }) {
            return true
        }
        let scaleServices = ["FFF0", "FFB0", "181D", "181B"]
        if serviceUUIDs.contains(where: { u in scaleServices.contains(where: { u.uppercased().contains($0) }) }) {
            return true
        }
        if let m = manufacturerData, m.count >= 6 {
            let b = [UInt8](m)
            if (b[0] == 0xCA && (b[1] == 0x20 || b[1] == 0x11 || b[1] == 0x10))
                || b[0] == 0xC0
                || (b[0] == 0xFF && b[1] == 0xF0) {
                return true
            }
        }
        return false
    }

    private static func decodePropertyWeight(msb: UInt8, lsb: UInt8, props: UInt8) -> Double? {
        let divider: Double = {
            switch (props >> 1) & 0x03 {
            case 0: return 10.0
            case 1: return 1.0
            case 2: return 100.0
            default: return 10.0
            }
        }()

        let unitBits = (props >> 3) & 0x03
        let raw = Double(u16be(msb, lsb))

        switch unitBits {
        case 0: // kg
            return raw / divider
        case 1: // jin (0.5 kg)
            return (raw / divider) * 0.5
        case 2: // lb
            return (raw / divider) * lbToKg
        case 3: // st:lb
            let stones = Double(msb)
            let pounds = Double(lsb) / divider
            return stones * stoneToKg + pounds * lbToKg
        default:
            return nil
        }
    }

    private static func isValidWeight(_ kg: Double) -> Bool {
        kg >= 0.3 && kg <= 280.0
    }

    private static func formatMac(_ bytes: [UInt8]) -> String? {
        guard bytes.count == 6 else { return nil }
        if bytes.allSatisfy({ $0 == 0x00 }) || bytes.allSatisfy({ $0 == 0xFF }) {
            return nil
        }
        return bytes.map { String(format: "%02X", $0) }.joined(separator: ":")
    }

    private static func u16be(_ msb: UInt8, _ lsb: UInt8) -> Int {
        (Int(msb) << 8) | Int(lsb)
    }

    private static func u16le(_ lsb: UInt8, _ msb: UInt8) -> Int {
        (Int(msb) << 8) | Int(lsb)
    }

    private static func round1(_ val: Double) -> Double {
        (val * 10.0).rounded() / 10.0
    }

    private static func round2(_ val: Double) -> Double {
        (val * 100.0).rounded() / 100.0
    }
}
