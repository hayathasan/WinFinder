// swift-tools-version: 5.10
import PackageDescription

let package = Package(
	name: "WinFinder",
	platforms: [
		.macOS(.v14)
	],
	targets: [
		.executableTarget(
			name: "WinFinder",
			path: "Sources/WinFinder"
		)
	]
)
