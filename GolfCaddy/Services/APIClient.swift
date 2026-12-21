import Foundation

enum APIError: LocalizedError {
    case invalidURL
    case cloudflareAuthRequired
    case httpError(Int, String)
    case decodingError(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "URL del servidor no válida."
        case .cloudflareAuthRequired:
            return "Cloudflare Access requiere Service Token o código OTP por Gmail."
        case .httpError(let code, let msg):
            return "Error HTTP \(code): \(msg)"
        case .decodingError(let msg):
            return "Error leyendo JSON del servidor: \(msg)"
        }
    }
}

final class APIClient {
    static let shared = APIClient()

    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 30
        config.httpCookieAcceptPolicy = .always
        config.httpShouldSetCookies = true
        self.session = URLSession(configuration: config)
    }

    var baseURLString: String {
        UserDefaults.standard.string(forKey: "golf_server_base_url") ?? "https://golf.vicentemartinvega.com"
    }

    var cfClientId: String {
        KeychainStore.load(key: "cf_access_client_id") ?? ""
    }

    var cfClientSecret: String {
        KeychainStore.load(key: "cf_access_client_secret") ?? ""
    }

    var cfAuthorizationCookie: String {
        KeychainStore.load(key: "cf_authorization_cookie") ?? ""
    }

    @discardableResult
    func saveCredentials(baseURL: String, clientId: String, clientSecret: String) -> Bool {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if !trimmed.isEmpty {
            UserDefaults.standard.set(trimmed, forKey: "golf_server_base_url")
        }
        let cid = clientId.trimmingCharacters(in: .whitespacesAndNewlines)
        let csec = clientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        let idOK = cid.isEmpty ? KeychainStore.delete(key: "cf_access_client_id") : KeychainStore.save(cid, key: "cf_access_client_id")
        let secretOK = csec.isEmpty ? KeychainStore.delete(key: "cf_access_client_secret") : KeychainStore.save(csec, key: "cf_access_client_secret")
        return idOK && secretOK
    }

    @discardableResult
    func saveCloudflareCookie(_ cookieValue: String) -> Bool {
        let clean = cookieValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty {
            return KeychainStore.delete(key: "cf_authorization_cookie")
        } else {
            return KeychainStore.save(clean, key: "cf_authorization_cookie")
        }
    }

    func buildRequest(path: String, method: String = "GET", body: Data? = nil) throws -> URLRequest {
        guard let url = URL(string: "\(baseURLString)\(path)") else {
            throw APIError.invalidURL
        }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = body
        }

        // 1. Service Token de Cloudflare Zero Trust (sin caducidad en el campo)
        if !cfClientId.isEmpty && !cfClientSecret.isEmpty {
            req.setValue(cfClientId, forHTTPHeaderField: "CF-Access-Client-Id")
            req.setValue(cfClientSecret, forHTTPHeaderField: "CF-Access-Client-Secret")
        }

        // 2. Cookie CF_Authorization obtenida por código OTP en Gmail
        if !cfAuthorizationCookie.isEmpty {
            req.setValue("CF_Authorization=\(cfAuthorizationCookie)", forHTTPHeaderField: "Cookie")
        }

        return req
    }

    func sendRaw(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw APIError.httpError(0, "Sin respuesta HTTP")
        }
        if let host = http.url?.host, host.contains("cloudflareaccess.com") {
            throw APIError.cloudflareAuthRequired
        }
        if http.statusCode == 401 || http.statusCode == 403 {
            throw APIError.cloudflareAuthRequired
        }
        let ct = http.value(forHTTPHeaderField: "Content-Type") ?? ""
        if ct.contains("text/html") {
            throw APIError.cloudflareAuthRequired
        }
        guard (200...299).contains(http.statusCode) else {
            let msg = String(data: data, encoding: .utf8) ?? "Error HTTP"
            throw APIError.httpError(http.statusCode, msg)
        }
        return data
    }

    private func perform<T: Decodable>(_ request: URLRequest, as type: T.Type) async throws -> T {
        let data = try await sendRaw(request)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.decodingError(error.localizedDescription)
        }
    }

    func checkHealth() async throws -> (ok: Bool, version: String?) {
        struct HealthResp: Decodable {
            let status: String
            let version: String?
        }
        var req = try buildRequest(path: "/api/health?_v=\(UUID().uuidString)")
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("no-cache, no-store", forHTTPHeaderField: "Cache-Control")
        let res = try await perform(req, as: HealthResp.self)
        return (res.status == "ok", res.version)
    }

    func fetchCourses() async throws -> [CourseDTO] {
        let req = try buildRequest(path: "/api/courses")
        return try await perform(req, as: [CourseDTO].self)
    }

    func fetchRounds() async throws -> [RoundSummaryDTO] {
        var req = try buildRequest(path: "/api/rounds?_v=\(UUID().uuidString)")
        req.cachePolicy = .reloadIgnoringLocalCacheData
        return try await perform(req, as: [RoundSummaryDTO].self)
    }

    func fetchRoundDetail(roundId: Int) async throws -> RoundDetailDTO {
        var req = try buildRequest(path: "/api/rounds/\(roundId)?_v=\(UUID().uuidString)")
        req.cachePolicy = .reloadIgnoringLocalCacheData
        return try await perform(req, as: RoundDetailDTO.self)
    }

    func createRound(courseId: Int, handicapIndex: Double) async throws -> RoundDetailDTO {
        struct Body: Encodable {
            let course_id: Int
            let exact_hcp: Double
            let handicap_index: Double
        }
        let data = try JSONEncoder().encode(Body(course_id: courseId, exact_hcp: handicapIndex, handicap_index: handicapIndex))
        let req = try buildRequest(path: "/api/rounds", method: "POST", body: data)
        return try await perform(req, as: RoundDetailDTO.self)
    }

    func closeRound(roundId: Int) async throws -> RoundSummaryDTO {
        let req = try buildRequest(path: "/api/rounds/\(roundId)/close", method: "POST")
        return try await perform(req, as: RoundSummaryDTO.self)
    }

    func reopenRound(roundId: Int) async throws -> RoundSummaryDTO {
        let req = try buildRequest(path: "/api/rounds/\(roundId)/reopen", method: "POST")
        return try await perform(req, as: RoundSummaryDTO.self)
    }

    func deleteRound(roundId: Int) async throws {
        let req = try buildRequest(path: "/api/rounds/\(roundId)", method: "DELETE")
        _ = try await sendRaw(req)
    }

    func deleteShot(clientUUID: String) async throws {
        let req = try buildRequest(path: "/api/shots/\(clientUUID)", method: "DELETE")
        _ = try await sendRaw(req)
    }

    func fetchStats(courseId: Int? = nil, roundId: Int? = nil) async throws -> StatsOverviewDTO {
        var path = "/api/stats?_v=\(Int(Date().timeIntervalSince1970 * 1000))"
        if let rid = roundId { path += "&round_id=\(rid)" }
        else if let cid = courseId { path += "&course_id=\(cid)" }
        var req = try buildRequest(path: path)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        return try await perform(req, as: StatsOverviewDTO.self)
    }
}
