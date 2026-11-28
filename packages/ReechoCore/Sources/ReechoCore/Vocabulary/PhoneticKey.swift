// PhoneticKey.swift
// A rough sound key for a word written in Latin letters, used to decide that
// two spellings would be pronounced alike ("Versal" and "Vercel", "SQ Light"
// and "SQLite"). It is tuned for how a speech engine misspells English-sounding
// words, not a general phonetic algorithm: it only has to agree with itself.

/// Sound keys for comparing spellings.
public enum PhoneticKey {
    private static let vowels: Set<Character> = ["a", "e", "i", "o", "u", "y"]
    private static let softeners: Set<Character> = ["e", "i", "y"]

    /// The key of a word given as lowercase letters and digits without spaces.
    ///
    /// Consonant spellings that sound alike share a letter (`ph` and `f`, `c`, `k` and `q`, `s` and
    /// `z`), silent `gh` goes, vowels after the first sound go, an `r` that is not followed by a
    /// vowel goes (so "super" and "supa" agree), and doubled sounds collapse.
    public static func key(_ word: String) -> String {
        let letters = Array(word)
        var sounds: [Character] = []
        var index = 0
        func at(_ offset: Int) -> Character? {
            letters.indices.contains(index + offset) ? letters[index + offset] : nil
        }
        while index < letters.count {
            let letter = letters[index]
            var consumed = 1
            var sound: Character?
            switch letter {
            case "p" where at(1) == "h":
                sound = "f"
                consumed = 2
            case "g" where at(1) == "h":
                consumed = 2
            case "c" where at(1) == "k":
                sound = "k"
                consumed = 2
            case "s" where at(1) == "h", "c" where at(1) == "h":
                sound = "x"
                consumed = 2
            case "c":
                sound = at(1).map(softeners.contains) == true ? "s" : "k"
            case "q":
                sound = "k"
                if at(1) == "u" { consumed = 2 }
            case "x":
                sounds.append("k")
                sound = "s"
            case "z":
                sound = "s"
            case "w" where at(1) == "h":
                sound = "w"
                consumed = 2
            case "r":
                sound = at(1).map(vowels.contains) == true ? "r" : nil
            case "h":
                sound = index == 0 ? "h" : nil
            case _ where vowels.contains(letter):
                sound = index == 0 ? "a" : nil
            default:
                sound = letter
            }
            if let sound, sounds.last != sound { sounds.append(sound) }
            index += consumed
        }
        return String(sounds)
    }
}

/// Edit distance between two strings.
public enum EditDistance {
    /// The number of single-character insertions, deletions and substitutions that turn `first`
    /// into `second`.
    public static func levenshtein(_ first: String, _ second: String) -> Int {
        let a = Array(first)
        let b = Array(second)
        guard !a.isEmpty else { return b.count }
        guard !b.isEmpty else { return a.count }
        var previous = Array(0...b.count)
        var current = [Int](repeating: 0, count: b.count + 1)
        for i in 1...a.count {
            current[0] = i
            for j in 1...b.count {
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            swap(&previous, &current)
        }
        return previous[b.count]
    }

    /// 1 for equal strings, falling to 0 as the distance reaches the length of the longer one.
    public static func similarity(_ first: String, _ second: String) -> Double {
        let longest = max(first.count, second.count)
        return longest == 0 ? 1 : 1 - Double(levenshtein(first, second)) / Double(longest)
    }
}
