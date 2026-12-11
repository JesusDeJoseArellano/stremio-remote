import Foundation

/// Stremio's own public catalog (no account or API key needed).
enum Cinemeta {
    static let base = "https://v3-cinemeta.strem.io"

    static func catalog(type: String, search: String) async throws -> [MetaPreview] {
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let path: String
        if q.isEmpty {
            path = "/catalog/\(type)/top.json"
        } else {
            let encoded = q.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/?#"))) ?? q
            path = "/catalog/\(type)/top/search=\(encoded).json"
        }
        let (data, _) = try await URLSession.shared.data(from: URL(string: base + path)!)
        return try JSONDecoder().decode(CatalogResponse.self, from: data).metas
    }

    static func meta(type: String, id: String) async throws -> MetaDetail {
        let url = URL(string: "\(base)/meta/\(type)/\(id).json")!
        let (data, _) = try await URLSession.shared.data(from: url)
        return try JSONDecoder().decode(MetaResponse.self, from: data).meta
    }
}

struct CatalogResponse: Decodable {
    let metas: [MetaPreview]
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        metas = ((try? c.decode([Lenient<MetaPreview>].self, forKey: .metas)) ?? []).compactMap(\.value)
    }
    enum CodingKeys: String, CodingKey { case metas }
}

struct MetaResponse: Decodable { let meta: MetaDetail }

/// Skips items that fail to decode instead of failing the whole list.
struct Lenient<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}

struct MetaPreview: Decodable, Identifiable, Hashable {
    let id: String
    let type: String
    let name: String
    let poster: String?
    let releaseInfo: String?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        type = try c.decode(String.self, forKey: .type)
        name = try c.decode(String.self, forKey: .name)
        poster = try? c.decodeIfPresent(String.self, forKey: .poster)
        releaseInfo = try? c.decodeIfPresent(String.self, forKey: .releaseInfo)
    }
    enum CodingKeys: String, CodingKey { case id, type, name, poster, releaseInfo }
}

struct MetaDetail: Decodable {
    let id: String
    let type: String
    let name: String
    let poster: String?
    let background: String?
    let description: String?
    let releaseInfo: String?
    let imdbRating: String?
    let runtime: String?
    let genres: [String]
    let videos: [Episode]

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        type = try c.decode(String.self, forKey: .type)
        name = try c.decode(String.self, forKey: .name)
        poster = try? c.decodeIfPresent(String.self, forKey: .poster)
        background = try? c.decodeIfPresent(String.self, forKey: .background)
        description = try? c.decodeIfPresent(String.self, forKey: .description)
        releaseInfo = try? c.decodeIfPresent(String.self, forKey: .releaseInfo)
        imdbRating = try? c.decodeIfPresent(String.self, forKey: .imdbRating)
        runtime = try? c.decodeIfPresent(String.self, forKey: .runtime)
        genres = (try? c.decodeIfPresent([String].self, forKey: .genres)) ?? []
        videos = ((try? c.decodeIfPresent([Lenient<Episode>].self, forKey: .videos)) ?? []).compactMap(\.value)
    }
    enum CodingKeys: String, CodingKey {
        case id, type, name, poster, background, description, releaseInfo, imdbRating, runtime, genres, videos
    }
}

struct Episode: Decodable, Identifiable, Hashable {
    let id: String
    let season: Int
    let episode: Int
    let title: String
    let overview: String?
    let thumbnail: String?
    let released: String?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        season = (try? c.decodeIfPresent(Int.self, forKey: .season)) ?? 0
        episode = (try? c.decodeIfPresent(Int.self, forKey: .episode))
            ?? (try? c.decodeIfPresent(Int.self, forKey: .number)) ?? 0
        let name = (try? c.decodeIfPresent(String.self, forKey: .name))
            ?? (try? c.decodeIfPresent(String.self, forKey: .title))
        title = name ?? "Episode \(episode)"
        overview = (try? c.decodeIfPresent(String.self, forKey: .overview))
            ?? (try? c.decodeIfPresent(String.self, forKey: .description))
        thumbnail = try? c.decodeIfPresent(String.self, forKey: .thumbnail)
        released = try? c.decodeIfPresent(String.self, forKey: .released)
    }
    enum CodingKeys: String, CodingKey {
        case id, season, episode, number, name, title, overview, description, thumbnail, released
    }
}
