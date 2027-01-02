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
        .library(name: "LuaMetadata", targets: ["LuaMetadata"]),
        .library(name: "LuaCompletion", targets: ["LuaCompletion"]),
        .library(name: "LuaInterface", targets: ["LuaInterface"]),
        .library(name: "LuaHomeWidget", targets: ["LuaHomeWidget"]),
    ],
    targets: [
        // Official Lua 5.4 C sources (unmodified, see Sources/CLua/lua) plus
        // the host runtime support in luart.c.
        .target(
            name: "CLua",
            path: "Sources/CLua",
            // Compiled in through the generated libs/*_script.h headers.
            exclude: ["libs/ui.lua", "libs/graphics.lua", "libs/homekit.lua", "libs/accessories.lua", "libs/smart_home.lua", "libs/widgets.lua",
                      "libs/sensing.lua", "libs/sensors.lua", "libs/sound.lua", "libs/camera.lua",
                      "libs/nearby.lua", "libs/bluetooth.lua", "libs/trigger.lua", "libs/app.lua", "libs/secrets.lua",
                      "libs/haptics.lua", "libs/music.lua", "libs/speech.lua", "libs/location.lua",
                      "libs/timers.lua", "libs/vision.lua", "libs/calendar.lua",
                      "libs/network.lua", "libs/socket.lua", "libs/websocket.lua", "libs/mqtt.lua",
                      "libs/webserver.lua", "libs/bonjour.lua", "libs/modules.lua"],
            cSettings: [
                .define("LUA_USE_POSIX", .when(platforms: [.macOS, .linux, .macCatalyst])),
                // LUA_USE_IOS implies LUA_USE_POSIX and stubs out system().
                .define("LUA_USE_IOS", .when(platforms: [.iOS, .tvOS, .watchOS, .visionOS])),
                .headerSearchPath("include"),
            ],
            // The system SQLite, for the 'sqlite' library. On Linux it needs
            // the libsqlite3-dev package. zlib, for 'zip', is there too.
            linkerSettings: [.linkedLibrary("sqlite3"), .linkedLibrary("z")]
        ),
        // What scripts can ask the phone for and what each takes: for
        // `app.capability`, and for the function catalog.
        .target(name: "LuaCapabilities"),
        .target(
            name: "LuaRuntime",
            dependencies: ["CLua", "LuaCapabilities"]
        ),
        .testTarget(
            name: "LuaRuntimeTests",
            dependencies: ["LuaRuntime"]
        ),
        // Draws the 'ui' library's screens with SwiftUI (empty where there
        // is no SwiftUI, such as Linux).
        .target(
            name: "LuaInterface",
            dependencies: ["LuaRuntime"]
        ),
        .testTarget(
            name: "LuaInterfaceTests",
            dependencies: ["LuaInterface", "LuaRuntime"]
        ),
        // Home Screen widgets: keeps what scripts show in them, shares
        // scripts with the widget extension and runs them there.
        .target(
            name: "LuaHomeWidget",
            dependencies: ["LuaRuntime"]
        ),
        .testTarget(
            name: "LuaHomeWidgetTests",
            dependencies: ["LuaHomeWidget", "LuaRuntime"]
        ),
        // Function metadata: the format, its loader and the descriptions of
        // the Lua language and standard library. Foundation only.
        .target(
            name: "LuaMetadata",
            dependencies: ["LuaCapabilities"],
            resources: [.copy("Libraries")]
        ),
        .testTarget(
            name: "LuaMetadataTests",
            dependencies: ["LuaMetadata", "LuaRuntime"]
        ),
        // Code intelligence: completion lists, argument suggestions and
        // placeholder navigation. No user interface code, so every platform
        // can use it.
        .target(
            name: "LuaCompletion",
            dependencies: ["LuaMetadata"]
        ),
        .testTarget(
            name: "LuaCompletionTests",
            dependencies: ["LuaCompletion", "LuaMetadata"]
        ),
    ],
    cLanguageStandard: .c11
)
