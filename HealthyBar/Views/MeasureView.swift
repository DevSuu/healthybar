import SwiftUI
import CoreBluetooth
import UIKit

struct MeasureView: View {
    @EnvironmentObject var ble: ScaleBluetoothManager
    @State private var pulseAnimation = false
    @State private var copiedHexToast = false

    private var displayedWeight: Double {
        if ble.liveWeightKg > 0 { return ble.liveWeightKg }
        return ble.latestReading?.weightKg ?? 0.0
    }

    private var displayedImpedance: Double? {
        if ble.liveWeightKg > 0 { return ble.liveImpedanceOhm }
        return ble.latestReading?.impedanceOhm
    }

    private var displayedComposition: BodyComposition? {
        if ble.isWeightLocked, let comp = ble.latestReading?.composition {
            return comp
        }
        if ble.liveWeightKg == 0, let comp = ble.latestReading?.composition {
            return comp
        }
        if ble.liveWeightKg > 0 {
            return OkOkBodyCompositionCalculator.compute(
                weightKg: ble.liveWeightKg,
                impedanceOhm: ble.liveImpedanceOhm,
                profile: ble.userProfile
            )
        }
        return nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    bluetoothStatusCard
                    liveScaleGaugeCard

                    if !ble.activeRawHex.isEmpty || ble.latestReading != nil {
                        rawTelemetryCard
                    }

                    if let comp = displayedComposition {
                        healthyRangeBarsSection(comp: comp)
                        metricsGridSection(comp: comp)
                    } else {
                        quickGuideCard
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .background(
                LinearGradient(
                    colors: [
                        Color(red: 0.04, green: 0.09, blue: 0.13),
                        Color(red: 0.03, green: 0.05, blue: 0.08)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
            )
            .navigationTitle("HealthyBar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        ble.resetLiveSession()
                    } label: {
                        Label("Đo mới", systemImage: "arrow.clockwise")
                            .font(.subheadline.weight(.semibold))
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button {
                            ble.runSimulatedMeasurement()
                        } label: {
                            Label("Mô phỏng bước lên cân (Demo)", systemImage: "sparkles")
                        }

                        if ble.isScanning {
                            Button {
                                ble.stopScanning()
                            } label: {
                                Label("Tạm dừng quét Bluetooth", systemImage: "pause.circle")
                            }
                        } else {
                            Button {
                                ble.startScanning()
                            } label: {
                                Label("Bật quét Bluetooth", systemImage: "play.circle")
                            }
                        }

                        if ble.hasBoundScale {
                            Button(role: .destructive) {
                                ble.unbindScale()
                            } label: {
                                Label("Bỏ khóa cân cố định", systemImage: "link.badge.plus")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle.fill")
                            .font(.title3)
                    }
                }
            }
            .onAppear {
                withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                    pulseAnimation = true
                }
            }
            .overlay(alignment: .bottom) {
                if copiedHexToast {
                    Text("Đã sao chép mã gói tin vào bộ nhớ tạm")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.bottom, 16)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
    }

    // MARK: - Top Status Banner
    private var bluetoothStatusCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Circle()
                    .fill(ble.bluetoothState == .poweredOn ? (ble.isScanning ? Color.green : Color.yellow) : Color.orange)
                    .frame(width: 10, height: 10)
                    .scaleEffect(ble.isScanning && pulseAnimation ? 1.25 : 0.9)

                Text(ble.isScanning ? "Đang lắng nghe sóng cân BLE" : "Bluetooth đang tạm dừng")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white)

                Spacer()

                if ble.hasBoundScale {
                    Text("Đã khóa: \(ble.boundDisplayName.isEmpty ? "Cân của tôi" : ble.boundDisplayName)")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.teal.opacity(0.25), in: Capsule())
                        .foregroundColor(Color(red: 0.4, green: 0.95, blue: 0.82))
                } else {
                    Text("Dò tự động")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.1), in: Capsule())
                        .foregroundColor(.white.opacity(0.8))
                }
            }

            Text(ble.statusMessage)
                .font(.caption)
                .foregroundColor(.white.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.1), lineWidth: 1)
        )
    }

    // MARK: - Live Weight Gauge
    private var liveScaleGaugeCard: some View {
        let progress = min(1.0, max(0.06, displayedWeight / 120.0))
        let stateTitle: String = {
            if ble.isWeightLocked { return "ĐÃ CHỐT DỮ LIỆU TỪ CÂN" }
            if ble.liveWeightKg > 0 { return "ĐANG NHẬN SỐ CÂN TRỰC TIẾP..." }
            if ble.latestReading != nil { return "LẦN ĐO GẦN NHẤT" }
            return "SẴN SÀNG ĐO"
        }()

        let accentColors: [Color] = ble.isWeightLocked
            ? [Color(red: 0.12, green: 0.88, blue: 0.62), Color(red: 0.22, green: 0.72, blue: 0.96)]
            : [Color(red: 0.24, green: 0.76, blue: 0.98), Color(red: 0.35, green: 0.92, blue: 0.75)]

        return VStack(spacing: 16) {
            ZStack {
                Circle()
                    .trim(from: 0.15, to: 0.85)
                    .stroke(Color.white.opacity(0.09), style: StrokeStyle(lineWidth: 18, lineCap: .round))
                    .rotationEffect(.degrees(90))
                    .frame(width: 235, height: 235)

                Circle()
                    .trim(from: 0.15, to: 0.15 + (0.70 * progress))
                    .stroke(
                        AngularGradient(colors: accentColors, center: .center),
                        style: StrokeStyle(lineWidth: 18, lineCap: .round)
                    )
                    .rotationEffect(.degrees(90))
                    .frame(width: 235, height: 235)
                    .animation(.spring(response: 0.45, dampingFraction: 0.8), value: displayedWeight)

                VStack(spacing: 6) {
                    Text(stateTitle)
                        .font(.caption2.weight(.bold))
                        .tracking(0.8)
                        .foregroundColor(ble.isWeightLocked ? Color(red: 0.35, green: 0.96, blue: 0.74) : .cyan)

                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(String(format: "%.2f", displayedWeight))
                            .font(.system(size: 50, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(.white)
                        Text("kg")
                            .font(.title3.weight(.semibold))
                            .foregroundColor(.white.opacity(0.7))
                    }

                    if let z = displayedImpedance {
                        Label(String(format: "Trở kháng: %.0f Ω", z), systemImage: "bolt.heart.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(Color(red: 0.45, green: 0.95, blue: 0.80))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.teal.opacity(0.22), in: Capsule())
                    } else if displayedWeight > 0 {
                        Text("Chưa có trở kháng Ω (đứng chân trần)")
                            .font(.caption2)
                            .foregroundColor(.white.opacity(0.55))
                    } else {
                        Text("Bước chân trần lên cân")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.6))
                    }
                }
            }
            .padding(.top, 8)

            HStack(spacing: 12) {
                infoPill(
                    title: "Thiết bị",
                    value: ble.activeScaleName ?? ble.latestReading?.deviceName ?? "Chưa nhận",
                    icon: "dot.radiowaves.left.and.right"
                )
                infoPill(
                    title: "Chuẩn giải mã",
                    value: ble.activeProtocol?.rawValue ?? ble.latestReading?.protocolVariant.rawValue ?? "Tự động",
                    icon: "cpu"
                )
            }
        }
        .padding(18)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(ble.isWeightLocked ? Color.mint.opacity(0.45) : Color.white.opacity(0.09), lineWidth: 1.2)
        )
    }

    // MARK: - Raw Packet Telemetry Card
    private var rawTelemetryCard: some View {
        let hexString = !ble.activeRawHex.isEmpty ? ble.activeRawHex : (ble.latestReading?.rawHex ?? "")
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Gói tin gốc nhận từ cân (Hex)", systemImage: "terminal.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.white.opacity(0.85))
                Spacer()
                Button {
                    UIPasteboard.general.string = hexString
                    withAnimation { copiedHexToast = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                        withAnimation { copiedHexToast = false }
                    }
                } label: {
                    Label("Sao chép", systemImage: "doc.on.doc")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.12), in: Capsule())
                }
            }

            Text(hexString.isEmpty ? "—" : hexString)
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(Color(red: 0.55, green: 0.92, blue: 0.98))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .padding(14)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - HealthyBar Range Bars
    private func healthyRangeBarsSection(comp: BodyComposition) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Thanh mức sức khỏe (HealthyBar)")
                .font(.subheadline.weight(.bold))
                .foregroundColor(.white)

            segmentedBarRow(
                title: "Chỉ số BMI",
                valueText: String(format: "%.1f", comp.bmi),
                level: comp.bmiLevel,
                normalizedPosition: min(1.0, max(0.0, (comp.bmi - 14.0) / 22.0))
            )

            if let fat = comp.bodyFatPercent, let fatLevel = comp.fatLevel(isMale: ble.userProfile.isMale) {
                let minFat = ble.userProfile.isMale ? 5.0 : 12.0
                let span = 34.0
                segmentedBarRow(
                    title: "Tỷ lệ Mỡ cơ thể",
                    valueText: String(format: "%.1f%%", fat),
                    level: fatLevel,
                    normalizedPosition: min(1.0, max(0.0, (fat - minFat) / span))
                )
            }
        }
        .padding(16)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func segmentedBarRow(
        title: String,
        valueText: String,
        level: MetricLevel,
        normalizedPosition: Double
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundColor(.white.opacity(0.8))
                Spacer()
                Text("\(valueText) • \(level.rawValue)")
                    .font(.caption.weight(.bold))
                    .foregroundColor(colorForLevel(level))
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    HStack(spacing: 3) {
                        Capsule().fill(Color.blue.opacity(0.85))
                        Capsule().fill(Color.green.opacity(0.85))
                        Capsule().fill(Color.orange.opacity(0.85))
                        Capsule().fill(Color.red.opacity(0.85))
                    }
                    .frame(height: 8)

                    Circle()
                        .fill(Color.white)
                        .frame(width: 14, height: 14)
                        .shadow(color: .black.opacity(0.5), radius: 2, x: 0, y: 1)
                        .offset(x: max(0, min(geo.size.width - 14, geo.size.width * normalizedPosition - 7)))
                }
            }
            .frame(height: 14)
        }
    }

    // MARK: - 12 Metrics Grid
    private func metricsGridSection(comp: BodyComposition) -> some View {
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Chỉ số giải mã từ cân")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(.white)
                Spacer()
                Text("\(ble.userProfile.isMale ? "Nam" : "Nữ"), \(ble.userProfile.age)t, \(Int(ble.userProfile.heightCm))cm")
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.6))
            }

            LazyVGrid(columns: columns, spacing: 12) {
                metricTile(title: "BMI", value: String(format: "%.1f", comp.bmi), unit: comp.bmiLevel.rawValue, icon: "figure.stand")
                metricTile(title: "Calo nền (BMR)", value: "\(comp.bmrKcal)", unit: "kcal/ngày", icon: "flame.fill")
                metricTile(title: "Mỡ cơ thể", value: comp.bodyFatPercent.map { String(format: "%.1f", $0) } ?? "--", unit: "%", icon: "drop.triangle.fill")
                metricTile(title: "Tỷ lệ Cơ", value: comp.musclePercent.map { String(format: "%.1f", $0) } ?? "--", unit: "%", icon: "figure.strengthtraining.traditional")
                metricTile(title: "Khối lượng cơ", value: comp.muscleMassKg.map { String(format: "%.1f", $0) } ?? "--", unit: "kg", icon: "dumbbell.fill")
                metricTile(title: "Tỷ lệ Nước", value: comp.waterPercent.map { String(format: "%.1f", $0) } ?? "--", unit: "%", icon: "drop.fill")
                metricTile(title: "Mỡ nội tạng", value: comp.visceralFat.map { String(format: "%.1f", $0) } ?? "--", unit: "cấp", icon: "heart.text.square.fill")
                metricTile(title: "Khối lượng xương", value: comp.boneMassKg.map { String(format: "%.1f", $0) } ?? "--", unit: "kg", icon: "figure.walk")
                metricTile(title: "Protein", value: comp.proteinPercent.map { String(format: "%.1f", $0) } ?? "--", unit: "%", icon: "leaf.fill")
                metricTile(title: "Cân nặng không mỡ", value: comp.leanBodyMassKg.map { String(format: "%.1f", $0) } ?? "--", unit: "kg", icon: "person.crop.circle.badge.checkmark")
                metricTile(title: "Tuổi sinh học", value: comp.bodyAge.map { "\($0)" } ?? "--", unit: "tuổi", icon: "calendar")
                metricTile(title: "Điểm cơ thể", value: comp.bodyScore.map { "\($0)" } ?? "--", unit: "/ 100", icon: "star.circle.fill")
            }
        }
    }

    // MARK: - Quick Guide Card
    private var quickGuideCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Hướng dẫn nhận dữ liệu lần đầu", systemImage: "checkmark.shield.fill")
                .font(.subheadline.weight(.bold))
                .foregroundColor(Color(red: 0.35, green: 0.95, blue: 0.76))

            guideStep("1", "Vuốt đóng hẳn ứng dụng OKOK gốc trên iPhone để tránh tranh quyền kết nối.")
            guideStep("2", "Đặt cân trên mặt phẳng cứng, bước chân trần lên 4 điện cực kim loại của cân.")
            guideStep("3", "Màn hình sẽ nhảy số cân trực tiếp và tự rung báo khi chốt xong cân nặng & trở kháng (Ω).")
            guideStep("4", "Nếu muốn kiểm tra mã sóng Bluetooth chi tiết của cân, mở tab 'Dò Sóng Cân' bên dưới.")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func guideStep(_ num: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(num)
                .font(.caption2.weight(.bold))
                .foregroundColor(.black)
                .frame(width: 20, height: 20)
                .background(Color(red: 0.35, green: 0.95, blue: 0.76), in: Circle())
            Text(text)
                .font(.caption)
                .foregroundColor(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func infoPill(title: String, value: String, icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundColor(.mint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.55))
                Text(value)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func metricTile(title: String, value: String, unit: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .font(.caption)
                    .foregroundColor(.mint)
                Text(title)
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.7))
                    .lineLimit(1)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(.white)
                Text(unit)
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.6))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func colorForLevel(_ level: MetricLevel) -> Color {
        switch level {
        case .low: return .blue
        case .standard: return .green
        case .high: return .orange
        case .veryHigh: return .red
        }
    }
}
