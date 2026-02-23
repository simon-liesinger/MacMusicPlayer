// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MacMusicPlayer",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "MacMusicPlayer",
            path: "Sources/MacMusicPlayer",
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "Info.plist"
                ])
            ]
        )
    ]
)
