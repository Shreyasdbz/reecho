import Testing

@testable import ReechoCore

@Suite struct RuleFormatterTests {
    let formatter = RuleFormatter()

    @Test(arguments: [
        ("", ""),
        ("   \n ", ""),
        ("um", ""),
        ("hello world", "Hello world."),
        ("  hello   world  ", "Hello world."),
        ("um hello uh world", "Hello world."),
        ("Um, hello world", "Hello world."),
        ("hello world, um", "Hello world."),
        ("i agree um. next point", "I agree. Next point."),
        ("is it ready? yes", "Is it ready? Yes."),
        ("the umbrella is here", "The umbrella is here."),
        ("already done!", "Already done!"),
        ("version 2 is out", "Version 2 is out."),
        ("are you ready? um.", "Are you ready?"),
        ("open report.pdf now", "Open report.pdf now."),
        ("it costs 3.5 dollars", "It costs 3.5 dollars."),
        ("\"hello there\" she said", "\"Hello there\" she said."),
        ("he asked \"why?\" then left", "He asked \"why?\" then left."),
        ("/usr/bin is on the path", "/usr/bin is on the path."),
        ("the results (surprising, right?) are in", "The results (surprising, right?) are in."),
        ("done. (see the notes)", "Done. (See the notes)."),
        ("hello (world)", "Hello (world)."),
        ("she said \"stop!\"", "She said \"stop!\""),
    ])
    func formats(input: String, expected: String) {
        #expect(formatter.format(input) == expected)
    }

    @Test func optionsCanDisableRules() {
        let plain = RuleFormatter(
            options: RuleFormatterOptions(fillers: [], capitalizeSentences: false, ensureFinalPunctuation: false))
        #expect(plain.format("um hello  world") == "um hello world")
    }

    @Test func stageFormatsPayloadText() async throws {
        let output = try await RuleFormatterStage().process(PipelinePayload(text: "uh hi there"))
        #expect(output.text == "Hi there.")
    }
}
