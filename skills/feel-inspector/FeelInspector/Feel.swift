import SwiftUI

// How a control moves, looks and taps back, as plain values. This file ships in every build.
// The inspector that changes them by hand is the other three files, and only test builds have it.
// The folder needs nothing else from the app, so it can be copied into any other.

/// The values behind one control's feel. The defaults in the type are what ships.
protocol Tunable: Codable, Equatable {
    static var knobs: [Knob<Self>] { get }
}

/// A spring, in Apple's own two numbers.
struct SpringFeel: Codable, Equatable {
    var duration: Double
    var bounce: Double = 0

    var animation: Animation { .spring(duration: duration, bounce: bounce) }
}

/// One tap back from the iPhone.
struct HapticFeel: Codable, Equatable {
    enum Kind: String, Codable, CaseIterable { case none, soft, solid, rigid, light, medium, heavy }

    var kind: Kind
    var strength: Double = 1

    var feedback: SensoryFeedback? {
        switch kind {
        case .none: nil
        case .soft: .impact(flexibility: .soft, intensity: strength)
        case .solid: .impact(flexibility: .solid, intensity: strength)
        case .rigid: .impact(flexibility: .rigid, intensity: strength)
        case .light: .impact(weight: .light, intensity: strength)
        case .medium: .impact(weight: .medium, intensity: strength)
        case .heavy: .impact(weight: .heavy, intensity: strength)
        }
    }
}

/// A shadow, or shading inside a shape.
struct ShadowFeel: Codable, Equatable {
    var opacity: Double
    var radius: Double
    var y: Double

    var color: Color { .black.opacity(opacity) }
}

/// Something the inspector can change: a title, and a row for each value under it.
struct Knob<Feel> {
    enum Unit { case plain, points, seconds, percent, degrees }

    enum Control {
        case number(WritableKeyPath<Feel, Double>, ClosedRange<Double>, Unit)
        case haptic(WritableKeyPath<Feel, HapticFeel.Kind>)
        case toggle(WritableKeyPath<Feel, Bool>)
    }

    struct Row {
        let name: String
        let hint: String
        let control: Control
    }

    let title: String
    let rows: [Row]

    static func number(_ title: String, _ path: WritableKeyPath<Feel, Double>, in range: ClosedRange<Double>, unit: Unit = .points, hint: String = "") -> Knob {
        Knob(title: title, rows: [Row(name: "Amount", hint: hint, control: .number(path, range, unit))])
    }

    static func toggle(_ title: String, _ path: WritableKeyPath<Feel, Bool>, hint: String = "") -> Knob {
        Knob(title: title, rows: [Row(name: "On", hint: hint, control: .toggle(path))])
    }

    static func spring(_ title: String, _ path: WritableKeyPath<Feel, SpringFeel>) -> Knob {
        Knob(title: title, rows: [
            Row(name: "Duration", hint: "Lower is snappier, higher is slower", control: .number(path.appending(path: \SpringFeel.duration), 0.05...1.2, .seconds)),
            Row(name: "Bounce", hint: "How far it overshoots. Below zero is heavier", control: .number(path.appending(path: \SpringFeel.bounce), -0.5...0.8, .plain))
        ])
    }

    static func haptic(_ title: String, _ path: WritableKeyPath<Feel, HapticFeel>) -> Knob {
        Knob(title: title, rows: [
            Row(name: "Kind", hint: "What the tap feels like", control: .haptic(path.appending(path: \HapticFeel.kind))),
            Row(name: "Intensity", hint: "How strong the tap is", control: .number(path.appending(path: \HapticFeel.strength), 0...1, .percent))
        ])
    }

    static func shadow(_ title: String, _ path: WritableKeyPath<Feel, ShadowFeel>) -> Knob {
        Knob(title: title, rows: [
            Row(name: "Opacity", hint: "How dark it is. Zero is off", control: .number(path.appending(path: \ShadowFeel.opacity), 0...1, .percent)),
            Row(name: "Radius", hint: "How soft the edge is", control: .number(path.appending(path: \ShadowFeel.radius), 0...40, .points)),
            Row(name: "Y offset", hint: "How far down it falls. Below zero is up", control: .number(path.appending(path: \ShadowFeel.y), -30...30, .points))
        ])
    }
}

/// A control's feel, under the name the inspector shows. Two controls with the same name share their values.
///
///     @Tuned("Shutter") private var feel = ShutterFeel()
@MainActor @propertyWrapper struct Tuned<Feel: Tunable> {
    private let handle: TunedHandle<Feel>

    init(wrappedValue: Feel, _ name: String) { handle = TunedHandle(name: name, shipped: wrappedValue) }

    var wrappedValue: Feel {
        #if (DEBUG || FEEL_INSPECTOR) && !FEEL_INSPECTOR_OFF
        FeelStore.shared.value(handle.name, shipped: handle.shipped)
        #else
        handle.shipped
        #endif
    }

    var projectedValue: TunedHandle<Feel> { handle }
}

struct TunedHandle<Feel: Tunable> {
    let name: String
    /// What's in the code.
    let shipped: Feel
}

extension View {
    /// Lets the inspector find this control. Does nothing in an App Store build.
    @ViewBuilder func tunable<Feel: Tunable>(_ handle: TunedHandle<Feel>) -> some View {
        #if (DEBUG || FEEL_INSPECTOR) && !FEEL_INSPECTOR_OFF
        background { FeelProbe(entry: FeelEntry(handle)).accessibilityHidden(true) }
        #else
        self
        #endif
    }
}
