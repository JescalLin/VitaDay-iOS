import SwiftUI
import UIKit
import UserNotifications

@MainActor
final class ReminderCenter: ObservableObject {
    @Published private(set) var status: UNAuthorizationStatus?
    @Published private(set) var showsAlerts = false
    @Published private(set) var scheduleError: String?
    @Published private(set) var actionMessage: String?

    private let iconRevision = "VitaSport-23"
    private let center = UNUserNotificationCenter.current()
    private var latest: [ReminderRequest] = []
    private var pending: [ReminderRequest]?
    private var syncing = false

    var canSchedule: Bool {
        guard let status else { return false }
        return [.authorized, .provisional, .ephemeral].contains(status)
    }

    func requestAccess() async {
        actionMessage = nil
        do {
            _ = try await center.requestAuthorization(options: [.alert, .sound])
        } catch {
            await refreshSettings()
            actionMessage = failureMessage(error, action: "要求通知權限")
        }
        sync(latest)
    }

    func sendTest() async {
        actionMessage = nil
        await refreshSettings()
        guard canSchedule else { return }
        let content = notificationContent(title: "VitaDay 測試通知", body: "這是本機提醒測試。", destination: .today)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        do {
            try await center.add(UNNotificationRequest(identifier: "dailyritual.notification-test", content: content, trigger: trigger))
            actionMessage = "測試通知已排程，約 5 秒後送出。"
        } catch {
            await refreshSettings()
            actionMessage = failureMessage(error, action: "排程測試通知")
        }
    }

    func sync(_ requests: [ReminderRequest]) {
        latest = requests
        pending = requests
        guard !syncing else { return }
        syncing = true
        Task {
            while let requests = pending {
                pending = nil
                do {
                    try await apply(requests)
                    scheduleError = nil
                } catch {
                    await refreshSettings()
                    scheduleError = failureMessage(error, action: "排程提醒")
                }
            }
            syncing = false
        }
    }

    private func refreshSettings() async {
        let settings = await center.notificationSettings()
        if status != settings.authorizationStatus { actionMessage = nil }
        status = settings.authorizationStatus
        showsAlerts = settings.authorizationStatus != .provisional && settings.alertSetting == .enabled
    }

    private func failureMessage(_ error: Error, action: String) -> String {
        if status == .denied || (error as? UNError)?.code == .notificationsNotAllowed {
            return "iOS 未允許 VitaDay 發送通知。請到系統通知設定開啟「允許通知」後再試。"
        }
        return "無法\(action)：\(error.localizedDescription)"
    }

    private func apply(_ requests: [ReminderRequest]) async throws {
        await refreshSettings()
        let desired = canSchedule ? requests : []
        let installed = await center.pendingNotificationRequests()
        let ids = Set(desired.map(\.identifier))
        let obsolete = installed.map(\.identifier).filter {
            $0.hasPrefix(ReminderRequest.prefix) && !ids.contains($0)
        }
        if !obsolete.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: obsolete)
        }
        for reminder in desired {
            let existing = installed.first { $0.identifier == reminder.identifier }
            let trigger = existing?.trigger as? UNCalendarNotificationTrigger
            if let trigger, trigger.repeats,
               trigger.dateComponents.hour == reminder.hour,
               trigger.dateComponents.minute == reminder.minute,
               trigger.dateComponents.weekday == reminder.weekday,
               existing?.content.userInfo["iconRevision"] as? String == iconRevision,
               existing?.content.title == reminder.title,
               existing?.content.body == reminder.message,
               existing?.content.userInfo["destination"] as? String == reminder.destination.rawValue {
                continue
            }
            let components = DateComponents(hour: reminder.hour, minute: reminder.minute, weekday: reminder.weekday)
            let content = notificationContent(title: reminder.title, body: reminder.message, destination: reminder.destination)
            try await center.add(UNNotificationRequest(
                identifier: reminder.identifier,
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            ))
        }
    }

    private func notificationContent(title: String, body: String, destination: RitualDestination) -> UNNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = ["destination": destination.rawValue, "iconRevision": iconRevision]
        return content
    }
}

@MainActor
final class RitualAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate, ObservableObject {
    @Published var destination: RitualDestination?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let raw = response.notification.request.content.userInfo["destination"] as? String,
              let route = RitualDestination(rawValue: raw) else { return }
        await MainActor.run { destination = route }
    }
}
