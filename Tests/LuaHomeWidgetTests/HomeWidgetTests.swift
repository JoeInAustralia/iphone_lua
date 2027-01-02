import Foundation
import XCTest
@testable import LuaHomeWidget
import LuaRuntime

final class HomeWidgetTests: XCTestCase {
    private var folder: URL!
    private var documents: URL { folder.appendingPathComponent("Documents") }
    private var mirror: URL { folder.appendingPathComponent("Mirror") }
    private var storage: URL { folder.appendingPathComponent("Shared/storage.json") }
    private var values: ScriptStorage {
        ScriptStorage(directory: folder.appendingPathComponent("Shared/Storage"), shared: storage)
    }
    private var store: HomeWidgetStore { HomeWidgetStore(directory: folder.appendingPathComponent("Widgets")) }

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("HomeWidgetTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    private func write(_ name: String, _ text: String) throws {
        let url = documents.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    private func label(_ text: String) -> LuaWidget {
        LuaWidget(id: 1, type: "label", properties: ["text": .string(text)])
    }

    private func runner(secrets: LuaMemorySecrets? = nil) -> HomeWidgetRunner {
        HomeWidgetRunner(store: store, scriptsDirectory: mirror, storage: values, http: nil, secrets: secrets)
    }

    // MARK: Moves

    func testMovedScriptsAreFoundByTheirOldNames() throws {
        let moves = ScriptMoves(file: folder.appendingPathComponent("Shared/moves.json"))
        func current(_ name: String) -> String { moves.current(name, in: documents) }
        func rename(_ old: String, _ new: String) throws {
            let url = documents.appendingPathComponent(new)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: documents.appendingPathComponent(old), to: url)
            try moves.record([(from: old, to: new)])
        }
        try write("a.lua", "")
        XCTAssertEqual(current("a.lua"), "a.lua")
        XCTAssertEqual(current("none.lua"), "none.lua")
        try rename("a.lua", "tools/a.lua")
        try rename("tools/a.lua", "b.lua")
        XCTAssertEqual(current("a.lua"), "b.lua")
        XCTAssertEqual(current("tools/a.lua"), "b.lua")
        // Back to where it was.
        try rename("b.lua", "a.lua")
        XCTAssertEqual(current("a.lua"), "a.lua")
        XCTAssertEqual(current("b.lua"), "a.lua")
        // A new script takes its name over, even once it is gone.
        try write("b.lua", "")
        XCTAssertEqual(current("b.lua"), "b.lua")
        try moves.forget("b.lua")
        try FileManager.default.removeItem(at: documents.appendingPathComponent("b.lua"))
        XCTAssertEqual(current("b.lua"), "b.lua")
        // Uses of a deleted script do not pass to a later one.
        XCTAssertEqual(current("tools/a.lua"), "a.lua")
        try FileManager.default.removeItem(at: documents.appendingPathComponent("a.lua"))
        try moves.forget(deleted: ["a.lua"])
        try write("a.lua", "")
        XCTAssertEqual(current("tools/a.lua"), "tools/a.lua")
    }

    func testWidgetsKeepTheirContentsWhenTheScriptMoves() throws {
        try store.save(LuaHomeWidgetUpdate(refresh: 7200, entries: [LuaHomeWidgetEntry(view: label("x"))]), for: "a.lua")
        let old = try XCTUnwrap(store.record(for: "a.lua"))
        store.move("a.lua", to: "tools/a.lua")
        XCTAssertNil(store.record(for: "a.lua"))
        let new = try XCTUnwrap(store.record(for: "tools/a.lua"))
        XCTAssertEqual(new.script, "tools/a.lua")
        XCTAssertEqual(new.entries, old.entries)
        XCTAssertEqual(new.nextRefresh, old.nextRefresh)
    }

    func testModulesBesideTheScript() async throws {
        try write("tools/both.lua", "return 'beside'")
        try write("tools/beside.lua", "return 'beside'")
        try write("both.lua", "return 'top'")
        try write("top.lua", "return 'top'")
        try write("tools/note.txt", "note")
        try write("tools/main.lua", """
            local words = {require('beside'), require('both'), require('top'), files.read('note.txt')}
            widgets.show(ui.label({text = table.concat(words, ' ')}))
            """)
        try ScriptMirror.sync(from: documents, to: mirror)
        let record = await runner().record(for: "tools/main.lua")
        XCTAssertNil(record?.problem)
        XCTAssertEqual(record?.entries.first?.view?.string("text"), "beside beside top note")
    }

    func testScriptsKnowTheyRunForAWidgetAndCanReadSecrets() async throws {
        try write("a.lua", """
            widgets.show(ui.label({text = app.event().source .. " " .. app.event().action .. " " .. tostring(app.is_on_screen()) .. " " .. secrets.get("key")}))
            """)
        try ScriptMirror.sync(from: documents, to: mirror)
        let secrets = LuaMemorySecrets()
        secrets.setSecret("abc", named: "key", info: LuaSecretInfo(scripts: ["a.lua"]))
        let record = await runner(secrets: secrets).record(for: "a.lua")
        XCTAssertNil(record?.problem)
        XCTAssertEqual(record?.entries.first?.view?.string("text"), "widget refresh false abc")
    }

    func testWidgetsCanUseSmartHomes() async throws {
        try write("a.lua", "local _, _, code = smart_home.connect() widgets.show(ui.label({text = code}))")
        try ScriptMirror.sync(from: documents, to: mirror)
        let homes = LuaSmartHomes(store: LuaMemorySecrets(), http: LuaSimulatedHub(), network: nil)
        let runner = HomeWidgetRunner(store: store, scriptsDirectory: mirror, storage: values, http: nil, smartHomes: homes)
        let record = await runner.record(for: "a.lua")
        XCTAssertNil(record?.problem)
        // Without `smartHomes` it would be "unavailable".
        XCTAssertEqual(record?.entries.first?.view?.string("text"), "not_found")
    }

    // MARK: Store

    func testRecordsSurviveAndSort() throws {
        let now = Date(timeIntervalSince1970: 10_000)
        try store.save(LuaHomeWidgetUpdate(refresh: 7200, entries: [
            LuaHomeWidgetEntry(at: 30_000, view: label("later")),
            LuaHomeWidgetEntry(at: 5_000, view: label("sooner")),
        ]), for: "tools/sun set.lua", now: now)
        let record = try XCTUnwrap(store.record(for: "tools/sun set.lua"))
        XCTAssertEqual(record.entries.map { $0.view?.string("text") }, ["sooner", "later"])
        XCTAssertEqual(record.nextRefresh, now.addingTimeInterval(7200))
        XCTAssertNil(store.record(for: "other.lua"))
        try write("tools/sun set.lua", "")
        store.removeRecords(ofScriptsMissingFrom: documents)
        XCTAssertEqual(store.records().count, 1)
        try FileManager.default.removeItem(at: documents.appendingPathComponent("tools"))
        store.removeRecords(ofScriptsMissingFrom: documents)
        XCTAssertTrue(store.records().isEmpty)
    }

    func testRefreshIsNotTooOften() throws {
        let now = Date()
        try store.save(LuaHomeWidgetUpdate(refresh: 1, entries: [LuaHomeWidgetEntry(view: label("x"))]), for: "a.lua", now: now)
        XCTAssertEqual(store.record(for: "a.lua")!.nextRefresh.timeIntervalSince(now), 15 * 60, accuracy: 1)
    }

    func testTimelineStartsWithTheCurrentEntry() {
        let entries = [100.0, 200, 300].map { LuaHomeWidgetEntry(at: $0, view: label("\($0)")) }
        let record = HomeWidgetRecord(script: "a.lua", updated: Date(), nextRefresh: Date(), entries: entries)
        func times(_ now: Double) -> [Double] {
            record.timeline(from: Date(timeIntervalSince1970: now)).map(\.date.timeIntervalSince1970)
        }
        func first(_ now: Double) -> Double? {
            record.timeline(from: Date(timeIntervalSince1970: now)).first?.entry.at
        }
        XCTAssertEqual(times(250), [250, 300])
        XCTAssertEqual(first(250), 200)
        XCTAssertEqual(first(200), 200)
        XCTAssertEqual(first(50), 100)
        XCTAssertEqual(times(50), [50, 200, 300])
        XCTAssertEqual(times(900), [900])
        XCTAssertEqual(first(900), 300)
        let empty = HomeWidgetRecord(script: "a.lua", updated: Date(), nextRefresh: Date(), entries: [])
        XCTAssertTrue(empty.timeline(from: Date()).isEmpty)
    }

    func testProblemsKeepTheContents() throws {
        try store.save(LuaHomeWidgetUpdate(entries: [LuaHomeWidgetEntry(view: label("x"))]), for: "a.lua")
        store.recordProblem("offline", for: "a.lua")
        var record = try XCTUnwrap(store.record(for: "a.lua"))
        XCTAssertEqual(record.entries.count, 1)
        XCTAssertEqual(record.problem, "offline")
        XCTAssertFalse(record.showsProblem)
        try store.save(LuaHomeWidgetUpdate(entries: [LuaHomeWidgetEntry(view: label("y"))]), for: "a.lua")
        record = try XCTUnwrap(store.record(for: "a.lua"))
        XCTAssertNil(record.problem)
    }

    // MARK: Host

    func testHostKeepsImagesAndRefusesOutsideFiles() throws {
        // A 1 × 1 PNG.
        let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")!
        try png.write(to: documents.appendingPathComponent("dot.png"))
        try png.write(to: folder.appendingPathComponent("secret.png"))
        try write("other.lua", "")
        let host = HomeWidgetHost(script: "a.lua", store: store, scriptsDirectory: documents)
        let lua = try LuaInterpreter(configuration: LuaConfiguration(widgets: host))
        XCTAssertFalse(host.didUpdate)
        try lua.execute("widgets.show({ui.vstack({ui.image({file = 'dot.png'})})})")
        XCTAssertTrue(host.didUpdate)
        let image = try XCTUnwrap(store.record(for: "a.lua")?.entries.first?.view?.children.first)
        XCTAssertEqual(image.string("data"), png.base64EncodedString())
        XCTAssertNil(image.string("file"))
        // For a script in a folder, names start there.
        let inFolder = HomeWidgetHost(script: "tools/b.lua", store: store, scriptsDirectory: documents)
        try write("tools/b.lua", "")
        try png.write(to: documents.appendingPathComponent("tools/own.png"))
        let other = try LuaInterpreter(configuration: LuaConfiguration(widgets: inFolder))
        for file in ["own.png", "../dot.png"] {
            XCTAssertEqual(try other.execute("return widgets.show({ui.image({file = '\(file)'})}) ~= nil"), [.boolean(true)], file)
        }
        XCTAssertEqual(try other.execute("return (widgets.show({ui.image({file = '../../secret.png'})}))"), [.nil])
        XCTAssertEqual(try lua.execute("return (widgets.show({ui.image({file = '../secret.png'})}))"), [.nil])
        XCTAssertEqual(try lua.execute("return (widgets.show({ui.image({file = 'missing.png'})}))"), [.nil])
        try lua.execute("widgets.show({ui.label({text = 'x'}), script = 'other'})")
        XCTAssertNotNil(store.record(for: "other.lua"))
        XCTAssertEqual(try lua.execute("return (widgets.show({ui.label({text = 'x'}), script = 'nobody'}))"), [.nil])
    }

    // MARK: Sharing

    func testMirrorFollowsTheFolder() throws {
        try write("a.lua", "return 1")
        try write("tools/b.lua", "return 2")
        try write("data.json", "{}")
        try write("large.bin", String(repeating: "x", count: ScriptMirror.maximumFileSize + 1))
        XCTAssertEqual(try ScriptMirror.sync(from: documents, to: mirror), ["a.lua", "tools/b.lua"])
        XCTAssertEqual(ScriptMirror.scripts(in: mirror), ["a.lua", "tools/b.lua"])
        func mirrored(_ name: String) -> String? {
            try? String(contentsOf: mirror.appendingPathComponent(name), encoding: .utf8)
        }
        XCTAssertEqual(mirrored("data.json"), "{}")
        XCTAssertNil(mirrored("large.bin"))
        try write("a.lua", "return 3")
        try FileManager.default.removeItem(at: documents.appendingPathComponent("tools"))
        // A folder where there was a file.
        try FileManager.default.removeItem(at: documents.appendingPathComponent("data.json"))
        try write("data.json/c.lua", "return 4")
        XCTAssertEqual(try ScriptMirror.sync(from: documents, to: mirror), ["a.lua", "data.json/c.lua"])
        XCTAssertEqual(mirrored("a.lua"), "return 3")
        XCTAssertEqual(mirrored("data.json/c.lua"), "return 4")
        XCTAssertNil(mirrored("tools/b.lua"))
        // The originals are untouched.
        XCTAssertEqual(try String(contentsOf: documents.appendingPathComponent("a.lua"), encoding: .utf8), "return 3")
    }

    func testStorageIsAdoptedOnce() throws {
        let old = folder.appendingPathComponent("old.json")
        try SharedStorage.adopt(from: old, to: storage)
        XCTAssertFalse(FileManager.default.fileExists(atPath: storage.path))
        try #"{"city":"Sydney"}"#.write(to: old, atomically: true, encoding: .utf8)
        try SharedStorage.adopt(from: old, to: storage)
        let lua = try LuaInterpreter(configuration: LuaConfiguration(storageURL: storage))
        XCTAssertEqual(try lua.execute("return storage.get('city')"), ["Sydney"])
        try lua.execute("storage.set({'city', value = 'Perth'})")
        try SharedStorage.adopt(from: old, to: storage)
        XCTAssertEqual(try LuaInterpreter(configuration: LuaConfiguration(storageURL: storage))
            .execute("return storage.get('city')"), ["Perth"])
        XCTAssertEqual(try String(contentsOf: old, encoding: .utf8), #"{"city":"Sydney"}"#)
    }

    // MARK: Runner

    func testRunsOnlyWhenDue() async throws {
        try write("count.lua", """
            local n = storage.get({"n", default = 0}) + 1
            storage.set({"n", value = n})
            widgets.show({ui.label({text = n}), refresh = 3600})
            """)
        try ScriptMirror.sync(from: documents, to: mirror)
        let runner = runner()
        async let one = runner.record(for: "count.lua")
        async let two = runner.record(for: "count.lua")
        let texts = await [one, two].map { $0?.entries.first?.view?.string("text") }
        XCTAssertEqual(texts, ["1", "1"])
        let again = await runner.record(for: "count.lua")
        XCTAssertEqual(again?.entries.first?.view?.string("text"), "1")
        try store.save(LuaHomeWidgetUpdate(entries: again!.entries), for: "count.lua", now: Date(timeIntervalSinceNow: -7 * 3600))
        let later = await runner.record(for: "count.lua")
        XCTAssertEqual(later?.entries.first?.view?.string("text"), "2")
    }

    func testRunnerCannotChangeFiles() async throws {
        for (name, code) in [("files.lua", "files.write({'data.txt', data = 'new'})"),
                             ("error.lua", "error('boom')"), ("silent.lua", "local x = 1")] {
            try write(name, code)
        }
        try write("data.txt", "old")
        try ScriptMirror.sync(from: documents, to: mirror)
        let runner = runner()
        _ = await runner.record(for: "files.lua")
        XCTAssertEqual(try String(contentsOf: mirror.appendingPathComponent("data.txt"), encoding: .utf8), "old")
        let failed = await runner.record(for: "error.lua")
        XCTAssertEqual(failed?.problem, "error.lua:1: boom")
        XCTAssertGreaterThan(failed!.nextRefresh, Date())
        let silent = await runner.record(for: "silent.lua")
        XCTAssertEqual(silent?.problem, "silent.lua did not call widgets.show.")
        let missing = await runner.record(for: "missing.lua")
        XCTAssertEqual(missing?.problem, "missing.lua is not there any more.")
    }

    // MARK: Links

    func testLinks() {
        func read(_ link: HomeWidgetLink, key: String = "k") -> HomeWidgetLink? {
            HomeWidgetLink(link.url(scheme: "luaeditor", key: "k"), scheme: "luaeditor", key: key)
        }
        XCTAssertEqual(HomeWidgetLink(tap: nil, script: "a.lua"), .open("a.lua"))
        XCTAssertEqual(HomeWidgetLink(tap: "tasks", script: "a.lua"), .run("tasks.lua"))
        let address = URL(string: "https://example.com/?a=b&c=d#e")!
        XCTAssertEqual(HomeWidgetLink(tap: address.absoluteString, script: "a.lua"), .visit(address))
        for link in [HomeWidgetLink.open("a b&c.lua"), .run("tools/ü+.lua"), .visit(address)] {
            XCTAssertEqual(read(link), link)
        }
        // Without the key, nothing runs.
        XCTAssertEqual(read(.run("a.lua"), key: "other"), .open("a.lua"))
        XCTAssertNil(read(.visit(address), key: "other"))
        XCTAssertNil(HomeWidgetLink(URL(string: "luaeditor://x-callback/success/ID")!, scheme: "luaeditor", key: "k"))
    }
}
