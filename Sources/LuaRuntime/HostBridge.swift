import CLua
import Foundation

/// The services that scripts reach through the runtime's host callback
/// (luart_set_host): the `http`, `clipboard`, `notifications`, `ui`,
/// `shortcuts`, `graphics`, `homekit`, `smart_home`, `widgets`, `sensors`, `sound`,
/// `camera`, `nearby`, `bluetooth`, `trigger`, `app`, `secrets`, `haptics`, `music`, `speech`,
/// `location`, `timers`, `vision`, `calendar` and `zip` libraries.
struct HostServices: Sendable {
    var http: (any LuaHTTPClient)?
    var clipboard: (any LuaClipboard)?
    var notifications: (any LuaNotificationScheduler)?
    var timers: (any LuaTimerScheduler)?
    var interface: (any LuaInterfaceHost)?
    var shortcuts: (any LuaShortcutRunner)?
    var homes: (any LuaHomeController)?
    var smartHomes: LuaSmartHomes?
    var widgets: (any LuaHomeWidgetHost)?
    var sensing: LuaSensing?
    var nearby: LuaNearby?
    var networking: LuaNetworking?
    var execution: LuaExecution
    /// For `app.event`; `shortcuts.input` has it from the C runtime.
    var shortcutInput: String?
    var secrets: LuaSecrets?
    var haptics: (any LuaHapticPlayer)?
    var music: (any LuaMusicPlayer)?
    var instruments: URL?
    var speech: (any LuaSpeaker)?
    var graphics: GraphicsService
    /// For `app.capability`, as is the next.
    var capabilities: (any LuaCapabilitySource)?
    var canWriteFiles: Bool

    init(_ configuration: LuaConfiguration, graphics: GraphicsService) {
        http = configuration.http
        clipboard = configuration.clipboard
        notifications = configuration.notifications
        timers = configuration.timers
        interface = configuration.interface
        shortcuts = configuration.shortcuts
        homes = configuration.homes
        smartHomes = configuration.smartHomes
        widgets = configuration.widgets
        sensing = configuration.sensing
        nearby = configuration.nearby
        networking = configuration.networking
        execution = configuration.execution
        shortcutInput = configuration.shortcutInput
        secrets = configuration.secrets
        haptics = configuration.haptics
        music = configuration.music
        instruments = configuration.instruments
        speech = configuration.speech
        capabilities = configuration.capabilities
        canWriteFiles = configuration.fileAccess.contains(where: \.isWritable)
        self.graphics = graphics
        graphics.factory = configuration.graphics
        graphics.canvas = configuration.canvas
        graphics.interface = configuration.interface
    }
}

/// An answer to the runtime: a JSON-compatible value, or an error. One
/// without a code stops the script, as that is to blame; otherwise the
/// library's function returns `nil`, the reason and the code.
struct Answer {
    var value: Any?
    var payload: Data?
    var error: LuaServiceError?

    static func failure(_ message: String, _ code: LuaFailureCode? = nil) -> Answer {
        Answer(error: LuaServiceError(message, code))
    }

    static func failure(_ error: LuaServiceError) -> Answer { Answer(error: error) }
}

struct Stopped: Error {}

/// The result of an operation running on another task.
private final class ResultBox<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Result<T, Error>?

    var result: Result<T, Error>? {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }
}

enum HostBridge {
    /// Runs an asynchronous operation and waits for it, giving up when
    /// `keepGoing` says the script has been stopped.
    static func wait<T>(keepGoing: () -> Bool, _ operation: @escaping @Sendable () async throws -> T) throws -> T {
        let box = ResultBox<T>()
        let semaphore = DispatchSemaphore(value: 0)
        let task = Task {
            do {
                box.result = .success(try await operation())
            } catch {
                box.result = .failure(error)
            }
            semaphore.signal()
        }
        while semaphore.wait(timeout: .now() + .milliseconds(50)) == .timedOut {
            if !keepGoing() {
                task.cancel()
                throw Stopped()
            }
        }
        return try box.result!.get()
    }

    fileprivate static func handle(_ request: [String: Any], payload: Data?, services: HostServices,
                                   keepGoing: () -> Bool) -> Answer {
        let service = request["service"] as? String ?? ""
        let call = request["call"] as? String ?? ""
        do {
            switch service {
            case "http":
                guard let client = services.http else { return .failure("network access is not available", .unavailable) }
                return try http(call, request, payload: payload, client: client, keepGoing: keepGoing)
            case "clipboard":
                guard let clipboard = services.clipboard else { return .failure("the clipboard is not available", .unavailable) }
                return try self.clipboard(call, payload: payload, clipboard: clipboard, keepGoing: keepGoing)
            case "notifications":
                guard let scheduler = services.notifications else {
                    return .failure("notifications are not available", .unavailable)
                }
                return try notifications(call, request, scheduler: scheduler, execution: services.execution,
                                         keepGoing: keepGoing)
            case "timers":
                guard let scheduler = services.timers else { return .failure("timers are not available here", .unavailable) }
                return try timers(call, request, scheduler: scheduler, execution: services.execution,
                                  keepGoing: keepGoing)
            case "ui":
                guard let host = services.interface else {
                    return .failure("the interface is not available here", .unavailable)
                }
                return try interface(call, request, payload: payload, host: host, keepGoing: keepGoing)
            case "shortcuts":
                guard let runner = services.shortcuts else {
                    return .failure("running shortcuts is not available here", .unavailable)
                }
                guard call == "run" else { return .failure("unknown shortcuts call '\(call)'") }
                let name = request["name"] as? String ?? ""
                let input = request["has_input"] as? Bool == true
                    ? String(decoding: payload ?? Data(), as: UTF8.self) : nil
                return Answer(value: try wait(keepGoing: keepGoing) {
                    try await runner.runShortcut(named: name, input: input)
                })
            case "graphics":
                return try services.graphics.handle(call, request, payload: payload, keepGoing: keepGoing)
            case "homekit":
                guard let controller = services.homes else { return .failure("HomeKit is not available here", .unavailable) }
                return try homekit(call, request, controller: controller, sensing: services.sensing,
                                   keepGoing: keepGoing)
            case "smart_home":
                guard let homes = services.smartHomes else {
                    return .failure("smart home hubs cannot be reached here", .unavailable)
                }
                return try homes.handle(call, request, interface: services.interface, sensing: services.sensing,
                                        keepGoing: keepGoing)
            case "widgets":
                guard let host = services.widgets else {
                    return .failure("Home Screen widgets are not available here", .unavailable)
                }
                guard call == "update" else { return .failure("unknown widgets call '\(call)'") }
                try host.update(try JSONDecoder().decode(LuaHomeWidgetUpdate.self, from: payload ?? Data()))
                return Answer()
            case "sensors":
                guard let sensing = services.sensing else { return .failure("the sensors are not available here", .unavailable) }
                return try sensing.sensors(call, request, keepGoing: keepGoing)
            case "sound":
                guard let sensing = services.sensing else { return .failure("sound is not available here", .unavailable) }
                return try sensing.sound(call, request, keepGoing: keepGoing)
            case "camera":
                guard let camera = services.sensing?.camera else { return .failure("the camera is not available here", .unavailable) }
                return try camera.handle(call, request, keepGoing: keepGoing)
            case "vision":
                guard let sensing = services.sensing else { return .failure("vision is not available here", .unavailable) }
                return try sensing.vision(call, request, payload: payload, keepGoing: keepGoing)
            case "trigger":
                guard let sensing = services.sensing else {
                    return .failure("signals from outside the script are not available here", .unavailable)
                }
                return try sensing.trigger(call, request)
            case "nearby":
                guard let nearby = services.nearby else { return .failure("nearby is not available here", .unavailable) }
                return try nearby.handle(call, request, payload: payload, keepGoing: keepGoing)
            case "bluetooth":
                guard let sensing = services.sensing else { return .failure(LuaSensing.noBluetooth, .unavailable) }
                return try sensing.bluetooth(call, request, keepGoing: keepGoing)
            case _ where LuaNetworking.libraries.contains(service):
                guard let networking = services.networking else { return .failure("\(service) is not available here", .unavailable) }
                return try networking.handle(service, call, request, payload: payload, keepGoing: keepGoing)
            case "app" where call == "capability":
                return try services.capability(request, keepGoing: keepGoing)
            case "app":
                return services.execution.handle(call, input: services.shortcutInput)
            case "secrets":
                guard let secrets = services.secrets else { return .failure("secrets are not available here", .unavailable) }
                return try secrets.handle(call, request, interface: services.interface, keepGoing: keepGoing)
            case "haptics":
                guard let player = services.haptics else { return .failure("haptics are not available here", .unavailable) }
                return try haptics(call, request, player: player, keepGoing: keepGoing)
            case "music":
                if call == "play" { services.sensing?.freeLoudspeaker() }
                return try music(call, request, player: services.music, instruments: services.instruments, keepGoing: keepGoing)
            case "speech":
                guard let speaker = services.speech else { return .failure("speech is not available here", .unavailable) }
                if call == "say" { services.sensing?.freeLoudspeaker() }
                return try speech(call, request, speaker: speaker, keepGoing: keepGoing)
            case "calendar":
                return try CalendarService.handle(call, request)
            case "zip":
                return try ZipService.handle(call, request, keepGoing: keepGoing)
            case "location":
                if let answer = LocationService.calculate(call, request) { return answer }
                guard let sensing = services.sensing else { return .failure("the location is not available here", .unavailable) }
                return try sensing.location(call, request, keepGoing: keepGoing)
            default:
                return .failure("unknown service '\(service)'")
            }
        } catch is Stopped {
            return .failure("stopped")
        } catch {
            return .failure(LuaServiceError(error))
        }
    }

    /// The failure of a request to a web address.
    private static func failure(_ address: String, _ error: Error) -> Answer {
        let error = LuaServiceError(error)
        return .failure(error.with(message: "\(address): \(error.message)"))
    }

    // MARK: Services

    private static func http(_ call: String, _ request: [String: Any], payload: Data?,
                             client: any LuaHTTPClient, keepGoing: () -> Bool) throws -> Answer {
        let address = request["url"] as? String ?? ""
        guard let url = URL(string: address), url.host?.isEmpty == false else {
            return .failure("\(address): not a valid address")
        }
        let timeout = number(request["timeout"]) ?? 60
        if call == "fingerprint" {
            do {
                return Answer(value: try wait(keepGoing: keepGoing) {
                    try await client.fingerprint(of: url, timeout: timeout)
                })
            } catch is Stopped {
                throw Stopped()
            } catch {
                return failure(address, error)
            }
        }
        var headers: [String: String] = [:]
        for (name, value) in request["headers"] as? [String: Any] ?? [:] {
            headers[name] = value as? String ?? "\(value)"
        }
        let httpRequest = LuaHTTPRequest(method: request["method"] as? String ?? "GET", url: url,
                                         headers: headers, body: payload,
                                         timeout: timeout, trustedFingerprint: request["trust"] as? String)
        let response: LuaHTTPResponse
        do {
            response = try wait(keepGoing: keepGoing) { try await client.send(httpRequest) }
        } catch is Stopped {
            throw Stopped()
        } catch {
            return failure(address, error)
        }
        var value: [String: Any] = ["status": response.status, "headers": response.headers]
        if let final = response.url { value["url"] = final.absoluteString }
        return Answer(value: value, payload: response.body)
    }

    private static func clipboard(_ call: String, payload: Data?, clipboard: any LuaClipboard,
                                  keepGoing: () -> Bool) throws -> Answer {
        switch call {
        case "get":
            return Answer(value: try wait(keepGoing: keepGoing) { try await clipboard.text() })
        case "set":
            let text = String(decoding: payload ?? Data(), as: UTF8.self)
            try wait(keepGoing: keepGoing) { try await clipboard.setText(text) }
            return Answer()
        case "clear":
            try wait(keepGoing: keepGoing) { try await clipboard.clear() }
            return Answer()
        case "has_text":
            return Answer(value: try wait(keepGoing: keepGoing) { try await clipboard.hasText() })
        default:
            return .failure("unknown clipboard call '\(call)'")
        }
    }

    private static func notifications(_ call: String, _ request: [String: Any],
                                      scheduler: any LuaNotificationScheduler, execution: LuaExecution,
                                      keepGoing: () -> Bool) throws -> Answer {
        let script = execution.script, scope = RequestScope(request, execution: execution)
        switch call {
        case "authorize":
            return Answer(value: try wait(keepGoing: keepGoing) { try await scheduler.requestAuthorization() })
        case "schedule":
            var date: Date?
            if let at = number(request["at"]) {
                date = Date(timeIntervalSince1970: at)
            } else if let after = number(request["delay"]) {
                date = Date().addingTimeInterval(after)
            }
            let id = request["id"] as? String ?? UUID().uuidString
            let notification = LuaNotification(id: scope.text(id),
                                                title: request["title"] as? String ?? "",
                                                subtitle: request["subtitle"] as? String ?? "",
                                                body: request["body"] as? String ?? "",
                                                date: date,
                                                sound: request["sound"] as? Bool ?? true,
                                                image: (request["image"] as? String).map { URL(fileURLWithPath: $0) },
                                                buttons: (request["buttons"] as? [[String: Any]] ?? []).map(button),
                                                runsScript: request["run"] as? Bool ?? false,
                                                script: script)
            guard script != nil || (notification.buttons.isEmpty && !notification.runsScript) else {
                return .failure(needsScript, .unavailable)
            }
            try wait(keepGoing: keepGoing) {
                try await scheduler.schedule(notification)
                // It replaces one that the script made when all shared their ids.
                if notification.id != id { try await scheduler.cancel(id: id) }
            }
            return Answer(value: id)
        case "cancel":
            let id = request["id"] as? String ?? ""
            let text = scope.text(id)
            try wait(keepGoing: keepGoing) {
                try await scheduler.cancel(id: text)
                try await scheduler.cancel(id: id)  // from when all shared their ids
            }
            return Answer()
        case "cancel_all":
            try wait(keepGoing: keepGoing) {
                for item in try await scheduler.pending() where scope.id(of: item.id) != nil {
                    try await scheduler.cancel(id: item.id)
                }
            }
            return Answer()
        case "pending":
            let pending = try wait(keepGoing: keepGoing) { try await scheduler.pending() }
            let list: [[String: Any]] = pending.compactMap { notification in
                guard let id = scope.id(of: notification.id) else { return nil }
                var item: [String: Any] = ["id": id, "title": notification.title,
                                           "subtitle": notification.subtitle, "body": notification.body,
                                           "sound": notification.sound]
                if let date = notification.date { item["at"] = date.timeIntervalSince1970 }
                return item
            }
            return Answer(value: list)
        default:
            return .failure("unknown notifications call '\(call)'")
        }
    }

    private static let needsScript = "only a script with a name can be run by a tap, not code typed into a shortcut"

    private static func button(_ fields: [String: Any]) -> LuaNotificationButton {
        LuaNotificationButton(id: fields["id"] as? String ?? "", title: fields["title"] as? String ?? "",
                              opensApp: fields["open"] as? Bool ?? false,
                              isDestructive: fields["destructive"] as? Bool ?? false,
                              reply: fields["reply"] as? String)
    }

    private static func timers(_ call: String, _ request: [String: Any], scheduler: any LuaTimerScheduler,
                               execution: LuaExecution, keepGoing: () -> Bool) throws -> Answer {
        let script = execution.script, scope = RequestScope(request, execution: execution)
        switch call {
        case "authorize":
            return Answer(value: try wait(keepGoing: keepGoing) { try await scheduler.requestAuthorization() })
        case "start":
            let time: LuaTimer.Time
            if let seconds = number(request["after"]) {
                time = .after(seconds)
            } else if let at = number(request["at"]) {
                time = .at(Date(timeIntervalSince1970: at))
            } else {
                time = .daily(hour: Int(number(request["hour"]) ?? 0), minute: Int(number(request["minute"]) ?? 0),
                              weekdays: (request["weekdays"] as? [Any] ?? []).compactMap { number($0).map { Int($0) } })
            }
            let id = request["id"] as? String ?? UUID().uuidString
            let timer = LuaTimer(id: scope.text(id),
                                 title: request["title"] as? String ?? "", time: time,
                                 button: (request["button"] as? [String: Any]).map(button),
                                 snooze: number(request["snooze"]), script: script)
            guard script != nil || timer.button == nil else { return .failure(needsScript, .unavailable) }
            try wait(keepGoing: keepGoing) {
                try await scheduler.start(timer)
                // It replaces one that the script made when all shared their ids.
                if timer.id != id { try await scheduler.cancel(id: id) }
            }
            return Answer(value: id)
        case "cancel":
            let id = request["id"] as? String ?? ""
            let text = scope.text(id)
            try wait(keepGoing: keepGoing) {
                try await scheduler.cancel(id: text)
                try await scheduler.cancel(id: id)  // from when all shared their ids
            }
            return Answer()
        case "cancel_all":
            try wait(keepGoing: keepGoing) {
                for item in try await scheduler.pending() where scope.id(of: item.id) != nil {
                    try await scheduler.cancel(id: item.id)
                }
            }
            return Answer()
        case "pending":
            let pending = try wait(keepGoing: keepGoing) { try await scheduler.pending() }
            return Answer(value: pending.compactMap { timer -> [String: Any]? in
                guard let id = scope.id(of: timer.id) else { return nil }
                var item: [String: Any] = ["id": id, "title": timer.title, "state": timer.state.rawValue]
                if let date = timer.date { item["at"] = date.timeIntervalSince1970 }
                return item
            })
        default:
            return .failure("unknown timers call '\(call)'")
        }
    }

    private static func interface(_ call: String, _ request: [String: Any], payload: Data?,
                                  host: any LuaInterfaceHost, keepGoing: () -> Bool) throws -> Answer {
        switch call {
        case "render":
            let layers: [LuaInterfaceLayer]
            do {
                layers = try LuaInterfaceLayer.layers(fromJSON: payload ?? Data())
            } catch {
                return .failure("could not read the screens: \(LuaServiceError(error).message)")
            }
            host.show(layers)
            return Answer()
        case "dialog":
            let kind = LuaDialog.Kind(rawValue: request["kind"] as? String ?? "") ?? .alert
            let dialog = LuaDialog(kind: kind,
                                   title: request["title"] as? String ?? "",
                                   message: request["message"] as? String,
                                   buttons: request["buttons"] as? [String] ?? ["OK"],
                                   text: request["text"] as? String ?? "",
                                   placeholder: request["placeholder"] as? String ?? "")
            let response = try wait(keepGoing: keepGoing) { await host.present(dialog) }
            if kind == .prompt {
                return Answer(value: response.button == 2 ? (response.text ?? "") : nil)
            }
            return Answer(value: response.button)
        case "timer":
            host.startTimer(id: Int(number(request["id"]) ?? 0),
                            interval: number(request["seconds"]) ?? 0,
                            repeats: request["repeats"] as? Bool ?? false)
            return Answer()
        case "cancel_timer":
            host.cancelTimer(id: Int(number(request["id"]) ?? 0))
            return Answer()
        case "close":
            host.close()
            return Answer()
        case "share":
            var items = LuaSharedItems(text: request["text"] as? String,
                                       files: (request["files"] as? [String] ?? []).map { URL(fileURLWithPath: $0) },
                                       image: request["has_image"] as? Bool == true ? payload : nil)
            if let address = request["url"] as? String {
                guard let url = URL(string: address), url.scheme != nil else {
                    return .failure("\(address): not a valid address")
                }
                items.url = url
            }
            for file in items.files where !FileManager.default.fileExists(atPath: file.path) {
                return .failure("\(file.lastPathComponent): no such file", .notFound)
            }
            let shared = items
            return Answer(value: try wait(keepGoing: keepGoing) { try await host.share(shared) })
        case "pick_photos":
            let kind = LuaPickerRequest.PhotoKind(rawValue: request["kind"] as? String ?? "") ?? .photo
            return try pick(.photos(kind, multiple: request["multiple"] as? Bool ?? false), request, host: host,
                            keepGoing: keepGoing)
        case "pick_files":
            let extensions = (request["types"] as? [String] ?? []).map {
                $0.hasPrefix(".") ? String($0.dropFirst()) : $0
            }
            return try pick(.files(extensions: extensions, multiple: request["multiple"] as? Bool ?? false), request,
                            host: host, keepGoing: keepGoing)
        default:
            return .failure("unknown ui call '\(call)'")
        }
    }

    private static func pick(_ wanted: LuaPickerRequest, _ request: [String: Any], host: any LuaInterfaceHost,
                             keepGoing: () -> Bool) throws -> Answer {
        let files = try wait(keepGoing: keepGoing) { try await host.pick(wanted) }
        guard !files.isEmpty else { return Answer() }
        let folder = URL(fileURLWithPath: request["folder"] as? String ?? "", isDirectory: true)
        return Answer(value: try PickedFiles.keep(files, in: folder))
    }

    static func number(_ value: Any?) -> Double? {
        switch value {
        case let value as Double: return value
        case let value as Int: return Double(value)
        case let value as NSNumber: return value.doubleValue
        default: return nil
        }
    }

    // MARK: Callback

    static func answer(_ call: UnsafeMutablePointer<luart_host_call>, services: HostServices) {
        let requestData = Data(bytes: call.pointee.request, count: call.pointee.request_length)
        let payload = call.pointee.payload.map { Data(bytes: $0, count: call.pointee.payload_length) }
        let keepGoing = call.pointee.keep_going
        let token = call.pointee.token
        let result: Answer
        if let request = (try? JSONSerialization.jsonObject(with: requestData)) as? [String: Any] {
            result = handle(request, payload: payload, services: services) {
                keepGoing?(token) != 0
            }
        } else {
            result = .failure("unreadable request")
        }
        var object: [String: Any] = [:]
        if let error = result.error {
            object["error"] = error.message
            object["code"] = error.code?.rawValue
        } else if let value = result.value {
            object["value"] = value
        }
        let json = (try? JSONSerialization.data(withJSONObject: object)) ?? Data(#"{"error":"unreadable answer"}"#.utf8)
        (call.pointee.result, call.pointee.result_length) = copy(json)
        if let data = result.payload {
            (call.pointee.result_payload, call.pointee.result_payload_length) = copy(data)
        }
    }

    private static func copy(_ data: Data) -> (UnsafeMutablePointer<CChar>?, Int) {
        guard let buffer = malloc(max(data.count, 1)) else { return (nil, 0) }
        data.withUnsafeBytes { bytes in
            if let address = bytes.baseAddress {
                buffer.copyMemory(from: address, byteCount: bytes.count)
            }
        }
        return (buffer.assumingMemoryBound(to: CChar.self), data.count)
    }
}
