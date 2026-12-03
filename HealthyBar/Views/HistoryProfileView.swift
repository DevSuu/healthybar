import SwiftUI
import UIKit

struct HistoryProfileView: View {
    @EnvironmentObject var ble: ScaleBluetoothManager
    @EnvironmentObject var hub: PersonalHubStore
    @State private var exportCopied = false

    var body: some View {
        NavigationStack {
            List {
                Section(
                    header: Text("Thông số cơ thể của bạn (Đồng bộ Server)"),
                    footer: Text("Chiều cao, tuổi và giới tính được dùng để tính các chỉ số BIA (Mỡ, Cơ, Nước, BMR) từ số cân và điện trở chân (Ω), đồng thời đồng bộ trực tiếp với Website quản trị.")
                ) {
                    Picker("Giới tính", selection: $hub.settings.isMale) {
                        Text("Nam").tag(true)
                        Text("Nữ").tag(false)
                    }

                    Stepper("Tuổi: \(hub.settings.age) tuổi", value: $hub.settings.age, in: 10...95)

                    HStack {
                        Text("Chiều cao")
                        Spacer()
                        Text("\(Int(hub.settings.heightCm)) cm")
                            .fontWeight(.semibold)
                            .foregroundColor(.mint)
                    }
                    Slider(value: $hub.settings.heightCm, in: 130...210, step: 1)

                    HStack {
                        Text("Cân nặng mục tiêu")
                        Spacer()
                        Text(String(format: "%.1f kg", hub.settings.targetWeightKg))
                            .fontWeight(.semibold)
                            .foregroundColor(.cyan)
                    }
                    Slider(value: $hub.settings.targetWeightKg, in: 35...130, step: 0.5)

                    Button {
                        hub.pushSettingsToServer()
                    } label: {
                        Label("Lưu thông số lên Server", systemImage: "checkmark.icloud.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.mint)
                    }
                }

                Section(header: HStack {
                    Text("Lịch sử dữ liệu từ cân (\(ble.savedReadings.count))")
                    Spacer()
                    if !ble.savedReadings.isEmpty {
                        Button("Xuất JSON") {
                            if let data = try? JSONEncoder().encode(ble.savedReadings),
                               let json = String(data: data, encoding: .utf8) {
                                UIPasteboard.general.string = json
                                exportCopied = true
                                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                                    exportCopied = false
                                }
                            }
                        }
                        .font(.caption.weight(.semibold))
                    }
                }) {
                    if ble.savedReadings.isEmpty {
                        Text("Chưa có lần đo nào được lưu. Khi bạn đứng lên cân và chốt số, dữ liệu sẽ tự động lưu tại đây.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .padding(.vertical, 6)
                    } else {
                        ForEach(ble.savedReadings) { item in
                            readingRow(item)
                        }
                        .onDelete { offsets in
                            offsets.map { ble.savedReadings[$0] }.forEach { ble.deleteReading($0) }
                        }
                    }
                }
            }
            .navigationTitle("Hồ Sơ & Lịch Sử")
            .navigationBarTitleDisplayMode(.inline)
            .overlay(alignment: .bottom) {
                if exportCopied {
                    Text("Đã sao chép toàn bộ JSON lịch sử cân!")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.bottom, 16)
                }
            }
        }
    }

    private func readingRow(_ item: ScaleReading) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(String(format: "%.2f kg", item.weightKg))
                    .font(.headline.monospacedDigit())
                    .foregroundColor(.mint)

                if let z = item.impedanceOhm {
                    Text(String(format: "%.0f Ω", z))
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.teal.opacity(0.22), in: Capsule())
                }

                Spacer()

                Text(item.timestamp.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            if let c = item.composition {
                HStack(spacing: 12) {
                    Text(String(format: "BMI %.1f", c.bmi))
                    if let fat = c.bodyFatPercent {
                        Text(String(format: "Mỡ %.1f%%", fat))
                    }
                    if let muscle = c.musclePercent {
                        Text(String(format: "Cơ %.1f%%", muscle))
                    }
                    Text("BMR \(c.bmrKcal) kcal")
                }
                .font(.caption)
                .foregroundColor(.primary.opacity(0.85))
            }

            Text("\(item.deviceName) • \(item.protocolVariant.rawValue)")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 4)
    }
}
