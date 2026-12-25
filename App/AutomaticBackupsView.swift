import SwiftUI
import UniformTypeIdentifiers

struct AutomaticBackupsView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.scenePhase) private var scenePhase
    @State private var snapshots: [PlanBackups.Snapshot] = []
    @State private var loadError: String?
    @State private var pendingRestore: Plan?
    @State private var confirmingRestore = false
    @State private var exportDocument = ExportFile()
    @State private var exportFilename = "VitaDay"
    @State private var exporting = false

    var body: some View {
        List {
            Section {
                if let loadError {
                    Text(loadError).foregroundStyle(.secondary)
                } else if snapshots.isEmpty {
                    Text("目前沒有自動備份").foregroundStyle(.secondary)
                }
                ForEach(snapshots) { snapshot in
                    Menu {
                        Button("匯出 JSON", systemImage: "square.and.arrow.up") { export(snapshot) }
                        Button("還原這份備份", systemImage: "arrow.counterclockwise") { prepareRestore(snapshot) }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(snapshot.day.map(Plan.displayDate) ?? "取代前的備份")
                                    .foregroundStyle(.primary)
                                if let modifiedAt = snapshot.modifiedAt {
                                    Text(modifiedAt.formatted(date: snapshot.day == nil ? .abbreviated : .omitted,
                                                              time: .shortened))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Image(systemName: "ellipsis.circle").accessibilityHidden(true)
                        }
                    }
                }
            } footer: {
                Text("最近 \(PlanBackups.dailyLimit) 個有資料更新的日期，每天保留最新一份。也會保留上次取代資料前的備份。備份存在這台裝置，可匯出到「檔案」。")
            }
        }
        .vitaPage()
        .navigationTitle("自動 JSON 備份")
        .task(id: scenePhase) { if scenePhase == .active { reload() } }
        .refreshable { await MainActor.run { reload() } }
        .fileExporter(isPresented: $exporting, document: exportDocument, contentType: .json,
                      defaultFilename: exportFilename) { result in
            if case .failure(let error) = result { store.error = error.localizedDescription }
        }
        .confirmationDialog("還原會取代現有計畫與紀錄", isPresented: $confirmingRestore, titleVisibility: .visible) {
            Button("確認還原", role: .destructive) {
                guard let pendingRestore else { return }
                self.pendingRestore = nil
                if store.replacePlan(with: pendingRestore) { reload() }
            }
            Button("取消", role: .cancel) { pendingRestore = nil }
        }
    }

    private func reload() {
        do {
            snapshots = try store.localRepository().backupSnapshots()
            loadError = nil
        } catch {
            loadError = "無法讀取自動備份：\(error.localizedDescription)"
        }
    }

    private func export(_ snapshot: PlanBackups.Snapshot) {
        do {
            let data = try store.localRepository().backupData(for: snapshot)
            _ = try PlanRepository.decode(data)
            exportDocument = ExportFile(data: data)
            exportFilename = String(snapshot.filename.dropLast(".json".count))
            exporting = true
        } catch {
            store.error = "無法匯出備份：\(error.localizedDescription)"
        }
    }

    private func prepareRestore(_ snapshot: PlanBackups.Snapshot) {
        do {
            let data = try store.localRepository().backupData(for: snapshot)
            pendingRestore = try PlanRepository.decode(data)
            confirmingRestore = true
        } catch {
            store.error = "無法讀取備份：\(error.localizedDescription)"
        }
    }
}
