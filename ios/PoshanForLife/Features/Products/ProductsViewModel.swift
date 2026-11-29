import Foundation

/// Backs `ProductsView` (IOS-21): segment tabs loaded from the server, a
/// debounced search, and the product grid. Admins see every status; every
/// other role is served published products only, which the backend enforces.
@MainActor
final class ProductsViewModel: ObservableObject {

    let isAdmin: Bool
    private let repository: ProductsRepository

    /// `nil` selects the "All" tab.
    @Published var selectedSegmentId: String? {
        didSet { if oldValue != selectedSegmentId { Task { await reload() } } }
    }
    @Published var searchQuery = "" {
        didSet { if oldValue != searchQuery { scheduleSearch() } }
    }
    @Published private(set) var segments: [ProductSegment] = []
    @Published private(set) var listState: CardState<[Product]> = .loading

    private var searchTask: Task<Void, Never>?

    init(repository: ProductsRepository, isAdmin: Bool) {
        self.repository = repository
        self.isAdmin = isAdmin
    }

    func load() async {
        listState = .loading
        await refresh()
    }

    /// Segments and products in parallel. A failed segments call leaves the
    /// "All" tab working rather than failing the whole screen.
    func refresh() async {
        async let segmentsResult = repository.segments()
        await performLoad()
        if case .success(let loaded) = await segmentsResult {
            segments = loaded.sorted { ($0.displayOrder ?? 0, $0.name) < ($1.displayOrder ?? 0, $1.name) }
            // The selected segment was deleted or archived elsewhere.
            if let id = selectedSegmentId, !segments.contains(where: { $0.id == id }) {
                selectedSegmentId = nil
            }
        }
    }

    private func reload() async {
        listState = .loading
        await performLoad()
    }

    private func scheduleSearch() {
        searchTask?.cancel()
        searchTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            await self?.performLoad()
        }
    }

    private func performLoad() async {
        let query = searchQuery.trimmingCharacters(in: .whitespaces)
        let segmentId = selectedSegmentId
        let result = await repository.list(segmentId: segmentId, status: nil, search: query.isEmpty ? nil : query)
        // A slower response for a tab or query the user has already left.
        guard segmentId == selectedSegmentId, query == searchQuery.trimmingCharacters(in: .whitespaces) else { return }
        switch result {
        case .success(let products): listState = .success(products)
        case .failure(let error): listState = .failure(error.message)
        }
    }

    var emptyMessage: String {
        if !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty { return "No products match \u{201C}\(searchQuery)\u{201D}" }
        if let id = selectedSegmentId, let name = segments.first(where: { $0.id == id })?.name { return "No products in \(name) yet" }
        return "No products yet"
    }
}
