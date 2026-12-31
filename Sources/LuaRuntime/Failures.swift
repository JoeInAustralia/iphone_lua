import Foundation

/// Why something that a script asked for could not be done, when the script
/// is not to blame: a library's function returns `nil`, the reason in words
/// and this code. All libraries take their codes from this list, which is
/// the same as `codes` in luart.c; a test compares them.
public enum LuaFailureCode: String, Sendable, CaseIterable {
    /// The user, or another device, refused it.
    case permissionDenied = "permission_denied"
    /// Not at the moment, or not where the script runs.
    case unavailable
    /// Never on this device or this version of iOS.
    case unsupported
    case timeout
    /// What it needs is not there: a file, a scene, a shortcut. A search that
    /// finds nothing has not failed.
    case notFound = "not_found"
    case connectionFailed = "connection_failed"
    case disconnected
    case invalidData = "invalid_data"
    case readFailed = "read_failed"
    case writeFailed = "write_failed"
    /// Something else uses it already.
    case busy
    case alreadyExists = "already_exists"
    /// Everything else.
    case failed
}

/// An error whose description is the message a script sees. Without a code
/// the script itself is to blame, and stops.
public struct LuaServiceError: Error, LocalizedError, Equatable {
    public var message: String
    public var code: LuaFailureCode?

    public init(_ message: String, _ code: LuaFailureCode? = nil) {
        self.message = message
        self.code = code
    }

    /// The words and the code for any error of the system.
    init(_ error: Error) {
        self.init(Self.words(error), Self.code(error))
    }

    public var errorDescription: String? { message }

    /// This with other words around the reason.
    func with(message: String) -> LuaServiceError { LuaServiceError(message, code) }

    private static func words(_ error: Error) -> String {
        if let error = error as? LocalizedError, let description = error.errorDescription { return description }
        return error.localizedDescription
    }

    private static func code(_ error: Error) -> LuaFailureCode? {
        if let error = error as? LuaServiceError { return error.code }
        if let error = error as? LuaGraphicsError { return error.code }
        if let error = error as? URLError {
            switch error.code {
            case .timedOut: return .timeout
            case .networkConnectionLost: return .disconnected
            case .cannotParseResponse, .badServerResponse, .cannotDecodeContentData, .cannotDecodeRawData:
                return .invalidData
            case .badURL, .unsupportedURL: return nil
            default: return .connectionFailed
            }
        }
        let error = error as NSError
        if let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError,
           underlying.domain == NSPOSIXErrorDomain, let code = posix(underlying.code) {
            return code
        }
        switch error.domain {
        case NSPOSIXErrorDomain:
            return posix(error.code) ?? .failed
        case NSCocoaErrorDomain:
            switch error.code {
            case CocoaError.fileNoSuchFile.rawValue, CocoaError.fileReadNoSuchFile.rawValue: return .notFound
            case CocoaError.fileWriteFileExists.rawValue: return .alreadyExists
            case CocoaError.fileReadNoPermission.rawValue, CocoaError.fileWriteNoPermission.rawValue:
                return .permissionDenied
            case CocoaError.fileReadCorruptFile.rawValue, 3840: return .invalidData
            case 256...511: return .readFailed
            case 512...1023: return .writeFailed
            default: return .failed
            }
        default:
            return .failed
        }
    }

    static func posix(_ number: Int) -> LuaFailureCode? {
        switch Int32(truncatingIfNeeded: number) {
        case ENOENT: return .notFound
        case EEXIST: return .alreadyExists
        case EACCES, EPERM: return .permissionDenied
        case ETIMEDOUT: return .timeout
        case EADDRINUSE, EBUSY: return .busy
        case ECONNREFUSED, EHOSTUNREACH, EHOSTDOWN, ENETUNREACH, ENETDOWN, EADDRNOTAVAIL: return .connectionFailed
        case ECONNRESET, ECONNABORTED, EPIPE, ENOTCONN: return .disconnected
        case ENOSPC: return .writeFailed
        default: return nil
        }
    }
}
