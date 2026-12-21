import Foundation

/// Domyślnie: ile minut przed lekcją przychodzi przypomnienie (można zmienić w ustawieniach).
let defaultReminderMinutes = 9
let reminderMinutesRange = 1...30

/// Jedna lekcja w komórce planu (w komórce może być kilka, np. dla grup).
struct Lesson: Codable, Hashable {
    var subject: String          // np. "j.angielski" (bez sufiksu grupy)
    var teacher: String = ""
    var room: String = ""
    var group: Int? = nil        // 1 dla "-1/2"
    var groupsOf: Int? = nil     // 2 dla "-1/2"

    /// Czy lekcję widzi uczeń z wybraną grupą (nil = wszystkie grupy).
    func visible(for selected: Int?) -> Bool {
        guard let selected, let group else { return true }
        return (groupsOf ?? 1) <= 1 || group == selected
    }
}

struct Slot: Codable, Hashable {
    var nr: Int
    var start: String
    var end: String

    var startMinutes: Int { Slot.minutes(start) }
    var endMinutes: Int { Slot.minutes(end) }

    static func minutes(_ t: String) -> Int {
        let p = t.split(separator: ":").map { Int($0.trimmingCharacters(in: .whitespaces)) ?? 0 }
        return (p.first ?? 0) * 60 + (p.count > 1 ? p[1] : 0)
    }
}

struct ClassRef: Codable, Hashable, Identifiable {
    var name: String
    var url: String
    var id: String { url }
}

/// Plan jednej klasy: days[dzień][indeks godziny] = lekcje.
struct ClassPlan: Codable, Equatable {
    var className: String
    var validFrom: String
    var slots: [Slot]
    var days: [[[Lesson]]]

    var maxGroups: Int {
        days.flatMap { $0 }.flatMap { $0 }.compactMap(\.groupsOf).max() ?? 0
    }

    func lessons(day: Int, slot: Int, group: Int?) -> [Lesson] {
        guard days.indices.contains(day), days[day].indices.contains(slot) else { return [] }
        return days[day][slot].filter { $0.visible(for: group) }
    }
}

let dayNames = ["Poniedziałek", "Wtorek", "Środa", "Czwartek", "Piątek", "Sobota", "Niedziela"]

private let subjectNames: [String: String] = [
    "j.polski": "Język polski", "j.angielski": "Język angielski", "j.niemiecki": "Język niemiecki",
    "j.rosyjski": "Język rosyjski", "matematyka": "Matematyka", "r_matematyka": "Matematyka rozszerzona",
    "r_angielski": "Język angielski rozszerzony", "matma_f": "Matematyka (matma_f)",
    "polski_f": "Polski (polski_f)", "wf": "WF", "historia": "Historia", "religia": "Religia",
    "etyka": "Etyka", "zaj_z_wych": "Godzina wychowawcza", "edb": "Edukacja dla bezpieczeństwa",
    "fizyka": "Fizyka", "chemia": "Chemia", "biologia": "Biologia", "geografia": "Geografia",
    "informatyka": "Informatyka",
]

func displaySubject(_ s: String) -> String { subjectNames[s] ?? s }

/// Odcień przedmiotu: ten sam algorytm co w projekcie „Plan lekcji ZST Turek” i w wersji Android.
func subjectHue(_ subject: String) -> Double {
    var h = 0
    for c in subject.utf16 { h = (h * 31 + Int(c)) % 360 }
    return Double(h)
}

/// Przypomnienie tygodniowe: dzień tygodnia (0 = poniedziałek) i minuta dnia.
struct WeeklyReminder: Equatable {
    var day: Int
    var minuteOfDay: Int
    var slotIndex: Int
    var title: String
    var body: String
}

/// Wszystkie przypomnienia w tygodniu: `minutesBefore` min przed każdą lekcją ucznia.
func weeklyReminders(plan: ClassPlan, group: Int?, minutesBefore: Int = defaultReminderMinutes) -> [WeeklyReminder] {
    var out: [WeeklyReminder] = []
    for day in plan.days.indices {
        for (i, slot) in plan.slots.enumerated() {
            let ls = plan.lessons(day: day, slot: i, group: group)
            if ls.isEmpty { continue }
            let title = "Za \(minutesBefore) min: " + ls.map { displaySubject($0.subject) }.joined(separator: " / ")
            let lines = ls.map { l -> String in
                var parts = [l.room.isEmpty ? "sala nieznana" : "sala \(l.room)"]
                if ls.count > 1 { parts.append(displaySubject(l.subject)) }
                if let g = l.group, (l.groupsOf ?? 1) > 1 { parts.append("grupa \(g)/\(l.groupsOf!)") }
                if !l.teacher.isEmpty { parts.append(l.teacher) }
                return parts.joined(separator: " · ")
            }
            let body = (lines + ["Lekcja \(slot.nr): \(slot.start)–\(slot.end)"]).joined(separator: "\n")
            out.append(WeeklyReminder(day: day, minuteOfDay: slot.startMinutes - minutesBefore,
                                      slotIndex: i, title: title, body: body))
        }
    }
    return out
}

/// Najbliższe przypomnienie po chwili `after`: data i treść.
func nextReminder(plan: ClassPlan, group: Int?, minutesBefore: Int, after: Date,
                  calendar: Calendar = Calendar(identifier: .gregorian)) -> (date: Date, reminder: WeeklyReminder)? {
    let all = weeklyReminders(plan: plan, group: group, minutesBefore: minutesBefore)
    let startOfToday = calendar.startOfDay(for: after)
    for offset in 0...7 {
        guard let day = calendar.date(byAdding: .day, value: offset, to: startOfToday) else { continue }
        let idx = (calendar.component(.weekday, from: day) + 5) % 7 // 0 = poniedziałek
        for r in all where r.day == idx {
            if let d = calendar.date(byAdding: .minute, value: r.minuteOfDay, to: day), d > after { return (d, r) }
        }
    }
    return nil
}

/// Co dzieje się teraz w danym dniu (dla wybranej grupy).
enum NowStatus: Equatable {
    /// Trwa lekcja `slot` (numer z planu: plan.slots[slot].nr).
    case during(slot: Int, minutesLeft: Int)
    /// Przerwa; następna lekcja ucznia to `nextSlot`.
    case breakTime(nextSlot: Int, minutesTo: Int)
    /// Przed pierwszą lekcją ucznia w tym dniu.
    case before(firstSlot: Int, minutesTo: Int)
    /// Po ostatniej lekcji ucznia.
    case after
}

/// Stan „teraz” dla dnia `day` o minucie dnia `minute`. Numer lekcji liczy się według dzwonków,
/// a lekcje ucznia (z uwzględnieniem grupy) wyznaczają początek i koniec dnia. nil = brak lekcji.
func nowStatus(plan: ClassPlan, day: Int, group: Int?, minute: Int) -> NowStatus? {
    let has = plan.slots.indices.filter { !plan.lessons(day: day, slot: $0, group: group).isEmpty }
    guard let first = has.first, let last = has.last else { return nil }
    let s = plan.slots
    if minute < s[first].startMinutes { return .before(firstSlot: first, minutesTo: s[first].startMinutes - minute) }
    if minute >= s[last].endMinutes { return .after }
    if let i = s.indices.first(where: { minute >= s[$0].startMinutes && minute < s[$0].endMinutes }) {
        return .during(slot: i, minutesLeft: s[i].endMinutes - minute)
    }
    let next = has.first { s[$0].startMinutes > minute }!
    return .breakTime(nextSlot: next, minutesTo: s[next].startMinutes - minute)
}
