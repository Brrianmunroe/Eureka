//
//  SynthesisService.swift
//  Eureka
//

import Foundation

enum SynthesisError: Error {
    case failed
    case missingApiKey
    case providerError(underlying: Error)
}

extension SynthesisService {
    /// Returns USER_FLOW–aligned message for synthesis failures.
    static func userFacingMessage(for error: Error) -> String {
        switch error {
        case SynthesisError.missingApiKey:
            return "Add your API key in Xcode: Edit Scheme → Run → Environment Variables → ANTHROPIC_API_KEY"
        case SynthesisError.failed:
            return "We couldn't synthesize this right now. Check your connection and try again."
        case SynthesisError.providerError(let underlying):
            return userFacingMessage(for: underlying)
        default:
            break
        }
        if let anthropic = error as? AnthropicSynthesisError {
            switch anthropic {
            case .missingApiKey:
                return "Add your API key in Xcode: Edit Scheme → Run → Environment Variables → ANTHROPIC_API_KEY"
            case .invalidResponse:
                return "We couldn't generate a summary. Your recording is saved. Tap Retry to try again."
            case .unacceptableStatusCode(let code, let snippet):
                switch code {
                case 401:
                    return "Anthropic rejected your API key (401). Update ANTHROPIC_API_KEY in Edit Scheme → Run → Environment Variables."
                case 403:
                    return "Access was denied (403). Check that your API key is allowed to use this model and try again."
                case 404:
                    return "Model or endpoint not found (404). Check ANTHROPIC_MODEL in your scheme, or remove it to use the default model."
                case 429:
                    return "Too many requests (429). Wait a moment and tap Retry."
                case 500, 529:
                    return "The AI service is temporarily unavailable. Tap Retry in a moment."
                default:
                    if let snippet, !snippet.isEmpty {
                        return "The AI service returned an error (\(code)). \(snippet)"
                    }
                    return "The AI service returned an error (\(code)). Tap Retry or check your API key and model name."
                }
            case .networkError(let underlying):
                return userFacingMessageForNetwork(underlying)
            }
        }
        if let urlError = error as? URLError {
            return userFacingMessageForURLError(urlError)
        }
        if error is DecodingError {
            return "We couldn't read the AI response format. Tap Retry—or your transcript is still saved if you use Save raw notes."
        }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            switch nsError.code {
            case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost:
                return "No internet connection. Don't worry, your recording is saved. Reconnect and tap Retry to generate your summary."
            case NSURLErrorTimedOut:
                return "This is taking longer than expected. Your recording is saved. Please try again."
            default:
                break
            }
        }
        return "We couldn't synthesize this right now. Check your connection and try again."
    }

    private static func userFacingMessageForNetwork(_ error: Error) -> String {
        if let urlError = error as? URLError {
            return userFacingMessageForURLError(urlError)
        }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            switch nsError.code {
            case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost:
                return "No internet connection. Don't worry, your recording is saved. Reconnect and tap Retry to generate your summary."
            case NSURLErrorTimedOut:
                return "This is taking longer than expected. Your recording is saved. Please try again."
            default:
                break
            }
        }
        return "We couldn't synthesize this right now. Check your connection and try again."
    }

    private static func userFacingMessageForURLError(_ urlError: URLError) -> String {
        switch urlError.code {
        case .notConnectedToInternet, .networkConnectionLost, .cannotConnectToHost:
            return "No internet connection. Don't worry, your recording is saved. Reconnect and tap Retry to generate your summary."
        case .timedOut:
            return "This is taking longer than expected. Your recording is saved. Please try again."
        default:
            return "We couldn't synthesize this right now. Check your connection and try again."
        }
    }
}

enum SynthesisService {
    /// Synthesize a transcript into a structured idea. Uses Anthropic by default.
    static func synthesize(
        transcript: String,
        simulateFailure: Bool = false
    ) async throws -> SynthesisResult {
        if simulateFailure {
            try await Task.sleep(nanoseconds: 400_000_000)
            throw SynthesisError.failed
        }

        let provider: AnthropicSynthesisProvider
        do {
            provider = try AnthropicSynthesisProvider()
        } catch AnthropicSynthesisError.missingApiKey {
            throw SynthesisError.missingApiKey
        } catch {
            throw SynthesisError.failed
        }

        do {
            return try await provider.synthesize(transcript: transcript)
        } catch {
            throw SynthesisError.providerError(underlying: error)
        }
    }
}
