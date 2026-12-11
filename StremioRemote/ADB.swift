import Foundation
import Network
import Security

// MARK: - Errors

enum ADBError: LocalizedError {
    case timeout
    case connectionFailed(String)
    case closed
    case notAuthorized
    case tlsRequired
    case keyError(String)

    var errorDescription: String? {
        switch self {
        case .timeout: return "The TV didn't respond. Check the IP address and that the TV is on."
        case .connectionFailed(let m): return "Couldn't connect to the TV: \(m)"
        case .closed: return "The TV closed the connection."
        case .notAuthorized: return "The TV didn't allow this phone. Try again and choose “Always allow” on the TV."
        case .tlsRequired: return "This TV only allows “Wireless debugging” with pairing, which isn't supported. Enable classic network/USB debugging (port 5555)."
        case .keyError(let m): return "Key error: \(m)"
        }
    }
}

// MARK: - Wire format

struct ADBMessage {
    static let CNXN: UInt32 = 0x4e58_4e43
    static let AUTH: UInt32 = 0x4854_5541
    static let OPEN: UInt32 = 0x4e45_504f
    static let OKAY: UInt32 = 0x5941_4b4f
    static let CLSE: UInt32 = 0x4553_4c43
    static let WRTE: UInt32 = 0x4554_5257
    static let STLS: UInt32 = 0x534c_5453

    var command: UInt32
    var arg0: UInt32
    var arg1: UInt32
    var payload: Data = Data()

    func encoded() -> Data {
        var d = Data(capacity: 24 + payload.count)
        let checksum = payload.reduce(UInt32(0)) { $0 &+ UInt32($1) }
        for v in [command, arg0, arg1, UInt32(payload.count), checksum, command ^ 0xffff_ffff] {
            d.appendLE(v)
        }
        d.append(payload)
        return d
    }
}

extension Data {
    mutating func appendLE(_ v: UInt32) {
        var le = v.littleEndian
        Swift.withUnsafeBytes(of: &le) { append(contentsOf: $0) }
    }

    func readLE(at offset: Int) -> UInt32 {
        var v: UInt32 = 0
        for i in 0..<4 { v |= UInt32(self[startIndex + offset + i]) << (8 * UInt32(i)) }
        return v
    }
}

// MARK: - Socket

private final class Once: @unchecked Sendable {
    private var done = false
    func fire() -> Bool { if done { return false }; done = true; return true }
}

final class ADBSocket: @unchecked Sendable {
    private let conn: NWConnection
    private let queue = DispatchQueue(label: "adb.socket")

    init(host: String, port: UInt16) {
        conn = NWConnection(host: NWEndpoint.Host(host),
                            port: NWEndpoint.Port(rawValue: port) ?? 5555,
                            using: .tcp)
    }

    func open(timeout: TimeInterval) async throws {
        let conn = self.conn
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            let once = Once()
            conn.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    if once.fire() { cont.resume() }
                case .failed(let e):
                    if once.fire() { cont.resume(throwing: ADBError.connectionFailed(e.localizedDescription)) }
                case .waiting(let e):
                    if once.fire() {
                        cont.resume(throwing: ADBError.connectionFailed(e.localizedDescription))
                        conn.cancel()
                    }
                case .cancelled:
                    if once.fire() { cont.resume(throwing: ADBError.closed) }
                default: break
                }
            }
            queue.asyncAfter(deadline: .now() + timeout) {
                if once.fire() { cont.resume(throwing: ADBError.timeout); conn.cancel() }
            }
            conn.start(queue: queue)
        }
    }

    func close() {
        conn.stateUpdateHandler = nil
        conn.cancel()
    }

    func write(_ msg: ADBMessage) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            conn.send(content: msg.encoded(), completion: .contentProcessed { error in
                if let error { cont.resume(throwing: ADBError.connectionFailed(error.localizedDescription)) }
                else { cont.resume() }
            })
        }
    }

    private func receive(_ count: Int, timeout: TimeInterval) async throws -> Data {
        if count == 0 { return Data() }
        let conn = self.conn
        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Data, Error>) in
            let once = Once()
            queue.asyncAfter(deadline: .now() + timeout) {
                if once.fire() { cont.resume(throwing: ADBError.timeout); conn.cancel() }
            }
            conn.receive(minimumIncompleteLength: count, maximumLength: count) { data, _, _, error in
                guard once.fire() else { return }
                if let error {
                    cont.resume(throwing: ADBError.connectionFailed(error.localizedDescription))
                } else if let data, data.count == count {
                    cont.resume(returning: data)
                } else {
                    cont.resume(throwing: ADBError.closed)
                }
            }
        }
    }

    func read(timeout: TimeInterval) async throws -> ADBMessage {
        let header = try await receive(24, timeout: timeout)
        let length = Int(header.readLE(at: 12))
        let payload = try await receive(length, timeout: timeout)
        return ADBMessage(command: header.readLE(at: 0),
                          arg0: header.readLE(at: 4),
                          arg1: header.readLE(at: 8),
                          payload: payload)
    }
}

// MARK: - Client

enum ADBClient {
    /// Connects, authenticates, runs one shell command and returns its output.
    static func shell(host: String, port: UInt16, command: String,
                      onNeedsApproval: @escaping @Sendable () -> Void = {}) async throws -> String {
        let key = try ADBKey.loadOrCreate()
        let sock = ADBSocket(host: host, port: port)
        defer { sock.close() }

        try await sock.open(timeout: 5)
        try await sock.write(ADBMessage(command: ADBMessage.CNXN, arg0: 0x0100_0001, arg1: 256 * 1024,
                                        payload: Data("host::\0".utf8)))

        var triedSignature = false
        var sentPublicKey = false
        handshake: while true {
            let msg = try await sock.read(timeout: sentPublicKey ? 60 : 8)
            switch msg.command {
            case ADBMessage.CNXN:
                break handshake
            case ADBMessage.STLS:
                throw ADBError.tlsRequired
            case ADBMessage.AUTH where msg.arg0 == 1: // token
                if !triedSignature {
                    triedSignature = true
                    let sig = try key.sign(msg.payload)
                    try await sock.write(ADBMessage(command: ADBMessage.AUTH, arg0: 2, arg1: 0, payload: sig))
                } else if !sentPublicKey {
                    sentPublicKey = true
                    try await sock.write(ADBMessage(command: ADBMessage.AUTH, arg0: 3, arg1: 0,
                                                    payload: try key.adbPublicKey()))
                    onNeedsApproval()
                } else {
                    throw ADBError.notAuthorized
                }
            default:
                continue
            }
        }

        let localId: UInt32 = 1
        try await sock.write(ADBMessage(command: ADBMessage.OPEN, arg0: localId, arg1: 0,
                                        payload: Data("shell:\(command)\0".utf8)))
        var output = Data()
        while true {
            let msg = try await sock.read(timeout: 15)
            switch msg.command {
            case ADBMessage.WRTE:
                output.append(msg.payload)
                try await sock.write(ADBMessage(command: ADBMessage.OKAY, arg0: localId, arg1: msg.arg0))
            case ADBMessage.CLSE:
                try? await sock.write(ADBMessage(command: ADBMessage.CLSE, arg0: localId, arg1: msg.arg0))
                return String(decoding: output, as: UTF8.self)
            default:
                continue
            }
        }
    }
}

// MARK: - RSA key (stored in the keychain, formatted the way adbd expects)

final class ADBKey {
    let privateKey: SecKey
    private static let tag = Data("com.stremioremote.adbkey".utf8)

    private init(privateKey: SecKey) { self.privateKey = privateKey }

    static func loadOrCreate() throws -> ADBKey {
        let query: [String: Any] = [
            kSecClass as String: kSecClassKey,
            kSecAttrApplicationTag as String: tag,
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: kSecAttrKeyClassPrivate,
            kSecReturnRef as String: true,
        ]
        var item: CFTypeRef?
        if SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let item {
            return ADBKey(privateKey: item as! SecKey)
        }
        let attrs: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeySizeInBits as String: 2048,
            kSecPrivateKeyAttrs as String: [
                kSecAttrIsPermanent as String: true,
                kSecAttrApplicationTag as String: tag,
            ],
        ]
        var error: Unmanaged<CFError>?
        guard let key = SecKeyCreateRandomKey(attrs as CFDictionary, &error) else {
            throw ADBError.keyError(error?.takeRetainedValue().localizedDescription ?? "generate failed")
        }
        return ADBKey(privateKey: key)
    }

    /// adbd sends a 20-byte token and verifies it as if it were a SHA-1 digest.
    func sign(_ token: Data) throws -> Data {
        var error: Unmanaged<CFError>?
        guard let sig = SecKeyCreateSignature(privateKey, .rsaSignatureDigestPKCS1v15SHA1,
                                              token as CFData, &error) as Data? else {
            throw ADBError.keyError(error?.takeRetainedValue().localizedDescription ?? "sign failed")
        }
        return sig
    }

    /// Android's custom RSAPublicKey struct, base64-encoded, plus a name.
    func adbPublicKey() throws -> Data {
        guard let pub = SecKeyCopyPublicKey(privateKey) else { throw ADBError.keyError("no public key") }
        var error: Unmanaged<CFError>?
        guard let der = SecKeyCopyExternalRepresentation(pub, &error) as Data? else {
            throw ADBError.keyError(error?.takeRetainedValue().localizedDescription ?? "export failed")
        }
        let modulus = try Self.modulus(fromPKCS1: [UInt8](der))

        let words = 64
        var n = [UInt32](repeating: 0, count: words)
        for w in 0..<words {
            let b = 256 - 4 * (w + 1)
            n[w] = UInt32(modulus[b]) << 24 | UInt32(modulus[b + 1]) << 16
                 | UInt32(modulus[b + 2]) << 8 | UInt32(modulus[b + 3])
        }

        // n0inv = -1 / n[0] mod 2^32
        var x = n[0]
        for _ in 0..<5 { x = x &* (2 &- n[0] &* x) }
        let n0inv = 0 &- x

        // rr = (2^2048)^2 mod n, computed by repeated doubling
        var r = [UInt32](repeating: 0, count: words)
        r[0] = 1
        for _ in 0..<4096 {
            var carry: UInt32 = 0
            for k in 0..<words {
                let v = r[k]
                r[k] = (v << 1) | carry
                carry = v >> 31
            }
            if carry == 1 || !Self.less(r, n) { Self.subtract(&r, n) }
        }

        var blob = Data()
        blob.appendLE(UInt32(words))
        blob.appendLE(n0inv)
        n.forEach { blob.appendLE($0) }
        r.forEach { blob.appendLE($0) }
        blob.appendLE(65537)

        return Data((blob.base64EncodedString() + " stremio-remote@iphone\0").utf8)
    }

    private static func less(_ a: [UInt32], _ b: [UInt32]) -> Bool {
        for k in stride(from: a.count - 1, through: 0, by: -1) where a[k] != b[k] {
            return a[k] < b[k]
        }
        return false
    }

    private static func subtract(_ a: inout [UInt32], _ b: [UInt32]) {
        var borrow: UInt64 = 0
        for k in 0..<a.count {
            let d = UInt64(a[k]) &- UInt64(b[k]) &- borrow
            a[k] = UInt32(truncatingIfNeeded: d)
            borrow = (d >> 63) & 1
        }
    }

    /// Pulls the modulus out of a PKCS#1 RSAPublicKey: SEQUENCE { INTEGER n, INTEGER e }.
    private static func modulus(fromPKCS1 der: [UInt8]) throws -> [UInt8] {
        var i = 0
        func readLength() -> Int {
            let first = der[i]; i += 1
            if first < 0x80 { return Int(first) }
            var len = 0
            for _ in 0..<Int(first & 0x7f) { len = (len << 8) | Int(der[i]); i += 1 }
            return len
        }
        guard der.count > 10, der[i] == 0x30 else { throw ADBError.keyError("bad key format") }
        i += 1; _ = readLength()
        guard der[i] == 0x02 else { throw ADBError.keyError("bad key format") }
        i += 1
        let len = readLength()
        guard i + len <= der.count else { throw ADBError.keyError("bad key length") }
        var mod = Array(der[i..<(i + len)])
        while mod.first == 0 { mod.removeFirst() }
        guard mod.count == 256 else { throw ADBError.keyError("unexpected key size") }
        return mod
    }
}
