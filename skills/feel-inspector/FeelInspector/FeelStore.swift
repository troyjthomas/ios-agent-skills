#if (DEBUG || FEEL_INSPECTOR) && !FEEL_INSPECTOR_OFF
import Foundation
import Observation

/// Values changed by hand, on this iPhone only. They stay after a relaunch.
/// Once the code has new defaults for a control, its old changes are dropped, so they never hide what's in the code.
@MainActor @Observable final class FeelStore {
    static let shared = FeelStore()

    private struct Saved: Codable {
        /// The code's defaults when it was changed.
        let shipped: Data
        let value: Data
    }

    private var changed: [String: any Tunable] = [:]
    @ObservationIgnored private var loaded: [String: any Tunable] = [:]
    @ObservationIgnored private var saved: [String: Saved]
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let key = "feelInspector.values"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        saved = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([String: Saved].self, from: $0) } ?? [:]
    }

    func value<Feel: Tunable>(_ name: String, shipped: Feel) -> Feel {
        if let value = changed[name] as? Feel { return value }
        if let value = loaded[name] as? Feel { return value }
        var value = shipped
        if let old = saved[name], old.shipped == Self.data(shipped), let kept = try? JSONDecoder().decode(Feel.self, from: old.value) { value = kept }
        loaded[name] = value
        return value
    }

    func set<Feel: Tunable>(_ name: String, to value: Feel, shipped: Feel) {
        changed[name] = value
        if value == shipped {
            saved[name] = nil
        } else if let old = Self.data(shipped), let new = Self.data(value) {
            saved[name] = Saved(shipped: old, value: new)
        }
        defaults.set(try? JSONEncoder().encode(saved), forKey: key)
    }

    /// Every value by its name in the code, with the old one beside it when it changed. Ready to paste to Claude.
    static func summary<Feel: Tunable>(_ name: String, value: Feel, shipped: Feel) -> String {
        let old = Dictionary(uniqueKeysWithValues: lines(shipped).map { ($0.name, $0.value) })
        let rows = lines(value).map { line in
            let before = old[line.name] ?? line.value
            return before == line.value ? "\(line.name): \(line.value)" : "\(line.name): \(line.value) (was \(before))"
        }
        return (["\(name) (\(Feel.self))"] + rows).joined(separator: "\n")
    }

    private static func lines(_ value: Any, under prefix: String = "") -> [(name: String, value: String)] {
        Mirror(reflecting: value).children.flatMap { child -> [(name: String, value: String)] in
            let name = prefix + (child.label ?? "value")
            if let number = child.value as? Double { return [(name, text(number))] }
            if Mirror(reflecting: child.value).displayStyle == .struct { return lines(child.value, under: name + ".") }
            return [(name, "\(child.value)")]
        }
    }

    /// Always with a point, never a comma, because it goes into code.
    private static func text(_ number: Double) -> String {
        let rounded = (number * 1000).rounded() / 1000
        return rounded == rounded.rounded() ? String(Int(rounded)) : String(rounded)
    }

    private static func data(_ value: some Encodable) -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try? encoder.encode(value)
    }
}
#endif
