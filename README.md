# CRM247 iOS Tracker (Swift)

Lightweight iOS tracker SDK for CRM247 visitor/activity tracking.

## What it does

- Registers a visitor with your CRM247 tracking backend
- Queues events locally and sends them in batches
- Tracks screen/page views
- Tracks custom events
- Tracks time-on-screen heartbeats
- Persists visitor/session/event queue across app restarts

## Install (Swift Package Manager)

Add the package to Xcode using your repository URL, then import:

```swift
import CRM247Tracker
```

## Quick Start

```swift
import CRM247Tracker

func setupTracking() {
    let config = CRM247Config(
        domainId: "YOUR_DOMAIN_ID",
        baseURL: URL(string: "https://api.auray.net")!,
        debug: true
    )

    CRM247Tracker.shared.initialize(config: config)
}
```

## Identify a Contact

```swift
CRM247Tracker.shared.identify(
    email: "jane@company.com",
    properties: [
        "firstname": "Jane",
        "lastname": "Doe",
        "plan": "Pro"
    ]
)
```

## Track Screens and Events

```swift
CRM247Tracker.shared.screen("Pricing")

CRM247Tracker.shared.track(
    eventType: "click",
    metadata: [
        "element_text": "Start Trial",
        "element_tag": "button"
    ]
)
```

## Flush / Reset

```swift
CRM247Tracker.shared.flush()
CRM247Tracker.shared.reset()
```

## Notes

- Events are batched to reduce network requests.
- `page_visit_id` and `event_seq` are included in event metadata automatically.
- If consent is required, pass `consentRequired: true` and `hasConsent`.
