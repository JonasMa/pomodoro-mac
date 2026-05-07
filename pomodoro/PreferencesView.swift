import SwiftUI

struct PreferencesView: View {
    @ObservedObject var store: PreferencesStore

    var body: some View {
        Form {
            Section("Durations") {
                Stepper(
                    "Work: \(store.workDuration / 60) min",
                    value: Binding(
                        get: { store.workDuration / 60 },
                        set: { store.workDuration = $0 * 60 }
                    ),
                    in: PreferencesStore.workRange
                )

                Stepper(
                    "Short break: \(store.shortBreakDuration / 60) min",
                    value: Binding(
                        get: { store.shortBreakDuration / 60 },
                        set: { store.shortBreakDuration = $0 * 60 }
                    ),
                    in: PreferencesStore.shortBreakRange
                )

                Stepper(
                    "Long break: \(store.longBreakDuration / 60) min",
                    value: Binding(
                        get: { store.longBreakDuration / 60 },
                        set: { store.longBreakDuration = $0 * 60 }
                    ),
                    in: PreferencesStore.longBreakRange
                )
            }

            Section {
                Toggle("Play sound at end of break", isOn: $store.soundEnabled)
            }
        }
        .padding()
        .frame(minWidth: 320)
    }
}
