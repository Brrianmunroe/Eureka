//
//  AnthropicSynthesisProvider.swift
//  Eureka
//
//  Sends synthesis requests through the backend proxy (Cloudflare Worker).
//  The proxy attaches the Anthropic API key server-side so it never lives on-device.
//

import Foundation

enum AnthropicSynthesisError: Error {
    case missingProxyURL
    case invalidResponse
    case unacceptableStatusCode(Int, bodySnippet: String?)
    case networkError(underlying: Error)
}

struct AnthropicSynthesisProvider: SynthesisProviding {
    private let proxyURL: URL
    private let model: String
    private let urlSession: URLSession

    init(
        proxyBaseURL: String = ApiConfig.proxyBaseURL,
        model: String = ApiConfig.anthropicModel,
        urlSession: URLSession = .shared
    ) throws {
        guard let url = URL(string: proxyBaseURL), !proxyBaseURL.contains("YOUR_SUBDOMAIN") else {
            throw AnthropicSynthesisError.missingProxyURL
        }
        self.proxyURL = url
        self.model = model
        self.urlSession = urlSession
    }

    func synthesize(transcript: String) async throws -> SynthesisResult {
        let systemPrompt = """
        You help people turn rambling voice notes into clear, actionable ideas. Given a raw transcript from someone dictating an idea, produce a structured output.

        Output valid JSON only, no markdown or extra text, with this exact structure:
        {
          "title": "Short catchy title (3-8 words)",
          "summaryBullets": ["Bullet 1", "Bullet 2", "Bullet 3"],
          "gamePlanSteps": ["Step 1", "Step 2", "Step 3", "Step 4", "Step 5"],
          "recommendedNextMove": "One specific action they can do right now",
          "nextMoveReason": "Brief reason why this is the best first step"
        }

        Rules:
        - title: distill the core idea
        - summaryBullets: 3-5 bullets capturing the essence, no filler
        - gamePlanSteps: 4-6 concrete steps to go from idea to action, specific to THIS idea
        - recommendedNextMove: one thing they can do in the next 24-48 hours
        - nextMoveReason: 1-2 sentences
        """

        let userPrompt = "Transcript:\n\n\(transcript)"

        var request = URLRequest(url: proxyURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(ApiConfig.proxyAppToken, forHTTPHeaderField: "x-eureka-token")
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        request.httpBody = try encoder.encode(AnthropicRequest(
            model: model,
            maxTokens: 1024,
            system: systemPrompt,
            messages: [.init(role: "user", content: userPrompt)]
        ))

        let data: Data
        do {
            let (responseData, response) = try await urlSession.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw AnthropicSynthesisError.invalidResponse
            }
            guard (200...299).contains(http.statusCode) else {
                let snippet = Self.bodySnippet(from: responseData, maxLen: 280)
                throw AnthropicSynthesisError.unacceptableStatusCode(http.statusCode, bodySnippet: snippet)
            }
            data = responseData
        } catch let error as AnthropicSynthesisError {
            throw error
        } catch {
            throw AnthropicSynthesisError.networkError(underlying: error)
        }

        let apiResponse: AnthropicResponse
        do {
            apiResponse = try JSONDecoder().decode(AnthropicResponse.self, from: data)
        } catch {
            throw AnthropicSynthesisError.invalidResponse
        }
        guard let text = apiResponse.content.first(where: { $0.type == "text" })?.text else {
            throw AnthropicSynthesisError.invalidResponse
        }

        return try parseSynthesisResult(from: text, transcript: transcript)
    }

    private func parseSynthesisResult(from jsonText: String, transcript: String) throws -> SynthesisResult {
        var cleaned = jsonText.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```json") { cleaned = String(cleaned.dropFirst(7)) }
        else if cleaned.hasPrefix("```") { cleaned = String(cleaned.dropFirst(3)) }
        if cleaned.hasSuffix("```") { cleaned = String(cleaned.dropLast(3)) }
        cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)

        let decoded = try JSONDecoder().decode(AnthropicSynthesisJSON.self, from: Data(cleaned.utf8))
        return SynthesisResult(
            title: decoded.title,
            summaryBullets: decoded.summaryBullets,
            gamePlanSteps: decoded.gamePlanSteps,
            recommendedNextMove: decoded.recommendedNextMove,
            nextMoveReason: decoded.nextMoveReason,
            transcript: transcript
        )
    }

    private static func bodySnippet(from data: Data, maxLen: Int) -> String? {
        guard let s = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !s.isEmpty
        else { return nil }
        if s.count <= maxLen { return s }
        return String(s.prefix(maxLen)) + "…"
    }
}

// MARK: - API request/response types

private struct AnthropicRequest: Encodable {
    let model: String
    let maxTokens: Int
    let system: String
    let messages: [Message]

    struct Message: Encodable {
        let role: String
        let content: String
    }
}

private struct AnthropicResponse: Decodable {
    let content: [ContentBlock]
    struct ContentBlock: Decodable {
        let type: String
        let text: String?
    }
}

private struct AnthropicSynthesisJSON: Decodable {
    let title: String
    let summaryBullets: [String]
    let gamePlanSteps: [String]
    let recommendedNextMove: String
    let nextMoveReason: String
}
