import Foundation
import JavaScriptCore

// MARK: - Haskell Runtime Service (Actor-Isolated 2-Tier Evaluator)

public actor HaskellRuntimeService {
    public static let shared = HaskellRuntimeService()

    private static let playgroundSubmitURL = URL(string: "https://play.haskell.org/submit")!
    private static let playgroundVersion = "9.10.1"
    private static let playgroundTimeoutSeconds: TimeInterval = 5.0
    private static let maxOutputCharacters = 24_000

    private var jsContext: JSContext?
    private var jsLoadError: String?
    private let urlSession: URLSession

    public init(session: URLSession? = nil) {
        if let session {
            self.urlSession = session
        } else {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = Self.playgroundTimeoutSeconds
            config.timeoutIntervalForResource = Self.playgroundTimeoutSeconds + 1.0
            config.waitsForConnectivity = false
            self.urlSession = URLSession(configuration: config)
        }
    }

    // MARK: - Public Evaluation Entrypoint

    public func evaluate(
        code rawCode: String,
        command explicitCommand: GhciCommand = .eval,
        preference: GhciEnginePreference = .auto
    ) async -> GhciEvalResult {
        let trimmed = rawCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return GhciEvalResult(
                ok: false,
                stdout: "",
                stderr: "请输入 Haskell 表达式或定义后再运行。",
                engine: .builtinOffline,
                elapsedMs: 0
            )
        }

        let parsed = parseLeadingCommand(trimmed, explicit: explicitCommand)

        // Session meta-commands (:help, :reset, :info) run locally on the offline engine.
        if parsed.isMetaCommand || parsed.command == .info || preference == .offline {
            return evaluateOffline(rawCode: trimmed, command: parsed.command)
        }

        // Try official Haskell Playground first when preference is .auto or .playground.
        if let playgroundResult = await evaluateViaPlayground(code: parsed.code, command: parsed.command) {
            return playgroundResult
        }

        // Seamless fallback to JavaScriptCore offline evaluator on network/timeout failure.
        let offline = evaluateOffline(rawCode: trimmed, command: parsed.command)
        let notice = preference == .playground
            ? "Haskell Playground 网络暂不可用或超时，已自动回退至本地离线引擎。"
            : "当前离线或在线 GHC 响应超时，已由内置离线引擎完成求值。"

        return GhciEvalResult(
            ok: offline.ok,
            stdout: offline.stdout,
            stderr: offline.stderr,
            inferredType: offline.inferredType,
            engine: .builtinOffline,
            ghcVersion: offline.ghcVersion,
            elapsedMs: offline.elapsedMs,
            fallbackNotice: notice
        )
    }

    /// Resets stateful `let` bindings in the offline JavaScriptCore session.
    public func resetSession() {
        ensureJSContextLoaded()
        guard let context = jsContext else { return }
        _ = context.evaluateScript(
            "if (typeof HaskellOfflineCore !== 'undefined' && typeof HaskellOfflineCore.reset === 'function') { HaskellOfflineCore.reset(); }"
        )
    }

    // MARK: - Tier 1: JavaScriptCore Offline Engine

    private func ensureJSContextLoaded() {
        if jsContext != nil || jsLoadError != nil {
            return
        }

        guard let scriptURL = locateOfflineCoreScript() else {
            jsLoadError = "未在应用资源包中找到 ghci-offline-core.js。"
            return
        }

        do {
            let scriptSource = try String(contentsOf: scriptURL, encoding: .utf8)
            guard let context = JSContext() else {
                jsLoadError = "无法初始化 JavaScriptCore 运行时上下文。"
                return
            }

            var capturedException: String?
            context.exceptionHandler = { _, exception in
                capturedException = exception?.toString()
            }
            defer { context.exceptionHandler = nil }

            // Provide minimal non-DOM globals expected by defensive JS bundles.
            context.evaluateScript("""
                if (typeof globalThis === 'undefined') { var globalThis = this; }
                if (typeof console === 'undefined') {
                    var console = { log: function(){}, warn: function(){}, error: function(){} };
                }
            """)

            context.evaluateScript(scriptSource)

            if let capturedException {
                jsLoadError = "加载离线求值核心失败：\(capturedException)"
                return
            }

            let coreObj = context.objectForKeyedSubscript("HaskellOfflineCore")
            if coreObj == nil || coreObj!.isUndefined || coreObj!.isNull {
                jsLoadError = "ghci-offline-core.js 未导出 HaskellOfflineCore 对象。"
                return
            }

            self.jsContext = context
        } catch {
            jsLoadError = "读取离线求值脚本失败：\(error.localizedDescription)"
        }
    }

    private func locateOfflineCoreScript() -> URL? {
        let bundle = Bundle.main
        if let url = bundle.url(forResource: "ghci-offline-core", withExtension: "js", subdirectory: "JS") {
            return url
        }
        if let url = bundle.url(forResource: "ghci-offline-core", withExtension: "js", subdirectory: "Resources/JS") {
            return url
        }
        return bundle.url(forResource: "ghci-offline-core", withExtension: "js")
    }

    private func evaluateOffline(rawCode: String, command: GhciCommand) -> GhciEvalResult {
        let start = CFAbsoluteTimeGetCurrent()
        ensureJSContextLoaded()

        guard let context = jsContext else {
            return GhciEvalResult(
                ok: false,
                stdout: "",
                stderr: jsLoadError ?? "内置离线 Haskell 引擎未就绪。",
                engine: .builtinOffline,
                elapsedMs: elapsedMilliseconds(since: start)
            )
        }

        var runtimeException: String?
        context.exceptionHandler = { _, exception in
            runtimeException = exception?.toString()
        }
        defer { context.exceptionHandler = nil }

        guard let core = context.objectForKeyedSubscript("HaskellOfflineCore"),
              let evaluateFn = core.objectForKeyedSubscript("evaluate"),
              !evaluateFn.isUndefined else {
            return GhciEvalResult(
                ok: false,
                stdout: "",
                stderr: "HaskellOfflineCore.evaluate 不可用。",
                engine: .builtinOffline,
                elapsedMs: elapsedMilliseconds(since: start)
            )
        }

        let jsReturn = evaluateFn.call(withArguments: [rawCode, command.rawValue])

        if let runtimeException {
            return GhciEvalResult(
                ok: false,
                stdout: "",
                stderr: "离线引擎运行时异常：\(runtimeException)",
                engine: .builtinOffline,
                elapsedMs: elapsedMilliseconds(since: start)
            )
        }

        let fallbackElapsed = elapsedMilliseconds(since: start)

        // Handle either JSON string return or plain JS object return.
        if let jsReturn, jsReturn.isString, let jsonString = jsReturn.toString(),
           let data = jsonString.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(OfflineJSResponse.self, from: data) {
            return GhciEvalResult(
                ok: decoded.ok,
                stdout: truncateOutput(decoded.stdout ?? ""),
                stderr: truncateOutput(decoded.stderr ?? ""),
                inferredType: decoded.inferredType,
                engine: .builtinOffline,
                ghcVersion: "Offline HM/Lazy Core",
                elapsedMs: decoded.elapsedMs ?? fallbackElapsed
            )
        }

        if let dict = jsReturn?.toDictionary() as? [String: Any] {
            let ok = (dict["ok"] as? Bool) ?? false
            let stdout = (dict["stdout"] as? String) ?? ""
            let stderr = (dict["stderr"] as? String) ?? ""
            let inferredType = dict["inferredType"] as? String
            let elapsedMs: Int
            if let num = dict["elapsedMs"] as? NSNumber {
                elapsedMs = num.intValue
            } else {
                elapsedMs = fallbackElapsed
            }

            return GhciEvalResult(
                ok: ok,
                stdout: truncateOutput(stdout),
                stderr: truncateOutput(stderr),
                inferredType: inferredType,
                engine: .builtinOffline,
                ghcVersion: "Offline HM/Lazy Core",
                elapsedMs: elapsedMs
            )
        }

        return GhciEvalResult(
            ok: false,
            stdout: "",
            stderr: "离线引擎返回了无法解析的结果格式。",
            engine: .builtinOffline,
            elapsedMs: fallbackElapsed
        )
    }

    // MARK: - Tier 2: Online Haskell Playground (`play.haskell.org/submit`)

    /// Returns `nil` when a network error, timeout, or rate-limit occurs so the caller can fall back offline.
    private func evaluateViaPlayground(code: String, command: GhciCommand) async -> GhciEvalResult? {
        let start = CFAbsoluteTimeGetCurrent()
        let wrappedCode = wrapCodeForPlayground(code: code, command: command)

        let payload = PlaygroundSubmitRequest(
            code: wrappedCode,
            version: Self.playgroundVersion,
            opt: "O1",
            output: "run"
        )

        guard let body = try? JSONEncoder().encode(payload) else {
            return nil
        }

        var request = URLRequest(url: Self.playgroundSubmitURL)
        request.httpMethod = "POST"
        request.timeoutInterval = Self.playgroundTimeoutSeconds
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = body

        do {
            let (data, response) = try await urlSession.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                return nil
            }

            // Network/service/rate-limit issues trigger seamless offline fallback.
            if httpResponse.statusCode == 429 || httpResponse.statusCode >= 500 || httpResponse.statusCode == 404 {
                return nil
            }

            guard let decoded = try? JSONDecoder().decode(PlaygroundSubmitResponse.self, from: data) else {
                return nil
            }

            if let err = decoded.err, !err.isEmpty {
                // Unknown version or server error -> fall back cleanly to offline engine.
                return nil
            }

            let ghcOut = truncateOutput(decoded.ghcout ?? decoded.out ?? "")
            let sout = truncateOutput((decoded.sout ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
            let serr = truncateOutput((decoded.serr ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
            let hasGhcError = ghcOut.range(of: #"(?:^|\n)[^\n]*\berror:"#, options: .regularExpression) != nil
            let exitCode = decoded.ec ?? (hasGhcError ? 1 : 0)
            let elapsed = elapsedMilliseconds(since: start)

            if command == .type || command == .kind {
                if exitCode == 0 && !hasGhcError,
                   let inferred = extractTypeFromGhcOutput(ghcOut, originalExpr: code) {
                    return GhciEvalResult(
                        ok: true,
                        stdout: inferred,
                        stderr: "",
                        inferredType: inferred,
                        engine: .haskellPlayground,
                        ghcVersion: Self.playgroundVersion,
                        elapsedMs: elapsed
                    )
                }
                // Fall back to offline HM inferencer for :t / :k if wildcard extraction didn't match.
                return nil
            }

            let hasRuntimeException =
                hasGhcError ||
                sout.contains("*** Exception:") ||
                serr.contains("*** Exception:")

            let errorParts = [
                (exitCode != 0 || hasGhcError) ? ghcOut.trimmingCharacters(in: .whitespacesAndNewlines) : "",
                serr
            ].filter { !$0.isEmpty }

            return GhciEvalResult(
                ok: exitCode == 0 && !hasRuntimeException && serr.isEmpty,
                stdout: sout,
                stderr: errorParts.joined(separator: "\n"),
                engine: .haskellPlayground,
                ghcVersion: Self.playgroundVersion,
                elapsedMs: elapsed
            )
        } catch {
            // Any URLSession timeout / offline / TLS / cancellation triggers offline fallback.
            return nil
        }
    }

    // MARK: - Command & Wrapping Helpers

    private struct ParsedCommand {
        let command: GhciCommand
        let code: String
        let isMetaCommand: Bool
    }

    private func parseLeadingCommand(_ trimmed: String, explicit: GhciCommand) -> ParsedCommand {
        let lower = trimmed.lowercased()
        if lower == ":help" || lower == ":h" || lower == ":?" || lower == ":reset" || lower == ":reload" || lower == ":r" {
            return ParsedCommand(command: .eval, code: trimmed, isMetaCommand: true)
        }

        if explicit != .eval {
            let stripped = stripLeadingCommandPrefix(trimmed)
            return ParsedCommand(command: explicit, code: stripped, isMetaCommand: false)
        }

        if let expr = matchPrefix(trimmed, prefixes: [":type ", ":t "]) {
            return ParsedCommand(command: .type, code: expr, isMetaCommand: false)
        }
        if let expr = matchPrefix(trimmed, prefixes: [":kind ", ":k "]) {
            return ParsedCommand(command: .kind, code: expr, isMetaCommand: false)
        }
        if let expr = matchPrefix(trimmed, prefixes: [":info ", ":i "]) {
            return ParsedCommand(command: .info, code: expr, isMetaCommand: false)
        }

        return ParsedCommand(command: .eval, code: trimmed, isMetaCommand: false)
    }

    private func matchPrefix(_ input: String, prefixes: [String]) -> String? {
        let lower = input.lowercased()
        for prefix in prefixes where lower.hasPrefix(prefix) {
            let rest = String(input.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            if !rest.isEmpty { return rest }
        }
        return nil
    }

    private func stripLeadingCommandPrefix(_ input: String) -> String {
        for prefix in [":type ", ":t ", ":kind ", ":k ", ":info ", ":i "] {
            if let rest = matchPrefix(input, prefixes: [prefix]) {
                return rest
            }
        }
        return input
    }

    private func wrapCodeForPlayground(code: String, command: GhciCommand) -> String {
        let stdImports = """
        import Data.List (foldl', sort, group, nub, intercalate, transpose, permutations, subsequences)
        import Data.Maybe
        import Data.Either
        import Control.Monad
        import Control.Applicative
        import Data.Foldable (toList)
        """

        if command == .type {
            let indented = code
                .components(separatedBy: .newlines)
                .map { "  \($0)" }
                .joined(separator: "\n")
            return """
            {-# LANGUAGE PartialTypeSignatures, NoMonomorphismRestriction #-}
            \(stdImports)

            _ghciTypeQuery :: _ => _
            _ghciTypeQuery = (
            \(indented)
              )

            main :: IO ()
            main = pure ()
            """
        }

        if command == .kind {
            let singleLine = code
                .components(separatedBy: .newlines)
                .joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return """
            {-# LANGUAGE KindSignatures, PartialTypeSignatures, PolyKinds #-}
            import Data.Proxy
            \(stdImports)

            _ghciKindQuery :: Proxy (\(singleLine) :: _)
            _ghciKindQuery = Proxy

            main :: IO ()
            main = pure ()
            """
        }

        // Eval mode
        let hasModule = code.range(of: #"^\s*module\s+"#, options: .regularExpression) != nil
        let hasMain = code.range(of: #"(^|\n)\s*main\s*(=|::)"#, options: .regularExpression) != nil
        let hasUserImport = code.range(of: #"(^|\n)\s*import\s+"#, options: .regularExpression) != nil

        if hasMain {
            return (hasModule || hasUserImport) ? code : "\(stdImports)\n\n\(code)"
        }

        let lines = code.components(separatedBy: .newlines)
        var importLines: [String] = []
        var bodyLines: [String] = []

        for line in lines {
            if line.trimmingCharacters(in: .whitespaces).hasPrefix("import ") {
                importLines.append(line)
            } else if !line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                bodyLines.append(line)
            }
        }

        let header = importLines.isEmpty ? stdImports : importLines.joined(separator: "\n")

        if bodyLines.count == 1 {
            let expr = bodyLines[0].trimmingCharacters(in: .whitespacesAndNewlines)
            if expr.hasPrefix("let ") && !expr.contains(" in "),
               let eqIndex = expr.firstIndex(of: "=") {
                let rhs = expr[expr.index(after: eqIndex)...].trimmingCharacters(in: .whitespaces)
                return "\(header)\n\nmain :: IO ()\nmain = print (\n  \(rhs)\n  )"
            }
            return "\(header)\n\nmain :: IO ()\nmain = print (\n  \(expr)\n  )"
        }

        if let first = bodyLines.first,
           first.trimmingCharacters(in: .whitespaces).hasPrefix("let "),
           bodyLines.contains(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("in ") || $0.trimmingCharacters(in: .whitespaces) == "in" }) {
            let indented = bodyLines.map { "  \($0)" }.joined(separator: "\n")
            return "\(header)\n\nmain :: IO ()\nmain = print (\n\(indented)\n  )"
        }

        guard let lastLine = bodyLines.last else {
            return "\(header)\n\nmain :: IO ()\nmain = pure ()"
        }

        let trimmedLast = lastLine.trimmingCharacters(in: .whitespaces)
        let isDefinition =
            trimmedLast.hasPrefix("data ") ||
            trimmedLast.hasPrefix("type ") ||
            trimmedLast.hasPrefix("newtype ") ||
            trimmedLast.hasPrefix("class ") ||
            trimmedLast.hasPrefix("instance ") ||
            (trimmedLast.contains(" = ") && !trimmedLast.hasPrefix("let "))

        if isDefinition {
            return """
            \(header)

            \(bodyLines.joined(separator: "\n"))

            main :: IO ()
            main = putStrLn "定义已通过 GHC 类型检查（添加表达式或 main = print ... 以查看求值结果）"
            """
        }

        let defs = bodyLines.dropLast().joined(separator: "\n")
        return """
        \(header)

        \(defs)

        main :: IO ()
        main = print (
          \(trimmedLast)
          )
        """
    }

    private func extractTypeFromGhcOutput(_ ghcOut: String, originalExpr: String) -> String? {
        guard !ghcOut.isEmpty else { return nil }

        let bodyType = extractQuotedDiagnostic(
            in: ghcOut,
            prefixPattern: #"Found (?:type|kind) wildcard\s+(?:‘_’|`_')\s+standing for"#
        )
        guard let bodyType, !bodyType.isEmpty else { return nil }

        let constraints = extractQuotedDiagnostic(
            in: ghcOut,
            prefixPattern: #"Found extra-constraints wildcard\s+standing for"#
        )

        let cleanConstraints = constraints?
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        let isEmptyConstraint =
            cleanConstraints.isEmpty ||
            cleanConstraints == "()" ||
            cleanConstraints.contains("() ::")

        if !isEmptyConstraint {
            return "\(originalExpr) :: \(cleanConstraints) => \(bodyType)"
        }
        return "\(originalExpr) :: \(bodyType)"
    }

    private func extractQuotedDiagnostic(in text: String, prefixPattern: String) -> String? {
        let patterns = [
            "\(prefixPattern)\\s*‘([\\s\\S]*?)’(?=\\s*(?:\\r?\\n\\s*(?:Where:|To use|[•*]\\s+In\\s+the|In\\s+the)|$))",
            "\(prefixPattern)\\s*`([\\s\\S]*?)'(?=\\s*(?:\\r?\\n\\s*(?:Where:|To use|[•*]\\s+In\\s+the|In\\s+the)|$))"
        ]

        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { continue }
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            if let match = regex.firstMatch(in: text, options: [], range: range),
               match.numberOfRanges > 1,
               let swiftRange = Range(match.range(at: 1), in: text) {
                let raw = String(text[swiftRange])
                return raw
                    .replacingOccurrences(of: #"\s*\r?\n\s*"#, with: " ", options: .regularExpression)
                    .replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return nil
    }

    private func truncateOutput(_ text: String) -> String {
        if text.count <= Self.maxOutputCharacters {
            return text
        }
        let endIndex = text.index(text.startIndex, offsetBy: Self.maxOutputCharacters)
        return String(text[..<endIndex]) + "\n… (输出已截断)"
    }

    private func elapsedMilliseconds(since start: CFAbsoluteTime) -> Int {
        max(1, Int((CFAbsoluteTimeGetCurrent() - start) * 1000.0))
    }
}

// MARK: - Private Wire Payloads

private struct OfflineJSResponse: Decodable {
    let ok: Bool
    let stdout: String?
    let stderr: String?
    let inferredType: String?
    let elapsedMs: Int?
}

private struct PlaygroundSubmitRequest: Encodable {
    let code: String
    let version: String
    let opt: String
    let output: String
}

private struct PlaygroundSubmitResponse: Decodable {
    let err: String?
    let ghcout: String?
    let out: String?
    let sout: String?
    let serr: String?
    let ec: Int?
}
