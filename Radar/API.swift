import Foundation
import Security

/// Leady (Supabase projekt lead-agent) přes REST. Publishable klíč je veřejný z principu;
/// data chrání pravidla v databázi (jen vlastník). Přihlášení e-mailem a heslem jako v Leady dashboardu.
enum Supabase {
    static let url = URL(string: "https://dliijbileawsspsfbptt.supabase.co")!
    static let key = "sb_publishable_MuVhQ6NR2IQw-eSI-8EYeg_R7RTeY8D"
}

struct Session: Codable {
    var access_token: String
    var refresh_token: String
    var expires_at: Double?
}

enum APIError: LocalizedError {
    case auth(String)
    case http(Int, String)
    var errorDescription: String? {
        switch self {
        case .auth(let message): return message
        case .http(let code, let body): return "Server odpověděl \(code). \(body.prefix(140))"
        }
    }
}

@MainActor
final class API {
    static let shared = API()
    private(set) var session: Session? = Keychain.load()

    var isSignedIn: Bool { session != nil }

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { decoder in
            let raw = try decoder.singleValueContainer().decode(String.self)
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = f.date(from: raw) { return date }
            f.formatOptions = [.withInternetDateTime]
            return f.date(from: raw) ?? Date()
        }
        return d
    }()

    func signIn(email: String, password: String) async throws {
        var req = URLRequest(url: Supabase.url.appending(path: "auth/v1/token").appending(queryItems: [.init(name: "grant_type", value: "password")]))
        req.httpMethod = "POST"
        req.setValue(Supabase.key, forHTTPHeaderField: "apikey")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["email": email, "password": password])
        let (data, response) = try await URLSession.shared.data(for: req)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw APIError.auth("Přihlášení nevyšlo. Zkontroluj e-mail a heslo.")
        }
        let s = try JSONDecoder().decode(Session.self, from: data)
        session = s
        Keychain.save(s)
    }

    func signOut() {
        session = nil
        Keychain.clear()
    }

    private func refreshIfNeeded() async throws {
        guard let s = session else { throw APIError.auth("Nejsi přihlášený.") }
        if let exp = s.expires_at, exp - 60 > Date().timeIntervalSince1970 { return }
        var req = URLRequest(url: Supabase.url.appending(path: "auth/v1/token").appending(queryItems: [.init(name: "grant_type", value: "refresh_token")]))
        req.httpMethod = "POST"
        req.setValue(Supabase.key, forHTTPHeaderField: "apikey")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["refresh_token": s.refresh_token])
        let (data, response) = try await URLSession.shared.data(for: req)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            signOut()
            throw APIError.auth("Přihlášení vypršelo. Přihlas se znovu.")
        }
        let fresh = try JSONDecoder().decode(Session.self, from: data)
        session = fresh
        Keychain.save(fresh)
    }

    private func request(_ path: String, query: [URLQueryItem] = [], method: String = "GET", body: Any? = nil, prefer: String? = nil) async throws -> Data {
        try await refreshIfNeeded()
        var req = URLRequest(url: Supabase.url.appending(path: "rest/v1/\(path)").appending(queryItems: query))
        req.httpMethod = method
        req.setValue(Supabase.key, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(session?.access_token ?? "")", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let prefer { req.setValue(prefer, forHTTPHeaderField: "Prefer") }
        if let body { req.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, response) = try await URLSession.shared.data(for: req)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw APIError.http(code, String(data: data, encoding: .utf8) ?? "") }
        return data
    }

    func opportunities() async throws -> [Opportunity] {
        let data = try await request("opportunities", query: [.init(name: "select", value: "*"), .init(name: "order", value: "created_at.desc")])
        return try decoder.decode([Opportunity].self, from: data)
    }

    func update(_ id: UUID, _ fields: [String: Any]) async throws {
        var body = fields
        body["updated_at"] = ISO8601DateFormatter().string(from: Date())
        _ = try await request("opportunities", query: [.init(name: "id", value: "eq.\(id.uuidString.lowercased())")], method: "PATCH", body: body)
    }

    func journal() async throws -> [JournalEntry] {
        let data = try await request("journal_entries", query: [.init(name: "select", value: "*"), .init(name: "order", value: "created_at.desc")])
        return try decoder.decode([JournalEntry].self, from: data)
    }

    func addJournal(text: String, link: String?, images: [String] = [], opportunityId: UUID?) async throws {
        var body: [String: Any] = ["text": text, "ai_status": "ceka", "images": images]
        if let link, !link.isEmpty { body["link"] = link }
        if let opportunityId { body["opportunity_id"] = opportunityId.uuidString.lowercased() }
        _ = try await request("journal_entries", method: "POST", body: body, prefer: "return=minimal")
    }

    func updateJournal(_ id: UUID, _ fields: [String: Any]) async throws {
        _ = try await request("journal_entries", query: [.init(name: "id", value: "eq.\(id.uuidString.lowercased())")], method: "PATCH", body: fields)
    }

    func deleteJournal(_ entry: JournalEntry) async throws {
        _ = try await request("journal_entries", query: [.init(name: "id", value: "eq.\(entry.id.uuidString.lowercased())")], method: "DELETE")
        for path in entry.images ?? [] {
            var req = URLRequest(url: Supabase.url.appending(path: "storage/v1/object/journal/\(path)"))
            req.httpMethod = "DELETE"
            authorize(&req)
            _ = try? await URLSession.shared.data(for: req)
        }
    }

    // MARK: Screenshoty (soukromý bucket „journal“)

    private let imageCache = NSCache<NSString, NSData>()

    /// Zmenší na max. 1600 px a nahraje jako JPEG. Vrací cestu v bucketu.
    func uploadImage(_ data: Data) async throws -> String {
        try await refreshIfNeeded()
        let jpeg = ImageTools.jpeg(data, maxSide: 1600) ?? data
        let path = "\(Date().formatted(.iso8601.year().month()))/\(UUID().uuidString.lowercased()).jpg"
        var req = URLRequest(url: Supabase.url.appending(path: "storage/v1/object/journal/\(path)"))
        req.httpMethod = "POST"
        authorize(&req)
        req.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        let (body, response) = try await URLSession.shared.upload(for: req, from: jpeg)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw APIError.http(code, String(data: body, encoding: .utf8) ?? "") }
        imageCache.setObject(jpeg as NSData, forKey: path as NSString)
        return path
    }

    func image(_ path: String) async throws -> Data {
        if let hit = imageCache.object(forKey: path as NSString) { return hit as Data }
        try await refreshIfNeeded()
        var req = URLRequest(url: Supabase.url.appending(path: "storage/v1/object/authenticated/journal/\(path)"))
        authorize(&req)
        let (data, response) = try await URLSession.shared.data(for: req)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw APIError.http((response as? HTTPURLResponse)?.statusCode ?? 0, "") }
        imageCache.setObject(data as NSData, forKey: path as NSString)
        return data
    }

    private func authorize(_ req: inout URLRequest) {
        req.setValue(Supabase.key, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(session?.access_token ?? "")", forHTTPHeaderField: "Authorization")
    }
}

/// Přihlášení drží Keychain (ne UserDefaults), aby token nebyl v běžném úložišti.
enum Keychain {
    private static let account = "radar.session"

    static func save(_ session: Session) {
        guard let data = try? JSONEncoder().encode(session) else { return }
        clear()
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: account, kSecValueData as String: data]
        SecItemAdd(query as CFDictionary, nil)
    }

    static func load() -> Session? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: account, kSecReturnData as String: true]
        var out: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return try? JSONDecoder().decode(Session.self, from: data)
    }

    static func clear() {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: account] as CFDictionary)
    }
}
