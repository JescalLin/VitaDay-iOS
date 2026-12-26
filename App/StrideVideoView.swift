import SwiftUI
import UniformTypeIdentifiers

struct VitaSportRoot: View {
    let delegate: RitualAppDelegate
    @EnvironmentObject var store: Store
    @StateObject private var bridge = MobileBridge()
    @Environment(\.scenePhase) var scenePhase
    var body: some View {
        MobileScreen(bridge: bridge)
            .background(Color.black.ignoresSafeArea())
            .preferredColorScheme(.dark)
            .onAppear {
                bridge.store = store
                bridge.snapshot = { [weak store = self.store] in
                    guard let store else { return [:] }
                    return store.plan.mobileSnapshot(connected: store.corosConnected)
                }
            }
            .onChange(of:scenePhase) { _, value in if value == .active { bridge.reload() } }
            .onReceive(store.$corosSyncing) { busy in
                if !busy { DispatchQueue.main.async { bridge.reload() } }
            }
            .onReceive(delegate.$destination) { item in if let item { bridge.open(item) } }
            .sheet(isPresented: Binding(get:{ bridge.panel != nil },set:{ if !$0 { bridge.panel = nil } }), onDismiss:{ bridge.reload() }) {
                NavigationStack {
                    contents.toolbar {
                        ToolbarItem(placement:.cancellationAction) { Button("完成") { bridge.panel = nil } }
                    }
                }.environmentObject(store)
            }
            .fileExporter(isPresented:$bridge.exporting,document:ExportFile(data:bridge.exportData),contentType:.json,defaultFilename:"VitaDay-Courses") { _ in }
            .fileImporter(isPresented:$bridge.importing,allowedContentTypes:[.data]) { bridge.imported($0) }
    }
    @ViewBuilder private var contents: some View {
        switch bridge.panel {
        case "coros": COROSTrainingView()
        case "presets": DrinkPresetsView()
        case "drinkReminder": ReminderSettingsView(center: store.reminders)
        case "drinkSync":
            Form {
#if VITADAY_HEALTHKIT
                HealthWaterSection(sync: store.healthWater)
#else
                Section { HealthWaterShortcutLink() }
#endif
            }.navigationTitle("水份同步")
        case "boost": ChallengeView()
        case "supp": TodayView()
        case "race": RaceListView()
        case "body": BodyMeasurementsView()
        case "history": HistoryView()
        case "mileage": MileageGoalView()
        default: SettingsView()
        }
    }
}
