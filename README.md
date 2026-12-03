# HealthyBar — iOS Smart Scale Companion (Giai đoạn 1: Kết nối & Đọc dữ liệu cân BLE)

Ứng dụng gốc **SwiftUI + CoreBluetooth** trên iPhone dùng để nhận trực tiếp dữ liệu từ các dòng cân sức khỏe thông minh dùng hệ sinh thái **OKOK International / Chipsea** và đóng gói thành file **`HealthyBar.ipa` (Unsigned)** để ký bằng chứng chỉ sẵn có trên điện thoại.

## Tính năng đã tích hợp (Giai đoạn 1)
1. **Tự động nhận diện & giải mã 6 chuẩn cân Bluetooth BLE:**
   - **Broadcast (`Manufacturer Data` / `Service Data`):** `OKOK C0`, `OKOK V20` (`0xCA 0x20`), `OKOK V11` (`0xCA 0x11`), `OKOK VF0` (`0xFF 0xF0`), `OKOK CA20 Short`.
   - **GATT (`0xFFF0` / `0x181D`):** Tự động kết nối, đồng bộ chiều cao/tuổi/giới tính qua `0xFFF2` và nhận luồng số cân + chỉ số cơ thể qua `0xFFF1` cho các cân tên `Chipsea-BLE`, `QN-Scale`, `Electronic Scale`.
2. **Hiển thị trực tiếp & tính toán 12 chỉ số BIA:**
   - Nhảy số cân theo thời gian thực khi đứng trên cân, rung phản hồi khi chốt số.
   - Đọc điện trở sinh học chân trần ($\Omega$) và tính **BMI, % Mỡ, % Cơ, Khối lượng cơ, % Nước, Mỡ nội tạng, Xương, Calo nền BMR, Protein, Cân nặng không mỡ, Tuổi sinh học, Điểm cơ thể**.
3. **Tab Dò Sóng & Gói Tin BLE (Chẩn đoán thực tế):**
   - Xem trực tiếp danh sách thiết bị Bluetooth, cường độ sóng RSSI, chuỗi mã **Raw Hex**, khóa cố định địa chỉ MAC/UUID của chiếc cân nhà bạn, sao chép log gói tin chỉ với 1 chạm, kèm chế độ tùy chỉnh vị trí Byte ngay trên điện thoại.

---

## Cách xuất file `HealthyBar.ipa` miễn phí qua GitHub Actions

1. Tạo một Repository mới trên GitHub (nên chọn **Public** để dùng máy chủ macOS miễn phí không giới hạn của GitHub Actions).
2. Chạy lệnh đẩy code lên GitHub tại thư mục này:
   ```powershell
   git remote add origin https://github.com/<TEN_TAI_KHOAN>/<TEN_REPO>.git
   git push -u origin main
   ```
3. Mở tab **Actions** trên trang GitHub repo của bạn $\rightarrow$ đợi khoảng **2–3 phút** để workflow **Build Unsigned iOS IPA** chạy xong (hiện dấu tích xanh).
4. Trên iPhone, vào mục **Releases** của repo (tag `latest-ipa`) $\rightarrow$ bấm tải trực tiếp file **`HealthyBar.ipa`** về máy $\rightarrow$ mở trong **ESign / Feather / Scarlet / GBox** để ký chứng chỉ của bạn và cài đặt!
