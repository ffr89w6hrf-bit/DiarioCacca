// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "DiarioBimbiCore", platforms: [.macOS(.v13), .iOS(.v16)], products: [.library(name: "DiarioBimbiCore", targets: ["DiarioBimbiCore"])], targets: [.target(name:"DiarioBimbiCore",path:"Core"), .testTarget(name:"DiarioBimbiCoreTests",dependencies:["DiarioBimbiCore"],path:"Tests")])
