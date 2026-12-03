import Foundation

struct GattScaleFrameResult {
    var weightKg: Double
    var isFinal: Bool
    var variant: ScaleProtocolVariant
    var fatPercent: Double?
    var waterPercent: Double?
    var musclePercent: Double?
    var bmrKcal: Int?
    var visceralIndex: Double?
    var boneMassKg: Double?
}

final class ScaleGattParser {
    private var fragmentBuffer: [Int: [UInt8]] = [:]

    /// Creates the 20-byte profile & clock synchronization packet expected on characteristic 0xFFF2.
    static func createProfileSyncPacket(profile: UserProfile, date: Date = Date()) -> Data {
        let cal = Calendar(identifier: .gregorian)
        let comps = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)

        var packet = [UInt8](repeating: 0, count: 20)
        packet[0] = 0xCA
        packet[1] = 0x10
        packet[2] = 0x0E
        packet[3] = 0x01
        packet[4] = UInt8((comps.year ?? 2026) % 100)
        packet[5] = UInt8(comps.month ?? 1)
        packet[6] = UInt8(comps.day ?? 1)
        packet[7] = UInt8(comps.hour ?? 0)
        packet[8] = UInt8(comps.minute ?? 0)
        packet[9] = UInt8(comps.second ?? 0)
        packet[13] = 0x01 // User slot 1
        packet[14] = profile.isMale ? 0x01 : 0x00
        packet[15] = UInt8(max(10, min(99, profile.age)))
        packet[16] = UInt8(max(100, min(230, Int(profile.heightCm.rounded()))))

        var check: UInt8 = 0
        for idx in 1...16 {
            check ^= packet[idx]
        }
        packet[17] = check
        return Data(packet)
    }

    /// Parses Bluetooth SIG standard Weight Measurement characteristic (0x2A9D).
    static func parseStandardWeightMeasurement(_ data: Data) -> GattScaleFrameResult? {
        let bytes = [UInt8](data)
        guard bytes.count >= 3 else { return nil }
        let flags = bytes[0]
        let isImperial = (flags & 0x01) != 0
        let rawVal = Int(bytes[1]) | (Int(bytes[2]) << 8)
        let kg = isImperial ? (Double(rawVal) * 0.01 * 0.45359237) : (Double(rawVal) * 0.005)
        guard kg >= 0.3 && kg <= 280.0 else { return nil }
        return GattScaleFrameResult(
            weightKg: (kg * 100.0).rounded() / 100.0,
            isFinal: true,
            variant: .standardWeightGatt
        )
    }

    /// Parses incoming UART GATT notification bytes from characteristic 0xFFF1.
    func parseUartNotification(_ data: Data) -> GattScaleFrameResult? {
        let b = [UInt8](data)
        guard b.count >= 4, b[0] == 0xCA else { return nil }

        switch b[1] {
        case 0x10:
            return decodeClass10(b)
        case 0x11:
            return decodeClass11(b)
        default:
            return nil
        }
    }

    private func decodeClass10(_ b: [UInt8]) -> GattScaleFrameResult? {
        guard b.count >= 7 else { return nil }
        let attr = b[4]
        let settled = (attr & 0x01) != 0
        let kg = convertWeight(hi: b[5], lo: b[6], attr: attr)
        guard kg >= 0.3 && kg <= 280.0 else { return nil }

        guard settled && b.count >= 18 else {
            return GattScaleFrameResult(weightKg: kg, isFinal: settled, variant: .chipseaBleGatt)
        }

        return GattScaleFrameResult(
            weightKg: kg,
            isFinal: true,
            variant: .chipseaBleGatt,
            fatPercent: Double(readU16BE(b, at: 7)) / 10.0,
            waterPercent: Double(readU16BE(b, at: 9)) / 10.0,
            musclePercent: Double(readU16BE(b, at: 11)) / 10.0,
            bmrKcal: readU16BE(b, at: 13),
            visceralIndex: Double(readU16BE(b, at: 15)) / 10.0,
            boneMassKg: Double(b[17]) / 10.0
        )
    }

    private func decodeClass11(_ b: [UInt8]) -> GattScaleFrameResult? {
        let kind = Int(b[3])
        if kind == 0 || kind == 1 {
            guard b.count >= 12 else { return nil }
            let kg = convertWeight(hi: b[5], lo: b[6], attr: b[11])
            guard kg >= 0.3 && kg <= 280.0 else { return nil }
            return GattScaleFrameResult(weightKg: kg, isFinal: kind == 1, variant: .chipseaBleGatt)
        }

        if kind == 18 {
            guard let merged = collectFragment(b), merged.count >= 23 else { return nil }
            let attr = merged[4]
            let settled = (attr & 0x01) != 0
            let kg = convertWeight(hi: merged[10], lo: merged[11], attr: attr)
            guard kg >= 0.3 && kg <= 280.0 else { return nil }

            guard settled else {
                return GattScaleFrameResult(weightKg: kg, isFinal: false, variant: .chipseaBleGatt)
            }
            return GattScaleFrameResult(
                weightKg: kg,
                isFinal: true,
                variant: .chipseaBleGatt,
                fatPercent: Double(readU16BE(merged, at: 12)) / 10.0,
                waterPercent: Double(readU16BE(merged, at: 14)) / 10.0,
                musclePercent: Double(readU16BE(merged, at: 16)) / 10.0,
                bmrKcal: readU16BE(merged, at: 18),
                visceralIndex: Double(readU16BE(merged, at: 20)) / 10.0,
                boneMassKg: Double(merged[22]) / 10.0
            )
        }

        return nil
    }

    private func collectFragment(_ b: [UInt8]) -> [UInt8]? {
        let segLen = Int(b[2]) - 2
        guard segLen > 0, b.count >= 5 + segLen else { return nil }
        let seq = Int(b[4] >> 4)
        let count = Int(b[4] & 0x0F)
        guard seq >= 1, count >= 1, seq <= count else { return nil }

        if seq == 1 {
            fragmentBuffer.removeAll()
        }
        fragmentBuffer[seq] = Array(b[5..<(5 + segLen)])
        guard seq == count, fragmentBuffer.count == count else { return nil }

        var combined: [UInt8] = []
        for idx in 1...count {
            guard let part = fragmentBuffer[idx] else {
                fragmentBuffer.removeAll()
                return nil
            }
            combined.append(contentsOf: part)
        }
        fragmentBuffer.removeAll()
        return combined
    }

    private func convertWeight(hi: UInt8, lo: UInt8, attr: UInt8) -> Double {
        let unitCode = (attr >> 3) & 0x03
        if unitCode == 0x03 {
            let lbs = Double(hi) * 14.0 + Double(lo) / 10.0
            return ((lbs * 0.45359237) * 100.0).rounded() / 100.0
        }
        let raw = Double((Int(hi) << 8) | Int(lo))
        let scale: Double = {
            switch (attr >> 1) & 0x03 {
            case 0x01: return 1.0
            case 0x02: return 100.0
            default: return 10.0
            }
        }()
        let base = raw / scale
        let kg: Double = {
            switch unitCode {
            case 0x01: return base * 0.5
            case 0x02: return base * 0.45359237
            default: return base
            }
        }()
        return (kg * 100.0).rounded() / 100.0
    }

    private func readU16BE(_ arr: [UInt8], at index: Int) -> Int {
        (Int(arr[index]) << 8) | Int(arr[index + 1])
    }
}
