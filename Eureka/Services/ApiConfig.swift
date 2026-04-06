//
//  ApiConfig.swift
//  Eureka
//
//  Production API configuration. The app calls a backend proxy that holds
//  the Anthropic key server-side. See proxy/README.md for setup.
//

import Foundation

enum ApiConfig {
    // MARK: - Proxy

    /// URL of the Cloudflare Worker proxy. Update this after running `npm run deploy` in the proxy/ folder.
    /// During local development you can temporarily point this at http://localhost:8787.
    static let proxyBaseURL = "https://eureka-proxy.eureka-app.workers.dev"

    /// Shared token the Worker checks to reject unauthorized callers.
    /// Must match the EUREKA_APP_TOKEN secret stored in Cloudflare.
    static let proxyAppToken = "eur_v1_8f3a6c9d2e1b7054a9c3f8e2d6b1a4f7"

    // MARK: - Model

    static var anthropicModel: String {
        ProcessInfo.processInfo.environment["ANTHROPIC_MODEL"] ?? "claude-haiku-4-5-20251001"
    }
}
