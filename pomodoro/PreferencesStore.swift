import Combine
import Foundation

protocol PreferencesStoring: AnyObject {
    var workDuration: Int { get set }
    var shortBreakDuration: Int { get set }
    var longBreakDuration: Int { get set }
    var soundEnabled: Bool { get set }
    var onChange: (() -> Void)? { get set }
}

final class PreferencesStore: ObservableObject, PreferencesStoring {
    static let defaultWorkDuration = 25 * 60
    static let defaultShortBreakDuration = 5 * 60
    static let defaultLongBreakDuration = 15 * 60

    static let workRange = 1 ... 90
    static let shortBreakRange = 1 ... 60
    static let longBreakRange = 1 ... 60

    var workDuration: Int {
        get { storedWorkDuration }
        set {
            let clamped = Self.clampDuration(newValue, minutesRange: Self.workRange)
            guard storedWorkDuration != clamped else { return }
            storedWorkDuration = clamped
            defaults.set(clamped, forKey: Keys.work)
            onChange?()
        }
    }

    var shortBreakDuration: Int {
        get { storedShortBreakDuration }
        set {
            let clamped = Self.clampDuration(newValue, minutesRange: Self.shortBreakRange)
            guard storedShortBreakDuration != clamped else { return }
            storedShortBreakDuration = clamped
            defaults.set(clamped, forKey: Keys.short)
            onChange?()
        }
    }

    var longBreakDuration: Int {
        get { storedLongBreakDuration }
        set {
            let clamped = Self.clampDuration(newValue, minutesRange: Self.longBreakRange)
            guard storedLongBreakDuration != clamped else { return }
            storedLongBreakDuration = clamped
            defaults.set(clamped, forKey: Keys.long)
            onChange?()
        }
    }

    var soundEnabled: Bool {
        get { storedSoundEnabled }
        set {
            guard storedSoundEnabled != newValue else { return }
            storedSoundEnabled = newValue
            defaults.set(newValue, forKey: Keys.sound)
            onChange?()
        }
    }

    var onChange: (() -> Void)?

    private let defaults: UserDefaults
    @Published private var storedWorkDuration: Int
    @Published private var storedShortBreakDuration: Int
    @Published private var storedLongBreakDuration: Int
    @Published private var storedSoundEnabled: Bool

    private enum Keys {
        static let work = "workDuration"
        static let short = "shortBreakDuration"
        static let long = "longBreakDuration"
        static let sound = "soundEnabled"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        storedWorkDuration = Self.readDuration(
            defaults,
            key: Keys.work,
            fallback: Self.defaultWorkDuration,
            minutesRange: Self.workRange
        )
        storedShortBreakDuration = Self.readDuration(
            defaults,
            key: Keys.short,
            fallback: Self.defaultShortBreakDuration,
            minutesRange: Self.shortBreakRange
        )
        storedLongBreakDuration = Self.readDuration(
            defaults,
            key: Keys.long,
            fallback: Self.defaultLongBreakDuration,
            minutesRange: Self.longBreakRange
        )
        storedSoundEnabled = defaults.object(forKey: Keys.sound) as? Bool ?? true
    }

    private static func readDuration(
        _ defaults: UserDefaults,
        key: String,
        fallback: Int,
        minutesRange: ClosedRange<Int>
    ) -> Int {
        guard let raw = defaults.object(forKey: key) as? Int else {
            return fallback
        }

        return clampDuration(raw, minutesRange: minutesRange)
    }

    private static func clampDuration(_ seconds: Int, minutesRange: ClosedRange<Int>) -> Int {
        let minSeconds = minutesRange.lowerBound * 60
        let maxSeconds = minutesRange.upperBound * 60
        return min(max(seconds, minSeconds), maxSeconds)
    }
}
