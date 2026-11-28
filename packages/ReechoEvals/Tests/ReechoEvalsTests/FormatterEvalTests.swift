import Foundation
import ReechoCore
import Testing

@testable import ReechoEvals

@Suite struct FormatterEvalTests {
    private static let package = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    private static let casesURL = package.appendingPathComponent("Cases/formatter.json")
    private static let reportURL = package.appendingPathComponent("Reports/formatter.md")

    private func committedCases() throws -> [FormatterCase] {
        try FormatterEval.cases(from: Data(contentsOf: Self.casesURL))
    }

    @Test func committedReportMatchesTheCurrentFormatter() throws {
        let report = FormatterEval.run(cases: try committedCases())
        if ProcessInfo.processInfo.environment["REECHO_WRITE_REPORTS"] != nil {
            try report.markdown.write(to: Self.reportURL, atomically: true, encoding: .utf8)
        }
        let committed = try String(contentsOf: Self.reportURL, encoding: .utf8)
        #expect(committed == report.markdown, "Formatter results changed; regenerate the report and review the diff.")
    }

    @Test func everyScoredCaseIsFormattedAsExpected() throws {
        let report = FormatterEval.run(cases: try committedCases())
        #expect(report.results.count >= 60)
        #expect(report.failures.map(\.item.input) == [])
        #expect(Set(report.results.map(\.item.language)).count >= 5)
    }

    /// A known limit that starts passing has to move to a scored category, so it cannot regress unseen.
    @Test func knownLimitsAreStillLimits() throws {
        let limits = FormatterEval.run(cases: try committedCases()).results.filter(\.isKnownLimit)
        #expect(!limits.isEmpty)
        #expect(limits.filter(\.passed).map(\.item.input) == [])
    }

    @Test func scoringSeparatesFailuresFromKnownLimits() throws {
        let json = """
            [{"category": "fillers", "language": "en", "input": "um hi", "expected": "Hi."},
             {"category": "fillers", "language": "pt", "input": "a|b", "expected": "wrong"},
             {"category": "known limit", "language": "en", "input": "half past five", "expected": "5:30."}]
            """
        let report = FormatterEval.run(cases: try FormatterEval.cases(from: Data(json.utf8)))
        #expect(report.results.map(\.passed) == [true, false, false])
        #expect(report.failures.map(\.item.input) == ["a|b"])
        #expect(report.categories == ["fillers", "known limit"])
        #expect(report.markdown.contains("| Scored cases formatted as expected | 1 of 2 |"))
        #expect(report.markdown.contains("| fillers | pt | `a\\|b` | `wrong` | `A\\|b.` | FAIL |"))
        #expect(report.markdown.contains("| limit |"))
        #expect(throws: (any Error).self) { try FormatterEval.cases(from: Data("{}".utf8)) }
    }
}
