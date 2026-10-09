// swift-tools-version: 5.10
// NOT: Bu dosya bir Swift Package tanımıdır; TypeScript dünyasındaki package.json'un karşılığı.
// PocketCore'u ayrı bir paket yapıyoruz ki UI'dan bağımsız derlensin ve `swift test` ile
// simülatör açmadan test edilebilsin. Android portunda birebir Kotlin'e çevrilecek katman bu.
import PackageDescription

let package = Package(
    name: "PocketCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "PocketCore", targets: ["PocketCore"])
    ],
    targets: [
        .target(name: "PocketCore"),
        .testTarget(name: "PocketCoreTests", dependencies: ["PocketCore"])
    ]
)
