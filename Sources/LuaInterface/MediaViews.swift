#if canImport(SwiftUI)
import AVKit
import Combine
import LuaRuntime
import MapKit
import SwiftUI
import WebKit

/// A script's file, if it is inside the folder. Relative names start in
/// `start`, or else in the folder.
func localFile(_ name: String?, in folder: URL?, from start: URL? = nil) -> URL? {
    guard let name, let base = folder?.standardizedFileURL.resolvingSymlinksInPath() else { return nil }
    let url = name.hasPrefix("/") ? URL(fileURLWithPath: name) : (start ?? base).appendingPathComponent(name)
    let path = url.standardizedFileURL.resolvingSymlinksInPath().path
    guard path == base.path || path.hasPrefix(base.path.hasSuffix("/") ? base.path : base.path + "/") else { return nil }
    return URL(fileURLWithPath: path)
}

// MARK: - Maps

struct MapWidget: View {
    let widget: LuaWidget
    let session: LuaInterfaceSession
    @State private var camera: MapCameraPosition
    /// The number of the marker chosen, from 1.
    @State private var selection: Int?

    init(widget: LuaWidget, session: LuaInterfaceSession) {
        self.widget = widget
        self.session = session
        _camera = State(initialValue: Self.camera(widget))
    }

    var body: some View {
        MapReader { proxy in
            map
                .modifier(TapPlace(isOn: widget.has("on_tap")) { point in
                    guard let place = proxy.convert(point, from: .local) else { return }
                    session.send(.place(widget.id, latitude: place.latitude, longitude: place.longitude))
                })
        }
        .modifier(DefaultHeight(widget: widget, height: 300))
        .accessibilityIdentifier("map")
        .onChange(of: selection) { _, selection in
            if let selection, widget.has("on_select") {
                session.send(.select(widget.id, index: selection))
            }
        }
        // The person's own moves last until the script moves the map.
        .onChange(of: Self.view(widget)) { _, _ in
            withAnimation { camera = Self.camera(widget) }
        }
    }

    private var map: some View {
        Map(position: $camera, selection: $selection) {
            // A line that is still being recorded may have one point so far.
            ForEach(Array(widget.mapLines.enumerated().filter { $1.points.count > 1 }), id: \.offset) { _, line in
                // Geodesic lines take the shortest way, also across the 180th meridian.
                MapPolyline(coordinates: line.points.map {
                    CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
                }, contourStyle: .geodesic)
                .stroke(color(line.color) ?? .accentColor,
                        style: StrokeStyle(lineWidth: line.width ?? 4, lineCap: .round, lineJoin: .round))
            }
            ForEach(Array(widget.markers.enumerated()), id: \.offset) { index, marker in
                let place = CLLocationCoordinate2D(latitude: marker.latitude, longitude: marker.longitude)
                if let icon = marker.icon {
                    Marker(marker.title ?? "", systemImage: icon, coordinate: place)
                        .tint(color(marker.color) ?? .red)
                        .tag(index + 1)
                } else {
                    Marker(marker.title ?? "", coordinate: place)
                        .tint(color(marker.color) ?? .red)
                        .tag(index + 1)
                }
            }
            if widget.boolean("user_location") == true {
                UserAnnotation()
            }
        }
        .mapStyle(style)
    }

    private var style: MapStyle {
        switch widget.string("style") {
        case "satellite": return .imagery
        case "hybrid": return .hybrid
        default: return .standard
        }
    }

    /// What the script wants to be seen, to notice when that changes.
    private static func view(_ widget: LuaWidget) -> [Double?] {
        [widget.center?.latitude, widget.center?.longitude, widget.number("distance")]
    }

    /// The place in the middle, or else all the markers and lines.
    private static func camera(_ widget: LuaWidget) -> MapCameraPosition {
        guard let center = widget.center else { return .automatic }
        let distance = min(max(widget.number("distance") ?? 1000, 10), 10_000_000)
        return .region(MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: center.latitude, longitude: center.longitude),
            latitudinalMeters: distance, longitudinalMeters: distance))
    }

    private struct TapPlace: ViewModifier {
        let isOn: Bool
        let action: (CGPoint) -> Void

        func body(content: Content) -> some View {
            if isOn {
                content.onTapGesture { action($0) }
            } else {
                content
            }
        }
    }
}

// MARK: - Videos

struct VideoWidget: View {
    let widget: LuaWidget
    let session: LuaInterfaceSession
    @State private var playback = VideoPlayback()

    var body: some View {
        sized
            .accessibilityIdentifier("video")
            .onChange(of: source, initial: true) { _, source in
                connect()
                playback.load(source)
                if widget.boolean("playing") == true { playback.play() }
            }
            .onChange(of: widget.revision) { _, _ in
                if widget.boolean("playing") == true { playback.play() } else { playback.pause() }
            }
            .onChange(of: [widget.boolean("loop"), widget.boolean("muted")], initial: true) { _, _ in
                playback.loops = widget.boolean("loop") == true
                playback.player.isMuted = widget.boolean("muted") == true
            }
    }

    /// As wide as it can be and shaped like most videos, unless the script
    /// gives a height.
    @ViewBuilder
    private var sized: some View {
        if widget.number("height") == nil {
            picture.aspectRatio(16 / 9, contentMode: .fit)
        } else {
            picture
        }
    }

    @ViewBuilder
    private var picture: some View {
        if source == nil {
            ContentUnavailableView("No Video", systemImage: "video.slash")
        } else {
            #if os(iOS)
            PlayerView(playback: playback, showsControls: widget.boolean("controls") != false)
            #else
            VideoPlayer(player: playback.player)
                .onDisappear { playback.pause() }
            #endif
        }
    }

    private var source: URL? {
        if let file = widget.string("file") {
            return localFile(file, in: session.fileDirectory, from: session.workingDirectory).flatMap {
                FileManager.default.fileExists(atPath: $0.path) ? $0 : nil
            }
        }
        return widget.string("url").flatMap { URL(string: $0) }.flatMap { $0.scheme == nil ? nil : $0 }
    }

    private func connect() {
        let session = session, id = widget.id
        playback.onPlaying = { session.send(.playing(id, $0)) }
        playback.onEnd = { session.send(.videoEnded(id)) }
    }
}

/// Plays a video and tells when it starts, pauses and ends.
@MainActor
final class VideoPlayback {
    let player = AVPlayer()
    var onPlaying: (Bool) -> Void = { _ in }
    var onEnd: () -> Void = {}
    var loops = false {
        didSet { player.actionAtItemEnd = loops ? .none : .pause }
    }
    private var isPlaying = false
    private var subscriptions: Set<AnyCancellable> = []

    init() {
        player.publisher(for: \.timeControlStatus)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] status in
                MainActor.assumeIsolated { self?.statusChanged(status) }
            }
            .store(in: &subscriptions)
        NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] note in
                let item = note.object as? AVPlayerItem
                MainActor.assumeIsolated { self?.ended(item) }
            }
            .store(in: &subscriptions)
    }

    func load(_ url: URL?) {
        player.replaceCurrentItem(with: url.map { AVPlayerItem(url: $0) })
    }

    func play() {
        #if os(iOS)
        // Without this the ringer switch silences videos. A category that the
        // sound or camera library has chosen stays.
        let audio = AVAudioSession.sharedInstance()
        if !player.isMuted, audio.category == .soloAmbient {
            try? audio.setCategory(.playback, mode: .moviePlayback)
        }
        #endif
        if isAtEnd {
            restart()
        } else {
            player.play()
        }
    }

    /// Also after a person has moved the video to its end.
    private var isAtEnd: Bool {
        guard let item = player.currentItem, item.duration.isNumeric else { return false }
        // The time stops a little short of the end in some videos.
        return item.duration.seconds - item.currentTime().seconds < 0.05
    }

    private func restart() {
        player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
        player.play()
    }

    func pause() { player.pause() }

    private func statusChanged(_ status: AVPlayer.TimeControlStatus) {
        let now = status != .paused
        guard now != isPlaying else { return }
        isPlaying = now
        onPlaying(now)
    }

    private func ended(_ item: AVPlayerItem?) {
        guard let item, item === player.currentItem else { return }
        if loops { restart() }
        onEnd()
    }
}

#if os(iOS)
/// The system's player, with its full-screen button.
private struct PlayerView: UIViewControllerRepresentable {
    let playback: VideoPlayback
    let showsControls: Bool

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = playback.player
        controller.showsPlaybackControls = showsControls
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        controller.showsPlaybackControls = showsControls
    }

    static func dismantleUIViewController(_ controller: AVPlayerViewController, coordinator: ()) {
        controller.player?.pause()
    }
}
#endif

// MARK: - Web pages

struct WebWidget: View {
    let widget: LuaWidget
    let session: LuaInterfaceSession
    @State private var failure: String?

    var body: some View {
        WebPage(contents: contents, folder: session.fileDirectory, failure: $failure, onMessage: onMessage)
            .overlay {
                if let failure {
                    ContentUnavailableView("The page did not open", systemImage: "wifi.exclamationmark",
                                           description: Text(failure))
                        .background(.background)
                }
            }
            .modifier(DefaultHeight(widget: widget, height: 400))
            .accessibilityIdentifier("webview")
    }

    private var onMessage: ((String?) -> Void)? {
        guard widget.has("on_message") else { return nil }
        return { [session, id = widget.id] in session.webMessage(id, json: $0) }
    }

    private var contents: WebContents {
        if let html = widget.string("html") { return .html(html) }
        if let name = widget.string("file") {
            guard let file = localFile(name, in: session.fileDirectory, from: session.workingDirectory),
                  FileManager.default.fileExists(atPath: file.path) else { return .missing("\(name): no such file") }
            return .file(file)
        }
        if let address = widget.string("url") {
            guard let url = URL(string: address), let scheme = url.scheme?.lowercased(),
                  ["http", "https"].contains(scheme) else { return .missing("\(address): not a valid address") }
            return .url(url)
        }
        return .html("")
    }
}

enum WebContents: Equatable {
    case html(String)
    case file(URL)
    case url(URL)
    case missing(String)

    /// Part of a page gets what a page needs to look right on a phone: its
    /// width, the system's font and dark mode.
    static func page(_ html: String) -> String {
        guard html.range(of: "<html", options: .caseInsensitive) == nil else { return html }
        return """
            <!DOCTYPE html><html><head><meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <style>:root { color-scheme: light dark; } body { font: -apple-system-body; margin: 16px; }
            img { max-width: 100%; }</style></head><body>\(html)</body></html>
            """
    }
}

@MainActor
final class WebCoordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
    /// Gives pages `lua.send(value)`.
    static let script = """
        window.lua = Object.freeze({ send(value) {
          window.webkit.messageHandlers.lua.postMessage(JSON.stringify(value) ?? "");
        } });
        """

    var loaded: WebContents?
    var failure: Binding<String?>
    /// Gets what the page sends, as JSON, or `nil` for no value.
    var onMessage: ((String?) -> Void)?
    /// The opening of the script's own page, until that page is there.
    private var opening: WKNavigation?
    /// Where the script's own page is from, after any redirection.
    private var site: [String?]?

    init(failure: Binding<String?>) { self.failure = failure }

    func load(_ contents: WebContents, folder: URL?, in view: WKWebView) {
        guard contents != loaded else { return }
        loaded = contents
        tell(nil)
        site = nil
        opening = nil
        switch contents {
        case .html(let html): opening = view.loadHTMLString(WebContents.page(html), baseURL: nil)
        case .url(let url): opening = view.load(URLRequest(url: url))
        case .file(let file):
            // Its pictures and styles may be elsewhere in the script's folder.
            opening = view.loadFileURL(file, allowingReadAccessTo: folder ?? file)
        case .missing(let message): tell(message)
        }
    }

    /// Not while the view is being updated, which is when `load` is called.
    private func tell(_ message: String?) {
        DispatchQueue.main.async { [failure] in
            if failure.wrappedValue != message { failure.wrappedValue = message }
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        let error = error as NSError
        // Another page was asked for meanwhile.
        if error.domain == NSURLErrorDomain, error.code == NSURLErrorCancelled { return }
        // A link to something that is not a page.
        if error.domain == "WebKitErrorDomain", error.code == 102 { return }
        tell(error.localizedDescription)
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        tell(nil)
        if let opening, navigation === opening {
            site = Self.site(webView.url)
            self.opening = nil
        }
    }

    /// Other sites that the person goes to from the page, and pages inside it
    /// such as advertisements, cannot send the script anything.
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let onMessage, let json = message.body as? String, message.frameInfo.isMainFrame,
              let site, Self.site(message.frameInfo.request.url) == site else { return }
        onMessage(json.isEmpty ? nil : json)
    }

    private static func site(_ url: URL?) -> [String?] {
        [url?.scheme?.lowercased(), url?.host()?.lowercased() ?? "", url?.port.map(String.init)]
    }
}

@MainActor
func makeWebView(_ coordinator: WebCoordinator) -> WKWebView {
    let configuration = WKWebViewConfiguration()
    #if os(iOS)
    configuration.allowsInlineMediaPlayback = true
    #endif
    configuration.userContentController.addUserScript(
        WKUserScript(source: WebCoordinator.script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
    configuration.userContentController.add(coordinator, name: "lua")
    let view = WKWebView(frame: .zero, configuration: configuration)
    view.navigationDelegate = coordinator
    view.allowsBackForwardNavigationGestures = true
    #if os(iOS)
    // The page's own color shows once there is one, not white in dark mode.
    view.isOpaque = false
    view.backgroundColor = .systemBackground
    #endif
    return view
}

#if canImport(UIKit)
private struct WebPage: UIViewRepresentable {
    let contents: WebContents
    let folder: URL?
    @Binding var failure: String?
    let onMessage: ((String?) -> Void)?

    func makeCoordinator() -> WebCoordinator { WebCoordinator(failure: $failure) }
    func makeUIView(context: Context) -> WKWebView { makeWebView(context.coordinator) }
    func updateUIView(_ view: WKWebView, context: Context) {
        context.coordinator.onMessage = onMessage
        context.coordinator.load(contents, folder: folder, in: view)
    }
    static func dismantleUIView(_ view: WKWebView, coordinator: WebCoordinator) { view.stopLoading() }
}
#elseif canImport(AppKit)
private struct WebPage: NSViewRepresentable {
    let contents: WebContents
    let folder: URL?
    @Binding var failure: String?
    let onMessage: ((String?) -> Void)?

    func makeCoordinator() -> WebCoordinator { WebCoordinator(failure: $failure) }
    func makeNSView(context: Context) -> WKWebView { makeWebView(context.coordinator) }
    func updateNSView(_ view: WKWebView, context: Context) {
        context.coordinator.onMessage = onMessage
        context.coordinator.load(contents, folder: folder, in: view)
    }
}
#endif
#endif
