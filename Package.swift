// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "GameOnMac",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "GameOnMac", targets: ["GameOnMac"])
    ],
    targets: [
        .executableTarget(
            name: "GameOnMac",
            path: "Sources/GameOnMac",
            exclude: [
                "Resources/Info.plist"
            ],
            resources: [
                .process("Resources/Assets.xcassets")
            ],
            swiftSettings: [
                // Info.plist를 __TEXT,__info_plist 섹션에 임베드
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "Sources/GameOnMac/Resources/Info.plist"
                ])
            ]
        )
    ]
)
