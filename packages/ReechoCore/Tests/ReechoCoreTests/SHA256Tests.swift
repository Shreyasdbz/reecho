// SHA256Tests.swift
// The plain Swift SHA-256 against published test vectors and against CryptoKit.

import Foundation
import Testing

@testable import ReechoCore

@Suite struct SHA256Tests {
    private func portable(_ data: Data, pieces: Int = 1) -> String {
        var digest = PortableSHA256()
        let size = max(1, data.count / pieces)
        var start = 0
        while start < data.count {
            let end = min(data.count, start + size)
            digest.update(data.subdata(in: start..<end))
            start = end
        }
        return digest.finalizeHex()
    }

    @Test func matchesPublishedVectors() {
        // FIPS 180-4 examples.
        #expect(portable(Data()) == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        #expect(portable(Data("abc".utf8)) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        let twoBlocks = "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"
        #expect(
            portable(Data(twoBlocks.utf8)) == "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1")
        let million = Data(repeating: UInt8(ascii: "a"), count: 1_000_000)
        #expect(portable(million) == "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0")
    }

    @Test func isIndependentOfHowTheInputIsSplit() {
        let data = Data((0..<1_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        let whole = portable(data)
        for pieces in [2, 3, 7, 64, 1_000] {
            #expect(portable(data, pieces: pieces) == whole)
        }
    }

    @Test func hashesFilesInChunks() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("reecho-sha-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: url) }
        let data = Data((0..<5_000).map { UInt8(truncatingIfNeeded: $0) })
        try data.write(to: url)
        let expected = portable(data)
        #expect(try FileDigest.hex(ofFileAt: url, using: PortableSHA256.self, chunkSize: 333) == expected)
        #expect(try FileDigest.sha256Hex(ofFileAt: url) == expected)
    }

    @Test func missingFileThrows() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("reecho-missing-\(UUID().uuidString)")
        #expect(throws: (any Error).self) { try FileDigest.sha256Hex(ofFileAt: url) }
    }
}
