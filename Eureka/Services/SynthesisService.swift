//
//  SynthesisService.swift
//  Eureka
//

import Foundation

enum SynthesisError: Error {
    case failed
    case missingProxyURL
    case providerError(underlying: Error)
}

extension SynthesisService {
    static func userFacingMessage(for error: Error) -> String {
        switch error {
        case SynthesisError.missingProxyURL:
            return "Something went wrong on our end. Please try again."
        case SynthesisError.failed:
            return "We couldn't synthesize this right now. Check your connection and try again."
        case SynthesisError.providerError(let underlying):
            return userFacingMessage(for: underlying)
        default:
            break
        }
        if let anthropic = error as? AnthropicSynthesisError {
            switch anthropic {
            case .missingProxyURL:
                return "Something went wrong on our end. Please try again."
            case .invalidResponse:
                return "We couldn't generate a summary. Your recording is saved. Tap Retry to try again."
            case .unacceptableStatusCode(let code, _):
                switch code {
                case 401, 403:
                    return "We're having trouble connecting to our service. Please try again in a moment."
                case 404:
                    return "Our service is temporarily unavailable. Please try again."
                case 429:
                    return "We're a little busy right now. Wait a moment and tap Retry."
                case 500, 502, 529:
                    return "Our service is temporarily unavailable. Tap Retry in a moment."
                default:
                    return "Something went wrong. Please try again."
                }
            case .networkError(let underlying):
                return userFacingMessageForNetwork(underlying)
            }
        }
        if let urlError = error as? URLError {
            return userFacingMessageForURLError(urlError)
        }
        if error is DecodingError {
            return "We couldn't read the response. Tap Retry — or your transcript is still saved if you use Save raw notes."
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
        } catch AnthropicSynthesisError.missingProxyURL {
            throw SynthesisError.missingProxyURL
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
