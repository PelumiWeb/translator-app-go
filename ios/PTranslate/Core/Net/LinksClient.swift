import Foundation

/// A listening link (ADR 0042): something the user said face to face, translated and in their voice, on a page of the
/// website for anyone who has the link.
struct ListeningLink: Decodable, Equatable, Identifiable, Sendable {
    let id: String
    /// The secret end of its address. The server says it once, when the link is made, and does not keep it.
    let token: String?
    let language: Language
    let text: String
    let expiresAt: Date

    init(id: String, token: String? = nil, language: Language, text: String, expiresAt: Date) {
        self.id = id
        self.token = token
        self.language = language
        self.text = text
        self.expiresAt = expiresAt
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        token = try container.decodeIfPresent(String.self, forKey: .token)
        language = Language(try container.decode(String.self, forKey: .lang))
        text = try container.decode(String.self, forKey: .text)
        expiresAt = try container.decode(Date.self, forKey: .expiresAt)
    }

    enum CodingKeys: String, CodingKey {
        case id, token, lang, text
        case expiresAt = "expires_at"
    }
}

/// Makes, lists and stops the user's listening links.
final class LinksClient: Sendable {
    private let rest: Rest

    init(rest: Rest) {
        self.rest = rest
    }

    /// A link to the speech that job `jobID` made. Throws with code "speech_not_found" once the server no longer has
    /// it, an hour after it was made, and "link_limit_reached" past what one day allows.
    func create(jobID: String) async throws -> ListeningLink {
        try await rest.send("POST", "/v1/listening-links", json: ["job_id": jobID])
    }

    /// Those that still work, the newest first.
    func working() async throws -> [ListeningLink] {
        struct Answer: Decodable { let links: [ListeningLink] }
        return try await rest.get("/v1/me/listening-links", as: Answer.self).links
    }

    func stop(id: String) async throws {
        try await rest.send(await rest.request("/v1/listening-links/\(id)", method: "DELETE"))
    }
}
