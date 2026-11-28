// CorpusManifest.swift
// The versioned description of the eval corpus (testing/corpus/manifest.json):
// where each audio file comes from, its licence and checksum, and the
// recordings built from those files with their reference transcripts and tags.
// The audio itself is fetched by scripts/fetch-corpus.py and never committed.

import Foundation

/// The eval corpus: sources, the files fetched from them, and the recordings scored.
public struct CorpusManifest: Codable, Sendable, Equatable {
    /// Where audio comes from and under which licence it may be used.
    public struct Source: Codable, Sendable, Equatable {
        public let id: String
        public let name: String
        public let homepage: String
        public let licence: String
        public let licenceURL: String
        public let attribution: String
    }

    /// One downloaded file. `url` (optionally with `byteRange`) or `archive` and `member` say where it is.
    public struct File: Codable, Sendable, Equatable {
        public let id: String
        public let source: String
        /// File extension of the audio container, for example `flac`.
        public let format: String
        public let bytes: Int
        public let sha256: String
        public var url: String?
        /// Offset and length of the file inside `url`.
        public var byteRange: [Int]?
        /// A `tar.gz` archive that holds the file as `member`.
        public var archive: String?
        public var member: String?

        /// Name of the file in the audio directory.
        public var fileName: String { "\(id).\(format)" }
    }

    /// How the samples of a recording are obtained from the fetched files.
    public struct Audio: Codable, Sendable, Equatable {
        /// What `Audio` describes.
        public enum Kind: String, Codable, Sendable {
            /// A fetched file, or the part of it from `start` lasting `duration`.
            case file
            /// `speech` with `noise` added at `snrDB`, the noise taken from `noiseOffset` seconds on.
            case mix
            /// `file` attenuated or amplified by `gainDB`.
            case gain
            /// `files` one after the other with `gap` seconds of silence between them.
            case concatenate
            /// `duration` seconds of digital silence.
            case silence
            /// `duration` seconds of white noise at `rmsDB`, from a fixed seed.
            case whiteNoise
        }

        public let kind: Kind
        public var file: String?
        public var start: Double?
        public var duration: Double?
        public var speech: String?
        public var noise: String?
        public var snrDB: Double?
        public var noiseOffset: Double?
        public var gainDB: Double?
        public var files: [String]?
        public var gap: Double?
        public var rmsDB: Double?
        public var seed: UInt64?

        public init(kind: Kind) {
            self.kind = kind
        }

        /// Identifiers of every fetched file this audio is built from.
        public var fileIDs: [String] {
            [file, speech, noise].compactMap { $0 } + (files ?? [])
        }
    }

    /// One scored recording.
    public struct Recording: Codable, Sendable, Equatable {
        public let id: String
        public let audio: Audio
        /// Language spoken, as an identifier such as `en` or `fr`.
        public let language: String
        /// What was said; empty for a recording without speech.
        public let reference: String
        public let tags: [String]
        public var notes: String?

        public init(
            id: String, audio: Audio, language: String = "en", reference: String, tags: [String], notes: String? = nil
        ) {
            self.id = id
            self.audio = audio
            self.language = language
            self.reference = reference
            self.tags = tags
            self.notes = notes
        }
    }

    /// The tag of recordings that contain no speech and must produce no text.
    public static let noSpeechTag = "no-speech"

    /// Semantic version of the corpus. A change to any recording changes it.
    public let version: String
    public let description: String
    public let sources: [Source]
    public let files: [File]
    public let recordings: [Recording]

    public init(
        version: String, description: String = "", sources: [Source] = [], files: [File] = [],
        recordings: [Recording]
    ) {
        self.version = version
        self.description = description
        self.sources = sources
        self.files = files
        self.recordings = recordings
    }

    /// Reads a manifest from a JSON file.
    public static func load(contentsOf url: URL) throws -> CorpusManifest {
        try JSONDecoder().decode(CorpusManifest.self, from: Data(contentsOf: url))
    }

    /// Every tag in the corpus, in order of first use.
    public var tags: [String] {
        var seen = Set<String>()
        return recordings.flatMap(\.tags).filter { seen.insert($0).inserted }
    }

    /// What is wrong with the manifest, one sentence per problem; empty when it is sound.
    public func problems() -> [String] {
        var problems: [String] = []
        let sourceIDs = Set(sources.map(\.id))
        let fileIDs = Set(files.map(\.id))
        if files.count != fileIDs.count { problems.append("file ids are not unique") }
        if recordings.count != Set(recordings.map(\.id)).count { problems.append("recording ids are not unique") }
        for source in sources where source.licence.isEmpty || source.licenceURL.isEmpty || source.attribution.isEmpty {
            problems.append("source \(source.id) has no licence, licence URL or attribution")
        }
        for file in files {
            if !sourceIDs.contains(file.source) { problems.append("file \(file.id) names an unknown source") }
            if file.sha256.count != 64 || !file.sha256.allSatisfy(\.isHexDigit) {
                problems.append("file \(file.id) has no SHA-256")
            }
            if file.url == nil && (file.archive == nil || file.member == nil) {
                problems.append("file \(file.id) has no location")
            }
        }
        for recording in recordings {
            if recording.tags.isEmpty { problems.append("recording \(recording.id) has no tags") }
            if recording.tags.contains(Self.noSpeechTag) != recording.reference.isEmpty {
                problems.append("recording \(recording.id): the no-speech tag and an empty reference go together")
            }
            for id in recording.audio.fileIDs where !fileIDs.contains(id) {
                problems.append("recording \(recording.id) names an unknown file \(id)")
            }
        }
        return problems
    }
}
