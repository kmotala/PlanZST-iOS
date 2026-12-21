import Foundation
import SwiftUI

enum ThemeMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String { ["system": "Systemowy", "light": "Jasny", "dark": "Ciemny"][rawValue]! }
    var colorScheme: ColorScheme? { self == .light ? .light : self == .dark ? .dark : nil }
}

/// Stan aplikacji: ustawienia ucznia, pobieranie planu i kopia offline.
@MainActor
final class PlanStore: ObservableObject {
    /// Stały adres, pod którym szkoła publikuje zawsze aktualny plan (VULCAN Optivum).
    static let currentPlanURL = "https://www.zst.net.pl/pliki/plany/!_aktualny_plan/"

    private let defaults = UserDefaults.standard

    @Published private(set) var className: String? = UserDefaults.standard.string(forKey: "class")
    /// nil = wszystkie grupy
    @Published var group: Int? = UserDefaults.standard.integer(forKey: "group") > 0 ? UserDefaults.standard.integer(forKey: "group") : nil {
        didSet { defaults.set(group ?? 0, forKey: "group"); scheduleReminders() }
    }
    @Published var theme: ThemeMode = ThemeMode(rawValue: UserDefaults.standard.string(forKey: "theme") ?? "") ?? .system {
        didSet { defaults.set(theme.rawValue, forKey: "theme") }
    }
    @Published var remindersEnabled: Bool = UserDefaults.standard.object(forKey: "reminders") as? Bool ?? true {
        didSet { defaults.set(remindersEnabled, forKey: "reminders"); scheduleReminders() }
    }
    @Published var reminderMinutes: Int = {
        let v = UserDefaults.standard.integer(forKey: "reminderMinutes")
        return reminderMinutesRange.contains(v) ? v : defaultReminderMinutes
    }() {
        didSet { defaults.set(reminderMinutes, forKey: "reminderMinutes"); scheduleReminders() }
    }
    @Published var sound: ReminderSound = ReminderSound(rawValue: UserDefaults.standard.string(forKey: "sound") ?? "") ?? .dzwonek {
        didSet { defaults.set(sound.rawValue, forKey: "sound"); scheduleReminders() }
    }
    /// Stan powiadomień do pokazania w ustawieniach.
    @Published private(set) var notificationsAllowed: Bool?
    @Published private(set) var scheduledCount = 0
    @Published var autoPlanURL: Bool = UserDefaults.standard.object(forKey: "autoUrl") as? Bool ?? true {
        didSet { defaults.set(autoPlanURL, forKey: "autoUrl") }
    }
    @Published var planURL: String = UserDefaults.standard.string(forKey: "planUrl") ?? PlanStore.currentPlanURL {
        didSet { defaults.set(planURL, forKey: "planUrl") }
    }

    @Published private(set) var classes: [ClassRef] = []
    @Published private(set) var plan: ClassPlan?
    @Published private(set) var loading = false
    @Published var error: String?
    /// Plan innej klasy oglądany tylko do podglądu (nil = własna klasa).
    @Published private(set) var browsing: ClassPlan?
    @Published private(set) var browsingName: String?

    private let dir: URL = {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()
    private var classesFile: URL { dir.appendingPathComponent("classes.json") }
    private var planFile: URL { dir.appendingPathComponent("plan.json") }

    init() {
        classes = (try? JSONDecoder().decode([ClassRef].self, from: Data(contentsOf: classesFile))) ?? []
        if let p = try? JSONDecoder().decode(ClassPlan.self, from: Data(contentsOf: planFile)), p.className == className {
            plan = p
        }
    }

    func selectClass(_ ref: ClassRef) {
        if ref.name != className { plan = nil }
        className = ref.name
        defaults.set(ref.name, forKey: "class")
        Task { await refresh() }
    }

    func browse(_ ref: ClassRef) async {
        if ref.name == className { stopBrowsing(); return }
        browsingName = ref.name
        browsing = nil
        await loadBrowsed()
    }

    func stopBrowsing() {
        browsingName = nil
        browsing = nil
        error = nil
    }

    private func loadBrowsed() async {
        guard let name = browsingName else { return }
        loading = true
        error = nil
        defer { loading = false }
        do {
            let base = await resolvePlanURL()
            guard let listURL = URL(string: base + "lista.html") else { throw URLError(.badURL) }
            let list = OptivumParser.parseClassList(html: try await fetch(listURL), baseURL: listURL)
            if !list.isEmpty { classes = list }
            guard let ref = list.first(where: { $0.name == name }), let url = URL(string: ref.url) else {
                throw Msg("Klasy \(name) nie ma w aktualnym planie")
            }
            let p = try OptivumParser.parseClassPlan(html: try await fetch(url), className: name)
            if browsingName == name { browsing = p }
        } catch {
            self.error = "Nie udało się pobrać planu klasy \(name) (\(error.localizedDescription))."
        }
    }

    func refresh() async {
        if browsingName != nil { await loadBrowsed(); return }
        guard !loading else { return }
        loading = true
        error = nil
        defer { loading = false }
        do {
            let base = await resolvePlanURL()
            guard let listURL = URL(string: base + "lista.html") else { throw URLError(.badURL) }
            let list = OptivumParser.parseClassList(html: try await fetch(listURL), baseURL: listURL)
            guard !list.isEmpty else { throw Msg("Na stronie planu nie znaleziono listy klas") }
            classes = list
            try JSONEncoder().encode(list).write(to: classesFile)
            if let name = className {
                guard let ref = list.first(where: { $0.name == name }), let url = URL(string: ref.url) else {
                    throw Msg("Klasy \(name) nie ma w aktualnym planie")
                }
                let p = try OptivumParser.parseClassPlan(html: try await fetch(url), className: name)
                plan = p
                try JSONEncoder().encode(p).write(to: planFile)
            }
            scheduleReminders()
        } catch {
            self.error = "Nie udało się pobrać planu (\(error.localizedDescription)). "
                + (plan != nil ? "Pokazuję zapisaną kopię." : "Sprawdź połączenie z internetem.")
        }
    }

    func scheduleReminders() {
        Reminders.schedule(plan: remindersEnabled ? plan : nil, group: group, minutesBefore: reminderMinutes, sound: sound)
        Task { await updateNotificationStatus() }
    }

    /// Prosi o zgodę na powiadomienia i po odpowiedzi planuje przypomnienia od nowa.
    func requestNotifications() {
        Reminders.requestPermission { _ in
            Task { @MainActor in self.scheduleReminders() }
        }
    }

    func updateNotificationStatus() async {
        notificationsAllowed = await Reminders.authorization()
        scheduledCount = await Reminders.pendingCount()
    }

    /// Opis najbliższego przypomnienia, np. „jutro 7:51 · Za 9 min: Religia”.
    var nextReminderText: String? {
        guard remindersEnabled, let plan,
              let n = nextReminder(plan: plan, group: group, minutesBefore: reminderMinutes, after: Date()) else { return nil }
        let cal = Calendar.current
        let day = cal.isDateInToday(n.date) ? "dziś" : cal.isDateInTomorrow(n.date) ? "jutro" : dayNames[n.reminder.day].lowercased()
        let time = String(format: "%d:%02d", n.reminder.minuteOfDay / 60, n.reminder.minuteOfDay % 60)
        return "\(day) \(time) · " + n.reminder.title.replacingOccurrences(of: "Za \(reminderMinutes) min: ", with: "")
            + (n.reminder.body.components(separatedBy: "\n").first.map { " (\($0))" } ?? "")
    }

    func sendTestNotification() {
        let sample: WeeklyReminder? = plan.flatMap {
            nextReminder(plan: $0, group: group, minutesBefore: reminderMinutes, after: Date())?.reminder
        }
        Reminders.sendTest(
            title: sample?.title ?? "Za \(reminderMinutes) min: Matematyka",
            body: sample?.body ?? "sala E35\nLekcja 5: 11:40–12:25",
            sound: sound
        )
    }
    }

    private func resolvePlanURL() async -> String {
        if autoPlanURL { return Self.currentPlanURL }
        var u = planURL.trimmingCharacters(in: .whitespaces)
        if u.hasSuffix(".html") { u = String(u[..<u.lastIndex(of: "/")!]) + "/" }
        if !u.hasSuffix("/") { u += "/" }
        return u
    }

    private func fetch(_ url: URL) async throws -> String {
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.setValue("PlanZST-iOS/1.0", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 { throw Msg("HTTP \(http.statusCode)") }
        return OptivumParser.decode(data)
    }

    struct Msg: LocalizedError {
        let text: String
        init(_ t: String) { text = t }
        var errorDescription: String? { text }
    }
}
