import SwiftUI

struct PlanSetupView: View {
    @EnvironmentObject var hub: PersonalHubStore
    @EnvironmentObject var ble: ScaleBluetoothManager

    @State private var sectionTab: Int = 0
    @State private var selectedDate: Date = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()

    // Sheets
    @State private var activeSlotForFoodPicker: MealSlotType? = nil
    @State private var showAddWorkoutTaskSheet: Bool = false
    @State private var showCopyRangeSheet: Bool = false

    private var selectedDateKey: String {
        PersonalHubStore.dateKey(selectedDate)
    }

    private var currentPlan: DailyPlanRecord {
        hub.dayPlan(forKey: selectedDateKey)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Chế độ thiết lập", selection: $sectionTab) {
                    Text("Thực đơn").tag(0)
                    Text("Lịch tập").tag(1)
                    Text("Đi chợ").tag(3)
                    Text("Mục tiêu").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                ScrollView {
                    VStack(spacing: 16) {
                        if sectionTab == 0 {
                            dateSelectorCard
                            dietPlannerSection
                        } else if sectionTab == 1 {
                            dateSelectorCard
                            workoutPlannerSection
                        } else if sectionTab == 3 {
                            GroceryAndPortionGuideSection()
                        } else {
                            macroTargetsSection
                        }
                    }
                    .padding(16)
                }
                .refreshable {
                    hub.syncWithServer()
                }
            }
            .background(Color(red: 0.03, green: 0.06, blue: 0.09).ignoresSafeArea())
            .navigationTitle("Lịch Theo Ngày")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showCopyRangeSheet = true
                    } label: {
                        Label("Sao chép dải ngày", systemImage: "doc.on.doc")
                            .font(.caption.weight(.semibold))
                    }
                }
            }
            .sheet(item: $activeSlotForFoodPicker) { slotType in
                FoodLibraryPickerSheet(targetDate: selectedDate, slotType: slotType)
                    .environmentObject(hub)
            }
            .sheet(isPresented: $showAddWorkoutTaskSheet) {
                AddWorkoutTaskSheet(targetDate: selectedDate)
                    .environmentObject(hub)
            }
            .sheet(isPresented: $showCopyRangeSheet) {
                CopyDayRangeSheet(sourceDate: selectedDate)
                    .environmentObject(hub)
            }
        }
    }

    // MARK: - Exact Date Calendar Strip + Picker
    private var dateSelectorCard: some View {
        let stripDates: [Date] = (-1...10).compactMap { offset in
            Calendar.current.date(byAdding: .day, value: offset, to: Date())
        }
        let todayKey = PersonalHubStore.dateKey(Date())
        let tmrKey = PersonalHubStore.dateKey(hub.tomorrowDate)

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                DatePicker("Chọn ngày cụ thể:", selection: $selectedDate, displayedComponents: .date)
                    .font(.caption.weight(.bold))
                    .foregroundColor(.white)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(stripDates, id: \.timeIntervalSince1970) { d in
                        let key = PersonalHubStore.dateKey(d)
                        let isSelected = (key == selectedDateKey)
                        let wd = Weekday.from(date: d)
                        let dayNum = Calendar.current.component(.day, from: d)
                        let tag: String? = (key == todayKey) ? "Hôm nay" : ((key == tmrKey) ? "Ngày mai" : nil)

                        Button {
                            selectedDate = d
                        } label: {
                            VStack(spacing: 2) {
                                Text(tag ?? wd.shortLabel)
                                    .font(.system(size: 10, weight: .bold))
                                Text("\(dayNum)")
                                    .font(.subheadline.weight(.heavy))
                            }
                            .frame(minWidth: 54)
                            .padding(.vertical, 8)
                            .padding(.horizontal, 6)
                            .background(isSelected ? Color.mint : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                            .foregroundColor(isSelected ? .black : .white)
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - 1. Diet Planner For Exact Date
    private var dietPlannerSection: some View {
        let slots = currentPlan.meals
        let dayKcal = slots.reduce(0) { $0 + $1.totalKcal }
        let dayProt = slots.reduce(0.0) { $0 + $1.totalProtein }
        let dayCarb = slots.reduce(0.0) { $0 + $1.totalCarb }
        let dayFat = slots.reduce(0.0) { $0 + $1.totalFat }

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Thực đơn ngày \(selectedDateKey)")
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(.white)
                    Spacer()
                    Text("\(dayKcal) / \(hub.settings.dailyKcal) kcal")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundColor(.mint)
                }
                Text(String(format: "Đạm: %.0fg • Tinh bột: %.0fg • Béo: %.0fg", dayProt, dayCarb, dayFat))
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.72))
            }
            .padding(14)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))

            ForEach(slots) { slot in
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: slot.slotType.icon)
                            .foregroundColor(slot.slotType.isCarryToWork ? .yellow : .mint)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(slot.slotType.displayTitle)
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(.white)
                            Text("\(slot.slotType.workSubtitle) • \(slot.timeString)")
                                .font(.caption2)
                                .foregroundColor(.white.opacity(0.55))
                        }
                        Spacer()
                        Text("\(slot.totalKcal) kcal")
                            .font(.caption.weight(.bold))
                            .foregroundColor(.mint)
                    }

                    if let note = slot.note, !note.isEmpty {
                        Text(note)
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(note.contains("NẤU ĐÔI") ? .yellow : .cyan)
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                    }

                    if slot.items.isEmpty {
                        Text("Chưa có món ăn nào cho bữa này.")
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
                                    hub.removeFoodFromDate(date: selectedDate, slotType: slot.slotType, entryId: item.id)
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

    // MARK: - 2. Workout Planner For Exact Date
    private var workoutPlannerSection: some View {
        let plan = currentPlan

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Lịch tập ngày \(selectedDateKey)")
                        .font(.headline)
                        .foregroundColor(.white)
                    Spacer()
                    Toggle("Ngày nghỉ", isOn: Binding(
                        get: { plan.workout.isRestDay },
                        set: { val in
                            var updated = plan
                            updated.workout.isRestDay = val
                            hub.saveDayPlan(updated)
                        }
                    ))
                    .labelsHidden()
                    Text(plan.workout.isRestDay ? "Nghỉ" : "Có tập")
                        .font(.caption.weight(.bold))
                        .foregroundColor(plan.workout.isRestDay ? .orange : .mint)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Tên buổi tập / Nhóm cơ:")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.65))
                    TextField("Ví dụ: Ngực & Tay sau, Chạy bộ...", text: Binding(
                        get: { plan.workout.focusTitle },
                        set: { val in
                            var updated = plan
                            updated.workout.focusTitle = val
                            hub.saveDayPlan(updated)
                        }
                    ))
                    .textFieldStyle(.roundedBorder)
                }

                if !plan.workout.isRestDay {
                    HStack {
                        Toggle("Bật nhắc tập ngày này", isOn: Binding(
                            get: { plan.workout.remindEnabled },
                            set: { val in
                                var updated = plan
                                updated.workout.remindEnabled = val
                                hub.saveDayPlan(updated)
                            }
                        ))
                        .font(.caption)
                        .foregroundColor(.white)

                        DatePicker("", selection: Binding(
                            get: {
                                var c = DateComponents()
                                c.hour = plan.workout.remindHour
                                c.minute = plan.workout.remindMinute
                                return Calendar.current.date(from: c) ?? Date()
                            },
                            set: { newDate in
                                var updated = plan
                                updated.workout.remindHour = Calendar.current.component(.hour, from: newDate)
                                updated.workout.remindMinute = Calendar.current.component(.minute, from: newDate)
                                hub.saveDayPlan(updated)
                            }
                        ), displayedComponents: .hourAndMinute)
                        .labelsHidden()
                    }
                }
            }
            .padding(14)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))

            if !plan.workout.isRestDay {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Bài tập / Việc cần hoàn thành (\(plan.workout.tasks.count))")
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(.white)

                    ForEach(plan.workout.tasks) { task in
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
                                updated.workout.tasks.removeAll { $0.id == task.id }
                                hub.saveDayPlan(updated)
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
                        Label("Thêm bài tập cho ngày \(selectedDateKey)", systemImage: "plus.circle.fill")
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

    // MARK: - 3. Macro Targets Synced With Server
    private var macroTargetsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Mục tiêu Dinh dưỡng & Cơ thể (Đồng bộ Server)")
                .font(.subheadline.weight(.bold))
                .foregroundColor(.white)

            TextField("Tên giai đoạn (vd: Siết mỡ tháng 12)", text: $hub.settings.phaseTitle)
                .textFieldStyle(.roundedBorder)

            Stepper("Calo mỗi ngày: \(hub.settings.dailyKcal) kcal", value: $hub.settings.dailyKcal, in: 1000...4500, step: 50)
                .foregroundColor(.white)
            Stepper("Đạm (Protein): \(hub.settings.proteinGrams) g", value: $hub.settings.proteinGrams, in: 40...300, step: 5)
                .foregroundColor(.white)
            Stepper("Tinh bột (Carb): \(hub.settings.carbGrams) g", value: $hub.settings.carbGrams, in: 20...500, step: 10)
                .foregroundColor(.white)
            Stepper("Chất béo (Fat): \(hub.settings.fatGrams) g", value: $hub.settings.fatGrams, in: 20...180, step: 5)
                .foregroundColor(.white)
            Stepper("Nước uống mục tiêu: \(hub.settings.waterGoalMl) ml", value: $hub.settings.waterGoalMl, in: 1000...5000, step: 250)
                .foregroundColor(.white)

            Button {
                hub.pushSettingsToServer()
            } label: {
                Label("Lưu Mục Tiêu Lên Server", systemImage: "icloud.and.arrow.up.fill")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color.mint, in: RoundedRectangle(cornerRadius: 12))
                    .foregroundColor(.black)
            }
        }
        .padding(14)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16))
    }
}

struct CopyDayRangeSheet: View {
    @EnvironmentObject var hub: PersonalHubStore
    @Environment(\.dismiss) private var dismiss

    let sourceDate: Date
    @State private var startDate: Date = Date()
    @State private var endDate: Date = Calendar.current.date(byAdding: .day, value: 6, to: Date()) ?? Date()
    @State private var copyMeals: Bool = true
    @State private var copyWorkout: Bool = true
    @State private var skipSunday: Bool = true

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("Sao chép lịch của ngày \(PersonalHubStore.dateKey(sourceDate)) sang:")) {
                    DatePicker("Từ ngày", selection: $startDate, displayedComponents: .date)
                    DatePicker("Đến ngày", selection: $endDate, displayedComponents: .date)
                    Toggle("Sao chép Thực đơn", isOn: $copyMeals)
                    Toggle("Sao chép Lịch tập", isOn: $copyWorkout)
                    Toggle("Bỏ qua Chủ Nhật", isOn: $skipSunday)
                }
            }
            .navigationTitle("Nhân Bản Dải Ngày")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                startDate = sourceDate
                endDate = Calendar.current.date(byAdding: .day, value: 5, to: sourceDate) ?? sourceDate
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Áp dụng") {
                        hub.copyDatePlanToRange(
                            sourceDate: sourceDate,
                            startDate: startDate,
                            endDate: endDate,
                            copyMeals: copyMeals,
                            copyWorkout: copyWorkout,
                            skipSunday: skipSunday
                        )
                        dismiss()
                    }
                }
            }
        }
    }
}

struct FoodLibraryPickerSheet: View {
    @EnvironmentObject var hub: PersonalHubStore
    @Environment(\.dismiss) private var dismiss

    let targetDate: Date
    let slotType: MealSlotType

    @State private var searchText: String = ""
    @State private var selectedCategory: FoodCategory? = nil
    @State private var selectedFoodForPortion: FoodItem? = nil
    @State private var showCreateCustomFood: Bool = false

    private var filteredFoods: [FoodItem] {
        hub.foods.filter { item in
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
                            categoryChip(title: cat.displayName, cat: cat)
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
                            Label("Tạo món ăn mới (lưu thẳng lên Server)", systemImage: "plus.square.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.mint)
                        }
                    }

                    Section(header: Text("Chọn món đưa vào \(slotType.displayTitle) (\(filteredFoods.count) món)")) {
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
                    hub.addFoodToDate(date: targetDate, slotType: slotType, food: food, amount: chosenAmount)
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
                            Text(cat.displayName).tag(cat)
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

struct AddWorkoutTaskSheet: View {
    @EnvironmentObject var hub: PersonalHubStore
    @Environment(\.dismiss) private var dismiss

    let targetDate: Date
    @State private var title: String = ""
    @State private var detail: String = "4 hiệp × 10 lần"

    var body: some View {
        let dateKey = PersonalHubStore.dateKey(targetDate)
        NavigationStack {
            Form {
                Section(header: Text("Thêm mục vào ngày \(dateKey)")) {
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
                        var plan = hub.dayPlan(forKey: dateKey)
                        plan.workout.tasks.append(WorkoutTaskItem(title: clean, detail: detail))
                        hub.saveDayPlan(plan)
                        dismiss()
                    }
                }
            }
        }
    }
}
