#if canImport(Network) && canImport(Security)
import Foundation
import Network
import Security

/// A web server like a home device's, with a certificate it made itself. It
/// answers every request with 200 and "hello", except:
/// /redirect?<address>, with a redirection there; /sign-in, with a cookie.
final class DeviceServer: @unchecked Sendable {
    /// Certificates made for these tests (openssl req -x509), and used for
    /// nothing else.
    enum Certificate {
        case hub, impostor

        var fingerprint: String {
            switch self {
            case .hub: return "5cadbb653943404d9bf022bc2ad3ace436eed88ca983c974fa2a70753332a1ed"
            case .impostor: return "11c18c71cd8fa0e6d6e14098116868952364662d6d676ab85a43b300616758af"
            }
        }

        fileprivate var archive: String {
            switch self {
            case .hub: return """
            MIIDggIBAzCCA0gGCSqGSIb3DQEHAaCCAzkEggM1MIIDMTCCAicGCSqGSIb3DQEHBqCCAhgwggIUAgEAMIICDQYJKoZIhvcNAQcB\
            MBwGCiqGSIb3DQEMAQMwDgQIhKplpsFS5FwCAggAgIIB4IBuJ1IwN9/fWSpb5grO0ozPoDtDH8kkNfoCYQKQ9qPDr4MVOoy0pRnQ\
            Mloc6u1m6uPP6voARTGgVmGtU8801ooyr4WJguXNkkeSyzYuRgp3+iyhipzRcDh4Ux1ffSJiGHz0dlDsnFWkcE/LRsCDhj96MzPa\
            h7JN06Qwz2BJNV9LK26WS590p0vCwXuFs2SVXchPhQ/7wtXyTkXrPLdRlidTB7Ul3Qy5QaWHzGHj5uIh4XiTOKEy96MlXmY9Aw0m\
            2/IDCaDcWiWpRVcBNaNiKQ7uZ+7pp7rJXOqVlJpyIbuXLmwmdhbsKZ0nDGXFWq60hg7+naxA3O82HpVPGNtjHjbFj/Th2B3sa1+R\
            HnMDrHxiFjSCe8RWon7W1/EzY3/rqmr+EJY/7KO8lyyCx1NjVo5XbFJOH7A8ccIpCJEzi5qtF8UZ4rOg41Zcf6/7gkkU5DQnELz1\
            5Am//fX1dfsOEKW8aJk5K1qMV6PeRHdBmeGyHYYLiWaNMr7M6gUjj/+cHL/gebpVRc9LldYllSBH3QEj7a1qHfuG6/RMcuNOCmEf\
            3YjvFN70TAUzyMxFFZItR1pjrAmdeqogZQHytseU9GUgHzt/LdzPfIaEbgm8AZYh++lYYXLrKU5rvn39aaM1WzCCAQIGCSqGSIb3\
            DQEHAaCB9ASB8TCB7jCB6wYLKoZIhvcNAQwKAQKggbQwgbEwHAYKKoZIhvcNAQwBAzAOBAgR8WWqphRJvQICCAAEgZCJtkeWsYNB\
            g/EzxlwmCbdrl4Up+XoP1LKUTULXhQUlUTkTfklYvO046r2iDzr98mImAajqW8dBIj6QMmSi8O42THmXXTQhcNmrr60+T5x1PDaJ\
            /P+X5vWOIFotPTVlEE1gLnYAZ90qP8UT6p2T9/yrKO1M49oEur2CO4inH8agjnnGIQciHxHo2sHf7ofG/RMxJTAjBgkqhkiG9w0B\
            CRUxFgQUT1uB+pOyzg3+0aBWd++AKiiiDBEwMTAhMAkGBSsOAwIaBQAEFDQF5ZanqBBWQhYzSBp9WX30uPovBAhD+GmDFMs0UAIC\
            CAA=
            """
            case .impostor: return """
            MIIDggIBAzCCA0gGCSqGSIb3DQEHAaCCAzkEggM1MIIDMTCCAicGCSqGSIb3DQEHBqCCAhgwggIUAgEAMIICDQYJKoZIhvcNAQcB\
            MBwGCiqGSIb3DQEMAQMwDgQIZk0cF7yTIlwCAggAgIIB4PoPBwQ47Hemo4YnD3h8ZRaUPRiZ5AFSrXmfRIAngSy2Q3Z0zwQwIQ8K\
            EnZi0y+ERfO93qjz3PBbPkwJpcrXMWST8Lq7r5y6eaRFoPhlJrQpPU9IPjzVeZ0Zdqby2nae2Bb2wi4RBrkf3FnPfFAIBpCWHGh1\
            rPb2oNJl4QrhHBQ8+YGPx4JxMck6UE7roctSClWX0ZOm7X657sqXS/hxlysy0sz5ZrJFraEgauds8t/c5jDY/o4+lxBJwUPGwkFV\
            t10a0gqZ3X9nM2z7Ygn6ET8cqH7y8KioPRNvQj56ZBbDJbBS2kBy81g4PewbfRicMareclkeQk9wAJdS/t4d2c/mY+rDt6uXtv6O\
            gabegiSeACyVDBgG2j5HANPhuCZVRn2yNqJUykr9RHDJ98JGYbWd1NM94LU3LEtl06kVRBkhV0kJPtFizsOv+GuV6wSvOUwMsPzq\
            oAH4W5gk1B88C/daMlvIE56aJkcWeQLxaqWYso5ixKVj/xQ0EKSAFzQl0j3S5c2K/u0vAeh3Lh1WMW48B5QkeuL3wZrjMzkkNS7l\
            HHcKcVMgdvHqDIED5TqfLVJ7GbLu+izyW9kxnX8XRYrM6BniGp9ul56cSnPGqRnzbB/xaEkp0zYXmnLNHkqDUTCCAQIGCSqGSIb3\
            DQEHAaCB9ASB8TCB7jCB6wYLKoZIhvcNAQwKAQKggbQwgbEwHAYKKoZIhvcNAQwBAzAOBAg1i6w1aVDQAAICCAAEgZD7E7ddJND4\
            jrM60I7zFvGpeP8tFzdvyIBUT2kISZd+aabKgl8Dm0CGjMCIMtUTMTDkQOKft1lzQTlsQs/gs7SVTeKw01fVXE4xEyjoOTLf2yED\
            P8xilJURH3A896ihCvTyNYzGdQH0s1rZzIaDcSLbh6gufVduZDql53krsBDpfMT1FDHXmEKsHTUZZz7E3h4xJTAjBgkqhkiG9w0B\
            CRUxFgQUjnCZYcgwTYP8UP+LNbPfuMhns10wMTAhMAkGBSsOAwIaBQAEFAXurXOUSNiXb5qRFCEbKf+sa48KBAjFTwKhqqoedAIC\
            CAA=
            """
            }
        }
    }

    struct Failure: Error { var what: String }

    private let queue = DispatchQueue(label: "DeviceServer")
    private let listener: NWListener
    private let isSecure: Bool
    private var received: [String] = []

    /// Starts the server; with no certificate, it speaks plain HTTP.
    init(_ certificate: Certificate?) throws {
        let parameters: NWParameters
        if let certificate {
            let options = NWProtocolTLS.Options()
            sec_protocol_options_set_local_identity(options.securityProtocolOptions, try Self.identity(certificate))
            parameters = NWParameters(tls: options)
        } else {
            parameters = .tcp
        }
        isSecure = certificate != nil
        listener = try NWListener(using: parameters)
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { state in
            if case .ready = state { ready.signal() }
        }
        listener.newConnectionHandler = { [weak self] connection in
            guard let self else { return }
            connection.start(queue: self.queue)
            self.read(from: connection, Data())
        }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 10) == .success else { throw Failure(what: "the server did not start") }
    }

    func stop() {
        listener.cancel()
    }

    func address(host: String = "127.0.0.1") -> String {
        "\(isSecure ? "https" : "http")://\(host):\(listener.port!.rawValue)"
    }

    /// The requests received: their first lines and headers.
    var requests: [String] { queue.sync { received } }

    private static func identity(_ certificate: Certificate) throws -> sec_identity_t {
        var options: [CFString: Any] = [kSecImportExportPassphrase: "test"]
        #if os(macOS)
        if #available(macOS 15, *) { options[kSecImportToMemoryOnly] = true }
        #endif
        var items: CFArray?
        let status = SecPKCS12Import(Data(base64Encoded: certificate.archive)! as CFData, options as CFDictionary, &items)
        guard status == errSecSuccess, let item = (items as? [[CFString: Any]])?.first,
              let value = item[kSecImportItemIdentity],
              let identity = sec_identity_create(value as! SecIdentity) else {
            throw Failure(what: "the certificate could not be read (\(status))")
        }
        return identity
    }

    /// Reads requests without bodies, one after another.
    private func read(from connection: NWConnection, _ data: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] more, _, isComplete, error in
            guard let self, error == nil else { return connection.cancel() }
            var data = data + (more ?? Data())
            while let end = data.range(of: Data("\r\n\r\n".utf8)) {
                let request = String(decoding: data[..<end.lowerBound], as: UTF8.self)
                data = Data(data[end.upperBound...])
                self.received.append(request)
                connection.send(content: self.answer(to: request), completion: .contentProcessed { _ in })
            }
            if isComplete { connection.cancel() } else { self.read(from: connection, data) }
        }
    }

    private func answer(to request: String) -> Data {
        let path = request.split(separator: " ").dropFirst().first.map(String.init) ?? "/"
        var lines = ["HTTP/1.1 200 OK", "Content-Length: 5", "Cache-Control: max-age=1000"]
        if path.hasPrefix("/redirect?") {
            lines[0] = "HTTP/1.1 302 Found"
            lines.append("Location: \(path.dropFirst("/redirect?".count))")
        } else if path == "/sign-in" {
            lines.append("Set-Cookie: session=abc; Path=/")
        }
        return Data((lines.joined(separator: "\r\n") + "\r\n\r\nhello").utf8)
    }
}
#endif
