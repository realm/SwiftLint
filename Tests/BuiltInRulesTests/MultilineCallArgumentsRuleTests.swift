// swiftlint:disable file_length

@testable import SwiftLintBuiltInRules
import SwiftLintCore
@testable import SwiftLintFramework
import TestHelpers
import Testing

// MARK: - Rule behavior and corrections

@Suite(.rulesRegistered)
struct MultilineCallArgumentsRuleTests {
    // MARK: - Reason tests

    @Test
    func reasonSingleLineNotAllowedHasPriorityOverMaxNumberOfSingleLineParameters() throws {
        let violations = try validate(
            "foo(a: 1, b: 2, c: 3)",
            config: [
                "allows_single_line": false,
                "max_number_of_single_line_parameters": 1,
            ]
        )

        #expect(violations.count == 1)
        #expect(
            violations.first?.reason == MultilineCallArgumentsRule.Reason.singleLineMultipleArgumentsNotAllowed
        )
    }

    @Test
    func reasonMixedDuplicateStartLineAndNewlineAfterComma() throws {
        let violations = try validate("""
            foo(
                a: 1, b: 2,
                c: (
                    3,
                    4
                ), d: 5
            )
            """)
        #expect(violations.count == 2)
        #expect(violations[0].reason == MultilineCallArgumentsRule.Reason.eachArgumentMustStartOnOwnLine)
        #expect(violations[1].reason == MultilineCallArgumentsRule.Reason.newlineRequiredAfterCommaInMultilineCall)
    }

    @Test
    func reasonMultipleNewlineAfterCommaViolations() throws {
        let violations = try validate("""
            foo(
                a: (
                    1,
                    2
                ), b: 3,
                c: (
                    4,
                    5
                ), d: 6
            )
            """)
        #expect(violations.count == 2)
        #expect(violations.allSatisfy {
            $0.reason == MultilineCallArgumentsRule.Reason.newlineRequiredAfterCommaInMultilineCall
        })
    }

    @Test
    func reasonTooManyArgumentsOnSingleLine() throws {
        let violations = try validate(
            "foo(a: 1, b: 2, c: 3)",
            config: ["max_number_of_single_line_parameters": 2]
        )
        #expect(violations.count == 1)
        #expect(violations.first?.reason == MultilineCallArgumentsRule.Reason.tooManyArgumentsOnSingleLine(max: 2))
    }

    // MARK: - Auto-correction: no correction when comments present

    @Test
    func correctionWithCommentBetweenArgumentsDoesNotAutoCorrect() throws {
        let contents = "foo(a: 1, /* comment */ b: 2)"
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let file = SwiftLintFile(contents: contents)
        #expect(rule.correct(file: file) == 0)
        #expect(file.contents == contents)
    }

    @Test
    func correctionWithCommentBetweenLabelAndColonDoesNotAutoCorrect() throws {
        let contents = "foo(a /* comment */: 1, b: 2)"
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let file = SwiftLintFile(contents: contents)
        #expect(rule.correct(file: file) == 0)
        #expect(file.contents == contents)
    }

    @Test
    func correctionWithCommentBeforeRightParenDoesNotAutoCorrect() throws {
        let contents = "foo(a: 1, b: 2\n/* c */)"
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let file = SwiftLintFile(contents: contents)
        #expect(!rule.validate(file: file).isEmpty)
        #expect(rule.correct(file: file) == 0)
        #expect(file.contents == contents)
    }

    @Test
    func correctionWithCommentAfterLeftParenDoesNotAutoCorrect() throws {
        let contents = "foo(/* c */ a: 1, b: 2)"
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let file = SwiftLintFile(contents: contents)
        #expect(!rule.validate(file: file).isEmpty)
        #expect(rule.correct(file: file) == 0)
        #expect(file.contents == contents)
    }

    @Test
    func correctionWithCommentAfterRightParenStillCorrects() throws {
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let file = SwiftLintFile(contents: "foo(a: 1, b: 2) /* c */")
        #expect(rule.correct(file: file) == 1)
        #expect(file.contents == "foo(\n    a: 1,\n    b: 2\n) /* c */")
    }

    @Test
    func correctionFullyExpandedReattachesCommaOnItsOwnLine() throws {
        let rule = try MultilineCallArgumentsRule(configuration: [:])
        let contents = "foo(a: 1\n    , b: 2)"
        let file = SwiftLintFile(contents: contents)
        #expect(!rule.validate(file: file).isEmpty)
        #expect(rule.correct(file: file) == 1)
        #expect(file.contents == "foo(\n    a: 1,\n    b: 2\n)")
    }

    @Test
    func correctionFullyExpandedWithCommentAfterLeftParenDoesNotAutoCorrect() throws {
        let rule = try MultilineCallArgumentsRule(configuration: [:])
        let contents = "foo(/* c */ a: 1\n    , b: 2)"
        let file = SwiftLintFile(contents: contents)
        #expect(!rule.validate(file: file).isEmpty, "the violation must still be reported")
        #expect(rule.correct(file: file) == 0)
        #expect(file.contents == contents)
    }

    @Test
    func correctionNestedFullyExpandedWithCommentAfterLeftParenDoesNotAutoCorrect() throws {
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let contents = "foo(/* c */ bar(\n    a: 1,\n    b: 2\n), c: 3)"
        let file = SwiftLintFile(contents: contents)
        #expect(!rule.validate(file: file).isEmpty)
        #expect(rule.correct(file: file) == 0)
        #expect(file.contents == contents)
    }

    @Test
    func correctionMultilineWithCommentsDoesNotAutoCorrect() throws {
        let rule = try MultilineCallArgumentsRule(configuration: [:])
        let cases = [
            "foo(\n    a: 1, /* comment */ b: 2,\n    c: 3\n)",
            "foo(\n    a: 1 /* comment */, b: 2,\n    c: 3\n)",
            "foo(\n    a: (\n        1,\n        2\n    ), /* comment */ b: 3\n)",
        ]
        for contents in cases {
            let file = SwiftLintFile(contents: contents)
            #expect(!rule.validate(file: file).isEmpty, "violations must be reported: \(contents)")
            #expect(rule.correct(file: file) == 0, "Should not correct: \(contents)")
            #expect(file.contents == contents)
        }
    }

    // MARK: - Line cache: multiple calls on different lines

    @Test
    func lineCacheMultipleCallsOnDifferentLinesViolationsHaveCorrectLineNumbers() throws {
        let contents = """
            foo(a: 1, b: 2, c: 3)
            bar(x: 1, y: 2, z: 3, w: 4)
            baz(1, 2, 3, 4, 5)
            """
        let violations = try validate(contents, config: ["max_number_of_single_line_parameters": 2])
        #expect(violations.count == 3)
        #expect(violations[0].location.line == 1)
        #expect(violations[1].location.line == 2)
        #expect(violations[2].location.line == 3)
    }

    // MARK: - Global indentation via CurrentRule.configuration

    @Test
    func correctionUsesGlobalTabIndentation() throws {
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let file = SwiftLintFile(contents: "foo(a: 1, b: 2)")
        CurrentRule.$configuration.withValue(GlobalConfiguration(indentation: .tabs)) {
            #expect(rule.correct(file: file) == 1)
        }
        #expect(file.contents == "foo(\n\ta: 1,\n\tb: 2\n)")
    }

    @Test
    func correctionUsesGlobal2SpaceIndentation() throws {
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let file = SwiftLintFile(contents: "foo(a: 1, b: 2)")
        CurrentRule.$configuration.withValue(GlobalConfiguration(indentation: .spaces(count: 2))) {
            #expect(rule.correct(file: file) == 1)
        }
        #expect(file.contents == "foo(\n  a: 1,\n  b: 2\n)")
    }

    @Test
    func correctionMultilineUsesGlobalTabIndentation() throws {
        let contents = """
            foo(
                a: 1, b: 2,
                c: 3
            )
            """
        let rule = try MultilineCallArgumentsRule(configuration: [:])
        let file = SwiftLintFile(contents: contents)
        CurrentRule.$configuration.withValue(GlobalConfiguration(indentation: .tabs)) {
            #expect(rule.correct(file: file) == 1)
        }
        // Only the violation (b: 2 on same line as a: 1) is corrected;
        // existing indentation of a: 1 and c: 3 is preserved.
        #expect(file.contents == "foo(\n    a: 1,\n\tb: 2,\n    c: 3\n)")
    }

    // MARK: - Full expansion (first arg glued to `(`, last arg stranded with `)`)

    @Test
    func correctionFullyExpandedUsesGlobalTabIndentation() throws {
        let contents = "foo(bar(\n\ta: 1,\n\tb: 2\n), c: 3)"
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let file = SwiftLintFile(contents: contents)
        CurrentRule.$configuration.withValue(GlobalConfiguration(indentation: .tabs)) {
            #expect(rule.correct(file: file) == 1)
        }
        #expect(file.contents == "foo(\n\tbar(\n\t\ta: 1,\n\t\tb: 2\n\t),\n\tc: 3\n)")
    }

    @Test
    func correctionFullyExpandedIsIdempotent() throws {
        let contents = "foo(bar(\n    a: 1,\n    b: 2\n), c: 3)"
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let file = SwiftLintFile(contents: contents)
        #expect(rule.correct(file: file) == 1)
        let firstPass = file.contents
        #expect(rule.correct(file: file) == 0, "second pass must not change a corrected call")
        #expect(file.contents == firstPass)
    }

    @Test
    func correctionCloseParenUsesGlobalTabIndentation() throws {
        let contents = "foo(\n\ta: bar(\n\t\t1\n\t), b: 2)"
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let file = SwiftLintFile(contents: contents)
        CurrentRule.$configuration.withValue(GlobalConfiguration(indentation: .tabs)) {
            #expect(rule.correct(file: file) == 1)
        }
        #expect(file.contents == "foo(\n\ta: bar(\n\t\t1\n\t),\n\tb: 2\n)")
    }

    @Test
    func correctionFullyExpandedHandlesCRLF() throws {
        let contents = "foo(bar(\r\n    a: 1,\r\n    b: 2\r\n), c: 3)"
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let file = SwiftLintFile(contents: contents)
        #expect(rule.correct(file: file) == 1)
        #expect(file.contents == "foo(\n    bar(\n        a: 1,\n        b: 2\n    ),\n    c: 3\n)")
    }

    @Test
    func correctionCloseParenHandlesCRLF() throws {
        let contents = "foo(\r\n    a: bar(\r\n        1\r\n    ), b: 2)"
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let file = SwiftLintFile(contents: contents)
        #expect(rule.correct(file: file) == 1)
        #expect(file.contents == "foo(\r\n    a: bar(\r\n        1\r\n    ),\n    b: 2\n)")
    }

    @Test
    func correctionCloseParenIsIdempotent() throws {
        let contents = "foo(\n    a: bar(\n        1\n    ), b: 2)"
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let file = SwiftLintFile(contents: contents)
        #expect(rule.correct(file: file) == 1)
        let firstPass = file.contents
        #expect(rule.correct(file: file) == 0, "second pass must not change a corrected call")
        #expect(file.contents == firstPass)
    }

    // MARK: - 3+ arguments: idempotent after multiple corrections

    @Test
    func correctionThreeArgsIsIdempotent() throws {
        let contents = "foo(a: bar(\n    1\n), b: 2, c: 3)"
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let file = SwiftLintFile(contents: contents)
        #expect(rule.correct(file: file) == 2)
        let firstPass = file.contents
        #expect(rule.correct(file: file) == 0, "second pass must not change a corrected call")
        #expect(file.contents == firstPass)
    }

    // MARK: - Pattern matching: nested call inside a pattern constructor

    @Test
    func nestedCallInsidePatternIsNotLinted() throws {
        let contents = """
            enum Outer { case foo(Inner) }
            enum Inner { case bar(Int, Int, Int) }
            func test(_ x: Outer) {
                if case .foo(.bar(1, 2, 3)) = x {}
            }
            """
        let violations = try validate(contents, config: ["max_number_of_single_line_parameters": 2])
        #expect(violations.isEmpty, "inner `.bar(1, 2, 3)` is part of the pattern, not a call to lint")
    }

    // MARK: - Idempotency of standard corrections

    @Test
    func correctionSingleLineIsIdempotent() throws {
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let file = SwiftLintFile(contents: "foo(a: 1, b: 2)")
        #expect(rule.correct(file: file) == 1)
        let firstPass = file.contents
        #expect(rule.correct(file: file) == 0, "second pass must not change a corrected call")
        #expect(file.contents == firstPass)
    }

    @Test
    func correctionNewlineAfterCommaIsIdempotent() throws {
        let contents = """
            foo(
                a: 1,
                b: 2, c: 3
            )
            """
        let rule = try MultilineCallArgumentsRule(configuration: [:])
        let file = SwiftLintFile(contents: contents)
        #expect(rule.correct(file: file) == 1)
        let firstPass = file.contents
        #expect(rule.correct(file: file) == 0, "second pass must not change a corrected call")
        #expect(file.contents == firstPass)
    }

    // MARK: - Multi-line closure argument reindentation

    @Test
    func correctionSingleLineWithMultilineClosureReindentsInnerLines() throws {
        let contents = "foo(a: 1, b: {\n    x\n})"
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let file = SwiftLintFile(contents: contents)
        #expect(rule.correct(file: file) == 1)
        #expect(file.contents == "foo(\n    a: 1,\n    b: {\n        x\n    }\n)")
    }

    @Test
    func correctionSingleLineWithMultilineClosureIsIdempotent() throws {
        let contents = "foo(a: 1, b: {\n    x\n})"
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let file = SwiftLintFile(contents: contents)
        #expect(rule.correct(file: file) == 1)
        let firstPass = file.contents
        #expect(rule.correct(file: file) == 0, "second pass must not change a corrected call")
        #expect(file.contents == firstPass)
    }

    // MARK: - Full expansion with labeled first argument

    @Test
    func correctionFullyExpandedHandlesPureCR() throws {
        let contents = "foo(bar(\r    a: 1,\r    b: 2\r), c: 3)"
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let file = SwiftLintFile(contents: contents)
        #expect(rule.correct(file: file) == 1)
        #expect(file.contents == "foo(\n    bar(\n        a: 1,\n        b: 2\n    ),\n    c: 3\n)")
    }

    @Test
    func correctionCloseParenHandlesPureCR() throws {
        let contents = "foo(\r    a: bar(\r        1\r    ), b: 2)"
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let file = SwiftLintFile(contents: contents)
        #expect(rule.correct(file: file) == 1)
        #expect(file.contents == "foo(\r    a: bar(\r        1\r    ),\n    b: 2\n)")
    }

    // MARK: - closingTokensThatSkipNewlineAfterComma: rightBrace (multiline)

    @Test
    func rightBraceSkipMultilineDoesNotViolate() throws {
        let contents = """
            foo(
                a: {
                    x in x
                }, b: 2
            )
            """
        let violations = try validate(contents, config: ["allows_single_line": false])
        #expect(violations.isEmpty, "argument ending with `}` must skip newline-after-comma check")
    }

    // MARK: - Helper

    private func validate(_ contents: String, config: [String: Any] = [:]) throws -> [StyleViolation] {
        let rule = try MultilineCallArgumentsRule(configuration: config)
        return rule.validate(file: SwiftLintFile(contents: contents))
    }
}

// MARK: - Linter integration

@Suite(.rulesRegistered)
struct MultilineCallArgumentsLinterTests {
    // MARK: - End-to-end: global indentation through Linter pipeline

    private func makeLinter(file: SwiftLintFile, indentation: IndentationStyle) throws -> CollectedLinter {
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let config = Configuration(
            rulesMode: .onlyConfiguration(["multiline_call_arguments"]),
            allRulesWrapped: [(rule, false)],
            indentation: indentation
        )
        let storage = RuleStorage()
        return Linter(file: file, configuration: config).collect(into: storage)
    }

    @Test
    func linterCorrectionUsesGlobalTabIndentation() throws {
        let file = SwiftLintFile(contents: "foo(a: 1, b: 2)")
        let linter = try makeLinter(file: file, indentation: .tabs)
        let storage = RuleStorage()
        let corrections = linter.correct(using: storage)
        #expect(corrections["multiline_call_arguments"] == 1)
        #expect(file.contents == "foo(\n\ta: 1,\n\tb: 2\n)")
    }
}

// MARK: - Correction regressions

@Suite(.rulesRegistered)
struct MultilineCallArgumentsRegressionTests {
    @Test
    func strandedCommasAreReattachedInEveryMultilineCorrectionPath() throws {
        let cases: [(name: String, contents: String, expected: String)] = [
            (
                name: "full expansion",
                contents: "foo(a: 1\n    , b: 2)",
                expected: "foo(\n    a: 1,\n    b: 2\n)"
            ),
            (
                name: "generic multiline correction",
                contents: "foo(\n    a: 1\n    , b: 2,\n    c: 3\n)",
                expected: "foo(\n    a: 1,\n    b: 2,\n    c: 3\n)"
            ),
            (
                name: "closing parenthesis correction",
                contents: "foo(\n    a: bar(\n        1\n    )\n    , b: 2\n)",
                expected: "foo(\n    a: bar(\n        1\n    ),\n    b: 2\n)"
            ),
        ]
        let rule = try MultilineCallArgumentsRule(configuration: [:])

        for testCase in cases {
            let file = SwiftLintFile(contents: testCase.contents)
            #expect(rule.correct(file: file) == 1, "\(testCase.name)")
            #expect(file.contents == testCase.expected, "\(testCase.name)")
            #expect(rule.correct(file: file) == 0, "\(testCase.name): second pass")
            #expect(file.contents == testCase.expected, "\(testCase.name): idempotency")
        }
    }

    @Test
    func multipleStrandedCommasAreReattachedInOnePass() throws {
        let rule = try MultilineCallArgumentsRule(configuration: [:])
        let file = SwiftLintFile(
            contents: "foo(\n    a: 1\n    , b: 2\n    , c: 3,\n    d: 4\n)"
        )
        let expected = "foo(\n    a: 1,\n    b: 2,\n    c: 3,\n    d: 4\n)"

        #expect(rule.correct(file: file) == 2)
        #expect(file.contents == expected)
        #expect(rule.correct(file: file) == 0)
        #expect(file.contents == expected)
    }

    @Test
    func strandedCommaCorrectionUsesConfiguredTabIndentation() throws {
        let rule = try MultilineCallArgumentsRule(configuration: [:])
        let file = SwiftLintFile(contents: "foo(\n\ta: 1\n\t, b: 2,\n\tc: 3\n)")
        let expected = "foo(\n\ta: 1,\n\tb: 2,\n\tc: 3\n)"

        CurrentRule.$configuration.withValue(GlobalConfiguration(indentation: .tabs)) {
            #expect(rule.correct(file: file) == 1)
            #expect(rule.correct(file: file) == 0)
        }
        #expect(file.contents == expected)
    }

    @Test
    func strandedCommaCorrectionHandlesCRLF() throws {
        let rule = try MultilineCallArgumentsRule(configuration: [:])
        let file = SwiftLintFile(contents: "foo(\r\n    a: 1\r\n    , b: 2,\r\n    c: 3\r\n)")
        let expected = "foo(\r\n    a: 1,\n    b: 2,\r\n    c: 3\r\n)"

        #expect(rule.correct(file: file) == 1)
        #expect(file.contents == expected)
        #expect(rule.correct(file: file) == 0)
        #expect(file.contents == expected)
    }

    @Test
    func parenthesisCommentsSuppressCorrectionAcrossMultilinePaths() throws {
        let cases = [
            "foo(/* full expansion */ a: 1\n    , b: 2)",
            "foo( // generic multiline\n    a: 1\n    , b: 2,\n    c: 3\n)",
            "foo(\n    a: 1\n    , b: 2,\n    c: 3\n    /* before right paren */)",
            "foo(/* closing paren path */\n    a: bar(\n        1\n    )\n    , b: 2)",
        ]
        let rule = try MultilineCallArgumentsRule(configuration: [:])

        for contents in cases {
            let file = SwiftLintFile(contents: contents)
            #expect(!rule.validate(file: file).isEmpty, "Violation must remain: \(contents)")
            #expect(rule.correct(file: file) == 0, "Correction must be skipped: \(contents)")
            #expect(file.contents == contents)
        }
    }

    @Test
    func outerParenthesisCommentDoesNotBlockIndependentInnerCorrection() throws {
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let file = SwiftLintFile(contents: "foo(/* c */ bar(1, 2), baz: 3)")

        #expect(rule.correct(file: file) == 1)
        #expect(file.contents == "foo(/* c */ bar(\n    1,\n    2\n), baz: 3)")
    }

    @Test(.parserDiagnosticsEnabled(true))
    func overlappingNestedCorrectionsPreserveValidSyntaxAcrossPasses() throws {
        let firstPass = "foo(\n    a: 1,\n    b: bar(x: 1, y: 2)\n)"
        let finalPass = "foo(\n    a: 1,\n    b: bar(\n        x: 1,\n        y: 2\n    )\n)"
        let cases = [
            (name: "closing parenthesis", contents: "foo(\n    a: 1\n    , b: bar(x: 1, y: 2))"),
            (name: "full expansion", contents: "foo(a: 1\n    , b: bar(x: 1, y: 2))"),
        ]
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])

        for testCase in cases {
            let file = SwiftLintFile(contents: testCase.contents)
            #expect(file.parserDiagnostics.isEmpty, "\(testCase.name): original syntax")

            for (index, expected) in [firstPass, finalPass].enumerated() {
                #expect(rule.correct(file: file) == 1, "\(testCase.name): pass \(index + 1)")
                #expect(file.contents == expected, "\(testCase.name): pass \(index + 1) contents")
                #expect(file.parserDiagnostics.isEmpty, "\(testCase.name): pass \(index + 1) syntax")
            }

            #expect(rule.correct(file: file) == 0, "\(testCase.name): idempotency")
            #expect(file.contents == finalPass, "\(testCase.name): unchanged after final pass")
            #expect(rule.validate(file: file).isEmpty, "\(testCase.name): no remaining violations")
            #expect(file.parserDiagnostics.isEmpty, "\(testCase.name): final syntax")
        }
    }

    @Test(.parserDiagnosticsEnabled(true))
    func deeplyNestedOverlappingCorrectionsPreserveValidSyntaxAcrossPasses() throws {
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let file = SwiftLintFile(
            contents: "foo(a: 1\n    , b: bar(x: 1, y: baz(p: 1, q: 2)))"
        )
        let expectedPasses = [
            "foo(\n    a: 1,\n    b: bar(x: 1, y: baz(p: 1, q: 2))\n)",
            "foo(\n    a: 1,\n    b: bar(\n        x: 1,\n        y: baz(p: 1, q: 2)\n    )\n)",
            """
            foo(
                a: 1,
                b: bar(
                    x: 1,
                    y: baz(
                        p: 1,
                        q: 2
                    )
                )
            )
            """,
        ]

        for (index, expected) in expectedPasses.enumerated() {
            #expect(rule.correct(file: file) == 1, "pass \(index + 1)")
            #expect(file.contents == expected, "pass \(index + 1) contents")
            #expect(file.parserDiagnostics.isEmpty, "pass \(index + 1) syntax")
        }

        #expect(rule.correct(file: file) == 0)
        #expect(file.contents == expectedPasses.last)
        #expect(rule.validate(file: file).isEmpty)
        #expect(file.parserDiagnostics.isEmpty)
    }

    @Test
    func disabledRegionSkipsNestedCorrections() throws {
        let contents = """
            // swiftlint:disable multiline_call_arguments
            foo(a: 1
                , b: bar(x: 1, y: 2))
            """
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let file = SwiftLintFile(contents: contents)

        #expect(rule.correct(file: file) == 0)
        #expect(file.contents == contents)
    }

    @Test
    func disabledOuterViolationDoesNotSuppressEnabledNestedCorrection() throws {
        let contents = """
            // swiftlint:disable:next multiline_call_arguments
            foo(a: 1, b: bar(
                x: 1, y: 2))
            """
        let expected = """
            // swiftlint:disable:next multiline_call_arguments
            foo(a: 1, b: bar(
                x: 1,
                y: 2
            ))
            """
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let file = SwiftLintFile(contents: contents)

        #expect(rule.correct(file: file) == 1)
        #expect(file.contents == expected)
        #expect(rule.correct(file: file) == 0)
        #expect(file.contents == expected)
    }

    @Test(.parserDiagnosticsEnabled(true))
    func wrappedNestedCorrectionsPreserveValidSyntaxAcrossPasses() throws {
        let cases = [
            (
                name: "member access",
                contents: "foo(a: bar(baz(x: 1, y: 2)).qux, b: 3)",
                firstPass: "foo(\n    a: bar(baz(x: 1, y: 2)).qux,\n    b: 3\n)"
            ),
            (
                name: "subscript",
                contents: "foo(a: bar(baz(x: 1, y: 2))[0], b: 3)",
                firstPass: "foo(\n    a: bar(baz(x: 1, y: 2))[0],\n    b: 3\n)"
            ),
            (
                name: "force unwrap",
                contents: "foo(a: bar(baz(x: 1, y: 2))!, b: 3)",
                firstPass: "foo(\n    a: bar(baz(x: 1, y: 2))!,\n    b: 3\n)"
            ),
            (
                name: "try",
                contents: "foo(a: try bar(baz(x: 1, y: 2)), b: 3)",
                firstPass: "foo(\n    a: try bar(baz(x: 1, y: 2)),\n    b: 3\n)"
            ),
            (
                name: "optional try",
                contents: "foo(a: try? bar(baz(x: 1, y: 2)), b: 3)",
                firstPass: "foo(\n    a: try? bar(baz(x: 1, y: 2)),\n    b: 3\n)"
            ),
            (
                name: "immediately called closure",
                contents: "foo(a: { bar(baz(x: 1, y: 2)) }(), b: 3)",
                firstPass: "foo(\n    a: { bar(baz(x: 1, y: 2)) }(),\n    b: 3\n)"
            ),
        ]
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])

        for testCase in cases {
            let file = SwiftLintFile(contents: testCase.contents)
            #expect(file.parserDiagnostics.isEmpty, "\(testCase.name): original syntax")
            #expect(rule.correct(file: file) == 1, "\(testCase.name): first pass")
            #expect(file.contents == testCase.firstPass, "\(testCase.name): first pass contents")
            #expect(file.parserDiagnostics.isEmpty, "\(testCase.name): first pass syntax")

            #expect(rule.correct(file: file) == 1, "\(testCase.name): second pass")
            #expect(file.parserDiagnostics.isEmpty, "\(testCase.name): second pass syntax")
            #expect(rule.validate(file: file).isEmpty, "\(testCase.name): no remaining violations")
            #expect(rule.correct(file: file) == 0, "\(testCase.name): idempotency")
        }
    }

    @Test(.parserDiagnosticsEnabled(true))
    func nonOverlappingNestedCorrectionsAreAppliedInOnePass() throws {
        let contents = """
            foo(
                a: bar(x: 1, y: 2),
                b: 3, c: 4
            )
            """
        let expected = """
            foo(
                a: bar(
                    x: 1,
                    y: 2
                ),
                b: 3,
                c: 4
            )
            """
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let file = SwiftLintFile(contents: contents)

        #expect(rule.correct(file: file) == 2)
        #expect(file.contents == expected)
        #expect(file.parserDiagnostics.isEmpty)
        #expect(rule.validate(file: file).isEmpty)
        #expect(rule.correct(file: file) == 0)
        #expect(file.contents == expected)
    }

    @Test(.parserDiagnosticsEnabled(true))
    func disabledOuterViolationOnLongLineDoesNotOverlapNestedCorrection() throws {
        let longValue = String(repeating: "a", count: 1100)
        let contents = """
            // swiftlint:disable:next multiline_call_arguments
            foo(a: "\(longValue)", b: bar(
                x: 1, y: 2))
            """
        let expected = """
            // swiftlint:disable:next multiline_call_arguments
            foo(a: "\(longValue)", b: bar(
                x: 1,
                y: 2
            ))
            """
        let rule = try MultilineCallArgumentsRule(configuration: ["allows_single_line": false])
        let file = SwiftLintFile(contents: contents)

        #expect(rule.correct(file: file) == 1)
        #expect(file.contents == expected)
        #expect(file.parserDiagnostics.isEmpty)
        #expect(rule.correct(file: file) == 0)
        #expect(file.contents == expected)
        #expect(file.parserDiagnostics.isEmpty)
    }
}
