import Foundation

/// Backs `EditReportView` (IOS-19, Practitioner/Admin only). Mirrors Android's
/// AN-19 `EditReportViewModel`.
@MainActor
final class EditReportViewModel: ObservableObject {

    enum SaveState: Equatable {
        case idle, saving
        case failure(String)
    }

    let original: ReportDetail
    private let repository: ReportsRepository

    @Published var title: String
    @Published var notes: String
    @Published var status: ReportStatus
    @Published var editedData: InBodyData
    @Published private(set) var saveState: SaveState = .idle

    private let originalData: InBodyData

    init(report: ReportDetail, repository: ReportsRepository) {
        self.original = report
        self.repository = repository
        title = report.title
        notes = report.notes ?? ""
        status = report.parsedStatus ?? .done
        originalData = report.parsedData ?? InBodyData()
        editedData = report.parsedData ?? InBodyData()
    }

    /// Only INBODY reports carry the 20 body-composition values.
    var isInBody: Bool { original.isInBody }

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedNotes: String { notes.trimmingCharacters(in: .whitespacesAndNewlines) }

    var titleError: String? { trimmedTitle.isEmpty ? "Title is required" : nil }

    var hasChanges: Bool { request() != nil }

    var canSave: Bool { titleError == nil && hasChanges && saveState != .saving }

    /// Only changed fields are sent; `nil` means nothing changed. `parsedData`
    /// in particular is sent only when a value changed, because the backend
    /// re-writes the patient's linked health record whenever it's present.
    func request() -> UpdateReportRequest? {
        var request = UpdateReportRequest()
        if trimmedTitle != original.title { request.title = trimmedTitle }
        // An empty string (not nil) is what clears notes on the backend.
        if trimmedNotes != (original.notes ?? "") { request.notes = trimmedNotes }
        if status != original.parsedStatus { request.status = status.rawValue }
        if isInBody && editedData != originalData { request.parsedData = editedData }

        let changed = request.title != nil || request.notes != nil
            || request.status != nil || request.parsedData != nil
        return changed ? request : nil
    }

    /// Returns the saved report, or nil on failure (with `saveState` set).
    func save() async -> ReportDetail? {
        guard titleError == nil, let request = request() else { return nil }
        saveState = .saving
        switch await repository.updateReport(id: original.id, request) {
        case .success(let report):
            saveState = .idle
            return report
        case .failure(let error):
            saveState = .failure(error.message)
            return nil
        }
    }
}
