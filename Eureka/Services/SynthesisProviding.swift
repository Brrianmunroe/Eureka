//
//  SynthesisProviding.swift
//  Eureka
//
//  Protocol for AI synthesis providers. Lets us swap Anthropic, OpenAI, etc. without changing callers.
//

import Foundation

/// Output shape for idea synthesis. Same for all providers.
struct SynthesisResult {
    let title: String
    let summaryBullets: [String]
    let gamePlanSteps: [String]
    let recommendedNextMove: String
    let nextMoveReason: String
    let transcript: String
}

/// Provider that turns a raw transcript into a structured idea summary and action plan.
protocol SynthesisProviding: Sendable {
    func synthesize(transcript: String) async throws -> SynthesisResult
}
