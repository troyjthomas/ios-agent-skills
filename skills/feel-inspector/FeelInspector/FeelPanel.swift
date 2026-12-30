#if (DEBUG || FEEL_INSPECTOR) && !FEEL_INSPECTOR_OFF
import SwiftUI
import UIKit

/// One control, as the inspector sees it, whatever its values are.
@MainActor struct FeelEntry {
    enum Control {
        /// The text reads the store itself. A binding made once can keep showing its first value.
        case number(Binding<Double>, ClosedRange<Double>, text: () -> String)
        case haptic(Binding<HapticFeel.Kind>)
        case toggle(Binding<Bool>)
    }

    struct Row: Identifiable {
        let id: Int
        let name: String
        let hint: String
        let control: Control
    }

    struct Section: Identifiable {
        let id: Int
        let title: String
        let rows: [Row]
    }

    let name: String
    let sections: [Section]
    let isChanged: () -> Bool
    let reset: () -> Void
    let summary: () -> String

    init<Feel: Tunable>(_ handle: TunedHandle<Feel>) {
        let store = FeelStore.shared, name = handle.name, shipped = handle.shipped

        func binding<Value>(_ path: WritableKeyPath<Feel, Value>, _ clean: @escaping (Value) -> Value = { $0 }) -> Binding<Value> {
            Binding {
                store.value(name, shipped: shipped)[keyPath: path]
            } set: { new in
                var value = store.value(name, shipped: shipped)
                value[keyPath: path] = clean(new)
                store.set(name, to: value, shipped: shipped)
            }
        }

        self.name = name
        sections = Feel.knobs.enumerated().map { index, knob in
            Section(id: index, title: knob.title, rows: knob.rows.enumerated().map { index, row in
                let control: Control = switch row.control {
                case .number(let path, let range, let unit):
                    // Points and degrees move in halves, the rest in hundredths, so a copied value is a clean one.
                    .number(binding(path) { new in
                        let steps: Double = unit == .points || unit == .degrees ? 2 : 100
                        return (new * steps).rounded() / steps
                    }, range, text: { Self.text(store.value(name, shipped: shipped)[keyPath: path], unit) })
                case .haptic(let path): .haptic(binding(path))
                case .toggle(let path): .toggle(binding(path))
                }
                return Row(id: index, name: row.name, hint: row.hint, control: control)
            })
        }
        isChanged = { store.value(name, shipped: shipped) != shipped }
        reset = { store.set(name, to: shipped, shipped: shipped) }
        summary = { FeelStore.summary(name, value: store.value(name, shipped: shipped), shipped: shipped) }
    }

    private static func text<Feel>(_ value: Double, _ unit: Knob<Feel>.Unit) -> String {
        switch unit {
        case .plain: value.formatted(.number.precision(.fractionLength(2)))
        case .points: value.formatted(.number.precision(.fractionLength(0...1))) + " pt"
        case .seconds: value.formatted(.number.precision(.fractionLength(2))) + " s"
        case .percent: value.formatted(.percent.precision(.fractionLength(0)))
        case .degrees: value.formatted(.number.precision(.fractionLength(0...1))) + "°"
        }
    }

    /// About how tall the panel wants to be.
    var height: CGFloat { 84 + sections.reduce(0) { $0 + 40 + CGFloat($1.rows.count) * 76 } }
}

/// The values of the control that's selected, or a short bar when there isn't one yet.
/// None of its words are for people who use the app, so they stay out of the string catalog.
struct FeelPanel: View {
    let entry: FeelEntry?
    let onClose: () -> Void

    @State private var hasCopied = false

    var body: some View {
        VStack(spacing: 0) {
            header
            if let entry {
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        ForEach(entry.sections) { section(for: $0) }
                    }
                    .padding(16)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(.regularMaterial, in: .rect(cornerRadius: 26))
        .clipShape(.rect(cornerRadius: 26))
        .tint(.white)
        .foregroundStyle(.primary)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .task(id: hasCopied) {
            guard hasCopied else { return }
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { hasCopied = false }
        }
    }

    private var header: some View {
        HStack(spacing: 4) {
            Text(verbatim: entry?.name ?? "")
                .font(.headline)
                .lineLimit(1)
            Spacer(minLength: 8)
            if let entry {
                icon("arrow.counterclockwise", "Reset", action: entry.reset)
                    .disabled(!entry.isChanged())
                    .opacity(entry.isChanged() ? 1 : 0.3)
                icon(hasCopied ? "checkmark" : "doc.on.doc", "Copy values") {
                    UIPasteboard.general.string = entry.summary()
                    hasCopied = true
                }
            }
            icon("xmark", "Close", action: onClose)
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .frame(height: 56)
    }

    private func icon(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .medium))
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: label))
    }

    private func section(for section: FeelEntry.Section) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: section.title)
                .font(.subheadline.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            ForEach(section.rows) { row($0) }
        }
    }

    @ViewBuilder private func row(_ row: FeelEntry.Row) -> some View {
        switch row.control {
        case .number(let value, let range, let text):
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    names(row)
                    Spacer(minLength: 8)
                    Text(verbatim: text()).font(.footnote.monospaced())
                }
                Slider(value: value, in: range) { Text(verbatim: row.name) }
            }
        case .haptic(let kind):
            HStack {
                names(row)
                Spacer(minLength: 8)
                Picker(selection: kind) {
                    ForEach(HapticFeel.Kind.allCases, id: \.self) { Text(verbatim: $0.rawValue.capitalized).tag($0) }
                } label: {
                    Text(verbatim: row.name)
                }
                .labelsHidden()
            }
        case .toggle(let isOn):
            Toggle(isOn: isOn) { names(row) }
        }
    }

    private func names(_ row: FeelEntry.Row) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: row.name).font(.footnote.weight(.medium))
            if !row.hint.isEmpty { Text(verbatim: row.hint).font(.caption2).foregroundStyle(.secondary) }
        }
    }
}
#endif
