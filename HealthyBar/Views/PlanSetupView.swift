import SwiftUI

struct PlanSetupView: View {
    @EnvironmentObject var hub: PersonalHubStore
    @EnvironmentObject var ble: ScaleBluetoothManager

    @State private var sectionTab: Int = 0
    @State private var selectedWeekday: Weekday = Weekday.from(date: Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date())

    // Sheets
    @State private var activeSlotForFoodPicker: MealSlotType? = nil
    @State private var editingSlotTime: DayMealSlot? = nil
    @State private var showAddWorkoutTaskSheet: Bool = false
    @State private var copiedWeekToast: Bool = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Chế độ thiết lập", selection: $sectionTab) {
                    Text("Thực đơn").tag(0)
                    Text("Lịch tập").tag(1)
                    Text("Mục tiêu").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                ScrollView {
                    VStack(spacing: 16) {
                        if sectionTab == 0 {
                            dietPlannerSection
                        } else if sectionTab == 1 {
                            workoutPlannerSection
                        } else {
                            macroTargetsSection
                        }
                    }
                    .padding(16)
                }
            }
            .background(Color(red: 0.03, green: 0.06, blue: 0.09).ignoresSafeArea())
            .navigationTitle("Thiết Lập Kế Hoạch")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $activeSlotForFoodPicker) { slotType in
                FoodLibraryPickerSheet(weekday: selectedWeekday, slotType: slotType)
                    .environmentObject(hub)
            }
            .sheet(item: $editingSlotTime) { slot in
                MealSlotTimeSheet(weekday: selectedWeekday, slot: slot)
                    .environmentObject(hub)
            }
            .sheet(isPresented: $showAddWorkoutTaskSheet) {
                AddWorkoutTaskSheet(weekday: selectedWeekday)
                    .environmentObject(hub)
            }
            .overlay(alignment: .bottom) {
                if copiedWeekToast {
                    Text("Đã sao chép thực đơn sang Thứ 2 – Thứ 7!")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.bottom, 16)
                }
            }
        }
    }

    // MARK: - Weekday Strip
    private var weekdayPickerBar: some View {
        let tmr = Weekday.from(date: hub.tomorrowDate)
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Weekday.orderedWeek) { day in
                    let isSelected = (day == selectedWeekday)
                    Button {
                        selectedWeekday = day
                    } label: {
                        VStack(spacing: 2) {
                            Text(day.shortLabel)
                                .font(.subheadline.weight(.bold))
                            if day == tmr {
                                Text("Ngày mai")
                                    .font(.system(size: 9, weight: .bold))
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(isSelected ? Color.mint : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                        .foregroundColor(isSelected ? .black : .white)
                    }
                }
            }
        }
    }

    // MARK: - 1. Diet Planner Section
    private var dietPlannerSection: some View {
        let slots = hub.mealSlots(for: selectedWeekday)
        let dayKcal = slots.reduce(0) { $0 + $1.totalKcal }
        let dayProt = slots.reduce(0.0) { $0 + $1.totalProtein }
        let dayCarb = slots.reduce(0.0) { $0 + $1.totalCarb }
        let dayFat = slots.reduce(0.0) { $0 + $1.totalFat }

        return VStack(alignment: .leading, spacing: 14) {
            weekdayPickerBar

            // Day Total Banner
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Thực đơn \(selectedWeekday.fullLabel)")
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(.white)
                    Spacer()
                    Text("\(dayKcal) / \(hub.targets.dailyKcal) kcal")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundColor(.mint)
                }

                Text(String(format: "Đạm: %.0fg • Tinh bột: %.0fg • Béo: %.0fg", dayProt, dayCarb, dayFat))
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.72))

                Button {
                    hub.copyDayDietToWorkweek(from: selectedWeekday)
                    withAnimation { copiedWeekToast = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                        withAnimation { copiedWeekToast = false }
                    }
                } label: {
                    Label("Áp dụng thực đơn ngày này cho cả tuần đi làm (T2–T7)", systemImage: "doc.on.doc.fill")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.cyan.opacity(0.18), in: Capsule())
                        .foregroundColor(.cyan)
                }
            }
            .padding(14)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))

            // Slots
            ForEach(slots) { slot in
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: slot.slotType.icon)
                            .foregroundColor(slot.slotType.isCarryToWork ? .yellow : .mint)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(slot.slotType.rawValue)
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(.white)
                            Text(slot.slotType.workSubtitle)
                                .font(.caption2)
                                .foregroundColor(.white.opacity(0.55))
                        }
                        Spacer()
                        Button {
                            editingSlotTime = slot
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: slot.notifyEnabled ? "bell.fill" : "bell.slash")
                                Text(slot.timeString)
                            }
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.1), in: Capsule())
                            .foregroundColor(slot.notifyEnabled ? .mint : .white.opacity(0.5))
                        }
                    }

                    if slot.items.isEmpty {
                        Text("Chưa có món ăn nào trong bữa này.")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.5))
                    } else {
                        ForEach(slot.items) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(item.formattedAmount) \(item.foodName)")
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(.white)
                                    Text(String(format: "%d kcal • %.1fg Đạm • %.1fg Carb • %.1fg Béo", item.totalKcal, item.totalProtein, item.totalCarb, item.totalFat))
                                        .font(.caption2)
                                        .foregroundColor(.white.opacity(0.6))
                                }
                                Spacer()
                                Button {
                                    hub.removeFoodFromSlot(weekday: selectedWeekday, slotType: slot.slotType, entryId: item.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.caption)
                                        .foregroundColor(.red.opacity(0.85))
                                        .padding(6)
                                }
                            }
                            .padding(9)
                            .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 10))
                        }
                    }

                    Button {
                        activeSlotForFoodPicker = slot.slotType
                    } label: {
                        Label("Thêm món từ Kho thực phẩm", systemImage: "plus.circle.fill")
                            .font(.caption.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(Color.mint.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))
                            .foregroundColor(.mint)
                    }
                }
                .padding(14)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16))
            }
        }
    }

    // MARK: - 2. Workout Planner Section
    private var workoutPlannerSection: some View {
        let plan = hub.workoutPlan(for: selectedWeekday)

        return VStack(alignment: .leading, spacing: 14) {
            weekdayPickerBar

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Lịch tập \(selectedWeekday.fullLabel)")
                        .font(.headline)
                        .foregroundColor(.white)
                    Spacer()
                    Toggle("Ngày nghỉ", isOn: Binding(
                        get: { plan.isRestDay },
                        set: { val in
                            var updated = plan
                            updated.isRestDay = val
                            hub.updateWorkoutPlan(updated)
                        }
                    ))
                    .labelsHidden()
                    Text(plan.isRestDay ? "Nghỉ" : "Có tập")
                        .font(.caption.weight(.bold))
                        .foregroundColor(plan.isRestDay ? .orange : .mint)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Tên buổi tập / Nhóm cơ:")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.65))
                    TextField("Ví dụ: Ngực & Tay sau, Chạy bộ...", text: Binding(
                        get: { plan.focusTitle },
                        set: { val in
                            var updated = plan
                            updated.focusTitle = val
                            hub.updateWorkoutPlan(updated)
                        }
                    ))
                    .textFieldStyle(.roundedBorder)
                }

                if !plan.isRestDay {
                    HStack {
                        Toggle("Bật thông báo nhắc đi tập", isOn: Binding(
                            get: { plan.remindEnabled },
                            set: { val in
                                var updated = plan
                                updated.remindEnabled = val
                                hub.updateWorkoutPlan(updated)
                            }
                        ))
                        .font(.caption)
                        .foregroundColor(.white)

                        DatePicker("", selection: Binding(
                            get: {
                                var c = DateComponents()
                                c.hour = plan.remindHour
                                c.minute = plan.remindMinute
                                return Calendar.current.date(from: c) ?? Date()
                            },
                            set: { newDate in
                                var updated = plan
                                updated.remindHour = Calendar.current.component(.hour, from: newDate)
                                updated.remindMinute = Calendar.current.component(.minute, from: newDate)
                                hub.updateWorkoutPlan(updated)
                            }
                        ), displayedComponents: .hourAndMinute)
                        .labelsHidden()
                    }
                }
            }
            .padding(14)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))

            if !plan.isRestDay {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Danh sách bài tập / Việc cần hoàn thành (\(plan.tasks.count))")
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(.white)
                        Spacer()
                    }

                    ForEach(plan.tasks) { task in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(task.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(.white)
                                if !task.detail.isEmpty {
                                    Text(task.detail)
                                        .font(.caption)
                                        .foregroundColor(.white.opacity(0.6))
                                }
                            }
                            Spacer()
                            Button {
                                var updated = plan
                                updated.tasks.removeAll { $0.id == task.id }
                                hub.updateWorkoutPlan(updated)
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundColor(.red.opacity(0.85))
                                    .padding(6)
                            }
                        }
                        .padding(10)
                        .background(Color.black.opacity(0.26), in: RoundedRectangle(cornerRadius: 12))
                    }

                    Button {
                        showAddWorkoutTaskSheet = true
                    } label: {
                        Label("Thêm bài tập / đầu mục mới", systemImage: "plus.circle.fill")
                            .font(.caption.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.mint.opacity(0.2), in: RoundedRectangle(cornerRadius: 12))
                            .foregroundColor(.mint)
                    }
                }
                .padding(14)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16))
            }
        }
    }

    // MARK: - 3. Flexible Macro & Calorie Targets Section
    private var macroTargetsSection: some View {
        let latestWeight = ble.savedReadings.first?.weightKg ?? 66.0
        let bmr = OkOkBodyCompositionCalculator.compute(weightKg: latestWeight, impedanceOhm: nil, profile: ble.userProfile).bmrKcal
        let estimatedTdee = Int((Double(bmr) * 1.45).rounded())

        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Gợi ý nhanh từ chỉ số cơ thể của bạn")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(.white)
                Text("BMR ước tính: \(bmr) kcal • TDEE đi làm & tập nhẹ: ~\(estimatedTdee) kcal/ngày")
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.7))

                HStack(spacing: 8) {
                    presetButton("Siết mỡ", kcal: max(1300, estimatedTdee - 400), p: Int(latestWeight * 2.1), c: 160, f: 50)
                    presetButton("Giữ cân", kcal: estimatedTdee, p: Int(latestWeight * 1.8), c: 220, f: 60)
                    presetButton("Tăng cơ", kcal: estimatedTdee + 280, p: Int(latestWeight * 2.0), c: 270, f: 65)
                }
            }
            .padding(14)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))

            VStack(alignment: .leading, spacing: 14) {
                Text("Tự chỉnh mục tiêu theo giai đoạn")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(.white)

                TextField("Tên giai đoạn (vd: Siết mỡ tháng 12)", text: $hub.targets.phaseTitle)
                    .textFieldStyle(.roundedBorder)

                Stepper("Calo mỗi ngày: \(hub.targets.dailyKcal) kcal", value: $hub.targets.dailyKcal, in: 1000...4500, step: 50)
                    .foregroundColor(.white)
                Stepper("Đạm (Protein): \(hub.targets.proteinGrams) g", value: $hub.targets.proteinGrams, in: 40...300, step: 5)
                    .foregroundColor(.white)
                Stepper("Tinh bột (Carb): \(hub.targets.carbGrams) g", value: $hub.targets.carbGrams, in: 20...500, step: 10)
                    .foregroundColor(.white)
                Stepper("Chất béo (Fat): \(hub.targets.fatGrams) g", value: $hub.targets.fatGrams, in: 20...180, step: 5)
                    .foregroundColor(.white)
                Stepper("Nước uống mục tiêu: \(hub.targets.waterGoalMl) ml", value: $hub.targets.waterGoalMl, in: 1000...5000, step: 250)
                    .foregroundColor(.white)
            }
            .padding(14)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private func presetButton(_ title: String, kcal: Int, p: Int, c: Int, f: Int) -> some View {
        Button {
            hub.targets.phaseTitle = title
            hub.targets.dailyKcal = kcal
            hub.targets.proteinGrams = p
            hub.targets.carbGrams = c
            hub.targets.fatGrams = f
        } label: {
            VStack(spacing: 2) {
                Text(title)
                    .font(.caption.weight(.bold))
                Text("\(kcal) kcal")
                    .font(.caption2)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(Color.mint.opacity(0.2), in: RoundedRectangle(cornerRadius: 10))
            .foregroundColor(.mint)
        }
    }
}

// MARK: - Food Library Picker Sheet + Custom Food Creator
struct FoodLibraryPickerSheet: View {
    @EnvironmentObject var hub: PersonalHubStore
    @Environment(\.dismiss) private var dismiss

    let weekday: Weekday
    let slotType: MealSlotType

    @State private var searchText: String = ""
    @State private var selectedCategory: FoodCategory? = nil
    @State private var selectedFoodForPortion: FoodItem? = nil
    @State private var showCreateCustomFood: Bool = false

    private var filteredFoods: [FoodItem] {
        hub.allFoods.filter { item in
            let matchesCat = (selectedCategory == nil || item.category == selectedCategory)
            let matchesSearch = searchText.trimmingCharacters(in: .whitespaces).isEmpty
                || item.name.localizedCaseInsensitiveContains(searchText)
            return matchesCat && matchesSearch
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        categoryChip(title: "Tất cả", cat: nil)
                        ForEach(FoodCategory.allCases) { cat in
                            categoryChip(title: cat.rawValue, cat: cat)
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.top, 6)

                List {
                    Section {
                        Button {
                            showCreateCustomFood = true
                        } label: {
                            Label("Tự tạo món ăn riêng vào kho của tôi", systemImage: "plus.square.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.mint)
                        }
                    }

                    Section(header: Text("Chọn món đưa vào \(slotType.rawValue) (\(filteredFoods.count) món)")) {
                        ForEach(filteredFoods) { food in
                            Button {
                                selectedFoodForPortion = food
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(food.name)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundColor(.primary)
                                        Text(String(format: "Mỗi %.0f %@: %d kcal • %.1fg Đạm • %.1fg Carb • %.1fg Béo", food.baseAmount, food.unit, food.kcal, food.protein, food.carb, food.fat))
                                            .font(.caption2)
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "plus.circle.fill")
                                        .foregroundColor(.mint)
                                }
                            }
                        }
                    }
                }
                .searchable(text: $searchText, prompt: "Tìm ức gà, cơm, trứng, khoai, phở...")
            }
            .navigationTitle("Kho Thực Phẩm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .sheet(item: $selectedFoodForPortion) { food in
                PortionConfirmSheet(food: food) { chosenAmount in
                    hub.addFoodToSlot(weekday: weekday, slotType: slotType, food: food, amount: chosenAmount)
                    dismiss()
                }
            }
            .sheet(isPresented: $showCreateCustomFood) {
                CreateCustomFoodSheet()
                    .environmentObject(hub)
            }
        }
    }

    private func categoryChip(title: String, cat: FoodCategory?) -> some View {
        let active = (selectedCategory == cat)
        return Button {
            selectedCategory = cat
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(active ? Color.mint : Color.secondary.opacity(0.18), in: Capsule())
                .foregroundColor(active ? .black : .primary)
        }
    }
}

struct PortionConfirmSheet: View {
    let food: FoodItem
    let onAdd: (Double) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var amount: Double = 100

    var body: some View {
        let ratio = food.baseAmount > 0 ? (amount / food.baseAmount) : 1.0
        let kcal = Int((Double(food.kcal) * ratio).rounded())
        let prot = food.protein * ratio
        let carb = food.carb * ratio
        let fat = food.fat * ratio
        let step: Double = (food.unit == "g" || food.unit == "ml") ? 25.0 : 0.5

        NavigationStack {
            Form {
                Section(header: Text(food.name)) {
                    HStack {
                        Text("Khối lượng / Khẩu phần")
                        Spacer()
                        Text(amount.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(amount)) \(food.unit)" : String(format: "%.1f %@", amount, food.unit))
                            .font(.headline)
                            .foregroundColor(.mint)
                    }

                    Stepper("Điều chỉnh định lượng", value: $amount, in: step...(step * 30), step: step)

                    if food.unit == "g" {
                        HStack(spacing: 8) {
                            ForEach([100, 150, 200, 250], id: \.self) { preset in
                                Button("\(preset)g") { amount = Double(preset) }
                                    .buttonStyle(.bordered)
                            }
                        }
                    }
                }

                Section(header: Text("Dinh dưỡng tính theo định lượng trên")) {
                    LabeledContent("Năng lượng", value: "\(kcal) kcal")
                    LabeledContent("Đạm (Protein)", value: String(format: "%.1f g", prot))
                    LabeledContent("Tinh bột (Carb)", value: String(format: "%.1f g", carb))
                    LabeledContent("Chất béo (Fat)", value: String(format: "%.1f g", fat))
                }
            }
            .navigationTitle("Chọn Định Lượng")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { amount = food.baseAmount }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Thêm vào bữa") {
                        onAdd(amount)
                        dismiss()
                    }
                }
            }
        }
    }
}

struct CreateCustomFoodSheet: View {
    @EnvironmentObject var hub: PersonalHubStore
    @Environment(\.dismiss) private var dismiss

    @State private var name: String = ""
    @State private var category: FoodCategory = .protein
    @State private var baseAmount: Double = 100
    @State private var unit: String = "g"
    @State private var kcal: Int = 150
    @State private var protein: Double = 20
    @State private var carb: Double = 10
    @State private var fat: Double = 5

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("Thông tin món ăn mới")) {
                    TextField("Tên món (vd: Ức gà sốt tiêu đen)", text: $name)
                    Picker("Nhóm thực phẩm", selection: $category) {
                        ForEach(FoodCategory.allCases) { cat in
                            Text(cat.rawValue).tag(cat)
                        }
                    }
                    Picker("Đơn vị tính", selection: $unit) {
                        Text("Gram (g)").tag("g")
                        Text("Mililit (ml)").tag("ml")
                        Text("Phần / Hộp").tag("phần")
                        Text("Quả / Cái").tag("quả")
                        Text("Muỗng").tag("muỗng")
                    }
                    Stepper("Định lượng gốc: \(Int(baseAmount)) \(unit)", value: $baseAmount, in: 1...500, step: unit == "g" || unit == "ml" ? 50 : 1)
                }

                Section(header: Text("Dinh dưỡng trên mỗi \(Int(baseAmount)) \(unit)")) {
                    Stepper("Calo: \(kcal) kcal", value: $kcal, in: 0...1500, step: 10)
                    Stepper(String(format: "Đạm: %.0f g", protein), value: $protein, in: 0...150, step: 1)
                    Stepper(String(format: "Tinh bột: %.0f g", carb), value: $carb, in: 0...200, step: 2)
                    Stepper(String(format: "Chất béo: %.0f g", fat), value: $fat, in: 0...100, step: 1)
                }
            }
            .navigationTitle("Tạo Món Ăn Riêng")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu món") {
                        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        hub.addCustomFood(FoodItem(
                            name: trimmed,
                            category: category,
                            baseAmount: baseAmount,
                            unit: unit,
                            kcal: kcal,
                            protein: protein,
                            carb: carb,
                            fat: fat,
                            isCustom: true
                        ))
                        dismiss()
                    }
                }
            }
        }
    }
}

struct MealSlotTimeSheet: View {
    @EnvironmentObject var hub: PersonalHubStore
    @Environment(\.dismiss) private var dismiss

    let weekday: Weekday
    let slot: DayMealSlot

    @State private var pickedTime: Date = Date()
    @State private var notifyEnabled: Bool = true

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("Giờ ăn & Thông báo nhắc • \(slot.slotType.rawValue)")) {
                    DatePicker("Khung giờ", selection: $pickedTime, displayedComponents: .hourAndMinute)
                    Toggle("Bắn thông báo nhắc đến giờ ăn", isOn: $notifyEnabled)
                }
            }
            .navigationTitle(slot.slotType.rawValue)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                notifyEnabled = slot.notifyEnabled
                var c = DateComponents()
                c.hour = slot.hour
                c.minute = slot.minute
                pickedTime = Calendar.current.date(from: c) ?? Date()
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        let h = Calendar.current.component(.hour, from: pickedTime)
                        let m = Calendar.current.component(.minute, from: pickedTime)
                        hub.updateSlotTime(weekday: weekday, slotType: slot.slotType, hour: h, minute: m, notify: notifyEnabled)
                        dismiss()
                    }
                }
            }
        }
    }
}

struct AddWorkoutTaskSheet: View {
    @EnvironmentObject var hub: PersonalHubStore
    @Environment(\.dismiss) private var dismiss

    let weekday: Weekday
    @State private var title: String = ""
    @State private var detail: String = "4 hiệp × 10 lần"

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("Thêm mục vào \(weekday.fullLabel)")) {
                    TextField("Tên bài tập / việc cần làm", text: $title)
                    TextField("Chi tiết (vd: 4 hiệp × 12 lần • 40kg)", text: $detail)
                }
            }
            .navigationTitle("Thêm Bài Tập")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Thêm") {
                        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !clean.isEmpty else { return }
                        var plan = hub.workoutPlan(for: weekday)
                        plan.tasks.append(WorkoutTaskItem(title: clean, detail: detail))
                        hub.updateWorkoutPlan(plan)
                        dismiss()
                    }
                }
            }
        }
    }
}
