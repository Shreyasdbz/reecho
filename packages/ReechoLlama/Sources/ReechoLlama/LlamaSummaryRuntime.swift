import Foundation
import ReechoCore

#if arch(arm64)
    import llama
#endif

public struct LlamaSummaryRuntime: LocalSummaryRuntime {
    public init() {}

    public static var isSupported: Bool {
        #if arch(arm64)
            true
        #else
            false
        #endif
    }

    public func summarize(model: URL, request: SummaryRequest) async throws -> String {
        #if arch(arm64)
            try Task.checkCancellation()
            return try Self.generate(model: model, request: request)
        #else
            throw SummaryError.unavailable
        #endif
    }

    #if arch(arm64)
        private enum InferenceError: Error {
            case model, context, prompt, sampler, decode
        }

        private static let backendInitialized: Void = llama_backend_init()
        private static let contextSize: UInt32 = 4096
        private static let maxOutputTokens = 192
        private static func generate(model url: URL, request: SummaryRequest) throws -> String {
            _ = backendInitialized
            var modelParams = llama_model_default_params()
            modelParams.n_gpu_layers = 99
            guard let model = llama_model_load_from_file(url.path, modelParams) else { throw InferenceError.model }
            defer { llama_model_free(model) }
            guard let vocab = llama_model_get_vocab(model) else { throw InferenceError.model }

            var contextParams = llama_context_default_params()
            contextParams.n_ctx = contextSize
            contextParams.n_batch = contextSize
            guard let context = llama_init_from_model(model, contextParams) else { throw InferenceError.context }
            defer { llama_free(context) }
            try Task.checkCancellation()

            let input = prompt(request)
            let inputCapacity = Int(contextSize) - maxOutputTokens
            var tokens = [llama_token](repeating: 0, count: inputCapacity)
            let count = input.withCString { text in
                llama_tokenize(vocab, text, Int32(input.utf8.count), &tokens, Int32(inputCapacity), false, true)
            }
            guard count > 0 else { throw InferenceError.prompt }
            guard let sampler = llama_sampler_chain_init(llama_sampler_chain_default_params()) else {
                throw InferenceError.sampler
            }
            defer { llama_sampler_free(sampler) }
            llama_sampler_chain_add(sampler, llama_sampler_init_greedy())
            try tokens.withUnsafeMutableBufferPointer {
                guard llama_decode(context, llama_batch_get_one($0.baseAddress, count)) == 0 else {
                    throw InferenceError.decode
                }
            }
            var output = Data()
            var piece = [CChar](repeating: 0, count: 256)
            for _ in 0..<maxOutputTokens {
                try Task.checkCancellation()
                var token = llama_sampler_sample(sampler, context, -1)
                if llama_vocab_is_eog(vocab, token) { return String(decoding: output, as: UTF8.self) }
                let length = llama_token_to_piece(vocab, token, &piece, Int32(piece.count), 0, false)
                guard length >= 0 else { return "" }
                output.append(contentsOf: piece.prefix(Int(length)).map { UInt8(bitPattern: $0) })
                guard llama_decode(context, llama_batch_get_one(&token, 1)) == 0 else {
                    throw InferenceError.decode
                }
            }
            return ""
        }

        private static func prompt(_ request: SummaryRequest) -> String {
            let text = request.text.replacingOccurrences(of: "<", with: "\\u003c")
            return """
                <|im_start|>system
                \(request.instructions)<|im_end|>
                <|im_start|>user
                \(text)<|im_end|>
                <|im_start|>assistant

                """
        }
    #endif
}
