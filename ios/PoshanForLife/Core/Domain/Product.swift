import Foundation

/// `ProductStatus` on the wire, lowercase. Non-admin callers only ever get
/// `published` products back; the backend enforces that, not this app.
enum ProductStatus: String, Codable, CaseIterable, Hashable {
    case draft, published

    var label: String {
        switch self {
        case .draft: return "Draft"
        case .published: return "Published"
        }
    }
}

/// An admin-managed product category (`ProductSegmentDto`). Segments are
/// records, not a fixed enum, so the browse tabs are always built from
/// `GET /products/segments`, never hard-coded.
struct ProductSegment: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let displayOrder: Int?
    let status: String?
    let publishedProductCount: Int?
}

/// `ProductDto`. `priceInr` and `sku` are decoded because the schema carries
/// them for a future purchase flow, but no screen shows a price or a buy
/// action (IOS-21 scope).
struct Product: Decodable, Identifiable, Hashable {
    let id: String
    let segmentId: String
    let segmentName: String?
    let name: String
    let description: String?
    let images: [String]
    let priceInr: Double?
    let sku: String?
    let status: ProductStatus?
    let displayOrder: Int?

    var coverImageUrl: String? { images.first }

    enum CodingKeys: String, CodingKey {
        case id, segmentId, segmentName, name, description, images, priceInr, sku, status, displayOrder
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        segmentId = try c.decode(String.self, forKey: .segmentId)
        segmentName = try c.decodeIfPresent(String.self, forKey: .segmentName)
        name = try c.decode(String.self, forKey: .name)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        images = (try? c.decodeIfPresent([String].self, forKey: .images)) ?? []
        priceInr = try c.decodeIfPresent(Double.self, forKey: .priceInr)
        sku = try c.decodeIfPresent(String.self, forKey: .sku)
        status = try? c.decodeIfPresent(ProductStatus.self, forKey: .status)
        displayOrder = try c.decodeIfPresent(Int.self, forKey: .displayOrder)
    }
}

/// `GET /products`'s `data` payload: one flat list, grouped client-side.
struct ProductListResponse: Decodable {
    let products: [Product]
}

/// No price field: the form deliberately doesn't set one (out of scope).
/// Status is omitted on create, so a new product starts as a draft that
/// only admins can see, until it's published from the edit form.
struct CreateProductRequest: Encodable {
    let segmentId: String
    let name: String
    let description: String?
    let sku: String?
}

/// Partial update: nil fields are left out of the JSON and unchanged on the
/// server. An empty string clears `description`/`sku` (the backend maps blank
/// to null), which is how the form removes them.
struct UpdateProductRequest: Encodable {
    let segmentId: String?
    let name: String?
    let description: String?
    let sku: String?
    let status: ProductStatus?
    let displayOrder: Int?
}

struct CreateProductSegmentRequest: Encodable {
    let name: String
}
