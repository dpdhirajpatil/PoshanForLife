import Foundation

/// Minimal backend client for arranging and cleaning up server-side state from
/// UI tests (things a test can't reasonably do through the UI, such as a
/// practitioner converting a lead, or deleting a report a test created).
/// Targets the same local backend the Debug build uses.
enum UITestBackend {
    static let base = URL(string: "http://localhost:8080/api/v1/")!

    static let adminEmail = "admin@poshanforlife.com"
    static let seedPassword = "Admin@123"

    struct Failure: Error, CustomStringConvertible { let description: String }

    // MARK: Auth

    struct Session { let token: String; let userId: String }

    static func login(email: String, password: String = seedPassword) async throws -> Session {
        let json = try await call("auth/login", method: "POST", body: ["email": email, "password": password])
        guard let data = json["data"] as? [String: Any],
              let token = data["accessToken"] as? String,
              let user = data["user"] as? [String: Any],
              let id = user["id"] as? String else {
            throw Failure(description: "login failed for \(email): \(json)")
        }
        return Session(token: token, userId: id)
    }

    static func adminToken() async throws -> String {
        try await login(email: adminEmail).token
    }

    /// Public self-signup: creates a LEAD account (plus its lead record).
    static func signUpLead(name: String, email: String, password: String) async throws {
        let json = try await call("auth/signup", method: "POST", body: ["name": name, "email": email, "password": password])
        guard json["success"] as? Bool == true else {
            throw Failure(description: "signup failed for \(email): \(json)")
        }
    }

    /// Phone (OTP) self-signup: a LEAD whose verified phone is `phone`.
    /// Relies on the local/dev fixed code 000000.
    static func signUpLeadWithPhone(name: String, phone: String) async throws {
        _ = try await call("auth/otp/request", method: "POST", body: ["phone": phone, "purpose": "SIGNUP"])
        let json = try await call("auth/otp/verify", method: "POST",
                                  body: ["phone": phone, "otp": "000000", "purpose": "SIGNUP", "name": name])
        guard json["success"] as? Bool == true else {
            throw Failure(description: "phone signup failed for \(phone): \(json)")
        }
    }

    // MARK: Leads

    static func leadId(forEmail email: String, token: String) async throws -> String {
        let query = email.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? email
        let json = try await call("leads?search=\(query)", token: token)
        // `GET /leads` wraps the page as `data.leads`.
        let items = ((json["data"] as? [String: Any])?["leads"] as? [[String: Any]]) ?? []
        guard let id = items.first(where: { ($0["email"] as? String) == email })?["id"] as? String
                ?? items.first?["id"] as? String else {
            throw Failure(description: "no lead found for \(email): \(json)")
        }
        return id
    }

    static func convertLead(id: String, token: String) async throws {
        let json = try await call("leads/\(id)/convert", method: "POST", body: [:], token: token)
        guard json["success"] as? Bool == true else {
            throw Failure(description: "convert failed: \(json)")
        }
    }

    // MARK: Reports

    /// Creates a manual report and returns its id.
    @discardableResult
    static func createReport(patientId: String, title: String, type: String, notes: String? = nil, token: String) async throws -> String {
        var body: [String: Any] = ["patientId": patientId, "title": title, "type": type]
        if let notes { body["notes"] = notes }
        let json = try await call("reports", method: "POST", body: body, token: token)
        guard let id = (json["data"] as? [String: Any])?["id"] as? String else {
            throw Failure(description: "create report failed: \(json)")
        }
        return id
    }

    /// Ids of a patient's reports whose title contains `titleFragment`.
    static func reportIds(patientId: String, titleContaining titleFragment: String, token: String) async throws -> [String] {
        let json = try await call("reports?patientId=\(patientId)&limit=100", token: token)
        let items = ((json["data"] as? [String: Any])?["reports"] as? [[String: Any]]) ?? []
        return items
            .filter { ($0["title"] as? String)?.contains(titleFragment) == true }
            .compactMap { $0["id"] as? String }
    }

    static func deleteReport(id: String, token: String) async throws {
        _ = try await call("reports/\(id)", method: "DELETE", token: token)
    }

    // MARK: Catalogue

    /// Creates a published SESSION (30 min) and returns its id.
    static func createPublishedSession(name: String, code: String, priceInr: Double, token: String) async throws -> String {
        let json = try await call("catalogue/sessions", method: "POST", body: [
            "name": name, "serviceCode": code, "type": "UI test",
            "priceInr": priceInr, "durationMinutes": 30, "status": "published",
        ], token: token)
        guard let id = (json["data"] as? [String: Any])?["id"] as? String else {
            throw Failure(description: "create catalogue item failed: \(json)")
        }
        return id
    }

    /// `type` is the plural URL segment: "programmes", "sessions", "challenges".
    static func setCatalogueStatus(type: String, id: String, status: String, token: String) async throws {
        let json = try await call("catalogue/\(type)/\(id)", method: "PATCH", body: ["status": status], token: token)
        guard json["success"] as? Bool == true else {
            throw Failure(description: "catalogue status change failed: \(json)")
        }
    }

    /// Best effort: the backend refuses to delete an item that has assignments.
    static func deleteCatalogueItem(type: String, id: String, token: String) async {
        _ = try? await call("catalogue/\(type)/\(id)", method: "DELETE", token: token)
    }

    // MARK: Badges

    /// Admin-only. Badges are global: every lead/patient sees one while it exists.
    static func createBadge(name: String, criteriaType: String, criteriaValue: Int, token: String) async throws -> String {
        let json = try await call("badges", method: "POST", body: [
            "name": name, "description": "UI test badge", "iconKey": "streak",
            "criteriaType": criteriaType, "criteriaValue": criteriaValue,
        ], token: token)
        guard let id = (json["data"] as? [String: Any])?["id"] as? String else {
            throw Failure(description: "create badge failed: \(json)")
        }
        return id
    }

    /// Best effort; earned records cascade with it.
    static func deleteBadge(id: String, token: String) async {
        _ = try? await call("badges/\(id)", method: "DELETE", token: token)
    }

    // MARK: Products

    static func createProductSegment(name: String, token: String) async throws -> String {
        let json = try await call("products/segments", method: "POST", body: ["name": name], token: token)
        guard let id = (json["data"] as? [String: Any])?["id"] as? String else {
            throw Failure(description: "create segment failed: \(json)")
        }
        return id
    }

    /// Ids of segments whose name contains `fragment` (for cleaning up a
    /// segment the UI created).
    static func productSegmentIds(nameContaining fragment: String, token: String) async throws -> [String] {
        let json = try await call("products/segments?includeArchived=true", token: token)
        return ((json["data"] as? [[String: Any]]) ?? [])
            .filter { ($0["name"] as? String)?.contains(fragment) == true }
            .compactMap { $0["id"] as? String }
    }

    static func createProduct(segmentId: String, name: String, description: String? = nil,
                              priceInr: Double? = nil, status: String, token: String) async throws -> String {
        var body: [String: Any] = ["segmentId": segmentId, "name": name, "status": status]
        if let description { body["description"] = description }
        if let priceInr { body["priceInr"] = priceInr }
        let json = try await call("products", method: "POST", body: body, token: token)
        guard let id = (json["data"] as? [String: Any])?["id"] as? String else {
            throw Failure(description: "create product failed: \(json)")
        }
        return id
    }

    static func productIds(nameContaining fragment: String, token: String) async throws -> [String] {
        let query = fragment.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? fragment
        let json = try await call("products?search=\(query)&limit=100", token: token)
        let items = ((json["data"] as? [String: Any])?["products"] as? [[String: Any]]) ?? []
        return items.compactMap { $0["id"] as? String }
    }

    /// Uploads a small solid-colour PNG (to the dev storage bucket the local
    /// backend is configured with).
    static func uploadProductImage(productId: String, png: Data, token: String) async throws {
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = Data()
        body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"test.png\"\r\nContent-Type: image/png\r\n\r\n".data(using: .utf8)!)
        body.append(png)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        var request = URLRequest(url: URL(string: "products/\(productId)/upload-image", relativeTo: base)!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        let (data, _) = try await URLSession.shared.data(for: request)
        let json = (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        guard json["success"] as? Bool == true else {
            throw Failure(description: "image upload failed: \(json)")
        }
    }

    /// Best effort, for teardown. Products go first: a segment with products
    /// can't be deleted.
    static func deleteProduct(id: String, token: String) async {
        _ = try? await call("products/\(id)", method: "DELETE", token: token)
    }

    static func deleteProductSegment(id: String, token: String) async {
        _ = try? await call("products/segments/\(id)", method: "DELETE", token: token)
    }

    // MARK: Transport

    private static func call(_ path: String, method: String = "GET", body: [String: Any]? = nil, token: String? = nil) async throws -> [String: Any] {
        var request = URLRequest(url: URL(string: path, relativeTo: base)!)
        request.httpMethod = method
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, _) = try await URLSession.shared.data(for: request)
        return (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }
}
