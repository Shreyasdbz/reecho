// Connects Studio summarization to the on-device Apple Intelligence model.
import Foundation
import ReechoCore

#if canImport(FoundationModels)
    import FoundationModels
#endif

struct AppleSummaryProvider: SummaryProvider {
    let id = "apple.system-language-model"

    var availability: SummaryAvailability {
        #if canImport(FoundationModels)
            if #available(macOS 26, *) {
                switch SystemLanguageModel.default.availability {
                case .available: return .available
                case .unavailable(.deviceNotEligible): return .deviceNotEligible
                case .unavailable(.appleIntelligenceNotEnabled): return .appleIntelligenceNotEnabled
                case .unavailable(.modelNotReady): return .modelNotReady
                case .unavailable: return .unavailable
                @unknown default: return .unavailable
                }
            }
        #endif
        return .unavailable
    }

    func summarize(_ request: SummaryRequest) async throws -> String {
        #if canImport(FoundationModels)
            if #available(macOS 26, *) {
                guard availability == .available else { throw SummaryError.unavailable }
                let session = LanguageModelSession(instructions: request.instructions)
                var options = GenerationOptions()
                options.maximumResponseTokens = 256
                let response = try await session.respond(
                    to: request.text,
                    generating: Choices.self, options: options)
                return response.content.paragraph
            }
        #endif
        throw SummaryError.unavailable
    }

    #if canImport(FoundationModels)
        @available(macOS 26, *)
        @Generable
        fileprivate struct Choices {
            @Guide(description: "A grounded third-person paragraph of two to four sentences")
            var paragraph: String
        }
    #endif
}
