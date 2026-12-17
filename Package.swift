// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "VaultLedger", platforms: [.macOS(.v14), .iOS(.v17)], products: [.library(name: "Vault", targets: ["Vault"])], targets: [.target(name: "Vault", path: "Vault", exclude: ["Views", "VaultApp.swift", "Assets.xcassets"], sources: ["Models", "Services"]), .testTarget(name: "VaultTests", dependencies: ["Vault"], path: "VaultTests")])
