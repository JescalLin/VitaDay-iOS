import SwiftUI
import UIKit

@main struct DailyRitualApp: App {
    @StateObject private var session = VitaSession()
    @StateObject private var store = Store()
    @UIApplicationDelegateAdaptor(RitualAppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            Group {
                if session.name.isEmpty {
                    VitaLoginView()
                } else if !session.owner {
                    NavigationStack { StrideVideoView() }.id(session.name)
                } else if store.ready {
                    MainView(delegate: delegate)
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
            .environmentObject(session)
            .onChange(of: session.name) { _, _ in
                if session.owner { store.activate() }
                else { delegate.destination = nil; store.error = nil }
            }
            .tint(.ritualGreen)
            .task(id: scenePhase) {
                if session.owner && scenePhase == .active { store.activate() }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                if session.owner && scenePhase == .active { store.load() }
            }
            .onOpenURL { url in
                if let destination = RitualDestination(url: url) { delegate.destination = destination }
            }
            .alert("VitaDay", isPresented: Binding(get: { session.owner && store.error != nil }, set: { if !$0 { store.error = nil } })) {
                Button("確定", role: .cancel) {}
            } message: { Text(store.error ?? "") }
        }
    }
}
