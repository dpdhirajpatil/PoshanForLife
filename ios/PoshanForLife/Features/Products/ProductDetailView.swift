import SwiftUI

/// One product (IOS-21): a swipeable gallery of every image, then name,
/// segment and description. There is no price or buy control: purchasing is
/// out of scope, so nothing for it is built here, hidden or otherwise.
///
/// Admins get Edit and Delete in the toolbar.
struct ProductDetailView: View {

    private let repository: ProductsRepository
    private let isAdmin: Bool
    /// Fired after an edit or delete so the list behind can reload.
    private let onChanged: () -> Void

    @State private var product: Product
    @State private var galleryIndex = 0
    @State private var editing = false
    @State private var confirmingDelete = false
    @State private var deleting = false
    @State private var errorMessage: String?

    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    init(product: Product, repository: ProductsRepository, isAdmin: Bool, onChanged: @escaping () -> Void) {
        self.repository = repository
        self.isAdmin = isAdmin
        self.onChanged = onChanged
        _product = State(initialValue: product)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                gallery

                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        if let segment = product.segmentName {
                            SegmentBadge(name: segment)
                        }
                        if isAdmin, let status = product.status {
                            Text(status.label)
                                .font(.bodyFont(size: 11))
                                .foregroundStyle(status == .published ? theme.onPrimary : theme.onSurface.opacity(0.75))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(status == .published ? theme.primary : theme.onSurface.opacity(0.1), in: Capsule())
                                .accessibilityIdentifier("product-status")
                        }
                    }

                    Text(product.name)
                        .font(.displayFont(.semibold, size: 24))
                        .foregroundStyle(theme.onSurface)
                        .accessibilityIdentifier("product-name")

                    if let description = product.description, !description.isEmpty {
                        Text(description)
                            .font(.bodyFont(size: 15))
                            .foregroundStyle(theme.onSurface.opacity(0.85))
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.bodyFont(size: 13))
                            .foregroundStyle(theme.error)
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.bottom, 24)
        }
        .background(theme.background.ignoresSafeArea())
        .navigationTitle(product.name)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await reload() }
        .task { await reload() }
        .toolbar {
            if isAdmin {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button {
                            editing = true
                        } label: {
                            Label("Edit", systemImage: "pencil")
                        }
                        Button(role: .destructive) {
                            confirmingDelete = true
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .disabled(deleting)
                    .accessibilityIdentifier("product-actions")
                }
            }
        }
        .sheet(isPresented: $editing) {
            NavigationStack {
                ProductFormView(existing: product, repository: repository, preselectedSegmentId: nil) { saved in
                    product = saved
                    galleryIndex = 0
                    onChanged()
                }
            }
        }
        .confirmationDialog("Delete \(product.name)?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { Task { await delete() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the product for everyone. It can't be undone.")
        }
    }

    // MARK: - Gallery

    @ViewBuilder
    private var gallery: some View {
        if product.images.isEmpty {
            ProductImage(url: nil)
                .frame(height: 300)
        } else {
            TabView(selection: $galleryIndex) {
                ForEach(Array(product.images.enumerated()), id: \.offset) { index, url in
                    ProductImage(url: url, contentMode: .fit)
                        .background(theme.surface)
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: product.images.count > 1 ? .always : .never))
            .indexViewStyle(.page(backgroundDisplayMode: .always))
            .frame(height: 320)
            .accessibilityIdentifier("product-gallery")
            .accessibilityValue("Image \(galleryIndex + 1) of \(product.images.count)")
        }
    }

    // MARK: - Actions

    private func reload() async {
        switch await repository.get(id: product.id) {
        case .success(let fresh):
            product = fresh
            errorMessage = nil
            if galleryIndex >= fresh.images.count { galleryIndex = 0 }
        case .failure(let error):
            // Keep showing the copy from the list; say why it may be stale.
            errorMessage = error.message
        }
    }

    private func delete() async {
        deleting = true
        defer { deleting = false }
        switch await repository.delete(id: product.id) {
        case .success:
            onChanged()
            dismiss()
        case .failure(let error):
            errorMessage = error.message
        }
    }
}
