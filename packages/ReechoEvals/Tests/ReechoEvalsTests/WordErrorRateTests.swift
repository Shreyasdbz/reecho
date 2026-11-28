import Testing

@testable import ReechoEvals

@Suite struct WordErrorRateTests {
    @Test(arguments: [
        ("the cat sat", "the cat sat", 0.0),
        ("The cat sat.", "the cat, sat", 0.0),
        ("the cat sat", "the dog sat", 1.0 / 3),
        ("the cat sat", "the cat", 1.0 / 3),
        ("the cat sat", "the big cat sat", 1.0 / 3),
        ("the cat sat", "", 1.0),
        ("", "", 0.0),
        ("", "hello", 1.0),
        ("a b", "c d e f", 2.0),
    ])
    func scores(reference: String, hypothesis: String, expected: Double) {
        #expect(abs(WordErrorRate.score(reference: reference, hypothesis: hypothesis) - expected) < 1e-9)
    }

    @Test func normalizeKeepsApostrophes() {
        #expect(WordErrorRate.normalize("Don't STOP — now!") == ["don't", "stop", "now"])
    }
}

@Suite struct WordErrorRateNormalizationTests {
    @Test func hyphensAndDashesSeparateWords() {
        #expect(WordErrorRate.normalize("far-field \u{2014} twenty\u{2013}one") == ["far", "field", "twenty", "one"])
    }

    @Test func typographicApostrophesMatchPlainOnes() {
        #expect(WordErrorRate.score(reference: "l\u{2019}eau", hypothesis: "l'eau") == 0)
    }
}
