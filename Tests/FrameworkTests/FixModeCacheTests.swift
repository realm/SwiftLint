import Foundation

@testable import SwiftLintFramework
import TestHelpers
import Testing

@Suite(.rulesRegistered)
struct FixModeCacheTests {
    private static let configurationContents = "only_rules:\n  - trailing_whitespace\n"
    private static let violatingContents = "let value = 1 \n"
    private static let correctedContents = "let value = 1\n"

    private var configurationURL: URL { URL.cwd.appending(path: ".swiftlint.yml") }
    private var cachePath: String { URL.cwd.appending(path: "cache", directoryHint: .isDirectory).path }
    private var fileURL: URL { URL.cwd.appending(path: "File.swift") }

    private func writeConfiguration() throws {
        try Self.configurationContents.write(to: configurationURL, atomically: true, encoding: .utf8)
    }

    private func makeConfiguration() -> Configuration {
        Configuration(configurationFiles: [configurationURL], cachePath: cachePath)
    }

    private func writeFile(_ contents: String) throws {
        try contents.write(to: fileURL, atomically: true, encoding: .utf8)
    }

    private func readFile() throws -> String {
        try String(contentsOf: fileURL, encoding: .utf8)
    }

    private func cacheViolations(_ violations: [StyleViolation], configuration: Configuration) throws {
        let cache = LinterCache(configuration: configuration)
        cache.cache(violations: violations, forFile: fileURL, configuration: configuration)
        try cache.save()
    }

    private func lintFile(configuration: Configuration) throws -> [StyleViolation] {
        let cache = LinterCache(configuration: configuration)
        let linter = Linter(
            file: SwiftLintFile(pathDeferringReading: fileURL),
            configuration: configuration.withPrecomputedCacheDescription(),
            cache: cache
        )
        let storage = RuleStorage()
        let violations = linter.collect(into: storage).styleViolations(using: storage)
        try cache.save()
        return violations
    }

    private func runFix(ignoreCache: Bool = false) async throws {
        let options = LintOrAnalyzeOptions(
            mode: .lint,
            paths: [fileURL],
            useSTDIN: false,
            configurationFiles: [configurationURL],
            strict: false,
            lenient: false,
            forceExclude: false,
            useExcludingByPrefix: false,
            useScriptInputFiles: false,
            useScriptInputFileLists: false,
            benchmark: false,
            reporter: nil,
            baseline: nil,
            writeBaseline: nil,
            workingDirectory: nil,
            quiet: true,
            output: nil,
            progress: false,
            cachePath: cachePath,
            ignoreCache: ignoreCache,
            enableAllRules: false,
            onlyRule: [],
            autocorrect: true,
            format: false,
            disableSourceKit: false,
            compilerLogPath: nil,
            compileCommands: nil,
            checkForUpdates: false
        )
        try await LintOrAnalyzeCommand.run(options)
    }

    @Test(.temporaryDirectory)
    func fileWithCachedEmptyViolationsIsSkipped() async throws {
        try writeConfiguration()
        try writeFile(Self.violatingContents)
        let configuration = makeConfiguration()
        // Simulate a cache entry stating that the file is clean. A real entry would have been
        // written by a previous lint run; the important part is that fix mode trusts it.
        try cacheViolations([], configuration: configuration)

        try await runFix()

        let uncorrectedContents = try readFile()
        #expect(uncorrectedContents == Self.violatingContents)

        // Without the cache, the same file is corrected as before.
        try await runFix(ignoreCache: true)

        let correctedContents = try readFile()
        #expect(correctedContents == Self.correctedContents)
    }

    @Test(.temporaryDirectory)
    func fileWithCachedViolationsIsCorrected() async throws {
        try writeConfiguration()
        try writeFile(Self.violatingContents)
        let configuration = makeConfiguration()
        let violations = try lintFile(configuration: configuration)
        #expect(violations.map(\.ruleIdentifier) == ["trailing_whitespace"])

        try await runFix()

        let correctedContents = try readFile()
        #expect(correctedContents == Self.correctedContents)
    }

    @Test(.temporaryDirectory)
    func changedFileIsNotSkipped() async throws {
        try writeConfiguration()
        try writeFile(Self.correctedContents)
        let configuration = makeConfiguration()
        try cacheViolations([], configuration: configuration)

        // Change the file after the cache entry was created.
        try writeFile(Self.violatingContents)
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(2)],
            ofItemAtPath: fileURL.path
        )

        try await runFix()

        let correctedContents = try readFile()
        #expect(correctedContents == Self.correctedContents)
    }
}
