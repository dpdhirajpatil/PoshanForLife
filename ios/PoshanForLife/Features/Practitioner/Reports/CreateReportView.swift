import SwiftUI

/// IOS-19: manually create a LAB, PRESCRIPTION or OTHER report for a patient
/// (Practitioner/Admin only). INBODY is never offered: it only comes from the
/// camera + AI pipeline. Saves with `POST /reports`; the backend stores the
/// report as `done`, with no file.
struct CreateReportView: View {

    let patientId: String
    let patientName: String
    let repository: ReportsRepository
    let onCreated: (ReportDetail) -> Void

    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focusedField: Field?

    @State private var title = ""
    @State private var type: ReportType = .lab
    @State private var notes = ""
    @State private var saving = false
    @State private var errorMessage: String?

    private enum Field { case title, notes }

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    labeled("Patient") {
                        Text(patientName)
                            .font(.bodyFont(size: 15))
                            .foregroundStyle(theme.onSurface)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(theme.surface.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    labeled("Title") {
                        TextField("e.g. Lipid profile", text: $title)
                            .font(.bodyFont(size: 15))
                            .focused($focusedField, equals: .title)
                            .padding(12)
                            .background(theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .accessibilityIdentifier("create-report-title")
                    }

                    labeled("Type") {
                        Picker("Type", selection: $type) {
                            ForEach(ReportType.manualTypes) { type in
                                Text(type.label).tag(type)
                            }
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("create-report-type")
                    }

                    labeled("Notes (optional)") {
                        TextEditor(text: $notes)
                            .font(.bodyFont(size: 15))
                            .focused($focusedField, equals: .notes)
                            .frame(minHeight: 120)
                            .padding(8)
                            .scrollContentBackground(.hidden)
                            .background(theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .accessibilityIdentifier("create-report-notes")
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.bodyFont(size: 13))
                            .foregroundStyle(theme.error)
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(theme.background.ignoresSafeArea())
            .navigationTitle("New report")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if saving {
                        ProgressView()
                    } else {
                        Button("Create") {
                            focusedField = nil
                            Task { await create() }
                        }
                        .disabled(trimmedTitle.isEmpty)
                        .accessibilityIdentifier("create-report-save")
                    }
                }
            }
            .interactiveDismissDisabled(saving)
        }
    }

    private func labeled<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.bodyFont(size: 13))
                .foregroundStyle(theme.onBackground.opacity(0.7))
            content()
        }
    }

    private func create() async {
        guard !trimmedTitle.isEmpty else { return }
        saving = true
        errorMessage = nil
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let result = await repository.createReport(CreateReportRequest(
            patientId: patientId,
            title: trimmedTitle,
            type: type.rawValue,
            notes: trimmedNotes.isEmpty ? nil : trimmedNotes
        ))
        saving = false
        switch result {
        case .success(let report):
            onCreated(report)
            dismiss()
        case .failure(let error):
            errorMessage = error.message
        }
    }
}
