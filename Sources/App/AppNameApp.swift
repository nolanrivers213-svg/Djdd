// swift-tools-version: 5.9
import PackageDescription
import AppleProductTypes

let package = Package(
    name: "RequestTracker",
    platforms: [.iOS("17.0")],
    products: [
        .iOSApplication(
            name: "RequestTracker",
            targets: ["AppModule"],
            bundleIdentifier: "com.example.requesttracker",
            displayVersion: "1.0",
            bundleVersion: "1",
            appIcon: .placeholder(icon: .gift),
            accentColor: .presetColor(.red),
            supportedDeviceFamilies: [.phone, .pad],
            supportedInterfaceOrientations: [.portrait],
            capabilities: [.faceID(purposeString: "Unlock your requests with Face ID.")]
        )
    ],
    targets: [.executableTarget(name: "AppModule", path: "Sources")]
)
