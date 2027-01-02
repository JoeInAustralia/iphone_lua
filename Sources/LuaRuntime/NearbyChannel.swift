import Foundation

#if canImport(CryptoKit)
import CryptoKit
#elseif canImport(Crypto)
import Crypto
#endif

// The encrypted connection between two phones, for the `nearby` library.
//
// Every phone has a permanent signing key (Curve25519), and its ID is a hash
// of the public key, so a phone can prove that an ID is its own. A
// connection starts like this, J being the phone that joins, H the host:
//
//     J -> H   a hash of J's one-time key and random number (a commitment)
//     H -> J   H's one-time key and random number
//     J -> H   J's one-time key and random number
//
// Both compute the same secret from the one-time keys, and everything after
// is encrypted with keys made from it. Then each sends its public key, its
// name and a signature over the three messages above, which someone between
// the two phones could not pass on: their one-time keys would differ.
//
// Phones that have not met cannot tell whose public key is whose. For them,
// both screens show a code made from the secret. As J commits to its key
// before it sees H's, someone in between has one chance in a million to get
// the same code on both screens.

/// A connection to another phone that carries bytes, in order.
public protocol LuaNearbyConnection: AnyObject, Sendable {
    /// Sends without waiting. `completion` is called when the data is on
    /// its way, or has failed.
    func send(_ data: Data, completion: @escaping @Sendable (Error?) -> Void)
    /// Waits for exactly `count` bytes; throws when the connection has
    /// ended. Cancellation ends the connection.
    func receive(_ count: Int) async throws -> Data
    /// Ends the connection after what was sent has gone out.
    func close()
    /// Ends the connection at once.
    func cancel()
}

struct NearbyFrame: Sendable {
    enum Kind: UInt8 {
        case message = 1, ask, reply
        /// The sender shows the code and asks its user.
        case asking
        case accept, refuse, bye
        /// About measuring where the phones are (NearbyRanging.swift). Only
        /// for phones that say they can.
        case measure, measureEnd, measureFailed
    }
    var kind: Kind
    /// Which question an `ask` or `reply` belongs to.
    var number: UInt32 = 0
    var payload = Data()
}

enum NearbyError: Error {
    case malformed, unsupported, closed, notItself
}

final class NearbyChannel: @unchecked Sendable {
    enum Role { case joins, hosts }

    /// The largest message, in bytes.
    static let largestMessage = 16 * 1024 * 1024
    /// Until a phone has been let in, it may only send little.
    static let largestEarlyFrame = 4096

    /// The other phone's ID, which it has proved to be its own.
    let peerID: String
    /// What the other phone calls itself.
    let peerName: String
    /// Whether the other phone can measure where this one is.
    let peerRanges: Bool
    /// Six digits, the same on both phones.
    let code: String

    private let connection: any LuaNearbyConnection
    private let lock = NSLock()
    private var sentFrames: UInt64 = 0
    private var isClosed = false
    /// Sent but not on its way yet. Has its own lock, as `completion` may be
    /// called while the other is held.
    private let waitingLock = NSLock()
    private var waitingBytes = 0
    /// Used by the one task that receives.
    private var receivedFrames: UInt64 = 0

    #if canImport(CryptoKit) || canImport(Crypto)
    private let sendingKey: SymmetricKey
    private let receivingKey: SymmetricKey

    private init(connection: any LuaNearbyConnection, keys: SessionKeys, peerID: String, peerName: String,
                 peerRanges: Bool) {
        self.connection = connection
        sendingKey = keys.sending
        receivingKey = keys.receiving
        code = keys.code
        self.peerID = peerID
        self.peerName = peerName
        self.peerRanges = peerRanges
        // Each phone has sent and received its introduction.
        sentFrames = 1
        receivedFrames = 1
    }
    #else
    private init() { fatalError("unavailable") }
    #endif

    /// Whether the other phone is slow to take what was sent.
    var isCongested: Bool { waitingLock.withLock { waitingBytes > Self.largestMessage } }

    /// Sends a frame; returns false when the connection has ended.
    @discardableResult
    func send(_ frame: NearbyFrame) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !isClosed else { return false }
        return sendLocked(frame)
    }

    private func sendLocked(_ frame: NearbyFrame) -> Bool {
        #if canImport(CryptoKit) || canImport(Crypto)
        var body = Data([frame.kind.rawValue])
        body.append(Self.bytes(of: frame.number))
        body.append(frame.payload)
        // The lock keeps the frames in the order of their numbers.
        guard let sealed = try? Self.seal(body, sendingKey, sentFrames) else { return false }
        sentFrames += 1
        let data = Self.framed(sealed)
        waitingLock.withLock { waitingBytes += data.count }
        connection.send(data) { [weak self] _ in
            guard let self else { return }
            self.waitingLock.withLock { self.waitingBytes -= data.count }
        }
        return true
        #else
        return false
        #endif
    }

    /// Waits for the next frame. For one task at a time.
    func receive(atMost limit: Int) async throws -> NearbyFrame {
        #if canImport(CryptoKit) || canImport(Crypto)
        // The kind, the number and the encryption's own 16 bytes.
        let sealed = try await Self.receiveFramed(connection, atMost: limit + 21)
        let body = try Self.open(sealed, receivingKey, receivedFrames)
        receivedFrames += 1
        guard body.count >= 5, let kind = NearbyFrame.Kind(rawValue: body[body.startIndex]) else {
            throw NearbyError.malformed
        }
        let number = body.dropFirst().prefix(4).reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        return NearbyFrame(kind: kind, number: number, payload: Data(body.dropFirst(5)))
        #else
        throw NearbyError.unsupported
        #endif
    }

    /// Ends the connection after what was sent has gone out.
    func close() {
        lock.lock()
        defer { lock.unlock() }
        guard !isClosed else { return }
        _ = sendLocked(NearbyFrame(kind: .bye))
        isClosed = true
        connection.close()
    }

    /// Ends the connection at once.
    func cancel() {
        lock.withLock { isClosed = true }
        connection.cancel()
    }
}

// MARK: - The start of a connection

#if canImport(CryptoKit) || canImport(Crypto)
private struct SessionKeys {
    var sending: SymmetricKey
    var receiving: SymmetricKey
    var code: String
}

extension NearbyChannel {
    static let isSupported = true

    /// Makes the secret key of a phone.
    static func makeIdentity() -> Data { Curve25519.Signing.PrivateKey().rawRepresentation }

    /// The ID of the phone with this secret key.
    static func id(ofIdentity identity: Data) throws -> String {
        id(ofPublicKey: try Curve25519.Signing.PrivateKey(rawRepresentation: identity).publicKey.rawRepresentation)
    }

    private static func id(ofPublicKey key: Data) -> String {
        SHA256.hash(data: Data("lua-nearby id".utf8) + key).prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    /// The first message starts with this: the protocol and its version.
    private static let magic = Data("LUANEAR1".utf8)

    /// Who a phone is, sent encrypted.
    private struct Introduction: Codable {
        var key: Data
        var signature: Data
        var name: String
        var room: String
        /// Older versions of the app do not say.
        var ranges: Bool?
    }

    /// Sets up encryption and learns who the other phone is. `identity` is
    /// this phone's secret key, `room` what the host calls its connection,
    /// `ranges` whether this phone can measure where others are.
    static func open(_ connection: any LuaNearbyConnection, as role: Role, identity: Data, name: String,
                     room: String, ranges: Bool = false) async throws -> NearbyChannel {
        let identityKey = try Curve25519.Signing.PrivateKey(rawRepresentation: identity)
        let oneTimeKey = Curve25519.KeyAgreement.PrivateKey()
        let mine = oneTimeKey.publicKey.rawRepresentation + randomBytes(32)

        let commitment: Data, joining: Data, hosting: Data
        switch role {
        case .joins:
            commitment = magic + commit(mine)
            send(commitment, over: connection)
            hosting = try await connection.receive(64)
            send(mine, over: connection)
            joining = mine
        case .hosts:
            commitment = try await connection.receive(magic.count + 32)
            guard commitment.prefix(magic.count) == magic else { throw NearbyError.malformed }
            send(mine, over: connection)
            hosting = mine
            joining = try await connection.receive(64)
            guard Data(commitment.dropFirst(magic.count)) == commit(joining) else { throw NearbyError.malformed }
        }

        // Each part has a fixed length.
        let transcript = Data(SHA256.hash(data: commitment + hosting + joining))
        let theirs = role == .joins ? hosting : joining
        let theirKey = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: Data(theirs.prefix(32)))
        let secret = try oneTimeKey.sharedSecretFromKeyAgreement(with: theirKey)
        func derive(_ purpose: String) -> SymmetricKey {
            secret.hkdfDerivedSymmetricKey(using: SHA256.self, salt: transcript,
                                           sharedInfo: Data("lua-nearby \(purpose)".utf8), outputByteCount: 32)
        }
        let fromJoining = derive("from joining"), fromHosting = derive("from hosting")
        let digits = derive("code").withUnsafeBytes { bytes in
            bytes.prefix(8).reduce(UInt64(0)) { $0 << 8 | UInt64($1) } % 1_000_000
        }
        let text = String(format: "%06d", Int(digits))
        let keys = SessionKeys(sending: role == .joins ? fromJoining : fromHosting,
                               receiving: role == .joins ? fromHosting : fromJoining,
                               code: text.prefix(3) + " " + text.suffix(3))

        // Names the role, so that a phone's own signature cannot be sent
        // back to it.
        func signed(by role: Role) -> Data {
            Data("lua-nearby \(role == .joins ? "joining" : "hosting")".utf8) + transcript
        }
        let introduction = Introduction(key: identityKey.publicKey.rawRepresentation,
                                        signature: try identityKey.signature(for: signed(by: role)),
                                        name: name, room: room, ranges: ranges)
        send(framed(try seal(try JSONEncoder().encode(introduction), keys.sending, 0)), over: connection)
        let answer = try open(try await receiveFramed(connection, atMost: largestEarlyFrame), keys.receiving, 0)
        let peer = try JSONDecoder().decode(Introduction.self, from: answer)
        let peerKey = try Curve25519.Signing.PublicKey(rawRepresentation: peer.key)
        guard peerKey.isValidSignature(peer.signature, for: signed(by: role == .joins ? .hosts : .joins)),
              peer.room == room else { throw NearbyError.malformed }
        guard peer.key != introduction.key else { throw NearbyError.notItself }
        return NearbyChannel(connection: connection, keys: keys, peerID: id(ofPublicKey: peer.key),
                             peerName: cleanName(peer.name), peerRanges: peer.ranges ?? false)
    }

    private static func commit(_ message: Data) -> Data {
        Data(SHA256.hash(data: Data("lua-nearby commitment".utf8) + message))
    }

    private static func randomBytes(_ count: Int) -> Data {
        SymmetricKey(size: SymmetricKeySize(bitCount: count * 8)).withUnsafeBytes { Data($0) }
    }

    private static func send(_ data: Data, over connection: any LuaNearbyConnection) {
        // A failure shows in the next `receive`.
        connection.send(data) { _ in }
    }

    /// Every key is used for one direction of one connection, so the number
    /// of the frame is never used twice.
    private static func nonce(_ number: UInt64) throws -> ChaChaPoly.Nonce {
        try ChaChaPoly.Nonce(data: Data(count: 4) + bytes(of: number))
    }

    fileprivate static func seal(_ body: Data, _ key: SymmetricKey, _ number: UInt64) throws -> Data {
        let box = try ChaChaPoly.seal(body, using: key, nonce: nonce(number))
        return box.ciphertext + box.tag
    }

    fileprivate static func open(_ sealed: Data, _ key: SymmetricKey, _ number: UInt64) throws -> Data {
        guard sealed.count >= 16 else { throw NearbyError.malformed }
        let box = try ChaChaPoly.SealedBox(nonce: nonce(number), ciphertext: sealed.dropLast(16),
                                           tag: sealed.suffix(16))
        return try ChaChaPoly.open(box, using: key)
    }

    fileprivate static func bytes<T: FixedWidthInteger>(of number: T) -> Data {
        withUnsafeBytes(of: number.bigEndian) { Data($0) }
    }

    /// The length comes first.
    fileprivate static func framed(_ sealed: Data) -> Data { bytes(of: UInt32(sealed.count)) + sealed }

    fileprivate static func receiveFramed(_ connection: any LuaNearbyConnection, atMost limit: Int) async throws -> Data {
        let length = try await connection.receive(4).reduce(0) { $0 << 8 | Int($1) }
        guard length >= 16, length <= limit else { throw NearbyError.malformed }
        return try await connection.receive(length)
    }
}
#else
extension NearbyChannel {
    static let isSupported = false
    static func makeIdentity() -> Data { Data() }
    static func id(ofIdentity identity: Data) throws -> String { throw NearbyError.unsupported }
    static func open(_ connection: any LuaNearbyConnection, as role: Role, identity: Data, name: String,
                     room: String, ranges: Bool = false) async throws -> NearbyChannel { throw NearbyError.unsupported }
}
#endif

extension NearbyChannel {
    /// A name fit for the screen: the other phone can call itself anything.
    static func cleanName(_ name: String) -> String {
        let visible = name.unicodeScalars.filter {
            !CharacterSet.controlCharacters.contains($0) && !CharacterSet.newlines.contains($0)
        }
        let text = String(String.UnicodeScalarView(visible)).trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? "Unnamed phone" : String(text.prefix(40))
    }
}
