import Foundation

enum EventType: String {
    case pageView = "page_view"
    case click = "click"
    case formSubmit = "form_submit"
    case download = "download"
    case scroll = "scroll"
    case timeOnPage = "time_on_page"
    case exitIntent = "exit_intent"
    case custom = "custom"

    static func normalize(_ raw: String) -> String {
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return EventType(rawValue: normalized)?.rawValue ?? EventType.custom.rawValue
    }
}
