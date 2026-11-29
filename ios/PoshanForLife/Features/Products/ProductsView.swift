import SwiftUI

/// The product line browse screen (IOS-21), for all four roles. The segment
/// tabs come from `GET /products/segments`, so a segment an admin adds shows
/// up here without an app release. Admins also get "Add product" and see
/// drafts; everyone else gets read-only browse and detail.
///
/// There is no price, cart or buy action anywhere in this feature, by design.
struct ProductsView: View {

    @StateObject private var viewModel: ProductsViewModel
    private let repository: ProductsRepository

    @Environment(\.appTheme) private var theme
    @State private var creatingNew = false

    init(repository: ProductsRepository, isAdmin: Bool) {
        self.repository = repository
        _viewModel = StateObject(wrappedValue: ProductsViewModel(repository: repository, isAdmin: isAdmin))
    }

    private let columns = [GridItem(.adaptive(minimum: 156), spacing: 14)]

    var body: some View {
        VStack(spacing: 0) {
            segmentTabs
            content
        }
        .background(theme.background.ignoresSafeArea())
        .navigationTitle("Products")
        .navigationBarTitleDisplayMode(.inline)
        // Always shown: the segment chips sit above the grid, so the usual
        // pull-down-to-reveal never reaches the search bar.
        .searchable(text: $viewModel.searchQuery, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search products")
        .toolbar {
            if viewModel.isAdmin {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        creatingNew = true
                    } label: {
                        Label("Add product", systemImage: "plus")
                    }
                    .accessibilityIdentifier("add-product")
                }
            }
        }
        .task { await viewModel.load() }
        .sheet(isPresented: $creatingNew) {
            NavigationStack {
                ProductFormView(existing: nil, repository: repository, preselectedSegmentId: viewModel.selectedSegmentId) { _ in
                    Task { await viewModel.refresh() }
                }
            }
        }
    }

    // MARK: - Segment tabs

    private var segmentTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                SegmentChip(title: "All", isSelected: viewModel.selectedSegmentId == nil) {
                    viewModel.selectedSegmentId = nil
                }
                ForEach(viewModel.segments) { segment in
                    SegmentChip(title: segment.name, isSelected: viewModel.selectedSegmentId == segment.id) {
                        viewModel.selectedSegmentId = segment.id
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .accessibilityIdentifier("product-segments")
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        switch viewModel.listState {
        case .loading:
            ScrollView {
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(0..<6, id: \.self) { _ in SkeletonBlock(height: 210, cornerRadius: 14) }
                }
                .padding(16)
            }

        case .failure(let message):
            VStack(spacing: 12) {
                Spacer(minLength: 0)
                Text(message)
                    .font(.bodyFont(size: 14))
                    .foregroundStyle(theme.onSurface.opacity(0.7))
                    .multilineTextAlignment(.center)
                Button("Try again") { Task { await viewModel.load() } }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
            .padding(24)

        case .success(let products):
            if products.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(products) { product in
                            // A destination link, not `NavigationLink(value:)`: the
                            // patient's More screen opens this view with a
                            // destination link, and mixing the two styles in
                            // one stack made SwiftUI push Products a second
                            // time on top of the detail screen.
                            NavigationLink {
                                ProductDetailView(
                                    product: product,
                                    repository: repository,
                                    isAdmin: viewModel.isAdmin,
                                    onChanged: { Task { await viewModel.refresh() } }
                                )
                            } label: {
                                ProductCard(product: product, showsStatus: viewModel.isAdmin)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                }
                .refreshable { await viewModel.refresh() }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 0)
            Image(systemName: "bag")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(theme.primary.opacity(0.8))
            Text(viewModel.emptyMessage)
                .font(.displayFont(.semibold, size: 18))
                .foregroundStyle(theme.onSurface)
                .multilineTextAlignment(.center)
            if viewModel.isAdmin {
                Text("Tap + to add one.")
                    .font(.bodyFont(size: 14))
                    .foregroundStyle(theme.onSurface.opacity(0.7))
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }
}

// MARK: - Pieces

private struct SegmentChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void
    @Environment(\.appTheme) private var theme

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.bodyFont(size: 14))
                .foregroundStyle(isSelected ? theme.onPrimary : theme.onSurface)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(isSelected ? theme.primary : theme.surface, in: Capsule())
                .overlay(Capsule().stroke(theme.onSurface.opacity(isSelected ? 0 : 0.15)))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct ProductCard: View {
    let product: Product
    let showsStatus: Bool
    @Environment(\.appTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ProductImage(url: product.coverImageUrl)
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            Text(product.name)
                .font(.displayFont(.semibold, size: 15))
                .foregroundStyle(theme.onSurface)
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            HStack(spacing: 6) {
                if let segment = product.segmentName {
                    SegmentBadge(name: segment)
                }
                if showsStatus, product.status == .draft {
                    Text("Draft")
                        .font(.bodyFont(size: 11))
                        .foregroundStyle(theme.onSurface.opacity(0.75))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(theme.onSurface.opacity(0.1), in: Capsule())
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("product-card")
    }
}

struct SegmentBadge: View {
    let name: String
    @Environment(\.appTheme) private var theme

    var body: some View {
        Text(name)
            .font(.bodyFont(size: 11))
            .foregroundStyle(theme.onTertiary)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(theme.tertiary, in: Capsule())
    }
}

/// A product photo, or a neutral placeholder when there's none or it fails.
struct ProductImage: View {
    let url: String?
    var contentMode: ContentMode = .fill
    @Environment(\.appTheme) private var theme

    var body: some View {
        GeometryReader { proxy in
            Group {
                if let url, let imageURL = URL(string: url) {
                    AsyncImage(url: imageURL) { phase in
                        if let image = phase.image {
                            image.resizable().aspectRatio(contentMode: contentMode)
                        } else if case .failure = phase {
                            placeholder
                        } else {
                            theme.onSurface.opacity(0.06)
                        }
                    }
                } else {
                    placeholder
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
    }

    private var placeholder: some View {
        ZStack {
            theme.onSurface.opacity(0.08)
            Image(systemName: "photo")
                .font(.system(size: 26))
                .foregroundStyle(theme.onSurface.opacity(0.3))
        }
    }
}
