import Foundation

final class TrackerStore {
    private let defaults: UserDefaults
    private let namespace: String
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(namespace: String, userDefaults: UserDefaults = .standard) {
        self.namespace = namespace
        self.defaults = userDefaults
    }

    private func key(_ suffix: String) -> String {
        "\(namespace).\(suffix)"
    }

    func getVisitorId() -> String? {
        defaults.string(forKey: key("visitor_id"))
    }

    func setVisitorId(_ visitorId: String) {
        defaults.set(visitorId, forKey: key("visitor_id"))
    }

    func getOrCreateVisitorId() -> String {
        if let existing = getVisitorId(), !existing.isEmpty {
            return existing
        }
        let generated = "v_\(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased())"
        setVisitorId(generated)
        return generated
    }

    func getSession() -> SessionState? {
        guard let data = defaults.data(forKey: key("session_state")) else { return nil }
        return try? decoder.decode(SessionState.self, from: data)
    }

    func saveSession(_ session: SessionState) {
        guard let data = try? encoder.encode(session) else { return }
        defaults.set(data, forKey: key("session_state"))
    }

    func loadQueue() -> [TrackerEvent] {
        guard let data = defaults.data(forKey: key("event_queue")) else { return [] }
        return (try? decoder.decode([TrackerEvent].self, from: data)) ?? []
    }

    func saveQueue(_ queue: [TrackerEvent]) {
        guard let data = try? encoder.encode(queue) else { return }
        defaults.set(data, forKey: key("event_queue"))
    }

    func clearAll() {
        let prefix = "\(namespace)."
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(prefix) {
            defaults.removeObject(forKey: key)
        }
    }
}
