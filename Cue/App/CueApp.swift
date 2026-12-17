import CueDomain
import CueServices
import SwiftUI
import UserNotifications

@main struct CueApp: App {
    @State private var model = AppModel.live()
    @Environment(\.scenePhase) private var scenePhase
    private let presenter = ForegroundNotificationPresenter()

    init() {
        UNUserNotificationCenter.current().delegate = presenter
    }

    var body: some Scene {
        WindowGroup {
            HomeView(model: model)
                .task { model.observeCalendarChanges() }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            // Opening Cue or bringing it to the foreground recomputes and reconciles.
            if phase == .active {
                Task { await model.refresh() }
            }
        }
    }
}
