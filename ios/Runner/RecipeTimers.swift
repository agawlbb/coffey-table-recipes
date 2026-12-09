import Flutter
import UIKit
import UserNotifications
import ActivityKit
import AlarmKit
import SwiftUI
import AVFoundation
import AppIntents
import FirebaseCore
import FirebaseAuth

@MainActor
enum NotificationPreferences {
    static let categories = ["invitations", "timers", "pendingSaves"]
    static func enabled(_ category: String) -> Bool { UserDefaults.standard.object(forKey: "notifications:" + category) as? Bool ?? true }
    static func register(_ messenger: FlutterBinaryMessenger) {
        let channel = FlutterMethodChannel(name: "coffey_table_recipes/notifications", binaryMessenger: messenger)
        channel.setMethodCallHandler { call, result in
            Task { @MainActor in
                do {
                    let args = call.arguments as? [String: Any] ?? [:]
                    switch call.method {
                    case "read": result(Dictionary(uniqueKeysWithValues: categories.map { ($0, enabled($0)) }))
                    case "set":
                        guard let category = args["category"] as? String, categories.contains(category), let enabled = args["enabled"] as? Bool else { throw RecipeTimers.failure("Invalid notification preference.") }
                        if category == "timers" { try await RecipeTimers.serializedSync { try await RecipeTimers.setTimerNotifications(enabled) } }
                        else { UserDefaults.standard.set(enabled, forKey: "notifications:" + category) }
                        if !enabled {
                            let center = UNUserNotificationCenter.current()
                            let delivered = await center.deliveredNotifications()
                            let ids = delivered.filter { notification in
                                let info = notification.request.content.userInfo
                                return (category == "invitations" && info["kind"] as? String == "cooking_invitation") || (category == "pendingSaves" && info["pendingSave"] as? Bool == true)
                            }.map { $0.request.identifier }
                            center.removeDeliveredNotifications(withIdentifiers: ids)
                            if category == "pendingSaves" {
                                for key in UserDefaults.standard.dictionaryRepresentation().keys where key.hasPrefix("pendingSaveReminders:") {
                                    let saved = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
                                    center.removePendingNotificationRequests(withIdentifiers: Array(saved.values))
                                    UserDefaults.standard.removeObject(forKey: key)
                                }
                            }
                        }
                        result(nil)
                    case "openSettings":
                        let value: String
                        if #available(iOS 16.0, *) { value = UIApplication.openNotificationSettingsURLString }
                        else { value = UIApplication.openSettingsURLString }
                        guard let url = URL(string: value), await UIApplication.shared.open(url) else { throw RecipeTimers.failure("Could not open notification settings.") }
                        result(nil)
                    default: result(FlutterMethodNotImplemented)
                    }
                } catch { result(FlutterError(code: "notifications", message: error.localizedDescription, details: nil)) }
            }
        }
    }
}

@available(iOS 26.0, *)
struct RecipeAlarmMetadata: AlarmMetadata {}

@MainActor
enum RecipeTimers {
    static var previewPlayer: AVAudioPlayer?
    static var previewStop: DispatchWorkItem?
    static var previewObserver: NSObjectProtocol?
    static func stopPreview() {
        previewStop?.cancel(); previewStop = nil
        guard previewPlayer != nil else { return }
        previewPlayer?.stop(); previewPlayer = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    static func previewTone(_ tone: String) throws {
        stopPreview()
        guard ["", "gentle.wav", "bright.wav"].contains(tone),
              let url = Bundle.main.url(forResource: tone.isEmpty ? "default" : String(tone.dropLast(4)), withExtension: "wav") else { throw failure("This sound is unavailable.") }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: .mixWithOthers)
        try session.setActive(true)
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            previewPlayer = player
            guard player.play() else { throw failure("Could not play this sound.") }
            let stop = DispatchWorkItem { Task { @MainActor in
                if previewPlayer === player { stopPreview() }
            } }
            previewStop = stop
            DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: stop)
        } catch { stopPreview(); try? session.setActive(false); throw error }
    }
    static var syncChannel: FlutterMethodChannel?
    static var alarmObserver: Task<Void, Never>?
    static var syncTail: Task<Void, Never>?
    static func serializedSync(_ action: @escaping @MainActor () async throws -> Void) async throws {
        let previous = syncTail
        let operation = Task { @MainActor in
            await previous?.value
            try await action()
        }
        syncTail = Task { _ = try? await operation.value }
        try await operation.value
    }
    static let defaults = UserDefaults.standard
    static var rows: [String: [String: Any]] {
        get { defaults.dictionary(forKey: "recipeTimers") as? [String: [String: Any]] ?? [:] }
        set { defaults.set(newValue, forKey: "recipeTimers") }
    }
    static func register(_ messenger: FlutterBinaryMessenger) {
        NotificationPreferences.register(messenger)
        if let observer = previewObserver { NotificationCenter.default.removeObserver(observer) }
        previewObserver = NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in stopPreview() }
        }
        let channel = FlutterMethodChannel(name: "coffey_table_recipes/timers", binaryMessenger: messenger)
        syncChannel = channel
        alarmObserver?.cancel()
        if #available(iOS 26.0, *) {
            alarmObserver = Task { @MainActor in
                for await _ in AlarmManager.shared.alarmUpdates {
                    if Task.isCancelled { return }
                    // Reuse the same serialized read/action path as notification
                    // buttons. Startup/resume still reconcile missed events.
                    syncChannel?.invokeMethod("changed", arguments: nil)
                }
            }
        }
        channel.setMethodCallHandler { call, result in
            Task { @MainActor in
                do {
                    let args = call.arguments as? [String: Any] ?? [:]
                    switch call.method {
                    case "configureSync":
                        try await serializedSync { try await configureSync(args) }; result(nil)
                    case "resetSyncCache":
                        pendingActions = []
                        defaults.removeObject(forKey: "timerSyncRevisions")
                        for key in UserDefaults.standard.dictionaryRepresentation().keys where key.hasPrefix("pendingSaveReminders:") {
                            let identifiers = UserDefaults.standard.stringArray(forKey: key) ?? []
                            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
                            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: identifiers)
                            UserDefaults.standard.removeObject(forKey: key)
                        }
                        result(nil)
                    case "pendingActions": result(pendingActions)
                    case "acknowledgeAction":
                        try await serializedSync {
                            guard args["account_uid"] as? String == defaults.string(forKey: "timerSyncUid") else { return }
                            if let timers = args["timers"] as? [[String: Any]] {
                                var versions = defaults.dictionary(forKey: "timerSyncRevisions") ?? [:]
                                for timer in timers {
                                    if let id = timer["timer_id"] as? String, let version = timer["revision"] as? NSNumber {
                                        let old = (versions[id] as? NSNumber)?.int64Value ?? 0
                                        if version.int64Value > old { versions[id] = version }
                                    }
                                }
                                defaults.set(versions, forKey: "timerSyncRevisions")
                            }
                            acknowledgeAction(args["account_uid"] as? String ?? "", args["operation_id"] as? String ?? "")
                        }
                        result(nil)
                    case "syncActions": Task { await syncActions() }; result(nil)
                    case "syncRevision":
                        result((defaults.dictionary(forKey: "timerSyncRevisions")?[args["timer_id"] as? String ?? ""] as? NSNumber)?.int64Value ?? 0)
                    case "recordSyncRevision", "forgetSyncRevision":
                        try await serializedSync {
                            if let id = args["timer_id"] as? String {
                                var versions = defaults.dictionary(forKey: "timerSyncRevisions") ?? [:]
                                if call.method == "forgetSyncRevision" { versions.removeValue(forKey: id) }
                                else if let version = args["revision"] as? NSNumber, version.int64Value > ((versions[id] as? NSNumber)?.int64Value ?? 0) { versions[id] = version }
                                defaults.set(versions, forKey: "timerSyncRevisions")
                            }
                        }
                        result(nil)
                    case "applyRemote":
                        try await serializedSync { try await applyRemote(args) }; result(nil)
                    case "requestTimerPermissions":
                        if !NotificationPreferences.enabled("timers") && args["force"] as? Bool != true { result(nil); return }
                        let allowed = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
                        guard allowed else { throw failure("Allow notifications in Settings, then try again.") }
                        if #available(iOS 26.0, *) {
                            guard try await AlarmManager.shared.requestAuthorization() == .authorized else { throw failure("Allow alarms in Settings, then try again.") }
                        }
                        result(nil)
                    case "settings":
                        let mode: String
                        if #available(iOS 26.0, *) { mode = "AlarmKit alarms require permission. Live Activities are optional and can be disabled by the system. Device shutdown and force-stop behavior are not guaranteed." }
                        else { mode = "On iOS before 26, timers use notification sounds, not persistent alarms. Silent mode, Focus and notification settings can suppress sound. Live Activities require iOS 16.2 or later." }
                        result(["tone": defaults.string(forKey: "recipeTimerTone") ?? "", "mode": mode])
                    case "setTone":
                        guard let tone = args["tone"] as? String, ["", "gentle.wav", "bright.wav"].contains(tone) else { throw failure("Choose a timer tone.") }
                        defaults.set(tone, forKey: "recipeTimerTone"); result(nil)
                    case "previewTone":
                        try previewTone(args["tone"] as? String ?? ""); result(nil)
                    case "stopPreview":
                        stopPreview(); result(nil)
                    case "list":
                        let saved = rows
                        result(saved.map { ["key": $0.key, "deadline": $0.value["deadline"] ?? 0, "title": $0.value["title"] ?? "Cooking timer", "extension_seconds": $0.value["extension_seconds"] ?? 0, "extra_offer_seconds": $0.value["extra_offer_seconds"] ?? 0, "cancelled": $0.value["cancelled"] ?? false] })
                    case "timerAction":
                        guard let key = args["key"] as? String, let action = args["action"] as? String else { throw failure("Missing timer action.") }
                        try await serializedSync {
                            if rows[key] == nil, let timer = args["timer"] as? [String: Any], timer["deadline"] is NSNumber {
                                var saved = rows; saved[key] = timer; rows = saved
                            }
                            try await timerAction(key, action)
                        }; result(nil)
                    case "cancel":
                        guard let key = args["key"] as? String else { throw failure("Missing timer.") }
                        try await serializedSync { try await cancel(key) }; result(nil)
                    case "schedule":
                        guard let key = args["key"] as? String, let deadline = args["deadline"] as? NSNumber, let title = args["title"] as? String else { throw failure("Missing timer details.") }
                        try await serializedSync { try await schedule(key, deadline.doubleValue, title, (args["extension_seconds"] as? NSNumber)?.intValue ?? 0) }; result(nil)
                    default: result(FlutterMethodNotImplemented)
                    }
                } catch { result(FlutterError(code: "timer", message: error.localizedDescription, details: nil)) }
            }
        }
    }
    static func failure(_ text: String) -> NSError { NSError(domain: "RecipeTimer", code: 1, userInfo: [NSLocalizedDescriptionKey: text]) }
    static func schedule(_ key: String, _ milliseconds: Double, _ title: String, _ extensionSeconds: Int = 0) async throws {
        let date = Date(timeIntervalSince1970: milliseconds / 1000)
        guard date > Date() else { throw failure("Choose a future timer deadline.") }
        let old = rows[key]
        // Schedule a new ID first: if permission or scheduling fails, the old timer survives.
        let id = UUID()
        let tone = defaults.string(forKey: "recipeTimerTone") ?? ""
        var mode = "notification"
        if !NotificationPreferences.enabled("timers") { mode = "muted" }
        else if #available(iOS 26.0, *) {
            guard try await AlarmManager.shared.requestAuthorization() == .authorized else { throw failure("Allow alarms in Settings to start a cooking timer.") }
            let stop = AlarmButton(text: key.hasPrefix("plan-start:") ? "Cancel" : "Silence", textColor: .white, systemImageName: "stop.circle")
            let presentation = AlarmPresentation(alert: .init(title: LocalizedStringResource(stringLiteral: title), stopButton: stop, secondaryButton: nil, secondaryButtonBehavior: nil))
            let attributes = AlarmAttributes(presentation: presentation, metadata: RecipeAlarmMetadata(), tintColor: Color.green)
            let configuration = AlarmManager.AlarmConfiguration.alarm(schedule: .fixed(date), attributes: attributes, stopIntent: RecipeTimerActionIntent(key: key, alarmID: id.uuidString, action: key.hasPrefix("plan-start:") ? "cancel" : "silence"), sound: .named(tone.isEmpty ? "default.wav" : tone))
            _ = try await AlarmManager.shared.schedule(id: id, configuration: configuration)
            mode = "alarmkit"
        } else {
            let center = UNUserNotificationCenter.current()
            guard try await center.requestAuthorization(options: [.alert, .sound, .badge]) else { throw failure("Allow notifications in Settings to start a cooking timer.") }
            let pending = await center.pendingNotificationRequests()
            guard pending.count < 60 else { throw failure("Too many pending timers. Cancel a timer first.") }
            let content = UNMutableNotificationContent()
            content.title = title; content.body = "Time is up"; content.userInfo = ["recipeTimer": true]
            let actions = [UNNotificationAction(identifier: "timer_silence", title: key.hasPrefix("plan-start:") ? "Cancel" : "Silence", options: [])]
            let category = UNNotificationCategory(identifier: "cooking-timer-\(extensionSeconds)", actions: actions, intentIdentifiers: [], options: [])
            var categories = await center.notificationCategories(); categories.insert(category); center.setNotificationCategories(categories)
            content.categoryIdentifier = category.identifier
            content.sound = UNNotificationSound(named: UNNotificationSoundName(rawValue: tone.isEmpty ? "default.wav" : tone))
            let request = UNNotificationRequest(identifier: id.uuidString, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false))
            try await center.add(request)
        }
        if let old {
            do { try cancelNative(old) }
            catch {
                try? cancelNative(["id": id.uuidString, "mode": mode])
                throw error
            }
        }
        var saved = rows
        saved[key] = ["id": id.uuidString, "deadline": milliseconds, "title": title, "mode": mode, "extension_seconds": extensionSeconds, "native_actions": true]
        rows = saved
        await endActivity(key)
        if #available(iOS 16.2, *), ActivityAuthorizationInfo().areActivitiesEnabled {
            // A missing/disabled Live Activity never cancels the independently scheduled alarm.
            _ = try? Activity<TimerActivityAttributes>.request(attributes: .init(key: key, title: title), content: ActivityContent(state: .init(deadline: date), staleDate: date), pushType: nil)
        }
    }
    static func setTimerNotifications(_ enabled: Bool) async throws {
        let previous = NotificationPreferences.enabled("timers")
        if enabled == previous { return }
        if !enabled {
            // Preserve deadlines and revisions; only cancel native delivery.
            for row in rows.values { try cancelNative(row) }
            var saved = rows
            for key in saved.keys { saved[key]?["mode"] = "muted" }
            rows = saved
            defaults.set(false, forKey: "notifications:timers")
        } else {
            defaults.set(true, forKey: "notifications:timers")
            do {
                for (key, row) in rows where ((row["deadline"] as? NSNumber)?.doubleValue ?? 0) > Date().timeIntervalSince1970 * 1000 {
                    try await schedule(key, (row["deadline"] as! NSNumber).doubleValue, row["title"] as? String ?? "Cooking timer", (row["extension_seconds"] as? NSNumber)?.intValue ?? 0)
                }
            } catch {
                defaults.set(false, forKey: "notifications:timers")
                for row in rows.values { try? cancelNative(row) }
                var saved = rows
                for key in saved.keys { saved[key]?["mode"] = "muted" }
                rows = saved
                throw error
            }
        }
    }
    static func cancelNative(_ row: [String: Any]) throws {
        guard let raw = row["id"] as? String, let id = UUID(uuidString: raw) else { return }
        if #available(iOS 26.0, *), row["mode"] as? String == "alarmkit" { if try AlarmManager.shared.alarms.contains(where: { $0.id == id }) { try AlarmManager.shared.cancel(id: id) } }
        else {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [raw])
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [raw])
        }
    }
    static func cancel(_ key: String) async throws {
        if let row = rows[key] { try cancelNative(row) }
        var saved = rows; saved.removeValue(forKey: key); rows = saved
        await endActivity(key)
    }
    static func endActivity(_ key: String) async {
        if #available(iOS 16.2, *) {
            for activity in Activity<TimerActivityAttributes>.activities where activity.attributes.key == key {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}


@MainActor
extension RecipeTimers {
    static func configureSync(_ args: [String: Any]) async throws {
        let uid = args["account_uid"] as? String ?? ""
        let enabled = args["receive_timers"] as? Bool ?? false
        let previous = defaults.string(forKey: "timerSyncUid") ?? ""
        pendingActions = pendingActions.filter { $0["account_uid"] as? String == uid }
        if args["guard_only"] as? Bool == true && previous == uid { return }
        var versions = defaults.dictionary(forKey: "timerSyncRevisions") ?? [:]
        // Reject pushes immediately; cancellation can then safely await AlarmKit.
        defaults.set(false, forKey: "timerSyncReceive")
        defaults.set(uid, forKey: "timerSyncUid")
        let sessions = args["session_ids"] as? [String] ?? (previous == uid ? defaults.stringArray(forKey: "cookingSessions") ?? [] : [])
        for key in rows.keys where key.hasPrefix("remote:session:") {
            let parts = key.components(separatedBy: ":")
            if parts.count > 2 && !sessions.contains(parts[2]) { try await cancel(key) }
        }
        defaults.set(sessions, forKey: "cookingSessions")
        if let offset = args["clock_offset_ms"] as? NSNumber { defaults.set(offset, forKey: "cookingClockOffset") }
        if previous != uid || !enabled {
            for key in rows.keys {
                if (key.hasPrefix("remote:") && !key.hasPrefix("remote:session:")) || (previous != uid && !previous.isEmpty) {
                    try await cancel(key)
                    if key.hasPrefix("remote:") { versions.removeValue(forKey: String(key.dropFirst(7))) }
                }
            }
        }
        defaults.set(previous != uid ? [:] : versions, forKey: "timerSyncRevisions")
        defaults.set(args["installation_id"] as? String ?? "", forKey: "timerSyncInstallation")
        defaults.set(enabled, forKey: "timerSyncReceive")
    }

    static func applyRemote(_ data: [String: Any]) async throws {
        let uid = defaults.string(forKey: "timerSyncUid") ?? ""
        let installation = defaults.string(forKey: "timerSyncInstallation") ?? ""
        guard !uid.isEmpty, data["account_uid"] as? String == uid,
              data["target_device"] as? String == installation else { return }
        guard let id = data["timer_id"] as? String,
              id.range(of: "^[A-Za-z0-9:_-]{1,160}$", options: .regularExpression) != nil,
              let version = Int64(String(describing: data["revision"] ?? "")),
              let serverDeadline = Double(String(describing: data["deadline_ms"] ?? "")) else { throw failure("Invalid shared timer.") }
        guard id.hasPrefix("session:") else { return }
        let deadline = serverDeadline - defaults.double(forKey: "cookingClockOffset")
        let parts = id.components(separatedBy: ":")
        guard parts.count > 1, (defaults.stringArray(forKey: "cookingSessions") ?? []).contains(parts[1]) else { return }
        var versions = defaults.dictionary(forKey: "timerSyncRevisions") ?? [:]
        let current = (versions[id] as? NSNumber)?.int64Value ?? 0
        guard version >= current else { return }
        if pendingActions.contains(where: {
            ($0["sent"] as? Bool) != true && $0["session_id"] as? String == parts[1] &&
            ($0["body"] as? [String: Any])?["action_id"] as? String == parts.last
        }) { return }
        let startAlarm = id.hasSuffix(":__plan_start")
        let key = startAlarm ? "plan-start:\(uid):\(parts[1])" : "remote:" + id
        if startAlarm && rows[key] == nil { return }
        let cancelled = ["1", "true"].contains(String(describing: data["cancelled"] ?? ""))
        let extensionSeconds = Int(String(describing: data["extension_seconds"] ?? "0")) ?? 0
        let offer = Int(String(describing: data["extra_offer_seconds"] ?? "0")) ?? 0
        if cancelled {
            let old = rows[key]
            if offer > 0 {
                if version > current || old?["cancelled"] as? Bool != true || (old?["extra_offer_seconds"] as? NSNumber)?.intValue != offer {
                    try await cancel(key)
                    var saved = rows
                    saved[key] = ["id": UUID().uuidString, "deadline": deadline, "title": data["title"] as? String ?? "Cooking timer", "cancelled": true, "extension_seconds": 0, "extra_offer_seconds": offer]
                    rows = saved
                    try await showExtraOffer(key)
                }
            } else { try await cancel(key) }
        } else {
            if NotificationPreferences.enabled("timers") {
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { throw failure("Allow notifications to receive this timer.") }
            if #available(iOS 26.0, *) {
                guard AlarmManager.shared.authorizationState == .authorized else { throw failure("Allow alarms to receive this timer.") }
            }
            }
            let title = data["title"] as? String ?? "Cooking timer"
            let old = rows[key]
            var alarmExists = false
            if #available(iOS 26.0, *), old?["mode"] as? String == "alarmkit" {
                alarmExists = try AlarmManager.shared.alarms.contains { $0.id.uuidString == old?["id"] as? String }
            } else if let identifier = old?["id"] as? String {
                alarmExists = await UNUserNotificationCenter.current().pendingNotificationRequests().contains { $0.identifier == identifier }
            }
            if (deadline > Date().timeIntervalSince1970 * 1000 && !alarmExists) || (old?["deadline"] as? NSNumber)?.doubleValue != deadline || old?["title"] as? String != title || ((old?["extension_seconds"] as? NSNumber)?.intValue ?? 0) != extensionSeconds {
                if deadline > Date().timeIntervalSince1970 * 1000 {
                    try await schedule(key, deadline, title, extensionSeconds)
                } else {
                    try await cancel(key)
                    var saved = rows
                    saved[key] = ["deadline": deadline, "title": title, "extension_seconds": extensionSeconds]
                    rows = saved
                }
            }
        }
        versions = defaults.dictionary(forKey: "timerSyncRevisions") ?? [:]
        let latest = (versions[id] as? NSNumber)?.int64Value ?? 0
        versions[id] = NSNumber(value: max(latest, version))
        defaults.set(versions, forKey: "timerSyncRevisions")
        syncChannel?.invokeMethod("changed", arguments: nil)
    }

    static func receivePush(_ userInfo: [AnyHashable: Any], completion: @escaping (Bool) -> Void) {
        var data: [String: Any] = [:]
        for (key, value) in userInfo { if let key = key as? String { data[key] = value } }
        Task { @MainActor in
            do { try await serializedSync { try await applyRemote(data) }; completion(true) }
            catch { NSLog("CTR incoming timer update failed"); completion(false) } // Keep revision unchanged so opening the app retries.
        }
    }
}

@available(iOS 26.0, *)
struct RecipeTimerActionIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Cooking timer"
    static var openAppWhenRun = false
    @Parameter(title: "Timer") var key: String
    @Parameter(title: "Alarm") var alarmID: String
    @Parameter(title: "Action") var action: String?
    // Retain decoding of actions attached to alarms scheduled before this update.
    @Parameter(title: "Add remaining time") var extend: Bool
    init() { key = ""; alarmID = ""; action = nil; extend = false }
    init(key: String, alarmID: String, action: String) { self.key = key; self.alarmID = alarmID; self.action = action; extend = false }
    func perform() async throws -> some IntentResult {
        try await RecipeTimers.serializedSync { try await RecipeTimers.timerAction(key, action ?? (extend ? "extend" : "silence"), alarmID: alarmID) }
        await RecipeTimers.syncActions()
        return .result()
    }
}

@MainActor
extension RecipeTimers {
    static var pendingActions: [[String: Any]] {
        get { defaults.array(forKey: "cookingTimerActions") as? [[String: Any]] ?? [] }
        set { defaults.set(newValue, forKey: "cookingTimerActions") }
    }
    static var sendingActions = false
    static func acknowledgeAction(_ uid: String, _ operation: String) {
        pendingActions = pendingActions.filter { ($0["account_uid"] as? String) != uid || ($0["operation_id"] as? String) != operation }
    }
    static func extensionLabel(_ seconds: Int) -> String {
        var parts: [String] = []
        if seconds / 3600 > 0 { parts.append("\(seconds / 3600) hr") }
        if seconds / 60 % 60 > 0 { parts.append("\(seconds / 60 % 60) min") }
        if seconds % 60 > 0 { parts.append("\(seconds % 60) sec") }
        return "Add " + parts.joined(separator: " ")
    }
    static func showExtraOffer(_ key: String) async throws {
        guard NotificationPreferences.enabled("timers"), let row = rows[key],
              let identifier = row["id"] as? String else { return }
        let extra = (row["extra_offer_seconds"] as? NSNumber)?.intValue ?? 0
        guard extra > 0 else { return }
        let center = UNUserNotificationCenter.current()
        let category = UNNotificationCategory(identifier: "cooking-extra-\(extra)", actions: [
            UNNotificationAction(identifier: "timer_extra", title: extensionLabel(extra).replacingOccurrences(of: "Add ", with: "Start ") + " timer", options: []),
            UNNotificationAction(identifier: "timer_cancel", title: "Cancel", options: [])
        ], intentIdentifiers: [], options: [])
        var categories = await center.notificationCategories(); categories.insert(category); center.setNotificationCategories(categories)
        let content = UNMutableNotificationContent()
        content.title = row["title"] as? String ?? "Cooking timer"
        content.body = "Extra timer ready"
        content.categoryIdentifier = category.identifier
        content.userInfo = ["recipeTimer": true, "extraTimerOffer": true]
        // No sound: the user has just silenced this alarm.
        try await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil))
    }

    static func timerAction(_ key: String, _ action: String, alarmID: String? = nil) async throws {
        guard let row = rows[key] else { return }
        if let alarmID, row["id"] as? String != alarmID { return }
        guard ["extend", "start_extra", "silence", "cancel"].contains(action) else { throw failure("Invalid timer action.") }
        let now = Date().timeIntervalSince1970 * 1000
        let oldDeadline = (row["deadline"] as? NSNumber)?.doubleValue ?? 0
        let offer = (row["extra_offer_seconds"] as? NSNumber)?.intValue ?? 0
        let extra = action == "start_extra" ? offer : ((row["extension_seconds"] as? NSNumber)?.intValue ?? 0)
        let starting = action == "extend" || action == "start_extra"
        guard !starting || extra > 0 else { throw failure("The extra time is no longer available.") }
        guard action != "extend" || (oldDeadline > now && row["cancelled"] as? Bool != true) else { throw failure("Silence the alarm before starting an extra timer.") }
        guard action != "silence" || oldDeadline <= now else { throw failure("This timer has not sounded yet.") }
        let deadline = starting ? (action == "extend" ? oldDeadline : now) + Double(extra) * 1000 : oldDeadline
        let remainingOffer = action == "silence" ? max(extra, offer) : 0
        let uid = defaults.string(forKey: "timerSyncUid") ?? ""
        let operation = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        let parts = key.components(separatedBy: ":")
        if key.hasPrefix("remote:session:"), parts.count == 4, !uid.isEmpty {
            var body: [String: Any] = ["action_id": parts[3], "cancelled": !starting,
                "extension_seconds": starting ? extra : 0, "extra_offer_seconds": remainingOffer,
                "deadline_ms": Int64(deadline + defaults.double(forKey: "cookingClockOffset"))]
            if action != "cancel" { body[action == "extend" ? "extend" : action] = true }
            // Persist before touching the alarm. A process interruption cannot
            // silently lose the corresponding shared action.
            pendingActions.append(["account_uid": uid, "installation_id": defaults.string(forKey: "timerSyncInstallation") ?? "",
                "session_id": parts[2], "operation_id": operation, "body": body])
        }
        do {
            if starting { try await schedule(key, deadline, row["title"] as? String ?? "Cooking timer", extra) }
            else {
                try await cancel(key)
                if remainingOffer > 0 {
                    var saved = rows
                    saved[key] = ["id": UUID().uuidString, "deadline": oldDeadline, "title": row["title"] as? String ?? "Cooking timer",
                                  "cancelled": true, "extension_seconds": 0, "extra_offer_seconds": remainingOffer]
                    rows = saved
                    // A notification failure must not undo successful Silence.
                    do { try await showExtraOffer(key) } catch { NSLog("CTR extra timer notification failed") }
                }
            }
        } catch {
            acknowledgeAction(uid, operation)
            throw error
        }
        syncChannel?.invokeMethod("changed", arguments: nil)
    }

    static func handleNotification(_ response: UNNotificationResponse) async -> Bool {
        let actions = ["timer_stop": "silence", "timer_silence": "silence", "timer_extend": "extend", "timer_extra": "start_extra", "timer_cancel": "cancel"]
        guard var action = actions[response.actionIdentifier] else { return false }
        let alarmID = response.notification.request.identifier
        guard let key = rows.first(where: { $0.value["id"] as? String == alarmID })?.key else { return true }
        if key.hasPrefix("plan-start:") { action = "cancel" }
        do {
            try await serializedSync { try await timerAction(key, action, alarmID: alarmID) }
            await syncActions()
        } catch { NSLog("CTR native timer action failed") }
        return true
    }
    static func syncActions() async {
        if UIApplication.shared.applicationState == .active {
            syncChannel?.invokeMethod("changed", arguments: nil)
            return
        }
        guard !sendingActions else { return }
        sendingActions = true
        defer { sendingActions = false }
        let connection: SiriConnection
        do { connection = try await SiriConnection.open() }
        catch { NSLog("CTR timer authentication unavailable"); return }
        defer { connection.close() }
        let user = connection.user
        do { _ = try await connection.authenticate(scope: "cooking") }
        catch { NSLog("CTR timer connection failed"); return }
        while let action = pendingActions.first(where: { ($0["sent"] as? Bool) != true }) {
            guard action["account_uid"] as? String == user.uid, Auth.auth().currentUser?.uid == user.uid else { return }
            do {
                var body = action["body"] as? [String: Any] ?? [:]
                body["installation_id"] = action["installation_id"]
                body["operation_id"] = action["operation_id"]
                let requestID = action["operation_id"] as? String ?? ""
                try await connection.send(["v": 1, "type": "request", "id": requestID, "path": "/me/cooking-sessions/\(action["session_id"] as? String ?? "")/timer", "body": body])
                var response = try await connection.receive(allowError: true)
                while ["snapshot", "progress", "pong"].contains(response["type"] as? String ?? "") { response = try await connection.receive(allowError: true) }
                guard response["id"] as? String == requestID else { throw failure("Unmatched timer response.") }
                guard Auth.auth().currentUser?.uid == user.uid else { return }
                if response["type"] as? String == "response" {
                    if let data = response["data"] as? [String: Any], let snapshot = data["session"] as? [String: Any], let timers = snapshot["timers"] as? [[String: Any]] {
                        for timer in timers where timer["action_id"] as? String == body["action_id"] as? String {
                            if let id = timer["timer_id"] as? String, let revision = timer["revision"] {
                                var versions = defaults.dictionary(forKey: "timerSyncRevisions") ?? [:]
                                let old = (versions[id] as? NSNumber)?.int64Value ?? 0
                                if let next = revision as? NSNumber, next.int64Value > old { versions[id] = next }
                                defaults.set(versions, forKey: "timerSyncRevisions")
                            }
                        }
                    }
                    pendingActions = pendingActions.map { row in
                        var copy = row
                        if row["operation_id"] as? String == action["operation_id"] as? String { copy["sent"] = true }
                        return copy
                    }
                } else if ["session_missing", "session_ended"].contains((response["error"] as? [String: Any])?["code"] as? String ?? "") {
                    let sessionID = action["session_id"] as? String ?? ""
                    try await serializedSync {
                        for key in rows.keys where key.hasPrefix("remote:session:\(sessionID):") { try await cancel(key) }
                        pendingActions = pendingActions.filter { $0["session_id"] as? String != sessionID }
                    }
                } else { return }
                syncChannel?.invokeMethod("changed", arguments: nil)
            } catch { NSLog("CTR timer delivery failed"); return } // Retain exact operation IDs for native or foreground retry.
        }
    }
}
