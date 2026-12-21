import AudioToolbox
import AVFoundation
import Foundation
import UIKit
import UserNotifications

/// Dźwięk przypomnienia. iOS pozwala używać tylko dźwięku systemowego albo plików
/// dołączonych do aplikacji (dzwonków z telefonu nie da się wybrać).
enum ReminderSound: String, CaseIterable, Identifiable {
    case dzwonek, gong, sygnal, systemDefault = "default", silent

    var id: String { rawValue }
    var label: String {
        switch self {
        case .dzwonek: "Dzwonek szkolny"
        case .gong: "Delikatny gong"
        case .sygnal: "Krótki sygnał"
        case .systemDefault: "Domyślny dźwięk iPhone’a"
        case .silent: "Bez dźwięku"
        }
    }
    var fileName: String? {
        switch self {
        case .dzwonek, .gong, .sygnal: "\(rawValue).wav"
        default: nil
        }
    }
    var notificationSound: UNNotificationSound? {
        if let fileName { return UNNotificationSound(named: UNNotificationSoundName(fileName)) }
        return self == .systemDefault ? .default : nil
    }

    private static var player: AVAudioPlayer?

    /// Odtwarza próbkę dźwięku po wybraniu go w ustawieniach.
    func preview() {
        Self.player?.stop()
        if let fileName, let url = Bundle.main.url(forResource: fileName, withExtension: nil) {
            try? AVAudioSession.sharedInstance().setCategory(.ambient)
            Self.player = try? AVAudioPlayer(contentsOf: url)
            Self.player?.play()
        } else if self == .systemDefault {
            AudioServicesPlaySystemSound(1007)
        }
    }
}

/// Przypomnienia jako powtarzające się co tydzień powiadomienia lokalne
/// (domyślnie 9 minut przed każdą lekcją, czas ustawia uczeń). Działają bez uruchamiania aplikacji.
/// iOS pozwala na 64 zaplanowane powiadomienia, a tydzień planu to zwykle 30–45 lekcji.
enum Reminders {
    private static let prefix = "lesson-"

    static func requestPermission(then done: @escaping @Sendable (Bool) -> Void) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            done(granted)
        }
    }

    /// Czy powiadomienia są dozwolone (nil = uczeń jeszcze nie odpowiedział).
    static func authorization() async -> Bool? {
        let s = await UNUserNotificationCenter.current().notificationSettings()
        switch s.authorizationStatus {
        case .notDetermined: return nil
        case .denied: return false
        default: return s.alertSetting != .disabled
        }
    }

    static func schedule(plan: ClassPlan?, group: Int?, minutesBefore: Int, sound: ReminderSound) {
        let center = UNUserNotificationCenter.current()
        // Usuwamy wszystko synchronicznie, żeby szybkie zmiany ustawień nie zostawiały starych przypomnień.
        center.removeAllPendingNotificationRequests()
        guard let plan else { return }
        for r in weeklyReminders(plan: plan, group: group, minutesBefore: minutesBefore).prefix(64) {
            let content = UNMutableNotificationContent()
            content.title = r.title
            content.body = r.body
            content.sound = sound.notificationSound
            content.threadIdentifier = "lessons"
            var when = DateComponents()
            when.weekday = (r.day + 1) % 7 + 1 // poniedziałek (0) -> 2 w kalendarzu Apple
            when.hour = r.minuteOfDay / 60
            when.minute = r.minuteOfDay % 60
            let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: true)
            center.add(UNNotificationRequest(identifier: "\(prefix)\(r.day)-\(r.slotIndex)", content: content, trigger: trigger))
        }
    }

    static func pendingCount() async -> Int {
        await UNUserNotificationCenter.current().pendingNotificationRequests().filter { $0.identifier.hasPrefix(prefix) }.count
    }

    /// Testowe powiadomienie za 5 sekund (można zablokować ekran i zobaczyć, jak wygląda).
    static func sendTest(title: String, body: String, sound: ReminderSound) {
        let content = UNMutableNotificationContent()
        content.title = "Test · " + title
        content.body = body
        content.sound = sound.notificationSound
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "test", content: content, trigger: trigger))
    }

    static var settingsURL: URL? {
        URL(string: UIApplication.openNotificationSettingsURLString)
    }
}

/// Pokazuje przypomnienie także wtedy, gdy aplikacja jest otwarta.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }
}
