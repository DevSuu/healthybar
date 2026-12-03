import SwiftUI
import UIKit

@main
struct HealthyBarApp: App {
    @StateObject private var bleManager = ScaleBluetoothManager()
    @StateObject private var hubStore = PersonalHubStore()
    @StateObject private var notifScheduler = NotificationScheduler.shared
    @StateObject private var audioManager = AlarmAudioManager.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environmentObject(bleManager)
                .environmentObject(hubStore)
                .environmentObject(notifScheduler)
                .environmentObject(audioManager)
                .preferredColorScheme(.dark)
                .onAppear {
                    UIApplication.shared.isIdleTimerDisabled = true
                    notifScheduler.requestPermissionIfNeeded()
                    hubStore.attachAndStartAutoSync(ble: bleManager)
                }
                .onChange(of: scenePhase) { newPhase in
                    if newPhase == .active {
                        hubStore.syncWithServer(silent: true)
                    }
                }
        }
    }
}

struct MainTabView: View {
    @EnvironmentObject var notif: NotificationScheduler

    var body: some View {
        ZStack {
            TabView {
                HomeDashboardView()
                    .tabItem {
                        Label("Trang Chính", systemImage: "chart.line.uptrend.xyaxis")
                    }

                PlanSetupView()
                    .tabItem {
                        Label("Lịch Ngày", systemImage: "calendar")
                    }

                AlarmsAndSettingsView()
                    .tabItem {
                        Label("Báo Thức & Cài Đặt", systemImage: "alarm.fill")
                    }
            }
            .tint(Color(red: 0.16, green: 0.84, blue: 0.68))

            if let alarmTitle = notif.ringingAlarmLabel {
                RingingAlarmFullOverlay(title: alarmTitle)
                    .transition(.opacity)
                    .zIndex(99)
            }
        }
    }
}

struct RingingAlarmFullOverlay: View {
    let title: String
    @EnvironmentObject var notif: NotificationScheduler

    var body: some View {
        ZStack {
            Color.black.opacity(0.92).ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()
                Image(systemName: "alarm.waves.left.and.right.fill")
                    .font(.system(size: 72))
                    .foregroundColor(.mint)

                Text(Date().formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 60, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(.white)

                Text(title)
                    .font(.title3.weight(.semibold))
                    .foregroundColor(.white.opacity(0.88))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)

                Spacer()

                Button {
                    notif.snoozeRingingAlarm5Minutes()
                } label: {
                    Text("Báo lại sau 5 phút")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Color.white.opacity(0.16), in: Capsule())
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 32)

                Button {
                    notif.dismissRingingAlarm()
                } label: {
                    Text("Tắt Báo Thức")
                        .font(.title3.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                        .background(Color.mint, in: Capsule())
                        .foregroundColor(.black)
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 48)
            }
        }
    }
}
