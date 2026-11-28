// WordErrorRate.swift
// Word error rate: word-level edit distance between a reference and a
// hypothesis, divided by the number of reference words.

import Foundation

/// Word error rate of a hypothesis against a reference transcript.
public enum WordErrorRate {
    /// Lowercases, splits on whitespace, hyphens and dashes, and removes punctuation other than
    /// apostrophes. Typographic apostrophes count as plain ones. Nothing else is rewritten: digits
    /// and spelled-out numbers are different words.
    public static func normalize(_ text: String) -> [String] {
        text.lowercased()
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .split { $0.isWhitespace || "-\u{2010}\u{2011}\u{2012}\u{2013}\u{2014}".contains($0) }
            .map { $0.filter { $0.isLetter || $0.isNumber || $0 == "'" } }
            .filter { !$0.isEmpty }
    }

    /// Minimum number of word substitutions, insertions and deletions turning `reference` into `hypothesis`.
    public static func editDistance(reference: [String], hypothesis: [String]) -> Int {
        guard !reference.isEmpty else { return hypothesis.count }
        guard !hypothesis.isEmpty else { return reference.count }
        var previous = Array(0...hypothesis.count)
        for (i, word) in reference.enumerated() {
            var current = [i + 1]
            for (j, candidate) in hypothesis.enumerated() {
                let substitution = previous[j] + (word == candidate ? 0 : 1)
                current.append(min(substitution, previous[j + 1] + 1, current[j] + 1))
            }
            previous = current
        }
        return previous[hypothesis.count]
    }

    /// Errors divided by reference word count, after normalization.
    /// An empty reference scores 0 for an empty hypothesis and 1 otherwise.
    public static func score(reference: String, hypothesis: String) -> Double {
        let ref = normalize(reference)
        let hyp = normalize(hypothesis)
        guard !ref.isEmpty else { return hyp.isEmpty ? 0 : 1 }
        return Double(editDistance(reference: ref, hypothesis: hyp)) / Double(ref.count)
    }
}
