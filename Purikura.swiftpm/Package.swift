// swift-tools-version: 5.9
import PackageDescription
import AppleProductTypes

let package = Package(
    name: "Purikura",
    platforms: [.iOS("17.0")],
    products: [
        .iOSApplication(
            name: "Purikura",
            targets: ["AppModule"],
            bundleIdentifier: "com.keiju.purikura",
            teamIdentifier: "6HY8YSMK7C",
            displayVersion: "1.0",
            bundleVersion: "1",
            appIcon: .placeholder(icon: .camera),
            accentColor: .presetColor(.pink),
            supportedDeviceFamilies: [.pad, .phone],
            supportedInterfaceOrientations: [.portrait, .landscapeLeft, .landscapeRight],
            capabilities: [
                .camera(purposeString: "プリクラ風の写真を撮るためにカメラを使います。"),
                .photoLibrary(purposeString: "写真を選んで編集するために使います。")
            ],
            appCategory: .photography
        )
    ],
    targets: [
        .executableTarget(
            name: "AppModule",
            path: ".",
            resources: [.process("Resources")]
        )
    ]
)
