//
//  AppConfiguration.swift
//  AppForClaude
//
//  Headroom-ready application configuration: non-secret settings live
//  in UserDefaults; secrets (auth tokens, API keys) are stored in the
//  macOS Keychain.  The singleton `shared` instance is the default for
//  all services; tests can inject a custom configuration.
//

import Foundation
import SwiftUI

// MARK: - AppConfiguration

final class AppConfiguration: ObservableObject {

    /// Shared singleton used by the app.
    static let shared = AppConfiguration()

    // MARK: Published (UserDefaults-backed) ─────────────────────────────────

    /// OmniRoute / Claude API base URL.
    @Published var baseURLString: String {
        didSet { UserDefaults.standard.set(baseURLString, forKey: Keys.baseURL) }
    }

    /// Model name sent via `--model`.  Common values: "auto", "sonnet",
    /// "opus", "haiku", or a full model id.
    @Published var model: String {
        didSet { UserDefaults.standard.set(model, forKey: Keys.model) }
    }

    /// Optional override for the `claude` binary path.  When nil the
    /// default discovery logic in `ClaudeEnvironment` is used.
    @Published var claudeBinaryPath: String? {
        didSet { UserDefaults.standard.set(claudeBinaryPath, forKey: Keys.binary) }
    }

    // MARK: Permissions (UserDefaults-backed)

    /// `--permission-mode` value.  Choices: "auto", "acceptEdits", "manual",
    /// "plan", "dontAsk", "bypassPermissions".  Default "auto" lets the CLI
    /// auto-approve low-risk tools and auto-deny the rest.
    @Published var permissionMode: String {
        didSet { UserDefaults.standard.set(permissionMode, forKey: Keys.permissionMode) }
    }

    /// Comma-separated list of tools to pre-approve via `--allowedTools`
    /// (e.g. "Read,Edit,Bash(git status:*)").  Empty = none.
    @Published var allowedTools: String {
        didSet { UserDefaults.standard.set(allowedTools, forKey: Keys.allowedTools) }
    }

    /// Comma-separated list of tools to block via `--disallowedTools`.
    /// Overrides `allowedTools` when the same tool appears in both.
    @Published var disallowedTools: String {
        didSet { UserDefaults.standard.set(disallowedTools, forKey: Keys.disallowedTools) }
    }

    // MARK: Secrets (Keychain-backed, not published to avoid leaking) ───────

    /// Authorization token forwarded to `ANTHROPIC_AUTH_TOKEN`.  The default
    /// value `"dummy"` is what OmniRoute expects when no real key is used.
    var authToken: String {
        get { KeychainStore.retrieve(service: Self.service, account: Keys.authToken) ?? "dummy" }
        set { KeychainStore.store(newValue, service: Self.service, account: Keys.authToken) }
    }

    /// Real API key (forwarded to `ANTHROPIC_API_KEY`).  Defaults to `""`
    /// which prevents any direct Anthropic authentication.
    var apiKey: String {
        get { KeychainStore.retrieve(service: Self.service, account: Keys.apiKey) ?? "" }
        set { KeychainStore.store(newValue, service: Self.service, account: Keys.apiKey) }
    }

    // MARK: Init ─────────────────────────────────────────────────────────────

    private init() {
        let d = UserDefaults.standard
        baseURLString = d.string(forKey: Keys.baseURL) ?? "http://127.0.0.1:20128"
        model = d.string(forKey: Keys.model) ?? "auto"
        claudeBinaryPath = d.string(forKey: Keys.binary)
        permissionMode = d.string(forKey: Keys.permissionMode) ?? "auto"
        allowedTools = d.string(forKey: Keys.allowedTools) ?? ""
        disallowedTools = d.string(forKey: Keys.disallowedTools) ?? ""
    }

    // MARK: Helpers ───────────────────────────────────────────────────────────

    private static let service = "com.appforclaude.AppForClaude"

    enum Keys {
        static let baseURL   = "omniRouteBaseURL"
        static let model     = "claudeModel"
        static let binary    = "claudeBinaryPath"
        static let authToken = "anthropicAuthToken"
        static let apiKey    = "anthropicAPIKey"
        static let permissionMode    = "claudePermissionMode"
        static let allowedTools      = "claudeAllowedTools"
        static let disallowedTools   = "claudeDisallowedTools"
    }

    /// Build the process environment for a Claude Code CLI invocation.
    func processEnvironment() -> [String: String] {
        var env = ProcessInfo.processInfo.environment

        env["ANTHROPIC_BASE_URL"]  = baseURLString
        env["ANTHROPIC_AUTH_TOKEN"] = authToken
        env["ANTHROPIC_API_KEY"]   = apiKey

        if env["HOME"] == nil { env["HOME"] = NSHomeDirectory() }

        if let p = env["PATH"], !p.isEmpty {
            env["PATH"] = p
        } else {
            env["PATH"] = "/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        }

        // Silence the unknown-model warning when using `auto`.
        env["CLAUDE_CODE_DISABLE_UNKNOWN_MODEL_WINDOW_ENFORCEMENT"] = "1"

        return env
    }

    // MARK: Human-readable display ────────────────────────────────────────────

    /// Short host display for the status bar, e.g. "127.0.0.1:20128".
    var baseURLDisplay: String {
        guard let url = URL(string: baseURLString) else { return baseURLString }
        let host = url.host ?? ""
        let port = url.port.map { ":\($0)" } ?? ""
        return "\(host)\(port)"
    }

    // MARK: CLI argument helpers

    /// Extra arguments for the `claude` CLI reflecting the permission
    /// configuration.  Uses `=` syntax to avoid greedy nargs consuming
    /// the prompt when followed by positional arguments.
    var permissionArgs: [String] {
        var args: [String] = ["--permission-mode=\(permissionMode)"]
        let allowed  = allowedTools.trimmingCharacters(in: .whitespaces)
        let disallowed = disallowedTools.trimmingCharacters(in: .whitespaces)
        if !allowed.isEmpty    { args.append("--allowedTools=\(allowed)") }
        if !disallowed.isEmpty { args.append("--disallowedTools=\(disallowed)") }
        return args
    }
}

// MARK: - KeychainStore (minimal wrapper)

enum KeychainStore {

    /// Store a string in the Keychain.  Pass `nil` to delete.
    static func store(_ value: String?, service: String, account: String) {
        let query: [String: Any] = [
            kSecClass as String:       kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]

        // Delete any existing item first.
        SecItemDelete(query as CFDictionary)

        guard let data = value?.data(using: .utf8) else { return }

        var addQuery = query
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock

        SecItemAdd(addQuery as CFDictionary, nil)
    }

    /// Read a string from the Keychain, or `nil` if absent.
    static func retrieve(service: String, account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String:       kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String:  true,
            kSecMatchLimit as String:  kSecMatchLimitOne,
        ]

        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let string = String(data: data, encoding: .utf8) else {
            return nil
        }
        return string
    }
}
