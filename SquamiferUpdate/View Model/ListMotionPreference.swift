// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit

enum ListMotionPreference {
    static let key = "AnimateApplicationList"
    static var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
    static func allowsTransition(enabled: Bool, reduceMotion: Bool, lowPower: Bool) -> Bool {
        enabled && !reduceMotion && !lowPower
    }
    static var allowsTransition: Bool {
        allowsTransition(enabled: isEnabled, reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
                         lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
    }
}
