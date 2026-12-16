// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "LuaRuntime",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "LuaRuntime", targets: ["LuaRuntime"]),
    ],
    targets: [
        // Official Lua 5.4 C sources (unmodified, see Sources/CLua/lua) plus
        // the host runtime support in luart.c.
        .target(
            name: "CLua",
            path: "Sources/CLua",
            cSettings: [
                .define("LUA_USE_POSIX", .when(platforms: [.macOS, .linux, .macCatalyst])),
                // LUA_USE_IOS implies LUA_USE_POSIX and stubs out system().
                .define("LUA_USE_IOS", .when(platforms: [.iOS, .tvOS, .watchOS, .visionOS])),
                .headerSearchPath("include"),
            ]
        ),
        .target(
            name: "LuaRuntime",
            dependencies: ["CLua"]
        ),
        .testTarget(
            name: "LuaRuntimeTests",
            dependencies: ["LuaRuntime"]
        ),
    ],
    cLanguageStandard: .c11
)
