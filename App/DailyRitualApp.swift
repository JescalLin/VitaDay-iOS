import SwiftUI
import UIKit

@main struct DailyRitualApp: App {
    @StateObject private var store = Store()
    @UIApplicationDelegateAdaptor(RitualAppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            Group {
                if store.ready {
                    VitaSportRoot(delegate: delegate)
                } else {
                    NavigationStack {
                        VStack(spacing: 20) {
                            Image(systemName: "leaf.circle.fill").font(.system(size: 64)).foregroundStyle(Color.ritualGreen)
                            Text("VitaDay").font(.largeTitle.bold())
                            Text("正在準備本機資料").foregroundStyle(.secondary)
                            Button("重新讀取") { store.activate() }.buttonStyle(.borderedProminent)
                            NavigationLink("從自動備份還原") { AutomaticBackupsView() }
                        }.padding()
                    }
                }
            }
            .environmentObject(store)
            .tint(.ritualGreen)
            .task(id: scenePhase) {
                if scenePhase == .active { store.activate() }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                if scenePhase == .active { store.load() }
            }
            .onOpenURL { url in
                if let destination = RitualDestination(url: url) { delegate.destination = destination }
            }
            .alert("VitaDay", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
                Button("確定", role: .cancel) {}
            } message: { Text(store.error ?? "") }
        }
    }
}
