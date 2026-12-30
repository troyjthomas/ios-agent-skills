import SwiftUI

/// One button style for the whole app. Every button that uses it can be tuned.
///
///     Button("Save", action: save).buttonStyle(FeelButtonStyle("Save button"))
///
/// Buttons with the same name share their values, so use one name for a kind of button.
struct FeelButtonStyle: ButtonStyle {
    let name: String
    let feel: PressFeel

    init(_ name: String, _ feel: PressFeel = PressFeel()) {
        self.name = name
        self.feel = feel
    }

    func makeBody(configuration: Configuration) -> some View {
        PressedLabel(name: name, shipped: feel, configuration: configuration)
    }
}

/// A view of its own, so it updates while its values change.
private struct PressedLabel: View {
    let configuration: ButtonStyleConfiguration
    @Tuned private var feel: PressFeel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(name: String, shipped: PressFeel, configuration: ButtonStyleConfiguration) {
        self.configuration = configuration
        _feel = Tuned(wrappedValue: shipped, name)
    }

    var body: some View {
        let isPressed = configuration.isPressed
        configuration.label
            .opacity(isPressed ? 1 - feel.dim : 1)
            .shadow(color: feel.shadow.color, radius: isPressed ? feel.shadow.radius / 2 : feel.shadow.radius, y: isPressed ? feel.shadow.y / 2 : feel.shadow.y)
            .scaleEffect(isPressed && !reduceMotion ? feel.scale : 1)
            .offset(y: isPressed && !reduceMotion ? feel.sink : 0)
            .animation(reduceMotion ? nil : (isPressed ? feel.press : feel.release).animation, value: isPressed)
            .sensoryFeedback(trigger: isPressed) { _, isPressed in isPressed ? feel.haptic.feedback : nil }
            .tunable($feel)
    }
}

struct PressFeel: Tunable {
    var press = SpringFeel(duration: 0.15)
    var release = SpringFeel(duration: 0.3, bounce: 0.2)
    var scale = 0.97
    var sink = 0.0
    var dim = 0.0
    var shadow = ShadowFeel(opacity: 0, radius: 8, y: 4)
    var haptic = HapticFeel(kind: .none, strength: 0.6)

    static var knobs: [Knob<PressFeel>] {
        [
            .spring("Press", \.press),
            .spring("Release", \.release),
            .number("Scale while pressed", \.scale, in: 0.8...1.1, unit: .percent, hint: "100% doesn't shrink"),
            .number("Sink while pressed", \.sink, in: 0...12, hint: "How far down it moves"),
            .number("Dim while pressed", \.dim, in: 0...0.6, unit: .percent),
            .shadow("Shadow", \.shadow),
            .haptic("Press haptic", \.haptic)
        ]
    }
}
