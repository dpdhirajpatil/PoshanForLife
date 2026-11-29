import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Admin-only add/edit form for a product (IOS-21). Presented in a sheet,
/// inside a `NavigationStack` the presenter provides.
///
/// - Segment is a Picker over `GET /products/segments` plus "New segment…",
///   which opens an inline field that creates one. Segments are records an
///   admin manages, not a fixed list.
/// - Photos: several at once from PhotosPicker. They're held locally and
///   uploaded one at a time on Save, because the upload endpoint needs the
///   product's id, which a new product only has once it's created.
/// - Edit adds the Published toggle and display order. Status isn't on the
///   create form, so a new product starts as a draft only admins can see.
/// - No price field: purchasing is out of scope. Edits never send a price,
///   so any price already stored is left alone.
struct ProductFormView: View {

    private let repository: ProductsRepository
    /// Fired after anything was saved, including a save whose image uploads
    /// partly failed, so the presenter can show what now exists.
    private let onSaved: (Product) -> Void

    /// The product as the server last returned it: the one being edited, or
    /// the one just created when a later image upload failed (so retrying
    /// Save updates it instead of creating a duplicate).
    @State private var savedProduct: Product?
    private let isEditing: Bool

    @State private var segments: [ProductSegment] = []
    @State private var segmentsError: String?
    @State private var segmentSelection: String
    @State private var newSegmentName = ""
    @State private var creatingSegment = false
    @State private var segmentError: String?

    @State private var name: String
    @State private var sku: String
    @State private var description: String
    @State private var isPublished: Bool
    @State private var displayOrderText: String

    @State private var images: [String]
    @State private var removedImages: [String] = []
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var pendingImages: [PendingImage] = []
    @State private var readingPhotos = false

    @State private var saving = false
    @State private var progressText: String?
    @State private var errorMessage: String?

    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    private static let newSegmentTag = "__new_segment__"
    private static let maxPhotosPerPick = 10

    init(existing: Product?, repository: ProductsRepository, preselectedSegmentId: String?, onSaved: @escaping (Product) -> Void) {
        self.repository = repository
        self.onSaved = onSaved
        isEditing = existing != nil
        _savedProduct = State(initialValue: existing)
        _segmentSelection = State(initialValue: existing?.segmentId ?? preselectedSegmentId ?? "")
        _name = State(initialValue: existing?.name ?? "")
        _sku = State(initialValue: existing?.sku ?? "")
        _description = State(initialValue: existing?.description ?? "")
        _isPublished = State(initialValue: existing?.status == .published)
        _displayOrderText = State(initialValue: existing?.displayOrder.map(String.init) ?? "")
        _images = State(initialValue: existing?.images ?? [])
    }

    var body: some View {
        Form {
            Section("Details") {
                TextField("Name", text: $name)
                    .accessibilityIdentifier("product-name-field")
                segmentPicker
                if segmentSelection == Self.newSegmentTag {
                    newSegmentRow
                }
                TextField("SKU (optional)", text: $sku)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                TextField("Description (optional)", text: $description, axis: .vertical)
                    .lineLimit(3...8)
                    .accessibilityIdentifier("product-description-field")
            }

            if isEditing {
                Section {
                    Toggle("Published", isOn: $isPublished)
                        .accessibilityIdentifier("product-published-toggle")
                    TextField("Display order", text: $displayOrderText)
                        .keyboardType(.numberPad)
                        .accessibilityIdentifier("product-display-order")
                } header: {
                    Text("Visibility")
                } footer: {
                    Text(isPublished
                         ? "Visible to practitioners, patients and leads."
                         : "Draft: only admins can see this product.")
                }
            }

            Section {
                photosSection
            } header: {
                Text("Photos")
            } footer: {
                Text("The first photo is the cover. New photos upload when you save.")
            }

            if let errorMessage {
                Section {
                    Text(errorMessage)
                        .font(.bodyFont(size: 13))
                        .foregroundStyle(theme.error)
                        .accessibilityIdentifier("product-form-error")
                }
            }
        }
        .navigationTitle(isEditing ? "Edit product" : "Add product")
        .navigationBarTitleDisplayMode(.inline)
        .interactiveDismissDisabled(saving)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button("Cancel") { dismiss() }
                    .disabled(saving)
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(saving ? "Saving…" : "Save") {
                    Task { await save() }
                }
                .disabled(!canSave || saving)
                .accessibilityIdentifier("save-product")
            }
            ToolbarItem(placement: .bottomBar) {
                if let progressText {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text(progressText).font(.bodyFont(size: 13))
                    }
                }
            }
        }
        .task { await loadSegments() }
    }

    // MARK: - Segment

    private var segmentPicker: some View {
        Picker("Segment", selection: $segmentSelection) {
            if segmentSelection.isEmpty {
                Text("Choose…").tag("")
            }
            ForEach(segments) { segment in
                Text(segment.name).tag(segment.id)
            }
            Text("New segment…").tag(Self.newSegmentTag)
        }
        .accessibilityIdentifier("product-segment-picker")
        .onChange(of: segmentSelection) { _ in segmentError = nil }
    }

    private var newSegmentRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                TextField("New segment name", text: $newSegmentName)
                    .accessibilityIdentifier("new-segment-name")
                Button(creatingSegment ? "Adding…" : "Add") {
                    Task { await createSegment() }
                }
                .disabled(newSegmentName.trimmingCharacters(in: .whitespaces).count < 2 || creatingSegment)
                .accessibilityIdentifier("create-segment")
            }
            if let message = segmentError ?? segmentsError {
                Text(message)
                    .font(.bodyFont(size: 12))
                    .foregroundStyle(theme.error)
            }
        }
    }

    private func loadSegments() async {
        switch await repository.segments() {
        case .success(let loaded):
            segmentsError = nil
            segments = loaded.sorted { ($0.displayOrder ?? 0, $0.name) < ($1.displayOrder ?? 0, $1.name) }
            // A product can sit in an archived segment, which the list
            // leaves out: keep it selectable rather than blanking the field.
            if let product = savedProduct, !segments.contains(where: { $0.id == product.segmentId }) {
                segments.append(ProductSegment(id: product.segmentId, name: product.segmentName ?? "Current segment",
                                               displayOrder: nil, status: nil, publishedProductCount: nil))
            }
        case .failure(let error):
            segmentsError = "Couldn't load segments: \(error.message)"
        }
    }

    private func createSegment() async {
        let trimmed = newSegmentName.trimmingCharacters(in: .whitespaces)
        creatingSegment = true
        segmentError = nil
        defer { creatingSegment = false }
        switch await repository.createSegment(name: trimmed) {
        case .success(let segment):
            segments.append(segment)
            segmentSelection = segment.id
            newSegmentName = ""
        case .failure(let error):
            segmentError = error.message
        }
    }

    // MARK: - Photos

    private var photosSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !images.isEmpty || !pendingImages.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(images, id: \.self) { url in
                            Thumbnail(onRemove: { remove(existing: url) }) {
                                ProductImage(url: url)
                            }
                        }
                        ForEach(pendingImages) { pending in
                            Thumbnail(isNew: true, onRemove: { pendingImages.removeAll { $0.id == pending.id } }) {
                                Image(uiImage: pending.preview).resizable().scaledToFill()
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
                .accessibilityIdentifier("product-photos")
            }

            PhotosPicker(
                selection: $pickerItems,
                maxSelectionCount: Self.maxPhotosPerPick,
                selectionBehavior: .ordered,
                matching: .images
            ) {
                HStack {
                    if readingPhotos { ProgressView() }
                    Label("Add photos", systemImage: "photo.on.rectangle.angled")
                }
            }
            .disabled(saving || readingPhotos)
            .accessibilityIdentifier("add-product-photos")
            .onChange(of: pickerItems) { items in
                guard !items.isEmpty else { return }
                Task { await addPicked(items) }
            }
        }
        .padding(.vertical, 4)
    }

    private func remove(existing url: String) {
        images.removeAll { $0 == url }
        removedImages.append(url)
    }

    private func addPicked(_ items: [PhotosPickerItem]) async {
        readingPhotos = true
        defer {
            readingPhotos = false
            pickerItems = []
        }
        var skipped = 0
        for item in items {
            guard let (mime, ext) = Self.mimeAndExtension(for: item.supportedContentTypes),
                  let data = try? await item.loadTransferable(type: Data.self),
                  let preview = UIImage(data: data) else {
                skipped += 1
                continue
            }
            pendingImages.append(PendingImage(data: data, mime: mime, ext: ext, preview: preview))
        }
        errorMessage = skipped == 0 ? nil
            : "\(skipped) photo\(skipped == 1 ? " was" : "s were") skipped. Only JPEG, PNG, WebP or GIF images can be uploaded."
    }

    /// The backend accepts only these four exact content types, so resolve
    /// the item's real type instead of guessing from a file name.
    private static func mimeAndExtension(for types: [UTType]) -> (mime: String, ext: String)? {
        for type in types {
            if type.conforms(to: .jpeg) { return ("image/jpeg", "jpg") }
            if type.conforms(to: .png) { return ("image/png", "png") }
            if type.conforms(to: .webP) { return ("image/webp", "webp") }
            if type.conforms(to: .gif) { return ("image/gif", "gif") }
        }
        return nil
    }

    // MARK: - Save

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var selectedSegmentId: String? {
        segmentSelection.isEmpty || segmentSelection == Self.newSegmentTag ? nil : segmentSelection
    }
    private var displayOrder: Int? { Int(displayOrderText.trimmingCharacters(in: .whitespaces)) }

    private var canSave: Bool {
        guard trimmedName.count >= 2, trimmedName.count <= 255, selectedSegmentId != nil, !readingPhotos else { return false }
        if isEditing, !displayOrderText.trimmingCharacters(in: .whitespaces).isEmpty, (displayOrder ?? -1) < 0 { return false }
        return true
    }

    private func save() async {
        guard let segmentId = selectedSegmentId else { return }
        saving = true
        errorMessage = nil
        defer {
            saving = false
            progressText = nil
        }
        let trimmedDescription = description.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSku = sku.trimmingCharacters(in: .whitespaces)

        // 1. The product itself.
        progressText = "Saving product…"
        let result: Result<Product, APIError>
        if let existing = savedProduct {
            result = await repository.update(id: existing.id, UpdateProductRequest(
                segmentId: segmentId,
                name: trimmedName,
                // "" clears the field on the server.
                description: trimmedDescription,
                sku: trimmedSku,
                status: isEditing ? (isPublished ? .published : .draft) : nil,
                displayOrder: isEditing ? displayOrder : nil
            ))
        } else {
            result = await repository.create(CreateProductRequest(
                segmentId: segmentId,
                name: trimmedName,
                description: trimmedDescription.isEmpty ? nil : trimmedDescription,
                sku: trimmedSku.isEmpty ? nil : trimmedSku
            ))
        }
        guard case .success(var product) = result else {
            if case .failure(let error) = result { errorMessage = error.message }
            return
        }
        savedProduct = product

        // 2. Photos removed in this edit.
        while let url = removedImages.first {
            progressText = "Removing photos…"
            switch await repository.removeImage(productId: product.id, url: url) {
            case .success(let updated):
                product = updated
                savedProduct = updated
                removedImages.removeFirst()
            case .failure(let error):
                finishPartially(product, message: "Saved, but a photo couldn't be removed: \(error.message)")
                return
            }
        }

        // 3. New photos, one request each, in the order picked.
        let total = pendingImages.count
        var done = 0
        while let pending = pendingImages.first {
            done += 1
            progressText = "Uploading photo \(done) of \(total)…"
            switch await repository.uploadImage(productId: product.id, fileName: "photo-\(done).\(pending.ext)",
                                                contentType: pending.mime, data: pending.data) {
            case .success(let updated):
                product = updated
                savedProduct = updated
                images = updated.images
                pendingImages.removeFirst()
            case .failure(let error):
                finishPartially(product, message:
                    "Saved, but photo \(done) of \(total) didn't upload: \(error.message). Tap Save to retry the remaining photos.")
                return
            }
        }

        onSaved(product)
        dismiss()
    }

    /// The product exists on the server but not every photo change went
    /// through. Stay open with what's left, and let the list show the rest.
    private func finishPartially(_ product: Product, message: String) {
        images = product.images.filter { !removedImages.contains($0) }
        errorMessage = message
        onSaved(product)
    }
}

// MARK: - Pieces

private struct PendingImage: Identifiable {
    let id = UUID()
    let data: Data
    let mime: String
    let ext: String
    let preview: UIImage
}

private struct Thumbnail<Content: View>: View {
    var isNew = false
    let onRemove: () -> Void
    @ViewBuilder let content: () -> Content
    @Environment(\.appTheme) private var theme

    var body: some View {
        content()
            .frame(width: 84, height: 84)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(alignment: .bottomLeading) {
                if isNew {
                    Text("New")
                        .font(.bodyFont(size: 10))
                        .foregroundStyle(theme.onPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(theme.primary, in: Capsule())
                        .padding(4)
                }
            }
            .overlay(alignment: .topTrailing) {
                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .black.opacity(0.6))
                        .font(.system(size: 20))
                }
                .buttonStyle(.plain)
                .padding(3)
                .accessibilityLabel("Remove photo")
            }
    }
}
