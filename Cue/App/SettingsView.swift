import CueDomain
import CueServices
import SwiftUI
import UIKit

struct SettingsView: View {
    let model: AppModel
    @State private var addingPlace = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            Form {
                shiftsSection
                placesSection
                gettingReadySection
                notificationsSection
                statusSection
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $addingPlace) { AddPlaceView(model: model) }
        }
    }

    // MARK: Shifts

    @ViewBuilder private var shiftsSection: some View {
        Section {
            switch model.reading {
            case .accessNotRequested:
                Button("Allow Calendar Access") { Task { await model.requestCalendarAccess() } }
            case .accessDenied:
                Text("Calendar access is off.")
                Button("Open Settings") { openSystemSettings() }
            default:
                Picker("Shift calendar", selection: calendarSelection) {
                    if model.settings.shiftCalendarID == nil || model.shiftCalendarName == nil {
                        Text("None").tag(String?.none)
                    }
                    ForEach(model.calendarChoices) { choice in
                        Text("\(choice.name) (\(choice.account))").tag(Optional(choice.id))
                    }
                }
            }
        } header: {
            Text("Shifts")
        } footer: {
            Text(
                "Every timed event in this calendar is a shift. Other calendars and all-day events are ignored. Cue looks 14 days ahead."
            )
        }
    }

    private var calendarSelection: Binding<String?> {
        Binding(
            get: { model.shiftCalendarName == nil ? nil : model.settings.shiftCalendarID },
            set: { id in if let id { model.pickShiftCalendar(id) } })
    }

    // MARK: Places

    @ViewBuilder private var placesSection: some View {
        Section {
            ForEach(model.settings.places) { place in
                NavigationLink {
                    PlaceEditor(model: model, place: place)
                } label: {
                    LabeledContent {
                        Text("\(place.commuteMinutes) min").monospacedDigit()
                    } label: {
                        Text(place.name.isEmpty ? "Unnamed place" : place.name)
                    }
                }
            }
            Button("Add Place") { addingPlace = true }
            Picker("Default place", selection: defaultPlaceSelection) {
                ForEach(model.settings.places) { place in
                    Text(place.name.isEmpty ? "Unnamed place" : place.name).tag(place.id)
                }
            }
        } header: {
            Text("Places and commutes")
        } footer: {
            Text(
                "A shift uses a saved place when its event location contains the place's name. Otherwise it uses the default place, and the Why? says so."
            )
        }
    }

    private var defaultPlaceSelection: Binding<UUID> {
        Binding(get: { model.settings.defaultPlaceID }, set: { id in model.update { $0.defaultPlaceID = id } })
    }

    // MARK: Getting ready

    private var gettingReadySection: some View {
        Section {
            Stepper(value: minutes(\.prepBufferMinutes), in: CueSettings.minuteRange, step: 5) {
                LabeledContent("Prep buffer", value: "\(model.settings.prepBufferMinutes) min")
            }
            Stepper(value: minutes(\.wakeRunwayMinutes), in: CueSettings.minuteRange, step: 5) {
                LabeledContent("Wake-up runway", value: "\(model.settings.wakeRunwayMinutes) min")
            }
        } header: {
            Text("Getting ready")
        } footer: {
            Text(
                "Leave = shift start − commute. Start getting ready = leave − prep buffer. Wake up = start getting ready − wake-up runway."
            )
        }
    }

    private func minutes(_ keyPath: WritableKeyPath<CueSettings, Int>) -> Binding<Int> {
        Binding(
            get: { model.settings[keyPath: keyPath] }, set: { value in model.update { $0[keyPath: keyPath] = value } })
    }

    // MARK: Notifications

    @ViewBuilder private var notificationsSection: some View {
        Section {
            switch model.notificationPermission {
            case .notAsked:
                LabeledContent("Notifications", value: "Not set up")
                Button("Turn On Notifications") { Task { await model.requestNotifications() } }
            case .allowed(let timeSensitive):
                LabeledContent("Notifications", value: "On")
                LabeledContent("Time Sensitive", value: timeSensitive ? "On" : "Off")
                if !timeSensitive {
                    Button("Open Settings") { openSystemSettings() }
                }
            case .denied:
                LabeledContent("Notifications", value: "Off")
                Button("Open Settings") { openSystemSettings() }
            }
        } header: {
            Text("Notifications")
        } footer: {
            Text(
                "For each shift, Cue sends “Start getting ready” and “Leave now”. They are Time Sensitive, so a Focus doesn't hide them."
            )
        }
    }

    // MARK: Status

    private var statusSection: some View {
        Section {
            LabeledContent("Last checked", value: model.lastChecked.map(checkedText) ?? "Not yet")
            LabeledContent("Notifications queued", value: model.queuedCount.map(String.init) ?? "Unknown")
            if let problem = model.problem {
                Text(problem).foregroundStyle(.secondary)
            }
        } header: {
            Text("Status")
        } footer: {
            Text(
                "Cue checks your shift calendar when you open it, when you change a setting, and when the calendar changes while Cue is open. A shift added while Cue is closed gets notifications the next time you open Cue."
            )
        }
    }

    private func checkedText(_ date: Date) -> String {
        let text = model.engine.text
        return "\(text.relativeDay(date, now: model.clock.now()).capitalized) \(text.time(date))"
    }

    private func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }
}

struct PlaceEditor: View {
    let model: AppModel
    let place: Place
    @State private var name: String
    @State private var commute: Int
    @Environment(\.dismiss) private var dismiss

    init(model: AppModel, place: Place) {
        self.model = model
        self.place = place
        _name = State(initialValue: place.name)
        _commute = State(initialValue: place.commuteMinutes)
    }

    private var isDefault: Bool { model.settings.defaultPlaceID == place.id }

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $name)
                    .onSubmit(saveName)
                Stepper(value: $commute, in: CueSettings.minuteRange) {
                    LabeledContent("Commute", value: "\(commute) min")
                }
                .onChange(of: commute) { _, value in
                    model.update { settings in
                        if let index = settings.places.firstIndex(where: { $0.id == place.id }) {
                            settings.places[index].commuteMinutes = value
                        }
                    }
                }
            } footer: {
                Text("Shifts whose event location contains this name use this commute.")
            }
            Section {
                if isDefault {
                    Text("This is the default place.").foregroundStyle(.secondary)
                } else {
                    Button("Make Default Place") { model.update { $0.defaultPlaceID = place.id } }
                    Button("Delete Place", role: .destructive) {
                        model.update { $0.places.removeAll { $0.id == place.id } }
                        dismiss()
                    }
                }
            }
        }
        .navigationTitle(name.isEmpty ? "Place" : name)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear(perform: saveName)
    }

    private func saveName() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }  // an empty name is not saved
        model.update { settings in
            if let index = settings.places.firstIndex(where: { $0.id == place.id }) {
                settings.places[index].name = trimmed
            }
        }
    }
}

struct AddPlaceView: View {
    let model: AppModel
    @State private var name = ""
    @State private var commute = CueSettings.defaultCommuteMinutes
    @Environment(\.dismiss) private var dismiss

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                Stepper(value: $commute, in: CueSettings.minuteRange) {
                    LabeledContent("Commute", value: "\(commute) min")
                }
            }
            .navigationTitle("New Place")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        model.update { $0.places.append(Place(name: trimmed, commuteMinutes: commute)) }
                        dismiss()
                    }
                    .disabled(trimmed.isEmpty)
                }
            }
        }
    }
}
