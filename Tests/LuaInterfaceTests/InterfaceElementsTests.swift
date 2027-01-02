#if canImport(SwiftUI)
@testable import LuaInterface
import AVFoundation
import LuaRuntime
import SwiftUI
import WebKit
import XCTest

@MainActor
final class InterfaceElementsTests: XCTestCase {
    private func waitUntil(_ condition: () -> Bool, state: () -> String = { "" }, file: StaticString = #filePath,
                           line: UInt = #line) async throws {
        let deadline = Date().addingTimeInterval(10)
        while !condition() {
            if Date() > deadline {
                XCTFail("timed out \(state())", file: file, line: line)
                return
            }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    func testCanvasWidgetsGetTheirPictures() async throws {
        let session = LuaInterfaceSession()
        let lua = try LuaInterpreter(configuration: LuaConfiguration(interface: session.host))
        try await lua.execute("""
            canvas = ui.canvas({on_draw = function() graphics.clear("red") end})
            ui.show(ui.screen({canvas}))
            """)
        try await waitUntil { !session.screens.isEmpty }
        let id = try XCTUnwrap(session.screens.first?.children.first?.id)
        // Its size is known before events are delivered, and is not lost.
        session.canvasWidgetSized(id, LuaCanvasSize(width: 50, height: 20, scale: 2))
        session.start(lua) { _ in }
        try await waitUntil { session.picture(of: id).image != nil }
        XCTAssertEqual(session.picture(of: id).image?.width, 100)
        XCTAssertEqual(session.picture(of: id).image?.height, 40)
        // The picture goes with the canvas.
        let picture = session.picture(of: id)
        try await lua.execute("ui.show(ui.screen()); ui.show(ui.screen({ui.label()}))")
        try await waitUntil { session.picture(of: id) !== picture }
        session.stop()
    }

    /// Opens pages without showing them, and returns what they send.
    private func messages(from contents: WebContents, folder: URL? = nil, count: Int,
                          then scripts: [String] = []) async throws -> [String?] {
        var received: [String?] = []
        let coordinator = WebCoordinator(failure: .constant(nil))
        coordinator.onMessage = { received.append($0) }
        let view = makeWebView(coordinator)
        coordinator.load(contents, folder: folder, in: view)
        try await waitUntil({ received.count >= count }, state: { "\(received)" })
        for script in scripts {
            view.evaluateJavaScript(script, completionHandler: nil)
            try await Task.sleep(nanoseconds: 1_000_000_000)
        }
        return received
    }

    func testPagesSendMessages() async throws {
        let sent = try await messages(from: .html("""
            <script>lua.send({a: [1, "é"]}); lua.send("Hi"); lua.send(null); lua.send(); lua.send(() => 1)</script>
            """), count: 5)
        XCTAssertEqual(sent, [#"{"a":[1,"é"]}"#, #""Hi""#, "null", nil, nil])
    }

    func testOnlyTheScriptsOwnPageSendsMessages() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("web-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let page = folder.appendingPathComponent("page.html")
        try Data("""
            <iframe srcdoc="<script>webkit.messageHandlers.lua.postMessage('1')</script>"></iframe>
            <script>onload = () => lua.send("page")</script>
            """.utf8).write(to: page)
        try Data("<script>lua.send('next')</script>".utf8).write(to: folder.appendingPathComponent("next.html"))
        // Pages inside it cannot; others from the same place can.
        let own = try await messages(from: .file(page), folder: folder, count: 1,
                                     then: ["location.href = 'next.html'"])
        XCTAssertEqual(own, [#""page""#, #""next""#])
        let away = try await messages(from: .file(page), folder: folder, count: 1,
                                      then: ["location.href = 'about:blank'", "lua.send(location.href)"])
        XCTAssertEqual(away, [#""page""#])
    }

    func testMessagesWaitForTheScript() async throws {
        let session = LuaInterfaceSession()
        let lua = try LuaInterpreter(configuration: LuaConfiguration(interface: session.host))
        try await lua.execute("""
            text = ""
            page = ui.webview({on_message = function(event) text = text .. event.message end})
            ui.show(ui.screen({page}))
            """)
        try await waitUntil { !session.screens.isEmpty }
        let id = try XCTUnwrap(session.screens.first?.children.first?.id)
        session.webMessage(id, json: "1")
        session.webMessage(id, json: "2")
        session.start(lua) { _ in }
        session.webMessage(id, json: "3")
        let deadline = Date().addingTimeInterval(10)
        var text: [LuaValue] = []
        while text != [.string("123")], Date() < deadline {
            text = try await lua.execute("return text")
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(text, [.string("123")])
        session.stop()
    }

    #if os(macOS)
    func testPanelsAreForPhones() async throws {
        let session = LuaInterfaceSession()
        let lua = try LuaInterpreter(configuration: LuaConfiguration(interface: session.host))
        do {
            try await lua.execute("ui.share('Hello')", chunkName: "t")
            XCTFail("no error")
        } catch {
            XCTAssertEqual((error as? LuaError)?.message, "t:1: sharing is not available here")
        }
    }
    #endif

    func testColorsAsText() {
        XCTAssertEqual(ColorPickerWidget.hex(Color.Resolved(red: 1, green: 0.5, blue: 0)), "#FF8000")
        XCTAssertEqual(ColorPickerWidget.hex(Color.Resolved(red: -0.1, green: 1.2, blue: 0, opacity: 0.5)),
                       "#00FF0080")
    }

    private func chart(_ properties: [String: LuaWidgetValue]) -> ChartWidget.Plot {
        ChartWidget.Plot(LuaWidget(id: 1, type: "chart", properties: properties))
    }

    private func values(_ numbers: [Double]) -> LuaWidgetValue {
        .array(numbers.map { .array([.number($0)]) })
    }

    func testChartPlots() {
        let line = chart(["values": values([3, 4])])
        XCTAssertEqual(line.across, .numbers)
        XCTAssertEqual(line.marks.map(\.x), [1, 2])
        XCTAssertFalse(line.hasLegend)

        let bars = chart(["values": values(Array(repeating: 1, count: 30)), "style": .string("bar")])
        XCTAssertEqual(bars.across, .names)
        XCTAssertEqual(bars.axisNames, ["1", "6", "11", "16", "21", "26"])

        let two = chart(["series": .array([.object(["title": .string("A"), "values": values([1])]),
                                           .object(["title": .string("A"), "values": values([2])])])])
        XCTAssertEqual(two.series, ["A", "A 2"])
        XCTAssertTrue(two.hasLegend)
    }

    func testBarsCoverTheTimeBetweenDates() {
        let day = 86_400.0
        XCTAssertEqual(ChartWidget.Plot.unit(for: [0, day, 2 * day]), .day)
        XCTAssertEqual(ChartWidget.Plot.unit(for: [0, 31 * day]), .month)
        XCTAssertEqual(ChartWidget.Plot.unit(for: [0, 3600]), .hour)
        XCTAssertEqual(ChartWidget.Plot.unit(for: []), .day)
    }

    func testQRCodes() throws {
        let black = CGColor(red: 0, green: 0, blue: 0, alpha: 1), white = CGColor(red: 1, green: 1, blue: 1, alpha: 1)
        let small = try XCTUnwrap(QRCodeWidget.image(of: "Hi", correction: "low", dark: black, light: white))
        // The smallest code has 21 squares, and a border of 4 on each side.
        XCTAssertEqual(small.width, 29)
        XCTAssertEqual(small.height, 29)
        XCTAssertNil(QRCodeWidget.image(of: String(repeating: "a", count: 5000), correction: nil, dark: black,
                                        light: white))
    }

    func testPlacesInACutPicture() {
        // A picture twice as wide as it is high, in a square.
        let place = ImageWidget.pointInCutPicture(CGPoint(x: 0, y: 50), CGSize(width: 100, height: 100),
                                                  CGSize(width: 400, height: 200))
        XCTAssertEqual(place?.x ?? 0, 0.25, accuracy: 0.001)
        XCTAssertEqual(place?.y ?? 0, 0.5, accuracy: 0.001)
    }

    func testFilesOutsideTheFolderAreNotShown() {
        let folder = FileManager.default.temporaryDirectory
        XCTAssertNotNil(localFile("a.mov", in: folder))
        XCTAssertNil(localFile("../a.mov", in: folder))
        XCTAssertNil(localFile("/etc/hosts", in: folder))
        XCTAssertNil(localFile("a.mov", in: nil))
        // A script in a folder starts there.
        let start = folder.appendingPathComponent("game")
        XCTAssertEqual(localFile("a.mov", in: folder, from: start)?.deletingLastPathComponent().lastPathComponent, "game")
        XCTAssertNotNil(localFile("../a.mov", in: folder, from: start))
        XCTAssertNil(localFile("../../a.mov", in: folder, from: start))
    }

    func testAPageAroundPartOfOne() {
        XCTAssertTrue(WebContents.page("<b>Hi</b>").contains("viewport"))
        XCTAssertEqual(WebContents.page("<HTML>x</HTML>"), "<HTML>x</HTML>")
    }

    /// Writes a silent, blank video of half a second. It was made beforehand
    /// (H.264, 64 by 64, 30 frames a second), as the Simulator's encoder
    /// sometimes never starts on GitHub's Macs.
    private func makeVideo() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mov")
        try XCTUnwrap(Data(base64Encoded: Self.video, options: .ignoreUnknownCharacters)).write(to: url)
        return url
    }

    private static let video = """
        AAAAFGZ0eXBxdCAgAAACAHF0ICAAAAM2bW9vdgAAAGxtdmhkAAAAAAAAAAAAAAAAAAAD6AAAAfQAAQAAAQAAAAAAAAAAAAAAAAEAAAAAAAAAAA
        AAAAAAAAABAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAgAAAqJ0cmFrAAAAXHRraGQAAAADAAAAAAAAAAAA
        AAABAAAAAAAAAfQAAAAAAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAABAAAAAAEAAAABAAAAAAAAkZWR0cwAAAB
        xlbHN0AAAAAAAAAAEAAAH0AAAAAAABAAAAAAIabWRpYQAAACBtZGhkAAAAAAAAAAAAAAAAAAA8AAAAHgB//wAAAAAALWhkbHIAAAAAbWhscnZp
        ZGUAAAAAAAAAAAAAAAAMVmlkZW9IYW5kbGVyAAABxW1pbmYAAAAUdm1oZAAAAAEAAAAAAAAAAAAAACxoZGxyAAAAAGRobHJ1cmwgAAAAAAAAAA
        AAAAAAC0RhdGFIYW5kbGVyAAAAJGRpbmYAAAAcZHJlZgAAAAAAAAABAAAADHVybCAAAAABAAABWXN0YmwAAAClc3RzZAAAAAAAAAABAAAAlWF2
        YzEAAAAAAAAAAQAAAABGRk1QAAACAAAAAgAAQABAAEgAAABIAAAAAAAAAAEUTGF2YzYzLjEuMTAyIGxpYngyNjQAAAAAAAAAAAAAAAAY//8AAA
        AvYXZjQwFCwAr/4QAXZ0LACtkEJsBEAAADAAQAAAMA8DxImSABAAVoy4PLIAAAABBwYXNwAAAAAQAAAAEAAAAYc3R0cwAAAAAAAAABAAAADwAA
        AgAAAAAUc3RzcwAAAAAAAAABAAAAAQAAABxzdHNjAAAAAAAAAAEAAAABAAAADwAAAAEAAABQc3RzegAAAAAAAAAAAAAADwAAABoAAAAKAAAACg
        AAAAoAAAAKAAAACgAAAAoAAAAKAAAACgAAAAoAAAAKAAAACgAAAAoAAAAKAAAACgAAABRzdGNvAAAAAAAAAAEAAANaAAAAIHVkdGEAAAAYqXN3
        cgAMVcRMYXZmNjMuMS4xMDIAAAAId2lkZQAAAK5tZGF0AAAAFmWIhAvyYoAAq8ycnJ1111111111114AAAAGQZo4F+EYAAAABkGaVAX4RgAAAA
        ZBmmAvwjAAAAAGQZqAL8IwAAAABkGaoC/CMAAAAAZBmsAvwjAAAAAGQZrgL8IwAAAABkGbAC/CMAAAAAZBmyAvwjAAAAAGQZtAL8IwAAAABkGb
        YC/CMAAAAAZBm4AvwjAAAAAGQZugK8IwAAAABkGbwCfCMA==
        """

    func testVideosTellWhenTheyPlayAndEnd() async throws {
        let video = try makeVideo()
        defer { try? FileManager.default.removeItem(at: video) }
        let playback = VideoPlayback()
        var log: [String] = []
        playback.onPlaying = { log.append($0 ? "playing" : "paused") }
        playback.onEnd = { log.append("end") }
        let state = {
            let player = playback.player, item = player.currentItem
            return "after \(log): player \(player.status.rawValue) \(player.timeControlStatus.rawValue) "
                + "\(player.reasonForWaitingToPlay?.rawValue ?? "-"), item \(item?.status.rawValue ?? -1), "
                + "at \(player.currentTime().seconds) of \(item?.duration.seconds ?? -1), "
                + "error \(String(describing: item?.error ?? player.error))"
        }
        playback.player.isMuted = true
        playback.load(video)
        playback.play()
        try await waitUntil({ log.contains("end") && log.contains("paused") }, state: state)
        XCTAssertEqual(log.first, "playing")
        // Again from the beginning.
        log = []
        playback.play()
        try await waitUntil({ log.contains("end") }, state: state)
        playback.loops = true
        log = []
        playback.play()
        try await waitUntil({ log.filter { $0 == "end" }.count >= 2 }, state: state)
        playback.pause()
    }
}
#endif
