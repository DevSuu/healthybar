import SwiftUI

struct GroceryCheckItem: Identifiable {
    let id: String
    let title: String
    let subtitle: String
}

struct GroceryGroupData: Identifiable {
    let id: String
    let heading: String
    let items: [GroceryCheckItem]
}

struct GroceryAndPortionGuideSection: View {
    @AppStorage("healthybar.grocery_checked_ids") private var checkedRaw: String = ""

    private var checkedSet: Set<String> {
        Set(checkedRaw.split(separator: ",").map(String.init))
    }

    private func toggle(_ id: String) {
        var s = checkedSet
        if s.contains(id) {
            s.remove(id)
        } else {
            s.insert(id)
        }
        checkedRaw = s.sorted().joined(separator: ",")
    }

    private let groups: [GroceryGroupData] = [
        GroceryGroupData(
            id: "meat",
            heading: "🥩 Thịt & Trứng (~400k – 465k)",
            items: [
                GroceryCheckItem(id: "g1", title: "Ức gà phi lê: 1,4 kg (~110–125k)", subtitle: "Nhờ chia sẵn 3 túi: 400g xay chả, 600g thái miếng xào sả ớt (3 bữa), 360g thái lát áp chảo (2 bữa)"),
                GroceryCheckItem(id: "g2", title: "Thịt đùi gà lọc xương bỏ da: 600g (~55–70k)", subtitle: "Hoặc 900g–1kg đùi góc tư tự lọc (nướng nồi chiên 3 bữa)"),
                GroceryCheckItem(id: "g3", title: "Thịt heo thăn / nạc vai: 400g (~55–65k)", subtitle: "Chia 360g thái lát áp chảo (2 bữa) + 40g băm nấu canh bí đỏ"),
                GroceryCheckItem(id: "g4", title: "Thịt bò thăn: 350g (~95–110k)", subtitle: "Dùng 2 bữa xào đậu cô ve (Tối T6 & Trưa T7)"),
                GroceryCheckItem(id: "g5", title: "Trứng gà: 30 quả (~85–95k)", subtitle: "Dùng 27 quả trong tuần, dư 3 quả dự phòng")
            ]
        ),
        GroceryGroupData(
            id: "dairy",
            heading: "🥛 Đậu phụ & Sữa (~120k – 138k)",
            items: [
                GroceryCheckItem(id: "g6", title: "Đậu phụ trắng: 6 bìa vừa (~24–30k)", subtitle: "Hoặc 3 hộp đậu vỉ 300g siêu thị để ngăn mát cả tuần"),
                GroceryCheckItem(id: "g7", title: "Sữa chua không đường: 12 hộp (~75–80k)", subtitle: "Dùng 10 hộp, dư 2 hộp dự phòng"),
                GroceryCheckItem(id: "g8", title: "Sữa đậu nành không đường 200ml: 4–6 hộp (~20–28k)", subtitle: "Dùng 4 hộp cho bữa sáng & phụ chiều")
            ]
        ),
        GroceryGroupData(
            id: "carb",
            heading: "🌾 Tinh bột (~117k – 140k)",
            items: [
                GroceryCheckItem(id: "g9", title: "Gạo lứt (đỏ / tím than): 1 kg (~32–38k)", subtitle: "Dùng nối sang tuần sau; có thể trộn 50/50 gạo trắng"),
                GroceryCheckItem(id: "g10", title: "Bánh mì gạo lứt gối cắt lát: 1 túi (~35–45k)", subtitle: "Dùng 4 lát/tuần (Sáng T4 & CN), phần dư bọc kín cất ngăn đông"),
                GroceryCheckItem(id: "g11", title: "Khoai lang: 1 kg / 3–4 củ vừa (~20–25k)", subtitle: "Đủ cho 5 bữa sáng và tối"),
                GroceryCheckItem(id: "g12", title: "Yến mạch cán dẹt: 1 túi 500g (~50k/túi)", subtitle: "Dùng 180g/tuần cho 3 bữa sáng ngâm qua đêm")
            ]
        ),
        GroceryGroupData(
            id: "veg",
            heading: "🥦 Rau củ, Trái cây & Gia vị (~135k – 175k)",
            items: [
                GroceryCheckItem(id: "g13", title: "Đậu cô ve: 1,4 – 1,5 kg (~35–42k)", subtitle: "Luộc và xào thịt bò"),
                GroceryCheckItem(id: "g14", title: "Dưa chuột: 7–8 quả (~1,2 kg) + Cà chua bi 300g", subtitle: "Ăn tươi mang hộp đi làm cực gọn"),
                GroceryCheckItem(id: "g15", title: "Bí đỏ (hoặc bí đao): 1 miếng ~400g", subtitle: "Luộc & nấu canh thịt băm"),
                GroceryCheckItem(id: "g16", title: "50g nấm hương khô + 1 mớ ngải cứu + 1 nải chuối 8–10 quả", subtitle: "Làm chả ức gà, trứng ngải cứu & bữa phụ"),
                GroceryCheckItem(id: "g17", title: "Gia vị: Sả, ớt, tỏi, hành, gừng, mắm, tiêu, tương ớt, dầu ô liu xịt", subtitle: "Lưu ý: Cắt hoàn toàn đường!")
            ]
        )
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Portion Conversion Card
            VStack(alignment: .leading, spacing: 10) {
                Text("🥣 Bảng quy đổi bằng bát, thìa & mắt thường")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(.mint)

                portionRow("Cơm gạo lứt chín (160–180g)", "3/4 bát đầy (lộ 1,5–2cm thành bát). Cắm 1 cốc gạo khô (~150g) đủ 2 bữa Tối + Trưa mai.")
                portionRow("Cơm trắng chín (150–160g)", "3/4 bát hơi vơi (có thể nấu trộn 50% gạo lứt + 50% gạo trắng).")
                portionRow("Bánh mì gạo lứt (2 lát)", "Cất ngăn đông, sáng bỏ nồi chiên 2–3 phút nóng giòn.")
                portionRow("Khoai lang chín (160–180g)", "2/3 củ vừa (bằng nắm tay người lớn) hoặc 1 củ nhỏ.")
                portionRow("Yến mạch cán dẹt (55–60g)", "5 – 6 thìa canh inox đầy hoặc 1/2 bát ăn cơm.")
                portionRow("Đậu phụ trắng (110–130g)", "1 bìa vừa ngoài chợ hoặc 1/2 hộp vỉ 300g siêu thị.")
                portionRow("Rau chín (150–200g)", "1 bát con đầy (rau ít calo có thể ăn thêm thoải mái).")
                portionRow("Rau tươi (100–150g)", "1 quả dưa chuột vừa hoặc 6 – 8 quả cà chua bi.")
            }
            .padding(14)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))

            // Weekly Grocery Checklist
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("🛒 Danh sách đi chợ 1 tuần")
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(.white)
                    Text("Ước tính ~750.000 – 910.000đ/tuần (Chỉ cân thịt lúc mua)")
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.65))
                }
                Spacer()
                Button("Làm mới") {
                    checkedRaw = ""
                }
                .font(.caption.weight(.bold))
                .foregroundColor(.cyan)
            }

            ForEach(groups) { grp in
                VStack(alignment: .leading, spacing: 8) {
                    Text(grp.heading)
                        .font(.caption.weight(.bold))
                        .foregroundColor(.yellow)

                    ForEach(grp.items) { item in
                        let done = checkedSet.contains(item.id)
                        Button {
                            toggle(item.id)
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: done ? "checkmark.square.fill" : "square")
                                    .foregroundColor(done ? .mint : .white.opacity(0.5))
                                    .padding(.top, 2)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .font(.caption.weight(.semibold))
                                        .strikethrough(done, color: .white.opacity(0.5))
                                        .foregroundColor(done ? .white.opacity(0.5) : .white)
                                    Text(item.subtitle)
                                        .font(.caption2)
                                        .foregroundColor(.white.opacity(0.58))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer()
                            }
                            .padding(9)
                            .background(Color.black.opacity(0.26), in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
                .padding(14)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16))
            }
        }
    }

    private func portionRow(_ left: String, _ right: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("• \(left)")
                .font(.caption.weight(.bold))
                .foregroundColor(.white)
            Text(right)
                .font(.caption2)
                .foregroundColor(.white.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
