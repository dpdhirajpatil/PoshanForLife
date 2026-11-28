import SwiftUI

/// IOS-19: edit an existing report (Practitioner/Admin only; the caller gates
/// it by role). Title, notes, status, and for INBODY reports the same
/// editable value list as IOS-10's review screen. Saves with
/// `PATCH /reports/{id}`, sending only what changed.
struct EditReportView: View {

    @StateObject private var viewModel: EditReportViewModel
    let onSaved: (ReportDetail) -> Void

    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focusedField: Field?

    private enum Field { case title, notes }

    init(report: ReportDetail, repository: ReportsRepository, onSaved: @escaping (ReportDetail) -> Void) {
        _viewModel = StateObject(wrappedValue: EditReportViewModel(report: report, repository: repository))
        self.onSaved = onSaved
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    titleField
                    notesField
                    statusPicker

                    if viewModel.isInBody {
                        Text("Body composition")
                            .font(.displayFont(.semibold, size: 16))
                            .foregroundStyle(theme.onBackground)
                            .padding(.top, 4)
                        Text("Tap a value to correct it. Saving changed values also updates the patient's health record.")
                            .font(.bodyFont(size: 12))
                            .foregroundStyle(theme.onBackground.opacity(0.65))
                        EditableInBodyFieldList(data: $viewModel.editedData)
                    }

                    if case .failure(let message) = viewModel.saveState {
                        Text(message)
                            .font(.bodyFont(size: 13))
                            .foregroundStyle(theme.error)
                            .accessibilityIdentifier("edit-report-error")
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(theme.background.ignoresSafeArea())
            .navigationTitle("Edit report")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(viewModel.saveState == .saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if viewModel.saveState == .saving {
                        ProgressView()
                    } else {
                        Button("Save") {
                            focusedField = nil
                            Task {
                                if let saved = await viewModel.save() {
                                    onSaved(saved)
                                    dismiss()
                                }
                            }
                        }
                        .disabled(!viewModel.canSave)
                        .accessibilityIdentifier("save-report-edit")
                    }
                }
            }
            .interactiveDismissDisabled(viewModel.saveState == .saving)
        }
    }

    private var titleField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Title")
                .font(.bodyFont(size: 13))
                .foregroundStyle(theme.onBackground.opacity(0.7))
            TextField("Report title", text: $viewModel.title)
                .font(.bodyFont(size: 15))
                .focused($focusedField, equals: .title)
                .padding(12)
                .background(theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityIdentifier("edit-report-title")
            if let error = viewModel.titleError {
                Text(error)
                    .font(.bodyFont(size: 12))
                    .foregroundStyle(theme.error)
            }
        }
    }

    private var notesField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Notes")
                .font(.bodyFont(size: 13))
                .foregroundStyle(theme.onBackground.opacity(0.7))
            TextEditor(text: $viewModel.notes)
                .font(.bodyFont(size: 15))
                .focused($focusedField, equals: .notes)
                .frame(minHeight: 100)
                .padding(8)
                .scrollContentBackground(.hidden)
                .background(theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityIdentifier("edit-report-notes")
        }
    }

    private var statusPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Status")
                .font(.bodyFont(size: 13))
                .foregroundStyle(theme.onBackground.opacity(0.7))
            Picker("Status", selection: $viewModel.status) {
                ForEach(ReportStatus.allCases) { status in
                    Text(status.label).tag(status)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("edit-report-status")
        }
    }
}
