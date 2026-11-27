// ModelManifest.swift
// What a model consists of: the files, where each is downloaded from, and the
// size and SHA-256 each must have before it is used.

import Foundation

/// One file of a model.
public struct ModelFile: Sendable, Equatable {
    /// Path relative to the model's directory, with `/` separators.
    public let path: String
    /// Where the file is downloaded from.
    public let url: URL
    /// Expected SHA-256 as lowercase hexadecimal.
    public let sha256: String
    /// Expected size in bytes.
    public let byteCount: Int64

    public init(path: String, url: URL, sha256: String, byteCount: Int64) {
        self.path = path
        self.url = url
        self.sha256 = sha256
        self.byteCount = byteCount
    }
}

/// The pinned contents of one model.
public struct ModelManifest: Sendable, Equatable {
    /// Name of the model's directory inside the model store. Change it when the files change.
    public let id: String
    public let files: [ModelFile]

    public init(id: String, files: [ModelFile]) {
        self.id = id
        self.files = files
    }

    /// Size of all files in bytes.
    public var totalByteCount: Int64 { files.reduce(0) { $0 + $1.byteCount } }
}
