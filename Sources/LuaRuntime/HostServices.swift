import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(UIKit) && !os(watchOS)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif
#if canImport(UserNotifications)
import UserNotifications
#endif
#if canImport(Security)
import CryptoKit
import Security
#endif
#if canImport(ImageIO)
import ImageIO
#endif

// MARK: - HTTP

/// A request made by the `http` library.
public struct LuaHTTPRequest: Sendable, Equatable {
    public var method: String
    public var url: URL
    public var headers: [String: String]
    public var body: Data?
    /// Seconds to wait for the server.
    public var timeout: TimeInterval
    /// The SHA-256 fingerprint (64 lower case hex digits) of the only
    /// certificate to accept, instead of those the system trusts. A client
    /// that cannot check it must refuse the request.
    public var trustedFingerprint: String?

    public init(method: String = "GET", url: URL, headers: [String: String] = [:], body: Data? = nil,
                timeout: TimeInterval = 60, trustedFingerprint: String? = nil) {
        self.method = method
        self.url = url
        self.headers = headers
        self.body = body
        self.timeout = timeout
        self.trustedFingerprint = trustedFingerprint
    }
}

/// The server's response to a `LuaHTTPRequest`.
public struct LuaHTTPResponse: Sendable, Equatable {
    public var status: Int
    /// The address that answered, after any redirections.
    public var url: URL?
    /// Header names in lower case.
    public var headers: [String: String]
    public var body: Data

    public init(status: Int, url: URL? = nil, headers: [String: String] = [:], body: Data = Data()) {
        self.status = status
        self.url = url
        self.headers = Dictionary(headers.map { ($0.key.lowercased(), $0.value) }, uniquingKeysWith: { a, _ in a })
        self.body = body
    }
}

/// Makes the requests of the `http` library. Failures to get any response
/// (no connection, an unknown host) are thrown; their descriptions become
/// the messages that scripts see.
public protocol LuaHTTPClient: Sendable {
    func send(_ request: LuaHTTPRequest) async throws -> LuaHTTPResponse
    /// The SHA-256 fingerprint (64 lower case hex digits) of the certificate
    /// that the server at an `https` address presents, trusted or not.
    /// Nothing is sent to the server.
    func fingerprint(of url: URL, timeout: TimeInterval) async throws -> String
}

extension LuaHTTPClient {
    public func fingerprint(of url: URL, timeout: TimeInterval) async throws -> String {
        throw LuaServiceError("reading certificates is not available here")
    }
}

/// Makes requests with `URLSession`. On iOS, App Transport Security allows
/// only `https` addresses unless the app's Info.plist says otherwise, and
/// `NSAllowsLocalNetworking` there is needed to reach IP addresses.
public final class LuaURLSessionClient: LuaHTTPClient, @unchecked Sendable {
    /// A client with an ephemeral session: no cookies or cache kept on disk.
    public static let shared = LuaURLSessionClient(configuration: .ephemeral)

    private let session: URLSession

    public init(configuration: URLSessionConfiguration) {
        session = URLSession(configuration: configuration)
    }

    public func send(_ request: LuaHTTPRequest) async throws -> LuaHTTPResponse {
        var urlRequest = URLRequest(url: request.url, timeoutInterval: request.timeout)
        urlRequest.httpMethod = request.method
        for (name, value) in request.headers {
            urlRequest.setValue(value, forHTTPHeaderField: name)
        }
        urlRequest.httpBody = request.body
        guard request.trustedFingerprint != nil else {
            return try await Self.send(urlRequest, in: session)
        }
        #if canImport(Security)
        let check = CertificateCheck(expected: request.trustedFingerprint)
        do {
            let response = try await withSession(checkedBy: check) { try await Self.send(urlRequest, in: $0) }
            // Should the system ever connect without asking, do not pass the
            // answer off as the trusted device's.
            guard check.hasAccepted else { throw LuaServiceError("the server's certificate could not be checked") }
            return response
        } catch {
            guard check.hasRefused else { throw error }
            throw LuaServiceError("the server's certificate is not the one given in 'trust'")
        }
        #else
        throw LuaServiceError("the 'trust' option is not available on this system")
        #endif
    }

    #if canImport(Security)
    public func fingerprint(of url: URL, timeout: TimeInterval) async throws -> String {
        let check = CertificateCheck(expected: nil)
        do {
            _ = try await withSession(checkedBy: check) {
                try await Self.send(URLRequest(url: url, timeoutInterval: timeout), in: $0)
            }
        } catch {
            // The check always ends the connection once it has the certificate.
            guard check.seen != nil else { throw error }
        }
        guard let seen = check.seen else { throw LuaServiceError("the server showed no certificate") }
        return seen
    }

    /// Runs `body` with a session of its own, which `check` decides for.
    /// Sharing no connections, cached responses or credentials keeps what is
    /// trusted here from being trusted by any other request.
    private func withSession<T>(checkedBy check: CertificateCheck,
                                _ body: (URLSession) async throws -> T) async throws -> T {
        // A copy, with the same cookies: devices may use them to sign in.
        let configuration = session.configuration
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        let own = URLSession(configuration: configuration, delegate: check, delegateQueue: nil)
        defer { own.invalidateAndCancel() }
        return try await body(own)
    }
    #endif

    private static func send(_ urlRequest: URLRequest, in session: URLSession) async throws -> LuaHTTPResponse {
        let holder = DataTaskHolder()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let task = session.dataTask(with: urlRequest) { data, response, error in
                    if let error {
                        continuation.resume(throwing: explained(error))
                        return
                    }
                    guard let response = response as? HTTPURLResponse else {
                        continuation.resume(throwing: URLError(.badServerResponse))
                        return
                    }
                    var headers: [String: String] = [:]
                    for (name, value) in response.allHeaderFields {
                        if let name = name as? String {
                            headers[name.lowercased()] = "\(value)"
                        }
                    }
                    continuation.resume(returning: LuaHTTPResponse(status: response.statusCode, url: response.url,
                                                                   headers: headers, body: data ?? Data()))
                }
                holder.start(task)
            }
        } onCancel: {
            holder.cancel()
        }
    }
}

/// iOS reports a connection that its Local Network permission forbids as
/// having no internet connection; only the details tell them apart.
private func explained(_ error: Error) -> Error {
    guard "\((error as NSError).userInfo)".localizedCaseInsensitiveContains("local network prohibited") else {
        return error
    }
    return LuaServiceError("""
        this app is not allowed to use the local network. Run the script in the app and choose Allow when asked, \
        or turn the app on in Settings > Privacy & Security > Local Network, then try again
        """)
}

#if canImport(Security)
/// Accepts one certificate only, whatever the system thinks of it. With
/// none expected, it notes the certificate and ends the connection.
private final class CertificateCheck: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let expected: String?
    private let lock = NSLock()
    private var latest: String?
    private var accepted = false
    private var refused = false

    init(expected: String?) {
        self.expected = expected
    }

    var seen: String? { lock.lock(); defer { lock.unlock() }; return latest }
    var hasAccepted: Bool { lock.lock(); defer { lock.unlock() }; return accepted }
    var hasRefused: Bool { lock.lock(); defer { lock.unlock() }; return refused }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust else {
            completionHandler(.performDefaultHandling, nil)
            return
        }
        guard let trust = challenge.protectionSpace.serverTrust,
              let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate], let leaf = chain.first else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        let digest = SHA256.hash(data: SecCertificateCopyData(leaf) as Data)
        let fingerprint = digest.map { String(format: "%02x", $0) }.joined()
        let matches = fingerprint == expected
        lock.lock()
        latest = fingerprint
        if matches { accepted = true } else { refused = true }
        lock.unlock()
        if matches {
            completionHandler(.useCredential, URLCredential(trust: trust))
        } else {
            completionHandler(.cancelAuthenticationChallenge, nil)
        }
    }

    /// Follows redirections only to where the certificate is checked too.
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(request.url?.scheme?.lowercased() == "https" ? request : nil)
    }
}
#endif

private final class DataTaskHolder: @unchecked Sendable {
    private let lock = NSLock()
    private var task: URLSessionDataTask?
    private var cancelled = false

    func start(_ task: URLSessionDataTask) {
        lock.lock()
        self.task = task
        let cancelled = self.cancelled
        lock.unlock()
        if cancelled { task.cancel() }
        task.resume()
    }

    func cancel() {
        lock.lock()
        cancelled = true
        let task = self.task
        lock.unlock()
        task?.cancel()
    }
}

// MARK: - Clipboard

/// The clipboard of the `clipboard` library.
public protocol LuaClipboard: Sendable {
    func text() async throws -> String?
    func setText(_ text: String) async throws
    func clear() async throws
    /// Whether there is text, without reading it (on iOS, reading shows the
    /// "pasted from" notice).
    func hasText() async throws -> Bool
}

/// A clipboard that only the interpreters sharing it can see.
public final class LuaMemoryClipboard: LuaClipboard, @unchecked Sendable {
    private let lock = NSLock()
    private var value: String?

    public init(text: String? = nil) {
        value = text
    }

    public func text() async throws -> String? { withLock { value } }
    public func setText(_ text: String) async throws { withLock { value = text } }
    public func clear() async throws { withLock { value = nil } }
    public func hasText() async throws -> Bool { withLock { value != nil } }

    private func withLock<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }
}

/// The system clipboard.
public enum LuaSystemClipboard {
    /// The system clipboard, or `nil` where there is none (Linux).
    public static var available: (any LuaClipboard)? {
        #if (canImport(UIKit) && !os(watchOS) && !os(tvOS)) || canImport(AppKit)
        return SystemClipboard()
        #else
        return nil
        #endif
    }
}

#if canImport(UIKit) && !os(watchOS) && !os(tvOS)
private struct SystemClipboard: LuaClipboard {
    func text() async throws -> String? {
        await MainActor.run { UIPasteboard.general.string }
    }

    func setText(_ text: String) async throws {
        await MainActor.run { UIPasteboard.general.string = text }
    }

    func clear() async throws {
        await MainActor.run { UIPasteboard.general.items = [] }
    }

    func hasText() async throws -> Bool {
        await MainActor.run { UIPasteboard.general.hasStrings }
    }
}
#elseif canImport(AppKit)
private struct SystemClipboard: LuaClipboard {
    func text() async throws -> String? {
        await MainActor.run { NSPasteboard.general.string(forType: .string) }
    }

    func setText(_ text: String) async throws {
        await MainActor.run {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
    }

    func clear() async throws {
        await MainActor.run { _ = NSPasteboard.general.clearContents() }
    }

    func hasText() async throws -> Bool {
        await MainActor.run { NSPasteboard.general.availableType(from: [.string]) != nil }
    }
}
#endif

// MARK: - Notifications

/// A local notification of the `notifications` library.
public struct LuaNotification: Sendable, Equatable {
    public var id: String
    public var title: String
    public var subtitle: String
    public var body: String
    /// When to show it; `nil` for now.
    public var date: Date?
    public var sound: Bool
    /// A picture to show in it.
    public var image: URL?
    public var buttons: [LuaNotificationButton]
    /// Whether tapping the notification itself runs the script, on screen.
    /// Otherwise it only opens the app.
    public var runsScript: Bool
    /// The script that the buttons run.
    public var script: String?

    public init(id: String, title: String = "", subtitle: String = "", body: String = "", date: Date? = nil,
                sound: Bool = true, image: URL? = nil, buttons: [LuaNotificationButton] = [],
                runsScript: Bool = false, script: String? = nil) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.body = body
        self.date = date
        self.sound = sound
        self.image = image
        self.buttons = buttons
        self.runsScript = runsScript
        self.script = script
    }
}

/// A button below a notification. It runs the script.
public struct LuaNotificationButton: Sendable, Equatable {
    /// What tells the script which button it was.
    public var id: String
    public var title: String
    /// Whether it opens the app and runs the script there, and not out of
    /// sight.
    public var opensApp: Bool
    /// Whether it is shown as one that deletes something.
    public var isDestructive: Bool
    /// For a button that asks for text: what the empty field says.
    public var reply: String?

    public init(id: String, title: String, opensApp: Bool = false, isDestructive: Bool = false,
                reply: String? = nil) {
        self.id = id
        self.title = title
        self.opensApp = opensApp
        self.isDestructive = isDestructive
        self.reply = reply
    }
}

/// An error whose description is the message a script sees.
public struct LuaServiceError: Error, LocalizedError, Equatable {
    public var message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

/// Schedules the notifications of the `notifications` library.
public protocol LuaNotificationScheduler: Sendable {
    /// Asks the user for permission, if they have not been asked; returns
    /// whether notifications are allowed.
    func requestAuthorization() async throws -> Bool
    /// Schedules a notification, replacing any with the same id. Throws
    /// `LuaServiceError` when the user has turned notifications off.
    func schedule(_ notification: LuaNotification) async throws
    func cancel(id: String) async throws
    func cancelAll() async throws
    /// Notifications scheduled and not yet shown.
    func pending() async throws -> [LuaNotification]
}

/// The system's notifications.
public enum LuaSystemNotifications {
    /// The system's notification center, or `nil` where scripts cannot use
    /// it: on Linux, and in processes that are not apps (such as tests).
    public static var available: (any LuaNotificationScheduler)? {
        #if canImport(UserNotifications) && !os(watchOS) && !os(tvOS)
        guard Bundle.main.bundleURL.pathExtension == "app" else { return nil }
        return SystemNotifications()
        #else
        return nil
        #endif
    }
}

#if canImport(UserNotifications) && !os(watchOS) && !os(tvOS)
private struct SystemNotifications: LuaNotificationScheduler {
    private var center: UNUserNotificationCenter { .current() }

    func requestAuthorization() async throws -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        case .denied:
            return false
        default:
            return true
        }
    }

    func schedule(_ notification: LuaNotification) async throws {
        guard try await requestAuthorization() else {
            throw LuaServiceError("notifications are turned off for this app (see Settings)")
        }
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.subtitle = notification.subtitle
        content.body = notification.body
        if notification.sound { content.sound = .default }
        var trigger: UNNotificationTrigger?
        if let date = notification.date {
            let interval = date.timeIntervalSinceNow
            if interval > 0.5 {
                trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
            }
        }
        if let image = notification.image {
            content.attachments = [try NotificationImage.attachment(for: image)]
        }
        content.userInfo = LuaNotificationTap.userInfo(for: notification)
        let request = UNNotificationRequest(identifier: notification.id, content: content, trigger: trigger)
        guard !notification.buttons.isEmpty else {
            try await center.add(request)
            return
        }
        content.categoryIdentifier = NotificationCategories.identifier(for: notification.id)
        try await NotificationCategories.shared.add(
            UNNotificationRequest(identifier: notification.id, content: content, trigger: trigger),
            buttons: notification.buttons)
    }

    func cancel(id: String) async throws {
        center.removePendingNotificationRequests(withIdentifiers: [id])
    }

    func cancelAll() async throws {
        center.removeAllPendingNotificationRequests()
    }

    func pending() async throws -> [LuaNotification] {
        await center.pendingNotificationRequests().map { request in
            let date = (request.trigger as? UNTimeIntervalNotificationTrigger)?.nextTriggerDate()
                ?? (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()
            return LuaNotification(id: request.identifier, title: request.content.title,
                                   subtitle: request.content.subtitle, body: request.content.body,
                                   date: date, sound: request.content.sound != nil)
        }
    }
}
#endif

#if canImport(UserNotifications) && !os(watchOS) && !os(tvOS)
/// The buttons of notifications. iOS knows them as categories, which an app
/// can only replace all together.
private actor NotificationCategories {
    static let shared = NotificationCategories()

    private var last: Task<Void, Error>?

    static func identifier(for id: String) -> String { "lua." + id }

    /// Schedules a request of the category for its id, with these buttons.
    /// One at a time, so that none undoes what another has set.
    func add(_ request: UNNotificationRequest, buttons: [LuaNotificationButton]) async throws {
        let previous = last
        let task = Task {
            _ = await previous?.result
            try await Self.add(request, buttons: buttons)
        }
        last = task
        try await task.value
    }

    private static func add(_ request: UNNotificationRequest, buttons: [LuaNotificationButton]) async throws {
        let center = UNUserNotificationCenter.current()
        let identifier = request.content.categoryIdentifier
        var used = Set(await center.pendingNotificationRequests().map(\.content.categoryIdentifier))
        used.formUnion(await center.deliveredNotifications().map(\.request.content.categoryIdentifier))
        // Those of notifications that are gone are not needed any more.
        var categories = await center.notificationCategories().filter {
            $0.identifier != identifier && (!$0.identifier.hasPrefix("lua.") || used.contains($0.identifier))
        }
        categories.insert(UNNotificationCategory(identifier: identifier, actions: buttons.map(action),
                                                 intentIdentifiers: []))
        center.setNotificationCategories(categories)
        // Setting them does not wait, but reading them back does.
        _ = await center.notificationCategories()
        try await center.add(request)
    }

    private static func action(for button: LuaNotificationButton) -> UNNotificationAction {
        var options: UNNotificationActionOptions = []
        if button.opensApp { options.insert(.foreground) }
        if button.isDestructive { options.insert(.destructive) }
        guard let reply = button.reply else {
            return UNNotificationAction(identifier: button.id, title: button.title, options: options)
        }
        return UNTextInputNotificationAction(identifier: button.id, title: button.title, options: options,
                                             textInputButtonTitle: button.title, textInputPlaceholder: reply)
    }
}

/// Makes pictures into what notifications can show.
enum NotificationImage {
    /// Notifications show these, up to 10 MB each.
    private static let types: Set = ["jpg", "jpeg", "png", "gif"]
    private static let maximumSize = 10_000_000

    /// iOS takes the file away, so this gives it a copy.
    static func attachment(for url: URL) throws -> UNNotificationAttachment {
        try UNNotificationAttachment(identifier: "", url: copy(of: url))
    }

    static func copy(of url: URL) throws -> URL {
        let name = url.lastPathComponent
        let folder = FileManager.default.temporaryDirectory
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) > 0 else {
            throw LuaServiceError("\(name): not a picture")
        }
        if types.contains(url.pathExtension.lowercased()), size <= maximumSize {
            let copy = folder.appendingPathComponent(UUID().uuidString + "." + url.pathExtension.lowercased())
            try FileManager.default.copyItem(at: url, to: copy)
            return copy
        }
        // Another kind, such as HEIC, or a large one.
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: 2048]
        let copy = folder.appendingPathComponent(UUID().uuidString + ".jpg")
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let file = CGImageDestinationCreateWithURL(copy as CFURL, "public.jpeg" as CFString, 1, nil) else {
            throw LuaServiceError("\(name): not a picture")
        }
        CGImageDestinationAddImage(file, image, nil)
        guard CGImageDestinationFinalize(file) else {
            throw LuaServiceError("\(name): could not be made into a picture for a notification")
        }
        return copy
    }
}

/// What the user tapped in a notification of a script. Make it from the
/// response that the app's `UNUserNotificationCenterDelegate` gets.
public struct LuaNotificationTap: Sendable, Equatable {
    public var action: LuaAction
    /// The script that is to respond.
    public var script: String
    /// Whether the script is to run in the open app.
    public var opensApp: Bool

    private static let scriptKey = "luaScript", runsKey = "luaRuns", opensKey = "luaOpens"

    /// `nil` when nothing is to run.
    public init?(_ response: UNNotificationResponse) {
        self.init(id: response.notification.request.identifier, actionIdentifier: response.actionIdentifier,
                  text: (response as? UNTextInputNotificationResponse)?.userText,
                  userInfo: response.notification.request.content.userInfo)
    }

    init?(id: String, actionIdentifier: String, text: String? = nil, userInfo: [AnyHashable: Any]) {
        guard let script = userInfo[Self.scriptKey] as? String,
              actionIdentifier != UNNotificationDismissActionIdentifier else { return nil }
        self.script = script
        if actionIdentifier == UNNotificationDefaultActionIdentifier {
            guard userInfo[Self.runsKey] as? Bool == true else { return nil }
            action = LuaAction(.notification, id: id)
            opensApp = true
        } else {
            action = LuaAction(.notification, id: id, button: actionIdentifier, text: text)
            opensApp = (userInfo[Self.opensKey] as? [String])?.contains(actionIdentifier) == true
        }
    }

    static func userInfo(for notification: LuaNotification) -> [AnyHashable: Any] {
        guard let script = notification.script, notification.runsScript || !notification.buttons.isEmpty else {
            return [:]
        }
        return [scriptKey: script, runsKey: notification.runsScript,
                opensKey: notification.buttons.filter(\.opensApp).map(\.id)]
    }
}
#endif

// MARK: - Timers

/// A timer or an alarm of the `timers` library.
public struct LuaTimer: Sendable, Equatable {
    public enum Time: Sendable, Equatable {
        /// Counts down, in seconds.
        case after(TimeInterval)
        case at(Date)
        /// At a time of the day: the next time, or every week on the
        /// `weekdays` (1 is Sunday).
        case daily(hour: Int, minute: Int, weekdays: [Int])
    }

    public var id: String
    public var title: String
    public var time: Time
    /// A button that runs the script, beside the one that stops the sound.
    public var button: LuaNotificationButton?
    /// Seconds until it rings again, for a Snooze button.
    public var snooze: TimeInterval?
    /// The script that made it.
    public var script: String?

    public init(id: String, title: String, time: Time, button: LuaNotificationButton? = nil,
                snooze: TimeInterval? = nil, script: String? = nil) {
        self.id = id
        self.title = title
        self.time = time
        self.button = button
        self.snooze = snooze
        self.script = script
    }
}

/// A timer that has not been stopped.
public struct LuaPendingTimer: Sendable, Equatable {
    public enum State: String, Sendable {
        /// Waiting for its time.
        case waiting
        /// Counting down.
        case counting
        case paused
        /// Making its sound.
        case ringing
    }

    public var id: String
    public var title: String
    public var state: State
    /// When it rings, if that is known.
    public var date: Date?

    public init(id: String, title: String, state: State, date: Date? = nil) {
        self.id = id
        self.title = title
        self.state = state
        self.date = date
    }
}

/// Runs the timers of the `timers` library, which ring whether or not the
/// app is open.
public protocol LuaTimerScheduler: Sendable {
    /// Asks the user for permission, if they have not been asked; returns
    /// whether timers are allowed.
    func requestAuthorization() async throws -> Bool
    /// Starts a timer, replacing any with the same id. Throws
    /// `LuaServiceError` when the user does not allow timers.
    func start(_ timer: LuaTimer) async throws
    func cancel(id: String) async throws
    func cancelAll() async throws
    func pending() async throws -> [LuaPendingTimer]
}

// MARK: - Shortcuts

/// Runs shortcuts for the `shortcuts` library's `shortcuts.run`.
public protocol LuaShortcutRunner: Sendable {
    /// Runs the shortcut named `name`, giving it `input` (`nil` for none),
    /// and returns its result as text, or `nil` when it gives none. Throws
    /// `LuaServiceError` when the shortcut fails or cannot be run.
    func runShortcut(named name: String, input: String?) async throws -> String?
}
