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
        ("open report.pdf. then email it", "Open report.pdf. Then email it."),
        ("she has a Ph.D. in physics", "She has a Ph.D. in physics."),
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

    /// The two findings left open by the first formatter review.
    @Test(arguments: [
        ("is it 5 p.m. um?", "Is it 5 p.m.?"),
        ("see you at 5 p.m. um.", "See you at 5 p.m."),
        ("\"stop!\" \"go on.\"", "\"Stop!\" \"Go on.\""),
        ("he said \"wait.\" \"why?\" then left", "He said \"wait.\" \"Why?\" then left."),
        ("we met dr. smith at 5 p.m. today", "We met dr. smith at 5 p.m. today."),
        ("wait.. what", "Wait.. what."),
    ])
    func settlesReviewFindings(input: String, expected: String) {
        #expect(formatter.format(input) == expected)
    }

    /// Text the engine already punctuated and capitalized comes back unchanged.
    @Test(arguments: [
        "Hello, world. It's 5 p.m. now.",
        "Is the iPhone ready? Yes!",
        "We grew 20% and made $5 million.",
        "Meet me at 5:30 PM on the 21st.",
        "She said, \"Stop!\" \"Go on.\"",
        "NASA launched at 9 a.m. (local time).",
        "It costs €3.50; pay by 10/12.",
        "Wait... what?",
    ])
    func leavesEngineOutputAlone(text: String) {
        #expect(formatter.format(text) == text)
    }

    @Test(arguments: [
        ("i have twenty five apples", "I have 25 apples."),
        ("Twenty-five people came", "25 people came."),
        ("one hundred and five", "105."),
        ("fourteen hundred people attended", "1400 people attended."),
        ("nineteen hundred and five", "1905."),
        ("one thousand fourteen hundred", "One thousand fourteen hundred."),
        ("fourteen hundred zero", "Fourteen hundred zero."),
        ("two thousand twenty four", "2024."),
        ("fifty thousand people", "50,000 people."),
        ("one million two hundred thousand and six", "1,200,006."),
        ("three million users", "3 million users."),
        ("two point five million users", "2.5 million users."),
        ("pi is three point one four", "Pi is 3.14."),
        ("zero", "Zero."),
        ("the hundredth time", "The hundredth time."),
        ("two hundred and", "200 and."),
        ("i have one idea and two cats", "I have one idea and two cats."),
        ("nineteen ninety nine", "Nineteen ninety nine."),
        ("call one two three", "Call one two three."),
        ("one hundred zero", "One hundred zero."),
        ("thousand million", "Thousand million."),
        ("five thirty", "Five thirty."),
        ("a hundred times", "A hundred times."),
        ("two point five point", "2.5 point."),
        ("two point five six seventy", "Two point five six seventy."),
        ("ten, twenty, thirty", "10, 20, 30."),
        ("twenty. five", "20. Five."),
        ("(twenty)", "(20)."),
    ])
    func writesCardinals(input: String, expected: String) {
        #expect(formatter.format(input) == expected)
    }

    @Test(arguments: [
        ("the twenty first of may", "The 21st of May."),
        ("the twenty-second floor", "The 22nd floor."),
        ("record a twenty-second clip", "Record a twenty-second clip."),
        ("five dollars and fifty cent coins", "$5 and 50 cent coins."),
        ("five dollars and one cent", "$5.01."),
        ("twenty second delay", "Twenty second delay."),
        ("the tenth time", "The 10th time."),
        ("the twelfth and thirteenth", "The 12th and 13th."),
        ("the one hundredth run", "The 100th run."),
        ("the one hundred and first", "The 101st."),
        ("two hundred twentieth", "220th."),
        ("the thirty third", "The 33rd."),
        ("the first and second", "The first and second."),
        ("five third", "Five third."),
        ("twenty tenth", "Twenty tenth."),
    ])
    func writesOrdinals(input: String, expected: String) {
        let expected = expected.replacingOccurrences(of: "May", with: "may")
        #expect(formatter.format(input) == expected)
    }

    @Test(arguments: [
        ("twenty percent off", "20% off."),
        ("5 percent", "5%."),
        ("five per cent", "5%."),
        ("two point five percent", "2.5%."),
        ("it costs five dollars", "It costs $5."),
        ("twenty dollars and fifty cents", "$20.50."),
        ("five dollars and five cents", "$5.05."),
        ("5 dollars", "$5."),
        ("3.50 dollars", "$3.50."),
        ("it costs 3.5 dollars", "It costs 3.5 dollars."),
        ("three million dollars", "$3 million."),
        ("two point five million euros", "€2.5 million."),
        ("ten euros", "€10."),
        ("one dollar", "$1."),
        ("five dollars and change", "$5 and change."),
        ("five dollars and two hundred cents", "$5 and 200 cents."),
        ("nineteen ninety nine dollars", "Nineteen ninety nine dollars."),
    ])
    func writesPercentagesAndCurrency(input: String, expected: String) {
        #expect(formatter.format(input) == expected)
    }

    @Test(arguments: [
        ("meet at five thirty pm", "Meet at 5:30 PM."),
        ("meet at five p m", "Meet at 5 PM."),
        ("at five oh five am", "At 5:05 AM."),
        ("text five oh five pm", "Text 5:05 PM."),
        ("at ten fifteen a m", "At 10:15 AM."),
        ("at seven forty five pm", "At 7:45 PM."),
        ("at 5 pm", "At 5 PM."),
        ("at 5:30 pm", "At 5:30 PM."),
        ("at five p.m. sharp", "At 5 p.m. sharp."),
        ("at five thirty a.m.", "At 5:30 a.m."),
        ("five o'clock", "5 o'clock."),
        ("5 o'clock", "5 o'clock."),
        ("thirteen pm", "13 pm."),
        ("at 5:3 pm", "At 5:3 pm."),
        ("at 1:2:3 pm", "At 1:2:3 pm."),
        ("five sixty pm", "Five sixty pm."),
        ("five p x", "Five p x."),
    ])
    func writesTimes(input: String, expected: String) {
        #expect(formatter.format(input) == expected)
    }

    @Test(arguments: [
        ("it opened in nineteen ninety nine", "It opened in 1999."),
        ("since twenty oh five", "Since 2005."),
        ("during the year seventeen fifty five", "During the year 1755."),
        ("in twenty twenty minutes", "In twenty twenty minutes."),
        ("it costs nineteen ninety nine dollars", "It costs nineteen ninety nine dollars."),
        ("call five five five one two three four", "Call 555-1234."),
        ("dial two one two five five five oh one two three", "Dial (212) 555-0123."),
        ("call me at one two one two five five five oh one two three", "Call me at +1 (212) 555-0123."),
        ("my number is 212 five five five zero one two three", "My number is (212) 555-0123."),
        ("my order number is five five five one two three four", "My order number is 5551234."),
        ("my order number is zero one two", "My order number is 012."),
        ("my order number is one hundred", "My order number is 100."),
        ("my cell number is five five five one two three four", "My cell number is 555-1234."),
        ("text five five five one two three four", "Text 5551234."),
        ("text one two three four five six seven to the short code", "Text 1234567 to the short code."),
        ("text two one two five five five oh one two three", "Text 2125550123."),
        ("call 2125550123", "Call 2125550123."),
        ("call one two three four five six seven eight", "Call one two three four five six seven eight."),
        ("code one two three four five six seven", "Code one two three four five six seven."),
        ("one of them has a couple", "One of them has a couple."),
        ("she said \"twenty dollars\" and paid twenty dollars", "She said \"twenty dollars\" and paid $20."),
        ("he said ‘five pm’ and left at five pm", "He said ‘five pm’ and left at 5 PM."),
        ("save 'twenty percent' but say twenty percent", "Save '20%' but say 20%."),
        ("save '20 percent' but say 20 percent", "Save '20%' but say 20%."),
        ("save ‘20 percent’ but say 20 percent", "Save ‘20 percent’ but say 20%."),
        ("don't quote me on twenty percent", "Don't quote me on 20%."),
        ("the students' class grew by twenty percent", "The students' class grew by 20%."),
        ("back in the '90s we paid twenty dollars", "Back in the '90s we paid $20."),
        ("in the '90s twenty percent of students' fees were waived", "In the '90s 20% of students' fees were waived."),
        ("back in the ’90s we paid twenty dollars", "Back in the ’90s we paid $20."),
        ("'tis currently twenty percent off", "'Tis currently 20% off."),
        ("save 'twenty percent. the fee is five dollars", "Save '20%. The fee is $5."),
        ("he said “they wrote 'twenty percent'”", "He said “they wrote 'twenty percent'”."),
        (
            "he said 'twenty percent of the '90s' and paid five dollars",
            "He said '20% of the '90s' and paid $5."
        ),
        ("he said \"twenty dollars", "He said \"twenty dollars."),
        ("he said \"twenty dollars. the fee is five dollars", "He said \"twenty dollars. The fee is $5."),
        ("at 5:90 pm", "At 5:90 pm."),
    ])
    func usesContextAndProtectsQuotations(input: String, expected: String) {
        #expect(formatter.format(input) == expected)
    }

    @Test func numberPassDoesNotChangeDictionaryMatches() async throws {
        let store = InMemoryDictionaryStore([
            DictionaryEntry(term: "Project X", aliases: ["project twenty"], replacement: "Project XX!"),
            DictionaryEntry(term: "coupon", replacement: "twenty percent!"),
            DictionaryEntry(term: "Mix 30"),
        ])
        let stage = RuleFormatterStage(dictionary: store)
        #expect(try await stage.process(PipelinePayload(text: "start project twenty")).text == "Start project twenty.")
        #expect(
            try await stage.process(PipelinePayload(text: "they wrote twenty percent!")).text
                == "They wrote twenty percent!")
        #expect(try await stage.process(PipelinePayload(text: "play mix thirty")).text == "Play mix thirty.")
        let value = try await stage.process(
            PipelinePayload(text: "send coupon and call five five five one two three four"))
        #expect(value.text == "Send coupon and call 555-1234.")
    }

    /// "um" is a filler in English and a word in Portuguese.
    @Test func fillersDependOnTheLanguage() {
        #expect(formatter.format("um café, por favor", language: "pt-BR") == "Um café, por favor.")
        #expect(formatter.format("um coffee please", language: "en-GB") == "Coffee please.")
        #expect(formatter.format("ähm das ist gut", language: "de") == "Das ist gut.")
        #expect(formatter.format("euh bonjour", language: "fr_FR") == "Bonjour.")
        #expect(RuleFormatter(options: RuleFormatterOptions(language: nil)).format("um twenty i") == "Um twenty i.")
        #expect(FormatterLanguage.languagesWithRules == ["de", "en", "fr"])
        #expect(FormatterLanguage.primarySubtag(of: "") == nil)
    }

    /// Number rules and the pronoun rule are English: other languages keep their words.
    @Test func numberRulesAreEnglishOnly() {
        #expect(formatter.format("i twenty", language: "pt") == "I twenty.")
        #expect(RuleFormatter(options: RuleFormatterOptions(formatNumbers: false)).format("twenty") == "Twenty.")
    }

    @Test func optionsCanDisableRules() {
        let plain = RuleFormatter(
            options: RuleFormatterOptions(fillers: [], capitalizeSentences: false, ensureFinalPunctuation: false))
        #expect(plain.format("um hello  world") == "um hello world")
    }

    @Test func stageFormatsPayloadText() async throws {
        let output = try await RuleFormatterStage().process(PipelinePayload(text: "uh hi there"))
        #expect(output.text == "Hi there.")
        let portuguese = try await RuleFormatterStage().process(PipelinePayload(text: "um dia", language: "pt"))
        #expect(portuguese.text == "Um dia.")
    }

    @Test func fillerRemovalKeepsQuotesAndBracketsMatched() {
        let formatter = RuleFormatter()
        #expect(formatter.format("he said \"uh, wait\" then left") == "He said \"wait\" then left.")
        #expect(formatter.format("he said \"wait um\" then left") == "He said \"wait\" then left.")
        #expect(formatter.format("(um) we should go") == "We should go.")
        #expect(formatter.format("he said \"um\" twice") == "He said twice.")
        #expect(formatter.format("um\" hello") == "Hello.")
    }

    @Test func fillerAfterQuotedSentenceAddsNoSecondPeriod() {
        #expect(RuleFormatter().format("she said \"go home.\" um.") == "She said \"go home.\"")
    }
}
