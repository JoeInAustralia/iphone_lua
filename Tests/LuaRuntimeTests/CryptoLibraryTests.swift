import XCTest
import LuaRuntime

final class CryptoLibraryTests: XCTestCase {
    private var lua: LuaInterpreter!

    override func setUpWithError() throws {
        lua = try LuaInterpreter()
    }

    private func run(_ code: String) throws -> [LuaValue] {
        try lua.execute(code)
    }

    func testKnownDigests() throws {
        XCTAssertEqual(try run("""
            return crypto.md5(''), crypto.md5('abc'), crypto.sha1('abc'), crypto.sha256(''),
                   crypto.sha256('abc'), crypto.sha512('abc')
            """), [
                "d41d8cd98f00b204e9800998ecf8427e",
                "900150983cd24fb0d6963f7d28e17f72",
                "a9993e364706816aba3e25717850c26c9cd0d89d",
                "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
                "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
                "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f",
            ])
    }

    /// Lengths around the padding boundaries of 64- and 128-byte blocks.
    func testDigestsAtBlockBoundaries() throws {
        let expected: [(Int, String, String, String, String)] = [
            (55, "ef1772b6dff9a122358552954ad0df65", "c1c8bbdc22796e28c0e15163d20899b65621d65a", "9f4390f8d30c2dd9", "b0220c772cbf6c18"),
            (56, "3b0c8ac703f828b04c6c197006d17218", "c2db330f6083854c99d4b5bfb6e8f29f201be699", "b35439a4ac6f0948", "962b64aae357d2a4"),
            (63, "b06521f39153d618550606be297466d5", "03f09f5b158a7a8cdad920bddc29b81c18a551f5", "7d3e74a05d7db15b", "c1b0f5c6d3b03dfe"),
            (64, "014842d480b571495a4a0363793f7367", "0098ba824b5c16427bd7a1122a5a442a25ec644d", "ffe054fe7ae0cb6d", "01d35c10c6c38c2d"),
            (111, "089f243d1e831c5879aa375ee364a06e", "ac877859d427d9192054eea8feb3b8a403ef83a5", "6374f73208854473", "fa9121c7b32b9e01"),
            (112, "9146ef3527c7cfcc66dc615c3986e391", "689993727ba37386bb032495e9dbdfb4dd1ba744", "f54353008a255326", "c01d080efd492776"),
            (127, "020406e1d05cdc2aa287641f7ae2cc39", "89d95fa32ed44a7c610b7ee38517ddf57e0bb975", "c57e9278af78fa3c", "828613968b501dc0"),
            (128, "e510683b3f5ffe4093d021808bc6ff70", "ad5b3fdbcb526778c2839d2f151ea753995e26a0", "6836cf13bac400e9", "b73d1929aa615934"),
            (1000, "cabe45dcc9ae5b66ba86600cca6b8ba8", "291e9a6c66994949b57ba5e650361e98fc36b1ba", "41edece42d63e8d9", "67ba5535a46e3f86"),
        ]
        for (n, md5, sha1, sha256, sha512) in expected {
            XCTAssertEqual(try run("""
                local s = string.rep('a', \(n))
                return crypto.md5(s), crypto.sha1(s), crypto.sha256(s):sub(1, 16), crypto.sha512(s):sub(1, 16)
                """), [.string(md5), .string(sha1), .string(sha256), .string(sha512)], "length \(n)")
        }
    }

    func testBinaryDigests() throws {
        XCTAssertEqual(try run("return #crypto.sha256({'x', binary = true}), crypto.hex_encode(crypto.md5({'abc', binary = true}))"),
                       [32, "900150983cd24fb0d6963f7d28e17f72"])
    }

    /// RFC 2202 and RFC 4231 test case 2, and a key longer than a block.
    func testHMAC() throws {
        XCTAssertEqual(try run("""
            local key, data = 'Jefe', 'what do ya want for nothing?'
            return crypto.hmac({algorithm = 'md5', key = key, data}), crypto.hmac({algorithm = 'sha1', key = key, data}),
                   crypto.hmac({algorithm = 'sha256', key = key, data}), crypto.hmac({algorithm = 'sha512', key = key, data}),
                   crypto.hmac({algorithm = 'sha256', key = string.rep('k', 200), 'data'})
            """), [
                "750c783e6ab0b503eaa86e310a5db738",
                "effcdf6ae5eb2fa2d27416d5f184df9c259a7c79",
                "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843",
                "164b7a7bfcf819e2e395fbe73b56e0a387bd64222e831fd610270cd7ea2505549758bf75c05a994a6d034f65f8f0e6fdcaeab1a34d4a6b4b636e070a38bce737",
                "0163658d479ec73f2b801df07141db1426aaae2c6b5e8e6d9e6789f92f5e2b4f",
            ])
        XCTAssertThrowsError(try run("crypto.hmac({algorithm = 'sha3', key = 'k', 'd'})")) { error in
            XCTAssertTrue((error as? LuaError)?.message.contains("unknown algorithm 'sha3'") == true)
        }
    }

    func testCRC32() throws {
        XCTAssertEqual(try run("return crypto.crc32('123456789'), crypto.crc32('')"), [3_421_780_262, 0])
    }

    func testBase64() throws {
        XCTAssertEqual(try run("""
            return crypto.base64_encode(''), crypto.base64_encode('f'), crypto.base64_encode('fo'),
                   crypto.base64_encode('foo'), crypto.base64_encode('foob'), crypto.base64_encode('\\251\\255'),
                   crypto.base64_encode({'\\251\\255', urlsafe = true})
            """), ["", "Zg==", "Zm8=", "Zm9v", "Zm9vYg==", "+/8=", "-_8"])
        XCTAssertEqual(try run("""
            return crypto.base64_decode('Zm9vYg=='), crypto.base64_decode('Zm9vYg'),
                   crypto.base64_decode('Zm9v\\nYmFy'), crypto.base64_decode('-_8') == '\\251\\255'
            """), ["foob", "foob", "foobar", true])
        XCTAssertEqual(try run("return crypto.base64_decode('Zm9v!')"), [nil, "invalid Base64 at position 5", "invalid_data"])
        XCTAssertEqual(try run("return crypto.base64_decode('Z')"), [nil, "invalid Base64 length", "invalid_data"])
        XCTAssertEqual(try run("local s = crypto.random_bytes(1000) return crypto.base64_decode(crypto.base64_encode(s)) == s"), [true])
    }

    func testHex() throws {
        XCTAssertEqual(try run("""
            return crypto.hex_encode('\\0\\255A'), crypto.hex_decode('00ff41') == '\\0\\255A',
                   crypto.hex_decode('DE:AD be ef') == '\\222\\173\\190\\239'
            """), ["00ff41", true, true])
        XCTAssertEqual(try run("return crypto.hex_decode('abc')"), [nil, "odd number of hexadecimal digits", "invalid_data"])
        XCTAssertEqual(try run("return crypto.hex_decode('zz')"), [nil, "invalid hexadecimal digit at position 1", "invalid_data"])
    }

    func testRandomBytesAndUUID() throws {
        XCTAssertEqual(try run("return #crypto.random_bytes(0), #crypto.random_bytes(33)"), [0, 33])
        XCTAssertEqual(try run("return crypto.random_bytes(16) ~= crypto.random_bytes(16)"), [true])
        let values = try run("return crypto.uuid(), crypto.uuid()")
        XCTAssertNotEqual(values[0], values[1])
        let uuid = values[0].description
        XCTAssertNotNil(uuid.range(of: "^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$",
                                   options: .regularExpression), uuid)
        XCTAssertThrowsError(try run("crypto.random_bytes(-1)"))
    }
}
