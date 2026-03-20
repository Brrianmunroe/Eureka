//
//  ApiConfig.swift
//  Eureka
//
//  API configuration. Reads from environment for development.
//  Add to your Xcode scheme: Edit Scheme → Run → Arguments → Environment Variables.
//  - ANTHROPIC_API_KEY: your API key (required)
//  - ANTHROPIC_MODEL: model ID (optional, defaults to Claude Haiku 4.5)
//

import Foundation

enum ApiConfig {
    /// Trims whitespace; empty values are treated as missing so we show the API-key help message instead of a vague failure.
    static var anthropicApiKey: String? {
        guard let raw = ProcessInfo.processInfo.environment["ANTHROPIC_API_KEY"] else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static var anthropicModel: String {
        ProcessInfo.processInfo.environment["ANTHROPIC_MODEL"] ?? "claude-haiku-4-5-20251001"
    }
}
