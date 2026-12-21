import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: PlanStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        NavigationStack {
            Form {
                Section("Klasa") {
                    NavigationLink {
                        ClassPickerView(firstRun: false)
                    } label: {
                        LabeledContent("Klasa", value: store.className ?? "wybierz")
                    }
                }
                Section {
                    Picker("Grupa", selection: Binding(get: { store.group ?? 0 }, set: { store.group = $0 == 0 ? nil : $0 })) {
                        Text("Wszystkie").tag(0)
                        ForEach(1...max(store.plan?.maxGroups ?? 2, 2), id: \.self) { Text("Grupa \($0)").tag($0) }
                    }
                    .pickerStyle(.segmented)
                } header: { Text("Grupa") } footer: {
                    Text("Lekcje dzielone na grupy (np. j.angielski-1/2) pokażą się tylko dla wybranej grupy.")
                }
                Section("Motyw") {
                    Picker("Motyw", selection: $store.theme) {
                        ForEach(ThemeMode.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Section {
                    Toggle("Przypomnienia przed lekcją", isOn: $store.remindersEnabled)
                    Stepper(value: $store.reminderMinutes, in: reminderMinutesRange) {
                        LabeledContent("Ile minut przed lekcją", value: "\(store.reminderMinutes) min")
                    }
                    .disabled(!store.remindersEnabled)
                    Picker("Szybki wybór", selection: $store.reminderMinutes) {
                        ForEach(Array(Set([5, defaultReminderMinutes, 15, store.reminderMinutes])).sorted(), id: \.self) { m in
                            Text(m == defaultReminderMinutes ? "\(m) (domyślnie)" : "\(m)").tag(m)
                        }
                    }
                    .pickerStyle(.segmented)
                    .disabled(!store.remindersEnabled)
                    if store.remindersEnabled {
                        if store.notificationsAllowed == false {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Powiadomienia dla Plan ZST są wyłączone, więc przypomnienia się nie pokażą.")
                                    .font(.subheadline)
                                Button("Włącz powiadomienia") {
                                    if let url = Reminders.settingsURL { UIApplication.shared.open(url) }
                                }
                            }
                        } else if store.notificationsAllowed == nil {
                            Button("Zezwól na powiadomienia") { store.requestNotifications() }
                        }
                        LabeledContent("Następne", value: store.nextReminderText ?? "brak (pobierz plan klasy)")
                            .font(.subheadline)
                        LabeledContent("Zaplanowane w tym tygodniu", value: "\(store.scheduledCount)")
                            .font(.subheadline)
                    }
                } header: { Text("Przypomnienia") } footer: {
                    Text("Powiadomienie pokaże przedmiot i salę. Przypomnienia działają też przy zamkniętej aplikacji; po zmianie planu wystarczy ją raz otworzyć.")
                }
                Section {
                    Picker("Dźwięk", selection: $store.sound) {
                        ForEach(ReminderSound.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                    .onChange(of: store.sound) { _, s in s.preview() }
                    Button("Wyślij testowe powiadomienie (za 5 s)") { store.sendTestNotification() }
                        .disabled(store.notificationsAllowed == false)
                } header: { Text("Dźwięk powiadomienia") } footer: {
                    Text("iOS nie pozwala aplikacjom używać dzwonków z telefonu, dlatego do wyboru są dźwięki wbudowane w aplikację. Wibracja zależy od ustawień iPhone’a (Dźwięki i haptyka).")
                }
                Section("Źródło planu") {
                    Toggle("Używaj aktualnego planu szkoły (zawsze najnowszy)", isOn: $store.autoPlanURL)
                    if store.autoPlanURL {
                        Text(PlanStore.currentPlanURL).font(.footnote).foregroundStyle(PlanColors.muted(scheme))
                    } else {
                        TextField("Adres planu (Optivum)", text: $store.planURL)
                            .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                    Button("Pobierz plan teraz") { Task { await store.refresh() } }
                }
                if let e = store.error { Section { Text(e).foregroundStyle(.red) } }
            }
            .navigationTitle("Ustawienia")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Gotowe") { dismiss() } } }
        }
        .tint(PlanColors.primary(scheme))
    }
}

struct ClassPickerView: View {
    @EnvironmentObject var store: PlanStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    let firstRun: Bool
    /// true = tylko podgląd planu innej klasy (bez zmiany klasy ucznia)
    var browse = false

    var body: some View {
        ScrollView {
            if store.loading { ProgressView().padding() }
            if let e = store.error { Text(e).foregroundStyle(.red).padding() }
            if browse {
                Text("Wybierz klasę, aby zobaczyć jej plan. Twoja klasa i przypomnienia się nie zmienią.")
                    .font(.subheadline).foregroundStyle(PlanColors.muted(scheme))
                    .frame(maxWidth: .infinity, alignment: .leading).padding([.horizontal, .top], 16)
            }
            if store.classes.isEmpty && !store.loading {
                Button("Pobierz listę klas") { Task { await store.refresh() } }.padding()
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 8)], spacing: 8) {
                ForEach(store.classes) { c in
                    let selected = c.name == (browse ? store.browsingName ?? store.className : store.className)
                    Button {
                        if browse { Task { await store.browse(c) } } else { store.selectClass(c) }
                        if !firstRun { dismiss() }
                    } label: {
                        Text(c.name).font(.body.weight(.medium))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(selected ? PlanColors.primary(scheme) : PlanColors.background(scheme))
                            .foregroundStyle(selected ? Color.white : PlanColors.ink(scheme))
                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(PlanColors.line(scheme)))
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
        }
        .navigationTitle(browse ? "Plan innej klasy" : firstRun ? "Wybierz swoją klasę" : "Klasa")
        .toolbar {
            if browse { ToolbarItem(placement: .cancellationAction) { Button("Zamknij") { dismiss() }.tint(.white) } }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(PlanColors.header(scheme), for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }
}
