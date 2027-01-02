import XCTest
import LuaMetadata
import LuaRuntime

/// The capabilities in the descriptions, which the catalog's requirements
/// come from.
final class CapabilityDescriptionTests: XCTestCase {
    private let catalog = try! Catalog.standard()

    private func requirements(_ name: String) throws -> Requirements {
        catalog.requirements(of: try XCTUnwrap(catalog.entry(named: name), name))
    }

    /// Completion offers each with the words of its details.
    func testEveryCapabilityIsOffered() throws {
        for name in ["app.capability", "app.is_available"] {
            let offered = try XCTUnwrap(catalog.entry(named: name)).signatures[0].parameters[0].suggestions
            XCTAssertEqual(offered.map(\.insert), LuaCapability.allCases.map { "\"\($0.rawValue)\"" })
            XCTAssertEqual(offered.map(\.description), LuaCapability.allCases.map(\.details.summary))
        }
    }

    /// Each is needed by some function; one that is not would be a mistake.
    func testEveryCapabilityIsUsed() {
        var used = Set(catalog.entries.flatMap { catalog.requirements(of: $0).capabilities })
        // These are for an argument: camera.set's `torch`, and secrets that
        // need confirmation.
        used.formUnion([.torch, .faceID])
        XCTAssertEqual(Set(LuaCapability.allCases).subtracting(used), [])
    }

    func testRestrictions() throws {
        XCTAssertEqual(try requirements("sensors.steps").restrictions, [
            "Does not work when iOS refreshes a widget.", "Needs a step counter.",
            "iOS asks whether the app may know your motion and fitness."])
        XCTAssertEqual(try requirements("timers.start").restrictions, [
            "Does not work when iOS refreshes a widget.", "Needs iOS 26 or later.", "iOS asks whether the app may set timers."])
        XCTAssertEqual(try requirements("haptics.stop").capabilities, [.haptics], "from its library")
        XCTAssertEqual(try requirements("location.distance"), Requirements())
        XCTAssertEqual(try requirements("string.find"), Requirements())
    }

    func testRestrictionsThatDependOnArguments() throws {
        XCTAssertEqual(try requirements("camera.depth").restrictions, [
            "Works only while the script runs on screen.", "iOS asks whether the app may use the camera.",
            "`front_depth`: Needs a Face ID camera.", "`back_depth`: Needs a LiDAR scanner, which Pro iPhones have."])
        let watch = try requirements("sensors.watch").restrictions
        XCTAssertEqual(watch.first, "Works only while the script runs on screen.")
        XCTAssertFalse(watch.joined().contains("widget"), "that is said already")
        XCTAssertTrue(watch.contains("`compass`: Needs a compass."))
        let read = try requirements("sensors.read").restrictions
        XCTAssertTrue(read.contains("`battery`: Does not work when iOS refreshes a widget."), "\(read)")
    }

    func testUnknownNamesAreFound() {
        let library = LibraryDescription(name: "test", origin: .user, summary: "Test.", capabilities: ["a"], entries: [
            Entry(name: "test.f", kind: .function, summary: "Test.", signatures: [Signature()],
                  capabilities: ["camera", "b"], capabilityChoices: ["c"]),
        ])
        XCTAssertEqual(catalog.adding(library).validate().map(\.message),
                       ["unknown capability a", "unknown capability b", "unknown capability c"])
        XCTAssertEqual(try Catalog.decodeLibrary(from: Catalog.encode(library)), library)
    }
}
