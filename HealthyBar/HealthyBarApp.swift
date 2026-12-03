import SwiftUI
import UIKit

@main
struct HealthyBarApp: App {
    @StateObject private var bleManager = ScaleBluetoothManager()

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environmentObject(bleManager)
                .preferredColorScheme(.dark)
                .onAppear {
                    UIApplication.shared.isIdleTimerDisabled = true
                }
        }
    }
}

struct MainTabView: View {
    @EnvironmentObject var bleManager: ScaleBluetoothManager

    var body: some View {
        TabView {
            MeasureView()
                .tabItem {
                    Label("Đo Cân", systemImage: "scalemass.fill")
                }

            BleScannerView()
                .tabItem {
                    Label("Dò Sóng Cân", systemImage: "antenna.radiowaves.left.and.right")
                }

            HistoryProfileView()
                .tabItem {
                    Label("Hồ Sơ & Lịch Sử", systemImage: "list.clipboard.fill")
                }
        }
        .tint(Color(red: 0.16, green: 0.84, blue: 0.68))
    }
}
