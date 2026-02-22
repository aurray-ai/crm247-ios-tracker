import Foundation

struct SessionState: Codable {
    let id: String
    let createdAtMs: Int64
    let lastSeenAtMs: Int64
}

struct TrackerEvent: Codable {
    let domainId: String
    var visitorId: String
    let eventType: String
    let pageUrl: String
    let pageTitle: String
    let referrer: String?
    let metadata: [String: JSONValue]
    let sessionId: String
    let timestamp: String

    enum CodingKeys: String, CodingKey {
        case domainId = "domain_id"
        case visitorId = "visitor_id"
        case eventType = "event_type"
        case pageUrl = "page_url"
        case pageTitle = "page_title"
        case referrer
        case metadata
        case sessionId = "session_id"
        case timestamp
    }
}
