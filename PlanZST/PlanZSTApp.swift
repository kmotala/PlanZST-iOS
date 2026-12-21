import SwiftUI
import UserNotifications

@main
struct PlanZSTApp: App {
    @StateObject private var store = PlanStore()
    @Environment(\.scenePhase) private var phase
    private let notificationDelegate = NotificationDelegate()

    init() {
        UNUserNotificationCenter.current().delegate = notificationDelegate
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .preferredColorScheme(store.theme.colorScheme)
                .task {
                    store.requestNotifications()
                    await store.refresh()
                }
        }
        .onChange(of: phase) { _, p in
            if p == .active {
                Task {
                    await store.updateNotificationStatus()
                    await store.refresh()
                }
            }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: PlanStore
    var body: some View {
        if store.className == nil {
            NavigationStack { ClassPickerView(firstRun: true) }
        } else {
            TimetableView()
        }
    }
}
