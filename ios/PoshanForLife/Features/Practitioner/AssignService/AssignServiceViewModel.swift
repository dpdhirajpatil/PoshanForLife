import Foundation

/// Backs `AssignServiceFlow` (IOS-20, Practitioner/Admin): type → catalogue
/// item → details → confirm → receipt. Mirrors Android's AN-20.
@MainActor
final class AssignServiceViewModel: ObservableObject {

    enum Step: Hashable { case pickItem, details, confirm }

    enum SubmitState: Equatable {
        case idle, submitting
        /// `canPickAnother`: the backend rejected the item itself (e.g. it was
        /// unpublished after browsing), so offer a way back to the picker.
        case failure(message: String, canPickAnother: Bool)
    }

    let patientId: String
    let patientName: String
    private let repository: ProgrammesRepository

    @Published var path: [Step] = []
    @Published var serviceType: ServiceType = .programme {
        didSet { if oldValue != serviceType { selectedItem = nil } }
    }
    @Published private(set) var selectedItem: CatalogueItem?
    @Published var startDate = Calendar.current.startOfDay(for: Date())
    @Published var priceText = ""
    @Published var notes = ""
    @Published private(set) var submitState: SubmitState = .idle
    @Published private(set) var receipt: AssignmentReceipt?

    init(patientId: String, patientName: String, repository: ProgrammesRepository) {
        self.patientId = patientId
        self.patientName = patientName
        self.repository = repository
    }

    // MARK: Step 2

    func select(_ item: CatalogueItem) {
        selectedItem = item
        priceText = Self.format(item.priceInr ?? 0)
        submitState = .idle
        path.append(.details)
    }

    // MARK: Step 3

    /// The backend accepts up to 8 integer digits and 2 decimals, ≥ 0.
    var price: Double? {
        let text = priceText.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "")
        guard let value = Double(text), value >= 0, value < 100_000_000 else { return nil }
        let decimals = text.split(separator: ".").dropFirst().first?.count ?? 0
        return decimals <= 2 ? value : nil
    }

    var priceError: String? {
        priceText.trimmingCharacters(in: .whitespaces).isEmpty ? "Enter a price (0 for free)"
            : price == nil ? "Enter a valid amount, up to 2 decimals" : nil
    }

    var canReviewDetails: Bool { selectedItem != nil && price != nil }

    var priceDiffersFromCatalogue: Bool {
        guard let price, let catalogue = selectedItem?.priceInr else { return false }
        return abs(price - catalogue) > 0.001
    }

    var expectedEndDate: Date? {
        guard let item = selectedItem else { return nil }
        return AssignmentDates.expectedEnd(type: serviceType, item: item, start: startDate)
    }

    func review() {
        guard canReviewDetails else { return }
        submitState = .idle
        path.append(.confirm)
    }

    // MARK: Step 4

    /// Only ever called from the explicit "Confirm assignment" button: this
    /// creates an order (a financial record), so nothing submits on its own.
    func confirm() async {
        guard let item = selectedItem, let price, submitState != .submitting else { return }
        submitState = .submitting
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let request = AssignServiceRequest(
            type: serviceType,
            itemId: item.id,
            startDate: LeadDateFormat.localDate(startDate),
            priceInr: price,
            notes: trimmedNotes.isEmpty ? nil : trimmedNotes
        )
        switch await repository.assign(patientId: patientId, request) {
        case .success(let receipt):
            submitState = .idle
            path = []
            self.receipt = receipt
        case .failure(let error):
            submitState = .failure(message: error.message, canPickAnother: Self.isItemProblem(error))
        }
    }

    /// Back to Step 2 after the backend rejected the chosen item.
    func pickAnother() {
        selectedItem = nil
        submitState = .idle
        path = [.pickItem]
    }

    /// The backend reports an unpublished or missing item as a 422
    /// `VALIDATION_ERROR` (not a 409 conflict); 409 and 404 are treated the
    /// same way, as "this item can't be assigned, choose another".
    static func isItemProblem(_ error: APIError) -> Bool {
        ["VALIDATION_ERROR", "ASSIGNMENT_CONFLICT", "NOT_FOUND", "HTTP_404", "HTTP_409", "HTTP_422"].contains(error.code)
    }

    static func format(_ value: Double) -> String {
        value.rounded() == value ? String(Int(value)) : String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), value)
    }
}
