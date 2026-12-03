import SwiftUI
import UIKit

struct BleScannerView: View {
    @EnvironmentObject var ble: ScaleBluetoothManager
    @State private var showCustomSheet = false
    @State private var copiedBanner = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    scannerControlCard
                    discoveredDevicesSection
                    rawConsoleSection
                }
                .padding(16)
            }
            .background(Color(red: 0.03, green: 0.06, blue: 0.09).ignoresSafeArea())
            .navigationTitle("Dò Sóng & Gói Tin BLE")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showCustomSheet = true
                    } label: {
                        Label("Tùy chỉnh Byte", systemImage: "slider.horizontal.3")
                            .font(.caption.weight(.semibold))
                    }
                }
            }
            .sheet(isPresented: $showCustomSheet) {
                CustomParserConfigSheet()
                    .environmentObject(ble)
            }
            .overlay(alignment: .bottom) {
                if copiedBanner {
                    Text("Đã sao chép dữ liệu chẩn đoán vào Clipboard!")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.bottom, 16)
                }
            }
        }
    }

    // MARK: - Controls
    private var scannerControlCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Bộ lọc thiết bị Bluetooth")
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(.white)
                    Text("Bật 'Hiện tất cả' nếu cân của bạn có tên lạ chưa nhận diện")
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.65))
                }
                Spacer()
                Toggle("", isOn: $ble.showAllBleDevices)
                    .labelsHidden()
            }

            if ble.hasBoundScale {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Đang khóa cố định: \(ble.boundDisplayName)")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.mint)
                        if !ble.boundHardwareMac.isEmpty {
                            Text("MAC: \(ble.boundHardwareMac)")
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundColor(.white.opacity(0.7))
                        }
                    }
                    Spacer()
                    Button("Gỡ khóa") {
                        ble.unbindScale()
                    }
                    .font(.caption.weight(.bold))
                    .foregroundColor(.red)
                }
                .padding(10)
                .background(Color.teal.opacity(0.16), in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .padding(14)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Discovered Devices
    private var discoveredDevicesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Thiết bị phát hiện (\(ble.filteredDevices.count))")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(.white)
                Spacer()
                Button(ble.isScanning ? "Tạm dừng" : "Quét lại") {
                    if ble.isScanning {
                        ble.stopScanning()
                    } else {
                        ble.startScanning()
                    }
                }
                .font(.caption.weight(.semibold))
            }

            if ble.filteredDevices.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "wave.3.right.circle")
                        .font(.largeTitle)
                        .foregroundColor(.mint.opacity(0.7))
                    Text("Chưa thấy tín hiệu cân nào")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                    Text("Hãy bước lên mặt cân để đánh thức chip Bluetooth bên trong cân, hoặc bật công tắc 'Bộ lọc thiết bị Bluetooth' phía trên để xem mọi thiết bị quanh bạn.")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.65))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(22)
                .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 16))
            } else {
                ForEach(ble.filteredDevices) { dev in
                    deviceCard(dev)
                }
            }
        }
    }

    private func deviceCard(_ dev: DiscoveredBleDevice) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(dev.name)
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(.white)
                        if dev.isLikelyScale {
                            Text("CÂN BLE")
                                .font(.system(size: 9, weight: .heavy))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.mint.opacity(0.25), in: Capsule())
                                .foregroundColor(.mint)
                        }
                    }
                    Text("RSSI: \(dev.rssi) dBm • Gói tin: \(dev.packetCount)\(dev.embeddedMac.map { " • MAC: \($0)" } ?? "")")
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.6))
                }
                Spacer()
                if let w = dev.latestWeightPreview {
                    Text(String(format: "%.2f kg", w))
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundColor(.mint)
                }
            }

            if let variant = dev.detectedVariant {
                Text("Chuẩn khớp tự động: \(variant.rawValue)")
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(.cyan)
            }

            if !dev.manufacturerHex.isEmpty {
                Text("Manuf Hex: \(dev.manufacturerHex)")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundColor(Color(red: 0.65, green: 0.92, blue: 1.0))
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
            }

            if !dev.serviceUUIDs.isEmpty {
                Text("Services: \(dev.serviceUUIDs.joined(separator: ", "))")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundColor(.white.opacity(0.65))
            }

            HStack(spacing: 10) {
                Button {
                    ble.bindDevice(dev)
                } label: {
                    Label("Khóa cân này", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.mint.opacity(0.22), in: Capsule())
                        .foregroundColor(.mint)
                }

                Button {
                    ble.connectGattManually(deviceId: dev.id)
                } label: {
                    Label("Kết nối GATT", systemImage: "cable.connector")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.cyan.opacity(0.2), in: Capsule())
                        .foregroundColor(.cyan)
                }

                Spacer()

                Button {
                    let info = "Name: \(dev.name)\nUUID: \(dev.id.uuidString)\nMAC: \(dev.embeddedMac ?? "-")\nManufHex: \(dev.manufacturerHex)\nServices: \(dev.serviceUUIDs.joined(separator: ","))"
                    UIPasteboard.general.string = info
                    triggerCopyToast()
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.caption)
                        .padding(7)
                        .background(Color.white.opacity(0.1), in: Circle())
                }
            }
        }
        .padding(14)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(dev.isLikelyScale ? Color.mint.opacity(0.35) : Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    // MARK: - Live Raw Packet Log Console
    private var rawConsoleSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Nhật ký gói tin thời gian thực", systemImage: "text.alignleft")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(.white)
                Spacer()
                Button("Sao chép Log") {
                    UIPasteboard.general.string = ble.packetLogs.joined(separator: "\n")
                    triggerCopyToast()
                }
                .font(.caption.weight(.semibold))

                Button("Xóa") {
                    ble.clearLogs()
                }
                .font(.caption)
                .foregroundColor(.red.opacity(0.85))
            }

            VStack(alignment: .leading, spacing: 4) {
                if ble.packetLogs.isEmpty {
                    Text("Chưa có log gói tin...")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.white.opacity(0.45))
                } else {
                    ForEach(Array(ble.packetLogs.prefix(40).enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.white.opacity(0.82))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
        }
        .padding(14)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16))
    }

    private func triggerCopyToast() {
        withAnimation { copiedBanner = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            withAnimation { copiedBanner = false }
        }
    }
}

struct CustomParserConfigSheet: View {
    @EnvironmentObject var ble: ScaleBluetoothManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section(
                    header: Text("Chế độ giải mã Byte thủ công"),
                    footer: Text("Chỉ bật mục này nếu chiếc cân của bạn dùng mạch nội địa lạ không tự khớp với 6 chuẩn OKOK/Chipsea tích hợp sẵn.")
                ) {
                    Toggle("Bật tùy chỉnh vị trí Byte", isOn: $ble.customParser.isEnabled)
                }

                if ble.customParser.isEnabled {
                    Section(header: Text("Cấu hình Cân nặng (2 Bytes)")) {
                        Stepper("Vị trí Byte bắt đầu: \(ble.customParser.weightOffset)", value: $ble.customParser.weightOffset, in: 0...24)
                        Toggle("Thứ tự Big-Endian (MSB trước)", isOn: $ble.customParser.isBigEndian)
                        Picker("Hệ số chia", selection: $ble.customParser.divider) {
                            Text("Chia 100 (vd: 6545 -> 65.45 kg)").tag(100.0)
                            Text("Chia 10 (vd: 654 -> 65.4 kg)").tag(10.0)
                            Text("Chia 200 (đơn vị Cân/Jin)").tag(200.0)
                        }
                    }

                    Section(header: Text("Trở kháng Ω (Tùy chọn, -1 = Tắt)")) {
                        Stepper("Byte bắt đầu trở kháng: \(ble.customParser.impedanceOffset)", value: $ble.customParser.impedanceOffset, in: -1...24)
                    }
                }
            }
            .navigationTitle("Tùy chỉnh Byte")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                }
            }
        }
    }
}
