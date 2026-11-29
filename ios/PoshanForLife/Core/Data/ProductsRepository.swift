import Foundation

/// Products (IOS-21): reads are open to every role; the backend returns only
/// published products to non-admins whatever is asked for. Every write is
/// admin-only on the server.
protocol ProductsRepository: AnyObject {
    func segments() async -> Result<[ProductSegment], APIError>
    func createSegment(name: String) async -> Result<ProductSegment, APIError>
    /// `status: nil` means every status (only meaningful for an admin).
    func list(segmentId: String?, status: ProductStatus?, search: String?) async -> Result<[Product], APIError>
    func get(id: String) async -> Result<Product, APIError>
    func create(_ request: CreateProductRequest) async -> Result<Product, APIError>
    func update(id: String, _ request: UpdateProductRequest) async -> Result<Product, APIError>
    func delete(id: String) async -> Result<EmptyResponse, APIError>
    func uploadImage(productId: String, fileName: String, contentType: String, data: Data) async -> Result<Product, APIError>
    func removeImage(productId: String, url: String) async -> Result<Product, APIError>
}

final class ProductsRepositoryImpl: ProductsRepository {

    private let client: APIClient

    init(client: APIClient) {
        self.client = client
    }

    func segments() async -> Result<[ProductSegment], APIError> {
        await client.send(Endpoint(path: "products/segments", method: .get))
    }

    func createSegment(name: String) async -> Result<ProductSegment, APIError> {
        do {
            return await client.send(try Endpoint.json(path: "products/segments", method: .post, body: CreateProductSegmentRequest(name: name)))
        } catch {
            return .failure(.decoding)
        }
    }

    func list(segmentId: String?, status: ProductStatus?, search: String?) async -> Result<[Product], APIError> {
        var items = [URLQueryItem(name: "limit", value: "100")]
        if let segmentId { items.append(URLQueryItem(name: "segmentId", value: segmentId)) }
        if let status { items.append(URLQueryItem(name: "status", value: status.rawValue)) }
        if let search, !search.trimmingCharacters(in: .whitespaces).isEmpty {
            items.append(URLQueryItem(name: "search", value: search))
        }
        let result: Result<ProductListResponse, APIError> = await client.send(
            Endpoint(path: "products", method: .get, queryItems: items)
        )
        return result.map(\.products)
    }

    func get(id: String) async -> Result<Product, APIError> {
        await client.send(Endpoint(path: "products/\(id)", method: .get))
    }

    func create(_ request: CreateProductRequest) async -> Result<Product, APIError> {
        do {
            return await client.send(try Endpoint.json(path: "products", method: .post, body: request))
        } catch {
            return .failure(.decoding)
        }
    }

    func update(id: String, _ request: UpdateProductRequest) async -> Result<Product, APIError> {
        do {
            return await client.send(try Endpoint.json(path: "products/\(id)", method: .patch, body: request))
        } catch {
            return .failure(.decoding)
        }
    }

    func delete(id: String) async -> Result<EmptyResponse, APIError> {
        await client.send(Endpoint(path: "products/\(id)", method: .delete))
    }

    /// One image per call; the server appends its URL to the product's list.
    func uploadImage(productId: String, fileName: String, contentType: String, data: Data) async -> Result<Product, APIError> {
        await client.send(
            Endpoint.multipart(
                path: "products/\(productId)/upload-image",
                fields: [:],
                fileField: "file",
                fileName: fileName,
                fileData: data,
                fileContentType: contentType
            )
        )
    }

    func removeImage(productId: String, url: String) async -> Result<Product, APIError> {
        await client.send(Endpoint(
            path: "products/\(productId)/images",
            method: .delete,
            queryItems: [URLQueryItem(name: "url", value: url)]
        ))
    }
}
