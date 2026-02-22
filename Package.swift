// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CRM247Tracker",
    platforms: [
        .iOS(.v13)
    ],
    products: [
        .library(
            name: "CRM247Tracker",
            targets: ["CRM247Tracker"]
        )
    ],
    targets: [
        .target(
            name: "CRM247Tracker"
        )
    ]
)
