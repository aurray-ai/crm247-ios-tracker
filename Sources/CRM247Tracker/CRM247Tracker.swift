import Foundation
#if canImport(UIKit)
import UIKit
#endif

public final class CRM247Tracker {
    public static let shared = CRM247Tracker()

    private let workQueue = DispatchQueue(label: "ai.crm247.tracker.queue")
    private let isoFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()

    private var initialized = false
    private var config: CRM247Config?
    private var store: TrackerStore?
    private var networkClient: TrackerNetworkClient?
    private var timer: DispatchSourceTimer?

    private var visitorReady = false
    private var flushInFlight = false

    private var visitorId = ""
    private var sessionId = ""

    private var currentScreenName: String?
    private var currentScreenPageURL: String?
    private var previousScreenPageURL: String?
    private var currentScreenStartedAt: Date?
    private var lastSentActiveMs: Int64 = 0

    private var pageVisitId: String?
    private var pageEventSeq = 0

    private var contextMetadata: [String: JSONValue] = [:]
    private var eventQueue: [TrackerEvent] = []

    private init() {}

    public func initialize(config: CRM247Config) {
        workQueue.async {
            self.initializeLocked(config: config)
        }
    }

    public func identify(email: String, properties: [String: Any] = [:]) {
        workQueue.async {
            guard self.canTrackLocked(), !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            self.registerVisitorLocked(email: email.trimmingCharacters(in: .whitespacesAndNewlines), properties: properties)
        }
    }

    public func screen(_ screenName: String, properties: [String: Any] = [:]) {
        workQueue.async {
            guard self.canTrackLocked() else { return }
            let name = screenName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return }

            self.emitTimeOnCurrentScreenLocked(reason: "page_visit_end", force: true)

            self.previousScreenPageURL = self.currentScreenPageURL
            self.currentScreenName = name
            self.currentScreenPageURL = self.pageURLForScreen(name)
            self.currentScreenStartedAt = Date()
            self.lastSentActiveMs = 0
            self.pageVisitId = self.generateId(prefix: "pv")
            self.pageEventSeq = 0

            var metadata = properties
            metadata["reason"] = "page_visit_start"
            metadata["screen_name"] = name
            metadata["platform"] = "ios"

            let event = self.buildEventLocked(
                eventType: EventType.pageView.rawValue,
                metadata: metadata,
                pageURL: self.currentScreenPageURL,
                pageTitle: name,
                referrer: self.previousScreenPageURL
            )
            self.enqueueLocked(event)
            self.flushIfNeededLocked()
        }
    }

    public func track(eventType: String, metadata: [String: Any] = [:]) {
        workQueue.async {
            guard self.canTrackLocked() else { return }
            let normalized = EventType.normalize(eventType)
            let event = self.buildEventLocked(
                eventType: normalized,
                metadata: metadata,
                pageURL: self.currentScreenPageURL,
                pageTitle: self.currentScreenName,
                referrer: self.previousScreenPageURL
            )
            self.enqueueLocked(event)
            self.flushIfNeededLocked()
        }
    }

    public func flush() {
        workQueue.async {
            guard self.canTrackLocked() else { return }
            self.emitTimeOnCurrentScreenLocked(reason: "heartbeat", force: false)
            self.flushLocked(forceAll: true)
        }
    }

    public func reset() {
        workQueue.async {
            guard let store = self.store else { return }
            store.clearAll()
            self.eventQueue.removeAll()
            self.visitorReady = false
            self.flushInFlight = false

            self.visitorId = store.getOrCreateVisitorId()
            self.sessionId = self.getOrCreateSessionIdLocked(forceNew: true)

            self.currentScreenName = nil
            self.currentScreenPageURL = nil
            self.previousScreenPageURL = nil
            self.currentScreenStartedAt = nil
            self.lastSentActiveMs = 0
            self.pageVisitId = nil
            self.pageEventSeq = 0

            self.registerVisitorLocked(email: nil, properties: [:])
        }
    }

    public func shutdown() {
        workQueue.async {
            guard self.initialized else { return }
            self.emitTimeOnCurrentScreenLocked(reason: "app_background", force: true)
            self.flushLocked(forceAll: true)
        }
        workQueue.async {
            self.timer?.cancel()
            self.timer = nil
        }
    }

    private func initializeLocked(config: CRM247Config) {
        self.config = config
        self.store = TrackerStore(namespace: config.storageNamespace)
        self.networkClient = TrackerNetworkClient(endpointBase: config.resolvedTrackingEndpoint, timeout: config.requestTimeoutSeconds)
        self.visitorId = self.store?.getOrCreateVisitorId() ?? ""
        self.sessionId = getOrCreateSessionIdLocked()
        self.eventQueue = self.store?.loadQueue() ?? []
        self.contextMetadata = buildContextMetadata()
        self.initialized = true

        startTimerIfNeededLocked()
        registerVisitorLocked(email: nil, properties: [:])
    }

    private func startTimerIfNeededLocked() {
        guard timer == nil, let config else { return }
        let timer = DispatchSource.makeTimerSource(queue: workQueue)
        let interval = config.batchIntervalSeconds
        timer.schedule(deadline: .now() + interval, repeating: interval)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            guard self.canTrackLocked() else { return }
            self.emitTimeOnCurrentScreenLocked(reason: "heartbeat", force: false)
            self.flushLocked(forceAll: false)
        }
        self.timer = timer
        timer.resume()
    }

    private func canTrackLocked() -> Bool {
        guard initialized, let config else { return false }
        if !config.consentRequired { return true }
        return config.hasConsent?() == true
    }

    private func registerVisitorLocked(email: String?, properties: [String: Any]) {
        guard let config, let networkClient, let store else { return }
        let mergedProps = mergeJSONMaps(contextMetadata, properties.toJSONValueMap())
        let payload: [String: Any] = [
            "domain_id": config.domainId,
            "visitor_id": visitorId,
            "email": email ?? NSNull(),
            "page_url": currentScreenPageURL ?? "app://unknown",
            "page_title": currentScreenName ?? "Unknown Screen",
            "referrer": previousScreenPageURL ?? NSNull(),
            "user_agent": userAgentString(),
            "ip_address": NSNull(),
            "properties": mergedProps.toJSONObject(),
        ]

        let response = networkClient.postJSON(path: "/visitor", bodyObject: payload)
        guard response.ok else {
            visitorReady = false
            log("Visitor registration failed: status=\(response.statusCode)")
            return
        }

        if let responseVisitorId = response.json?["visitor_id"] as? String,
           !responseVisitorId.isEmpty,
           responseVisitorId != visitorId {
            visitorId = responseVisitorId
            store.setVisitorId(responseVisitorId)
            eventQueue = eventQueue.map { event in
                var copy = event
                copy.visitorId = responseVisitorId
                return copy
            }
            store.saveQueue(eventQueue)
        }

        visitorReady = true
        flushLocked(forceAll: false)
    }

    private func buildEventLocked(
        eventType: String,
        metadata: [String: Any],
        pageURL: String?,
        pageTitle: String?,
        referrer: String?
    ) -> TrackerEvent {
        refreshSessionActivityLocked()
        pageEventSeq += 1

        var mergedMetadata = mergeJSONMaps(contextMetadata, metadata.toJSONValueMap())
        mergedMetadata["page_visit_id"] = pageVisitId.map(JSONValue.string) ?? .null
        mergedMetadata["event_seq"] = .number(Double(pageEventSeq))

        return TrackerEvent(
            domainId: config?.domainId ?? "",
            visitorId: visitorId,
            eventType: eventType,
            pageUrl: pageURL ?? "app://unknown",
            pageTitle: pageTitle ?? "Unknown Screen",
            referrer: referrer,
            metadata: mergedMetadata,
            sessionId: sessionId,
            timestamp: isoNow()
        )
    }

    private func enqueueLocked(_ event: TrackerEvent) {
        guard let config, let store else { return }
        if eventQueue.count >= config.maxQueueSize {
            eventQueue.removeFirst()
        }
        eventQueue.append(event)
        store.saveQueue(eventQueue)
    }

    private func flushIfNeededLocked() {
        guard let config else { return }
        guard visitorReady else { return }
        guard eventQueue.count >= config.batchSize else { return }
        flushLocked(forceAll: false)
    }

    private func flushLocked(forceAll: Bool) {
        guard canTrackLocked(), let config, let store, let networkClient else { return }

        while true {
            guard visitorReady, !flushInFlight, !eventQueue.isEmpty else { return }

            let count = forceAll ? eventQueue.count : min(config.batchSize, eventQueue.count)
            guard count > 0 else { return }

            let batch = Array(eventQueue.prefix(count))
            eventQueue.removeFirst(count)
            store.saveQueue(eventQueue)
            flushInFlight = true

            let encoder = JSONEncoder()
            encoder.outputFormatting = []
            guard let batchData = try? encoder.encode(batch),
                  let batchJSON = try? JSONSerialization.jsonObject(with: batchData, options: []) else {
                flushInFlight = false
                eventQueue.insert(contentsOf: batch, at: 0)
                store.saveQueue(eventQueue)
                return
            }

            let response = networkClient.postJSON(path: "/events/batch", bodyObject: ["events": batchJSON])
            flushInFlight = false

            if !response.ok {
                eventQueue.insert(contentsOf: batch, at: 0)
                store.saveQueue(eventQueue)
                log("Batch flush failed: status=\(response.statusCode)")
                return
            }

            if !forceAll { return }
        }
    }

    private func emitTimeOnCurrentScreenLocked(reason: String, force: Bool) {
        let activeMs = currentActiveMsLocked()
        guard activeMs > 0 else { return }
        let deltaMs = max(0, activeMs - lastSentActiveMs)
        if !force && deltaMs < 1000 { return }

        let event = buildEventLocked(
            eventType: EventType.timeOnPage.rawValue,
            metadata: [
                "active_ms_delta": deltaMs,
                "active_ms_total": activeMs,
                "reason": reason,
            ],
            pageURL: currentScreenPageURL,
            pageTitle: currentScreenName,
            referrer: previousScreenPageURL
        )
        enqueueLocked(event)
        lastSentActiveMs = activeMs
    }

    private func currentActiveMsLocked() -> Int64 {
        guard let start = currentScreenStartedAt else { return 0 }
        let ms = Int64(Date().timeIntervalSince(start) * 1000)
        return max(0, ms)
    }

    private func refreshSessionActivityLocked() {
        sessionId = getOrCreateSessionIdLocked(forceNew: false)
    }

    private func getOrCreateSessionIdLocked(forceNew: Bool = false) -> String {
        guard let config, let store else { return generateId(prefix: "sess") }
        let nowMs = nowEpochMs()
        let timeoutMs = Int64(config.sessionTimeoutMinutes) * 60 * 1000

        if !forceNew, let saved = store.getSession() {
            let stillValid = (nowMs - saved.lastSeenAtMs) <= timeoutMs
            if stillValid {
                let updated = SessionState(id: saved.id, createdAtMs: saved.createdAtMs, lastSeenAtMs: nowMs)
                store.saveSession(updated)
                return updated.id
            }
        }

        let newId = generateId(prefix: "sess")
        store.saveSession(SessionState(id: newId, createdAtMs: nowMs, lastSeenAtMs: nowMs))
        return newId
    }

    private func pageURLForScreen(_ screenName: String) -> String {
        let appBundle = Bundle.main.bundleIdentifier ?? "app"
        let slug = screenName
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "-")
            .replacingOccurrences(of: "[^a-z0-9_-]", with: "", options: .regularExpression)
        return "app://\(appBundle)/\(slug.isEmpty ? "screen" : slug)"
    }

    private func buildContextMetadata() -> [String: JSONValue] {
        var map: [String: JSONValue] = [
            "platform": .string("ios"),
            "sdk_name": .string("crm247-ios"),
            "sdk_version": .string("0.1.0"),
            "locale": .string(Locale.current.identifier),
            "timezone": .string(TimeZone.current.identifier),
            "os_name": .string("iOS"),
        ]

        if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
            map["app_version"] = .string(version)
        }
        if let bundleId = Bundle.main.bundleIdentifier {
            map["app_bundle"] = .string(bundleId)
        }

        #if canImport(UIKit)
        let device = UIDevice.current
        map["os_version"] = .string(device.systemVersion)
        map["device_model"] = .string(device.model)
        #endif

        return map
    }

    private func userAgentString() -> String {
        #if canImport(UIKit)
        let device = UIDevice.current
        return "crm247-ios/\(device.systemVersion) (\(device.model))"
        #else
        return "crm247-ios"
        #endif
    }

    private func mergeJSONMaps(_ left: [String: JSONValue], _ right: [String: JSONValue]) -> [String: JSONValue] {
        var merged = left
        right.forEach { merged[$0.key] = $0.value }
        return merged
    }

    private func isoNow() -> String {
        isoFormatter.string(from: Date())
    }

    private func nowEpochMs() -> Int64 {
        Int64(Date().timeIntervalSince1970 * 1000)
    }

    private func generateId(prefix: String) -> String {
        "\(prefix)_\(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased())"
    }

    private func log(_ message: String) {
        guard let config, config.debug else { return }
        print("[CRM247Tracker] \(message)")
    }
}

private extension Dictionary where Key == String, Value == JSONValue {
    func toJSONObject() -> [String: Any] {
        var result: [String: Any] = [:]
        for (key, value) in self {
            result[key] = value.foundationValue
        }
        return result
    }
}

private extension JSONValue {
    var foundationValue: Any {
        switch self {
        case let .string(value):
            return value
        case let .number(value):
            return value
        case let .bool(value):
            return value
        case let .object(value):
            var result: [String: Any] = [:]
            for (k, v) in value {
                result[k] = v.foundationValue
            }
            return result
        case let .array(value):
            return value.map { $0.foundationValue }
        case .null:
            return NSNull()
        }
    }
}
