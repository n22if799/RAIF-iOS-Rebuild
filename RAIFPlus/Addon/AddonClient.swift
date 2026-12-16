import Foundation

enum AddonError: LocalizedError {
    case invalidURL
    case notHTTPS
    case badStatus(Int)
    case emptyManifest
    case decoder

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "الرابط غير صالح"
        case .notHTTPS: return "يجب أن يبدأ الرابط بـ https"
        case .badStatus(let code): return "استجابة غير متوقعة من المستودع (\(code))"
        case .emptyManifest: return "لا يحتوي الرابط على manifest صالح"
        case .decoder: return "تعذّر قراءة بيانات المستودع"
        }
    }
}

/// Speaks the Stremio add-on protocol: manifest, catalog, meta, stream.
struct AddonClient {
    private let session: URLSession

    init(session: URLSession? = nil) {
        if let session {
            self.session = session
            return
        }
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 20
        config.waitsForConnectivity = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: config)
    }

    // MARK: Manifest

    func manifest(from string: String) async throws -> (manifest: AddonManifest, manifestURL: URL, base: URL) {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var url = URL(string: trimmed), let scheme = url.scheme else { throw AddonError.invalidURL }
        guard scheme.lowercased() == "https" else { throw AddonError.notHTTPS }
        if !url.path.hasSuffix("manifest.json") {
            url = url.appendingPathComponent("manifest.json")
        }

        let (data, response) = try await session.data(from: url)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw AddonError.badStatus(http.statusCode)
        }
        guard !data.isEmpty else { throw AddonError.emptyManifest }
        guard let decoded = try? JSONDecoder().decode(AddonManifest.self, from: data), !decoded.id.isEmpty else {
            throw AddonError.decoder
        }

        let basePath = url.deletingLastPathComponent()
        return (decoded, url, basePath)
    }

    // MARK: Resources

    func catalog(addon: InstalledAddon, type: String, id: String, extras: [String: String] = [:]) async throws -> [MetaPreview] {
        let url = try resourceURL(addon: addon, resource: "catalog", type: type, id: id, extras: extras)
        let response: CatalogResponse = try await get(url)
        return response.metas ?? []
    }

    func meta(addon: InstalledAddon, type: String, id: String) async throws -> MetaDetail? {
        let url = try resourceURL(addon: addon, resource: "meta", type: type, id: id)
        let response: MetaResponse = try await get(url)
        return response.meta
    }

    func streams(addon: InstalledAddon, type: String, id: String) async throws -> [StreamItem] {
        let url = try resourceURL(addon: addon, resource: "stream", type: type, id: id)
        let response: StreamResponse = try await get(url)
        return response.streams ?? []
    }

    func subtitles(addon: InstalledAddon, type: String, id: String) async throws -> [SubtitleEntry] {
        let url = try resourceURL(addon: addon, resource: "subtitles", type: type, id: id)
        let response: SubtitlesResponse = try await get(url)
        return response.subtitles ?? []
    }

    // MARK: Plumbing

    private func resourceURL(
        addon: InstalledAddon,
        resource: String,
        type: String,
        id: String,
        extras: [String: String] = [:]
    ) throws -> URL {
        guard let base = addon.base else { throw AddonError.invalidURL }
        let encodedType = type.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? type
        let encodedID = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id

        var path = base.absoluteString
        if path.hasSuffix("/") { path.removeLast() }
        path += "/\(resource)/\(encodedType)/\(encodedID)"

        if !extras.isEmpty {
            let segment = extras
                .sorted { $0.key < $1.key }
                .map { key, value in
                    let encoded = value.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? value
                    return "\(key)=\(encoded)"
                }
                .joined(separator: "&")
            path += "/\(segment)"
        }
        path += ".json"

        guard let url = URL(string: path) else { throw AddonError.invalidURL }
        return url
    }

    private func get<T: Decodable>(_ url: URL) async throws -> T {
        let (data, response) = try await session.data(from: url)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw AddonError.badStatus(http.statusCode)
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw AddonError.decoder
        }
    }
}
