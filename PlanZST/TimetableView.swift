import SwiftUI

struct TimetableView: View {
    @EnvironmentObject var store: PlanStore
    @Environment(\.colorScheme) private var scheme
    @State private var day = TimetableView.todayIndex()
    @State private var now = Date()
    @State private var showSettings = false
    @State private var showBrowse = false

    private var shownPlan: ClassPlan? { store.browsingName != nil ? store.browsing : store.plan }
    private var shownGroup: Int? { store.browsingName != nil ? nil : store.group }
    private var shownName: String { store.browsingName ?? store.className ?? "" }
    private let timer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    static func todayIndex() -> Int {
        let w = Calendar(identifier: .gregorian).component(.weekday, from: Date()) // 1 = niedziela
        let i = (w + 5) % 7
        return i > 4 ? 0 : i
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if store.loading { ProgressView().progressViewStyle(.linear).tint(PlanColors.primary(scheme)) }
                if let e = store.error {
                    Text(e).font(.footnote).padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(PlanColors.tone(scheme))
                }
                if let b = store.browsingName {
                    HStack {
                        Text("Przeglądasz plan klasy \(b)").font(.subheadline)
                        Spacer()
                        Button("Moja klasa (\(store.className ?? ""))") { store.stopBrowsing() }
                            .font(.subheadline.weight(.semibold)).tint(PlanColors.primary(scheme))
                    }
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(PlanColors.tone(scheme))
                }
                if let plan = shownPlan { NowBanner(plan: plan, group: shownGroup, now: now) }
                dayPicker
                if let plan = shownPlan {
                    TabView(selection: $day) {
                        ForEach(plan.days.indices, id: \.self) { d in
                            DayView(plan: plan, day: d, group: shownGroup, now: now).tag(d)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                } else {
                    Spacer()
                    Text(store.loading ? "Pobieram plan…" : "Brak planu. Odśwież, gdy będzie internet.")
                        .foregroundStyle(PlanColors.muted(scheme))
                    Spacer()
                }
            }
            .background(PlanColors.background(scheme))
            .navigationTitle("Klasa \(shownName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(PlanColors.header(scheme), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text("Klasa \(shownName)").font(.headline).foregroundStyle(.white)
                        Text(subtitle).font(.caption2).foregroundStyle(Color(hex: 0xDCE3F0))
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    if store.browsingName != nil {
                        Button { store.stopBrowsing() } label: { Image(systemName: "xmark") }
                            .accessibilityLabel("Wróć do mojej klasy")
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { showBrowse = true } label: { Image(systemName: "magnifyingglass") }
                        .accessibilityLabel("Plan innej klasy")
                    Button { Task { await store.refresh() } } label: { Image(systemName: "arrow.clockwise") }
                        .accessibilityLabel("Odśwież plan")
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Ustawienia")
                }
            }
            .tint(.white)
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $showBrowse) {
                NavigationStack { ClassPickerView(firstRun: false, browse: true) }
            }
            .onReceive(timer) { now = $0 }
        }
    }

    private var subtitle: String {
        var parts = [store.browsingName != nil ? "Podgląd · wszystkie grupy" : store.group.map { "Grupa \($0)" } ?? "Wszystkie grupy"]
        if let f = shownPlan?.validFrom, !f.isEmpty { parts.append("obowiązuje od \(f)") }
        return parts.joined(separator: " · ")
    }

    private var dayPicker: some View {
        let count = shownPlan?.days.count ?? 5
        let today = Self.todayIndex()
        return HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { d in
                Button {
                    withAnimation { day = d }
                } label: {
                    Text(String(dayNames[d].prefix(3)))
                        .fontWeight(d == today ? .bold : .regular)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(day == d ? PlanColors.primary(scheme) : Color.clear)
                        .foregroundStyle(day == d ? (scheme == .dark ? Color(hex: 0x0C1D33) : .white) : PlanColors.ink(scheme))
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(PlanColors.line(scheme)))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
    }
}

struct DayView: View {
    let plan: ClassPlan
    let day: Int
    let group: Int?
    let now: Date
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let cells = plan.slots.indices.map { plan.lessons(day: day, slot: $0, group: group) }
        let last = cells.lastIndex { !$0.isEmpty } ?? -1
        let cal = Calendar(identifier: .gregorian)
        let isToday = (cal.component(.weekday, from: now) + 5) % 7 == day
        let mins = cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now)

        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(dayNames[day].uppercased()).font(.subheadline.bold()).tracking(0.6)
                    .foregroundStyle(PlanColors.primary(scheme))
                if last < 0 { FreeBox(text: "Brak lekcji") }
                ForEach(0..<(last + 1), id: \.self) { i in
                    let slot = plan.slots[i]
                    let current = isToday && mins >= slot.startMinutes && mins < slot.endMinutes
                    HStack(alignment: .top, spacing: 8) {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("\(slot.nr).").font(.body.bold())
                                .foregroundStyle(current ? PlanColors.primary(scheme) : PlanColors.ink(scheme))
                            Group {
                                Text(slot.start)
                                Text(slot.end)
                            }
                            .font(.caption.weight(current ? .heavy : .regular))
                            .foregroundStyle(current ? PlanColors.primary(scheme) : PlanColors.muted(scheme))
                        }
                        .frame(width: 44, alignment: .trailing)
                        .padding(.top, 4)
                        VStack(spacing: 4) {
                            if cells[i].isEmpty { FreeBox(text: "Wolne") }
                            ForEach(cells[i], id: \.self) { LessonCard(lesson: $0, current: current) }
                        }
                    }
                }
            }
            .padding(16)
        }
    }
}

struct LessonCard: View {
    let lesson: Lesson
    let current: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let info = [
            lesson.teacher.isEmpty ? nil : lesson.teacher,
            lesson.room.isEmpty ? nil : "sala \(lesson.room)",
            lesson.group.flatMap { g in (lesson.groupsOf ?? 1) > 1 ? "grupa \(g) z \(lesson.groupsOf!)" : nil },
        ].compactMap { $0 }.joined(separator: ", ")
        HStack(spacing: 0) {
            PlanColors.stripe(lesson.subject, scheme).frame(width: 6)
            VStack(alignment: .leading, spacing: 2) {
                Text(displaySubject(lesson.subject)).font(.body.bold())
                if !info.isEmpty { Text(info).font(.footnote) }
            }
            .foregroundStyle(PlanColors.ink(scheme))
            .padding(.horizontal, 12).padding(.vertical, 10)
            Spacer(minLength: 0)
        }
        .background(PlanColors.card(lesson.subject, scheme))
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(PlanColors.primary(scheme), lineWidth: current ? 3 : 0))
        .accessibilityElement(children: .combine)
    }
}

struct FreeBox: View {
    let text: String
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Text(text).foregroundStyle(PlanColors.muted(scheme))
            .padding(.horizontal, 12).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(PlanColors.line(scheme), style: StrokeStyle(lineWidth: 1, dash: [4])))
    }
}

/// Pasek „Teraz”: numer trwającej lekcji, przerwa z następną lekcją albo koniec lekcji.
struct NowBanner: View {
    let plan: ClassPlan
    let group: Int?
    let now: Date
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if let t = texts() {
            VStack(alignment: .leading, spacing: 2) {
                Text(t.title).font(.subheadline.bold())
                Text(t.sub).font(.subheadline)
            }
            .foregroundStyle(PlanColors.ink(scheme))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(PlanColors.tone(scheme))
        }
    }

    private func texts() -> (title: String, sub: String)? {
        let cal = Calendar(identifier: .gregorian)
        let day = (cal.component(.weekday, from: now) + 5) % 7
        guard day < plan.days.count else { return nil }
        let minute = cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now)
        guard let st = nowStatus(plan: plan, day: day, group: group, minute: minute) else { return nil }
        func what(_ slot: Int) -> String {
            let ls = plan.lessons(day: day, slot: slot, group: group)
            if ls.isEmpty { return "okienko" }
            return ls.map { displaySubject($0.subject) + ($0.room.isEmpty ? "" : ", sala \($0.room)") }.joined(separator: " / ")
        }
        switch st {
        case let .during(i, left):
            let s = plan.slots[i]
            return ("Teraz: lekcja \(s.nr) (\(s.start)–\(s.end))", "\(what(i)) · do końca \(left) min")
        case let .breakTime(i, to):
            let s = plan.slots[i]
            return ("Przerwa · za \(to) min lekcja \(s.nr)", "\(s.start): \(what(i))")
        case let .before(i, _):
            let s = plan.slots[i]
            return ("Pierwsza lekcja dziś: \(s.nr) o \(s.start)", what(i))
        case .after:
            return ("Koniec lekcji na dziś", "Następne zajęcia w kolejnym dniu planu")
        }
    }
}
