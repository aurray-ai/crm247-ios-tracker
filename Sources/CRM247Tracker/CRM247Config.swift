import Foundation

public struct CRM247Config {
    public let domainId: String
    public let baseURL: URL
    public let trackingEndpoint: URL?
    public let storageNamespace: String
    public let sessionTimeoutMinutes: Int
    public let batchSize: Int
    public let batchIntervalSeconds: TimeInterval
    public let maxQueueSize: Int
    public let requestTimeoutSeconds: TimeInterval
    public let consentRequired: Bool
    public let hasConsent: (() -> Bool)?
    public let debug: Bool

    public init(
        domainId: String,
        baseURL: URL = URL(string: "https://api.auray.net")!,
        trackingEndpoint: URL? = nil,
        storageNamespace: String = "crm247.ai",
        sessionTimeoutMinutes: Int = 43200,
        batchSize: Int = 10,
        batchIntervalSeconds: TimeInterval = 5,
        maxQueueSize: Int = 500,
        requestTimeoutSeconds: TimeInterval = 15,
        consentRequired: Bool = false,
        hasConsent: (() -> Bool)? = nil,
        debug: Bool = false
    ) {
        let trimmedDomainId = domainId.trimmingCharacters(in: .whitespacesAndNewlines)
        precondition(!trimmedDomainId.isEmpty, "domainId is required")

        self.domainId = trimmedDomainId
        self.baseURL = baseURL
        self.trackingEndpoint = trackingEndpoint
        self.storageNamespace = storageNamespace
        self.sessionTimeoutMinutes = sessionTimeoutMinutes
        self.batchSize = max(1, min(500, batchSize))
        self.batchIntervalSeconds = max(1, batchIntervalSeconds)
        self.maxQueueSize = max(maxQueueSize, self.batchSize)
        self.requestTimeoutSeconds = max(5, requestTimeoutSeconds)
        self.consentRequired = consentRequired
        self.hasConsent = hasConsent
        self.debug = debug
    }

    var resolvedTrackingEndpoint: URL {
        if let trackingEndpoint {
            return trackingEndpoint
        }
        return baseURL
            .appendingPathComponent("api")
            .appendingPathComponent("v1")
            .appendingPathComponent("crm")
            .appendingPathComponent("tracking")
    }
}
