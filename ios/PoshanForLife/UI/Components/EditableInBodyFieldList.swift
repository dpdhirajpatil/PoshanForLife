import SwiftUI

/// The grouped, tap-to-edit list of the 20 InBody values. Shared by IOS-10's
/// upload review screen and IOS-19's edit-report screen; mirrors Android's
/// `EditableParsedDataList`. Groups come from `ReportFieldGroups`.
struct EditableInBodyFieldList: View {
    @Binding var data: InBodyData

    var body: some View {
        ForEach(ReportFieldGroups.all) { group in
            EditableInBodyFieldGroupCard(group: group, data: $data)
        }
    }
}

private struct EditableInBodyFieldGroupCard: View {
    let group: FieldGroupSpec
    @Binding var data: InBodyData
    @Environment(\.appTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(group.title)
                .font(.displayFont(.semibold, size: 18))
                .foregroundStyle(theme.onSurface)
                .padding(.bottom, 6)

            ForEach(group.fields) { field in
                EditableInBodyFieldRow(spec: field, data: $data)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct EditableInBodyFieldRow: View {
    let spec: FieldSpec
    @Binding var data: InBodyData

    @Environment(\.appTheme) private var theme
    @FocusState private var focused: Bool
    @State private var isEditing = false
    @State private var text = ""

    var body: some View {
        HStack {
            Text(spec.label)
                .font(.bodyFont(size: 14))
                .foregroundStyle(theme.onSurface.opacity(0.75))
            Spacer()
            if isEditing {
                TextField(spec.unit, text: $text)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .focused($focused)
                    .frame(width: 110)
                    .accessibilityIdentifier("inbody-field-\(spec.key)")
                    // Applied on every keystroke, not only when focus leaves:
                    // a Save tapped while the keyboard is still up must not
                    // send the old value (the same trap AN-19 hit on Android).
                    .onChange(of: text) { apply($0) }
                    .onSubmit { isEditing = false }
                    .onChange(of: focused) { isFocused in
                        if !isFocused { isEditing = false }
                    }
            } else {
                Button {
                    text = data.value(for: spec.key).map(formatted) ?? ""
                    isEditing = true
                    focused = true
                } label: {
                    Text(displayValue)
                        .font(.displayFont(.semibold, size: 15))
                        .foregroundStyle(theme.onSurface)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("inbody-value-\(spec.key)")
            }
        }
        .padding(.vertical, 6)
    }

    private var displayValue: String {
        guard let value = data.value(for: spec.key) else { return "—" }
        let text = formatted(value)
        return spec.unit.isEmpty ? text : "\(text) \(spec.unit)"
    }

    private func formatted(_ value: Double) -> String {
        spec.isInt
            ? String(Int(value))
            : String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    /// Empty clears the value. Unparseable input (e.g. a lone ".") is ignored
    /// rather than wiping the value already there. Accepts a comma decimal
    /// separator too, which some locales' decimal pads produce.
    private func apply(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        if trimmed.isEmpty {
            data.setValue(nil, for: spec.key)
        } else if let value = Double(trimmed) {
            data.setValue(value, for: spec.key)
        }
    }
}
