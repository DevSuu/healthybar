import SwiftUI
import Charts

struct DailyChartPoint: Identifiable {
    var id: String { dayKey }
    let dayKey: String
    let date: Date
    let dayOfMonth: Int
    let weightKg: Double
    let bmi: Double
}

struct HomeDashboardView: View {
    @EnvironmentObject var ble: ScaleBluetoothManager
    @EnvironmentObject var hub: PersonalHubStore

    @State private var displayedMonthDate: Date = Date()
    @State private var chartModeBMI: Bool = false
    @State private var showScaleMeasureSheet: Bool = false
    @State private var showManualWeightSheet: Bool = false
    @State private var showServerLoginSheet: Bool = false

    private var currentWeight: Double? {
        if ble.liveWeightKg > 0 && ble.isWeightLocked { return ble.liveWeightKg }
        return ble.savedReadings.first?.weightKg
    }

    private var currentBMI: Double? {
        guard let w = currentWeight else { return nil }
        let hm = max(1.0, hub.settings.heightCm / 100.0)
        return ((w / (hm * hm)) * 10.0).rounded() / 10.0
    }

    private var bmiCategoryText: (String, Color) {
        guard let bmi = currentBMI else { return ("Chưa đo", .gray) }
        if bmi < 18.5 { return ("Thiếu cân", .blue) }
        if bmi < 23.0 { return ("Chuẩn đẹp", .mint) }
        if bmi < 25.0 { return ("Hơi cao", .yellow) }
        return ("Thừa cân", .orange)
    }

    private var monthlyPoints: [DailyChartPoint] {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month], from: displayedMonthDate)
        let hm = max(1.0, hub.settings.heightCm / 100.0)

        var latestByDay: [Int: ScaleReading] = [:]
        for r in ble.savedReadings {
            let rc = cal.dateComponents([.year, .month, .day], from: r.timestamp)
            guard rc.year == comps.year, rc.month == comps.month, let d = rc.day else { continue }
            if let existing = latestByDay[d] {
                if r.timestamp > existing.timestamp { latestByDay[d] = r }
            } else {
                latestByDay[d] = r
            }
        }

        return latestByDay.keys.sorted().compactMap { day -> DailyChartPoint? in
            guard let r = latestByDay[day] else { return nil }
            let dayStart = cal.startOfDay(for: r.timestamp)
            let bmi = ((r.weightKg / (hm * hm)) * 10.0).rounded() / 10.0
            return DailyChartPoint(
                dayKey: "\(comps.year ?? 2026)-\(comps.month ?? 1)-\(day)",
                date: dayStart,
                dayOfMonth: day,
                weightKg: r.weightKg,
                bmi: bmi
            )
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    topHeaderBar
                    monthlyWeightAndBmiCard
                    tomorrowWorkMealPrepCard
                    officeWaterCard
                    todayWorkoutChecklistCard
                    todayDietChecklistCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .refreshable {
                hub.syncWithServer()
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
            .navigationBarHidden(true)
            .sheet(isPresented: $showScaleMeasureSheet) {
                MeasureView()
                    .environmentObject(ble)
                    .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showManualWeightSheet) {
                ManualWeightEntrySheet()
                    .environmentObject(ble)
            }
            .sheet(isPresented: $showServerLoginSheet) {
                ServerAccountLoginSheet()
                    .environmentObject(hub)
            }
        }
    }

    // MARK: - 1. Top Header + Server Sync Pill
    private var topHeaderBar: some View {
        let today = Date()
        let weekday = Weekday.from(date: today)
        let dateFmt: String = {
            let f = DateFormatter()
            f.dateFormat = "dd/MM/yyyy"
            return f.string(from: today)
        }()

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(weekday.fullLabel), \(dateFmt)")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.mint)
                    Text("Tổng Quan Của Tôi")
                        .font(.title2.weight(.bold))
                        .foregroundColor(.white)
                }

                Spacer()

                Button {
                    showManualWeightSheet = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundColor(.white.opacity(0.85))
                        .padding(8)
                        .background(Color.white.opacity(0.08), in: Circle())
                }

                Button {
                    showScaleMeasureSheet = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "scalemass.fill")
                        Text("Cân BLE")
                    }
                    .font(.caption.weight(.bold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color(red: 0.25, green: 0.92, blue: 0.74), in: Capsule())
                }
            }

            Button {
                if hub.isAuthenticated {
                    hub.syncWithServer()
                } else {
                    showServerLoginSheet = true
                }
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(hub.isServerOnline ? Color.mint : Color.orange)
                        .frame(width: 7, height: 7)
                    Text(hub.syncStatusText)
                        .font(.caption2.weight(.medium))
                        .foregroundColor(.white.opacity(0.82))
                    Spacer()
                    Image(systemName: hub.isAuthenticated ? "arrow.triangle.2.circlepath" : "person.badge.key.fill")
                        .font(.caption2)
                        .foregroundColor(.mint)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color.white.opacity(0.06), in: Capsule())
            }
        }
    }

    // MARK: - 2. Monthly Weight & BMI Chart Card
    private var monthlyWeightAndBmiCard: some View {
        let points = monthlyPoints
        let monthTitle: String = {
            let f = DateFormatter()
            f.dateFormat = "MM / yyyy"
            return "Tháng \(f.string(from: displayedMonthDate))"
        }()

        let monthDelta: Double? = {
            guard points.count >= 2, let first = points.first, let last = points.last else { return nil }
            return ((last.weightKg - first.weightKg) * 100.0).rounded() / 100.0
        }()

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("CÂN NẶNG & BMI HIỆN TẠI")
                        .font(.system(size: 10, weight: .heavy))
                        .tracking(0.8)
                        .foregroundColor(.white.opacity(0.55))

                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(currentWeight.map { String(format: "%.2f", $0) } ?? "--.--")
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(.white)
                        Text("kg")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.white.opacity(0.65))

                        if let bmi = currentBMI {
                            Text(String(format: "BMI %.1f • %@", bmi, bmiCategoryText.0))
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(bmiCategoryText.1.opacity(0.2), in: Capsule())
                                .foregroundColor(bmiCategoryText.1)
                        }
                    }

                    HStack(spacing: 12) {
                        Text(String(format: "Mục tiêu: %.1f kg", hub.settings.targetWeightKg))
                            .font(.caption2)
                            .foregroundColor(.cyan)

                        if let delta = monthDelta {
                            let sign = delta > 0 ? "+" : ""
                            Text(String(format: "Trong tháng: %@%.2f kg", sign, delta))
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(delta <= 0 ? .mint : .orange)
                        }
                    }
                }

                Spacer()

                Picker("", selection: $chartModeBMI) {
                    Text("Kg").tag(false)
                    Text("BMI").tag(true)
                }
                .pickerStyle(.segmented)
                .frame(width: 96)
            }

            HStack {
                Button {
                    if let prev = Calendar.current.date(byAdding: .month, value: -1, to: displayedMonthDate) {
                        displayedMonthDate = prev
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.caption.weight(.bold))
                        .padding(7)
                        .background(Color.white.opacity(0.08), in: Circle())
                }

                Spacer()
                Text("Biểu đồ ngày • \(monthTitle)")
                    .font(.caption.weight(.bold))
                    .foregroundColor(.white.opacity(0.9))
                Spacer()

                Button {
                    if let next = Calendar.current.date(byAdding: .month, value: 1, to: displayedMonthDate) {
                        displayedMonthDate = next
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .padding(7)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
            }

            if points.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "chart.xyaxis.line")
                        .font(.title2)
                        .foregroundColor(.mint.opacity(0.75))
                    Text("Chưa có số cân nào trong \(monthTitle.lowercased())")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.white.opacity(0.8))
                    HStack(spacing: 10) {
                        Button {
                            showScaleMeasureSheet = true
                        } label: {
                            Label("Bước lên cân BLE", systemImage: "scalemass")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(Color.mint.opacity(0.22), in: Capsule())
                                .foregroundColor(.mint)
                        }
                        Button {
                            showManualWeightSheet = true
                        } label: {
                            Label("Nhập số cân tay", systemImage: "pencil")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(Color.white.opacity(0.1), in: Capsule())
                                .foregroundColor(.white)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 165)
                .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 14))
            } else {
                monthlyChartBody(points: points)
            }
        }
        .padding(16)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.mint.opacity(0.25), lineWidth: 1)
        )
    }

    private func monthlyChartBody(points: [DailyChartPoint]) -> some View {
        let hm = max(1.0, hub.settings.heightCm / 100.0)
        let targetVal = chartModeBMI
            ? ((hub.settings.targetWeightKg / (hm * hm)) * 10.0).rounded() / 10.0
            : hub.settings.targetWeightKg

        let values = points.map { chartModeBMI ? $0.bmi : $0.weightKg } + [targetVal]
        let minY = (values.min() ?? 50.0) - 1.5
        let maxY = (values.max() ?? 80.0) + 1.5

        return VStack(alignment: .leading, spacing: 8) {
            Chart {
                RuleMark(y: .value("Mục tiêu", targetVal))
                    .foregroundStyle(Color.cyan.opacity(0.65))
                    .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [5, 4]))

                ForEach(points) { pt in
                    let yVal = chartModeBMI ? pt.bmi : pt.weightKg
                    AreaMark(
                        x: .value("Ngày", pt.dayOfMonth),
                        yStart: .value("Đáy", minY),
                        yEnd: .value("Chỉ số", yVal)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.mint.opacity(0.35), Color.mint.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                    LineMark(
                        x: .value("Ngày", pt.dayOfMonth),
                        y: .value("Chỉ số", yVal)
                    )
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .foregroundStyle(Color.mint)

                    PointMark(
                        x: .value("Ngày", pt.dayOfMonth),
                        y: .value("Chỉ số", yVal)
                    )
                    .symbolSize(36)
                    .foregroundStyle(Color.white)
                }
            }
            .chartYScale(domain: minY...maxY)
            .chartXScale(domain: 1...31)
            .chartXAxis {
                AxisMarks(values: [1, 5, 10, 15, 20, 25, 30]) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(Color.white.opacity(0.08))
                    AxisValueLabel()
                        .foregroundStyle(Color.white.opacity(0.6))
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(Color.white.opacity(0.08))
                    AxisValueLabel()
                        .foregroundStyle(Color.white.opacity(0.65))
                }
            }
            .frame(height: 175)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(points.reversed()) { pt in
                        Text(String(format: "Ng %02d: %.2fkg (BMI %.1f)", pt.dayOfMonth, pt.weightKg, pt.bmi))
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.07), in: Capsule())
                            .foregroundColor(.white.opacity(0.85))
                    }
                }
            }
        }
    }

    // MARK: - 3. Tomorrow Work Meal-Prep Card (Exact Date Synced With Web Admin)
    private var tomorrowWorkMealPrepCard: some View {
        let tmrDate = hub.tomorrowDate
        let tmrWeekday = Weekday.from(date: tmrDate)
        let tmrLabel: String = {
            let f = DateFormatter()
            f.dateFormat = "dd/MM"
            return "\(tmrWeekday.fullLabel) \(f.string(from: tmrDate))"
        }()
        let carrySlots = hub.tomorrowCarrySlots()
        let totalPrepKcal = carrySlots.reduce(0) { $0 + $1.totalKcal }
        let totalPrepProtein = carrySlots.reduce(0.0) { $0 + $1.totalProtein }
        let aggregated = hub.tomorrowPrepAggregatedIngredients()
        let prepDone = hub.tomorrowPlan.prepDone
        let tonightDinnerNote = hub.todayPlan.meals.first(where: { $0.slotType == .dinner })?.note ?? ""

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Image(systemName: "briefcase.fill")
                            .font(.caption)
                            .foregroundColor(.yellow)
                        Text("CHUẨN BỊ ĐI LÀM NGÀY MAI (\(tmrLabel.uppercased()))")
                            .font(.system(size: 11, weight: .heavy))
                            .foregroundColor(.yellow)
                    }
                    Text("Khung 7:30 sáng – 18:00 chiều • \(totalPrepKcal) kcal • \(Int(totalPrepProtein))g Đạm")
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.68))
                }
                Spacer()
            }

            if tonightDinnerNote.contains("NẤU ĐÔI") {
                Text(tonightDinnerNote)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.yellow)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.yellow.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
            }

            if totalPrepKcal == 0 && hub.daysByDate["2026-12-07"] != nil {
                Text("📅 Lộ trình siết đón Tết bắt đầu từ Thứ 2 (07/12). Cuối tuần này bạn mở mục 'Lịch Ngày → Đi chợ' để sắm đủ đồ tuần đầu nhé!")
                    .font(.caption)
                    .foregroundColor(.cyan)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.cyan.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            }

            ForEach(carrySlots) { slot in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Image(systemName: slot.slotType.icon)
                            .font(.caption)
                            .foregroundColor(.mint)
                        Text("\(slot.slotType.displayTitle) (\(slot.timeString))")
                            .font(.caption.weight(.bold))
                            .foregroundColor(.white)
                        Spacer()
                        Text("\(slot.totalKcal) kcal")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(.white.opacity(0.65))
                    }

                    if let note = slot.note, !note.isEmpty {
                        Text(note)
                            .font(.caption2)
                            .foregroundColor(.cyan)
                    }

                    if slot.items.isEmpty {
                        Text("Chưa có món cho \(tmrLabel) — hãy đặt trên Website quản trị hoặc tab Lịch Ngày")
                            .font(.caption2)
                            .foregroundColor(.white.opacity(0.45))
                    } else {
                        Text(slot.items.map { "• \($0.formattedAmount) \($0.foodName)" }.joined(separator: "\n"))
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.88))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.black.opacity(0.26), in: RoundedRectangle(cornerRadius: 12))
            }

            if !aggregated.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Tổng nguyên liệu cần sơ chế tối nay:")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(.cyan)
                    Text(aggregated.joined(separator: "  •  "))
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.82))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.cyan.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
            }

            Button {
                hub.toggleTomorrowPrepDone()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: prepDone ? "checkmark.square.fill" : "square")
                        .font(.title3)
                        .foregroundColor(prepDone ? .mint : .white.opacity(0.7))
                    Text(prepDone ? "Đã chuẩn bị xong hộp ăn ngày mai (7:30 xách đi!)" : "Tick khi đã chuẩn bị xong đồ ăn Sáng & Trưa mai")
                        .font(.caption.weight(.bold))
                        .foregroundColor(prepDone ? .mint : .white)
                    Spacer()
                }
                .padding(12)
                .background(prepDone ? Color.mint.opacity(0.18) : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(16)
        .background(
            LinearGradient(
                colors: [Color(red: 0.14, green: 0.16, blue: 0.10), Color.white.opacity(0.05)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(prepDone ? Color.mint.opacity(0.5) : Color.yellow.opacity(0.3), lineWidth: 1)
        )
    }

    // MARK: - 4. Office Water Quick Bar
    private var officeWaterCard: some View {
        let current = hub.todayPlan.waterMl
        let goal = max(500, hub.settings.waterGoalMl)
        let ratio = min(1.0, Double(current) / Double(goal))

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Nước uống hôm nay", systemImage: "drop.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(.cyan)
                Spacer()
                Text("\(current) / \(goal) ml")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundColor(.white)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.1))
                    Capsule()
                        .fill(LinearGradient(colors: [.cyan, .mint], startPoint: .leading, endPoint: .trailing))
                        .frame(width: geo.size.width * ratio)
                }
            }
            .frame(height: 8)

            HStack(spacing: 10) {
                Button { hub.adjustTodayWater(by: -250) } label: {
                    Text("-250 ml")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.08), in: Capsule())
                        .foregroundColor(.white.opacity(0.75))
                }

                Button { hub.adjustTodayWater(by: 250) } label: {
                    Label("+250 ml (1 cốc)", systemImage: "plus")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Color.cyan.opacity(0.24), in: Capsule())
                        .foregroundColor(.cyan)
                }

                Button { hub.adjustTodayWater(by: 500) } label: {
                    Text("+500 ml")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.mint.opacity(0.18), in: Capsule())
                        .foregroundColor(.mint)
                }
                Spacer()
            }
        }
        .padding(14)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18))
    }

    // MARK: - 5. Today's Workout Checklist Card (Exact Date Synced)
    private var todayWorkoutChecklistCard: some View {
        let workout = hub.todayPlan.workout
        let doneCount = workout.tasks.filter { $0.done }.count

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Lịch tập hôm nay (\(PersonalHubStore.dateKey()))", systemImage: "dumbbell.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(.white)
                Spacer()
                if !workout.isRestDay && !workout.tasks.isEmpty {
                    Text("\(doneCount)/\(workout.tasks.count) hoàn thành")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(doneCount == workout.tasks.count ? Color.mint.opacity(0.25) : Color.white.opacity(0.1), in: Capsule())
                        .foregroundColor(doneCount == workout.tasks.count ? .mint : .white.opacity(0.8))
                }
            }

            if workout.isRestDay {
                HStack(spacing: 10) {
                    Image(systemName: "bed.double.fill")
                        .foregroundColor(.mint)
                    Text("\(workout.focusTitle.isEmpty ? "Ngày nghỉ" : workout.focusTitle) — Hôm nay lịch nghỉ phục hồi cơ.")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.8))
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.mint.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
            } else {
                if !workout.focusTitle.isEmpty {
                    Text("Chủ đề: \(workout.focusTitle) • Giờ nhắc: \(workout.timeString)")
                        .font(.caption)
                        .foregroundColor(.mint)
                }

                if workout.tasks.isEmpty {
                    Text("Chưa có bài tập nào cho ngày hôm nay — đặt lịch trên Website quản trị hoặc tab Lịch Ngày.")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.6))
                } else {
                    ForEach(workout.tasks) { task in
                        Button {
                            hub.toggleWorkoutTask(taskId: task.id)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: task.done ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundColor(task.done ? .mint : .white.opacity(0.45))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(task.title)
                                        .font(.subheadline.weight(.semibold))
                                        .strikethrough(task.done, color: .white.opacity(0.6))
                                        .foregroundColor(task.done ? .white.opacity(0.55) : .white)
                                    if !task.detail.isEmpty {
                                        Text(task.detail)
                                            .font(.caption2)
                                            .foregroundColor(.white.opacity(0.55))
                                    }
                                }
                                Spacer()
                            }
                            .padding(10)
                            .background(Color.black.opacity(0.24), in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18))
    }

    // MARK: - 6. Today's Diet Checklist Card (Exact Date Synced)
    private var todayDietChecklistCard: some View {
        let consumed = hub.todayConsumedMacros()
        let slots = hub.todayPlan.meals

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Thực đơn hôm nay (\(hub.settings.phaseTitle))", systemImage: "fork.knife.circle.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(.white)
                Spacer()
                Text("\(consumed.kcal) / \(hub.settings.dailyKcal) kcal")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundColor(.mint)
            }

            HStack(spacing: 8) {
                macroMiniPill(name: "Đạm", val: Int(consumed.protein), goal: hub.settings.proteinGrams, color: .mint)
                macroMiniPill(name: "Carb", val: Int(consumed.carb), goal: hub.settings.carbGrams, color: .cyan)
                macroMiniPill(name: "Béo", val: Int(consumed.fat), goal: hub.settings.fatGrams, color: .orange)
            }

            ForEach(slots) { slot in
                let slotDone = hub.isEntireSlotDone(slot)
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Button {
                            hub.toggleEntireSlot(slotType: slot.slotType)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: slotDone ? "checkmark.square.fill" : "square")
                                    .foregroundColor(slotDone ? .mint : .white.opacity(0.6))
                                Text("\(slot.slotType.displayTitle) • \(slot.timeString)")
                                    .font(.caption.weight(.bold))
                                    .foregroundColor(.white)
                            }
                        }
                        Spacer()
                        Text("\(slot.totalKcal) kcal")
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(.white.opacity(0.65))
                    }

                    if let note = slot.note, !note.isEmpty {
                        Text(note)
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(note.contains("NẤU ĐÔI") ? .yellow : .cyan)
                    }

                    if slot.items.isEmpty {
                        Text("Chưa có món ăn")
                            .font(.caption2)
                            .foregroundColor(.white.opacity(0.4))
                    } else {
                        ForEach(slot.items) { entry in
                            Button {
                                hub.toggleMealItemDone(entryId: entry.id)
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: entry.done ? "checkmark.circle.fill" : "circle")
                                        .font(.caption)
                                        .foregroundColor(entry.done ? .mint : .white.opacity(0.4))
                                    Text("\(entry.formattedAmount) \(entry.foodName)")
                                        .font(.caption)
                                        .strikethrough(entry.done, color: .white.opacity(0.5))
                                        .foregroundColor(entry.done ? .white.opacity(0.5) : .white.opacity(0.88))
                                    Spacer()
                                    Text("\(entry.totalKcal) kcal")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundColor(.white.opacity(0.45))
                                }
                            }
                        }
                    }
                }
                .padding(11)
                .background(Color.black.opacity(0.24), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(16)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18))
    }

    private func macroMiniPill(name: String, val: Int, goal: Int, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(name)
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.65))
                Spacer()
                Text("\(val)/\(goal)g")
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .foregroundColor(.white)
            }
            GeometryReader { geo in
                let r = min(1.0, Double(val) / Double(max(1, goal)))
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.1))
                    Capsule().fill(color).frame(width: geo.size.width * r)
                }
            }
            .frame(height: 5)
        }
        .padding(8)
        .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct ManualWeightEntrySheet: View {
    @EnvironmentObject var ble: ScaleBluetoothManager
    @Environment(\.dismiss) private var dismiss

    @State private var weightValue: Double = 65.0
    @State private var selectedDate: Date = Date()

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("Nhập cân nặng thủ công (Đồng bộ lên Server)")) {
                    DatePicker("Ngày đo", selection: $selectedDate, displayedComponents: [.date, .hourAndMinute])

                    HStack {
                        Text("Số cân nặng")
                        Spacer()
                        Text(String(format: "%.2f kg", weightValue))
                            .font(.title3.weight(.bold).monospacedDigit())
                            .foregroundColor(.mint)
                    }
                    Slider(value: $weightValue, in: 35.0...140.0, step: 0.05)

                    HStack(spacing: 12) {
                        Button("-0.1 kg") { weightValue = max(30, weightValue - 0.1) }
                            .buttonStyle(.bordered)
                        Button("+0.1 kg") { weightValue = min(200, weightValue + 0.1) }
                            .buttonStyle(.bordered)
                    }
                }
            }
            .navigationTitle("Ghi Cân Nặng")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if let last = ble.savedReadings.first?.weightKg {
                    weightValue = last
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        ble.addManualReading(weightKg: weightValue, date: selectedDate)
                        dismiss()
                    }
                }
            }
        }
    }
}
