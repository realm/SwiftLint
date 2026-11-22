import Foundation
import SourceKittenFramework
import SwiftLintCore
import SwiftSyntax

// swiftlint:disable file_length

@SwiftSyntaxRule(correctable: true, optIn: true)
struct MultilineCallArgumentsRule: Rule {
    var configuration = MultilineCallArgumentsConfiguration()

    enum Reason {
        static let singleLineMultipleArgumentsNotAllowed =
            "Single-line calls with multiple arguments are not allowed"

        static func tooManyArgumentsOnSingleLine(max: Int) -> String {
            "Too many arguments on a single line (max: \(max))"
        }

        static let eachArgumentMustStartOnOwnLine =
            "In multi-line calls, each argument must start on its own line"

        static let newlineRequiredAfterCommaInMultilineCall =
            "In multi-line calls, a newline is required after each comma"
    }

    static let description = RuleDescription(
        identifier: "multiline_call_arguments",
        name: "Multiline Call Arguments",
        description: """
        Enforces one-argument-per-line for multi-line calls and requires a newline after commas \
        when arguments are split across lines;
        optionally limits or forbids multi-argument single-line calls via configuration.
        """,
        rationale: """
        Keeping each argument on its own line in multi-line calls improves readability and
        reduces merge conflicts. Requiring a newline after commas makes the call's structure
        immediately visible and avoids ambiguous layouts where arguments appear to share a line.
        """,
        kind: .style,
        nonTriggeringExamples: MultilineCallArgumentsRuleExamples.nonTriggeringExamples,
        triggeringExamples: MultilineCallArgumentsRuleExamples.triggeringExamples,
        corrections: MultilineCallArgumentsRuleExamples.corrections
    )
}

private extension MultilineCallArgumentsRule {
    /// A rule correction paired with the UTF-8 range used for overlap resolution.
    struct Correction {
        let ruleCorrection: ReasonedRuleViolation.ViolationCorrection
        let utf8Range: Range<Int>

        init(
            start: AbsolutePosition,
            end: AbsolutePosition,
            replacement: String
        ) {
            ruleCorrection = ReasonedRuleViolation.ViolationCorrection(
                start: start,
                end: end,
                replacement: replacement
            )
            utf8Range = start.utf8Offset..<end.utf8Offset
        }
    }

    /// A violation retained with its correction range until file traversal finishes.
    struct TrackedViolation {
        var violation: ReasonedRuleViolation
        let correctionUTF8Range: Range<Int>?
    }

    typealias IndexedCorrection = (index: Int, utf8Range: Range<Int>)

    final class Visitor: ViolationsSyntaxVisitor<ConfigurationType> {
        /// Cache line lookups by utf8Offset (stable, cheap key)
        private var lineCache: [Int: Int] = [:]
        private var trackedViolations: [TrackedViolation] = []

        private lazy var disabledRegions = file.regions()
            .filter { $0.areRulesDisabled(ruleIDs: MultilineCallArgumentsRule.description.allIdentifiers) }

        private static let closingTokensThatSkipNewlineAfterComma: [TokenKind] = [.rightBrace, .rightSquare]

        override init(configuration: ConfigurationType, file: SwiftLintFile) {
            super.init(configuration: configuration, file: file)

            // Most files trigger O(10–100) unique line lookups for this rule.
            // Reserving a small initial capacity reduces rehashing; it is NOT a hard limit.
            lineCache.reserveCapacity(64)
        }

        override func visitPost(_ node: FunctionCallExprSyntax) {
            guard node.arguments.count > 1 else { return }

            // Ignore calls that are part of pattern-matching syntax (patterns only, not bodies).
            guard !node.isInPatternMatchingPatternPosition else { return }

            let arguments = Array(node.arguments)
            trackedViolations.append(
                contentsOf: violations(
                    argumentPositions: arguments.map(\.positionAfterSkippingLeadingTrivia),
                    arguments: arguments,
                    callNode: node
                )
            )
        }

        override func visitPost(_: SourceFileSyntax) {
            // Remove disabled corrections first so they cannot suppress enabled nested corrections.
            removeDisabledCorrections()
            removeOverlappingCorrections()
            violations = trackedViolations.map(\.violation)
        }

        private func isEnabled(at position: AbsolutePosition) -> Bool {
            let location = Location(file: file, position: position)
            return !disabledRegions.contains { $0.contains(location) }
        }

        /// Keeps disabled violations visible without sending their corrections to the correction engine.
        private func removeDisabledCorrections() {
            for index in trackedViolations.indices {
                let tracked = trackedViolations[index]
                guard tracked.violation.correction != nil else { continue }
                if tracked.correctionUTF8Range == nil || !isEnabled(at: tracked.violation.position) {
                    trackedViolations[index].violation = removingCorrection(from: tracked.violation)
                }
            }
        }

        /// Keeps independent corrections and removes only those intersecting an accepted correction.
        private func removeOverlappingCorrections() {
            let sortedCorrections: [IndexedCorrection] = trackedViolations.enumerated()
                .compactMap { index, tracked in
                    guard tracked.violation.correction != nil,
                          let range = tracked.correctionUTF8Range else { return nil }
                    return (index: index, utf8Range: range)
                }
                .sorted(by: correctionPrecedes)

            var lastAcceptedEnd = Int.min
            for correction in sortedCorrections {
                guard correction.utf8Range.lowerBound >= lastAcceptedEnd else {
                    let violation = trackedViolations[correction.index].violation
                    trackedViolations[correction.index].violation = removingCorrection(from: violation)
                    continue
                }
                lastAcceptedEnd = correction.utf8Range.upperBound
            }
        }

        /// Sorts by start offset, then by descending end offset so outer corrections win.
        /// Children are visited first, so the later entry wins when ranges are identical.
        private func correctionPrecedes(_ lhs: IndexedCorrection, _ rhs: IndexedCorrection) -> Bool {
            if lhs.utf8Range.lowerBound == rhs.utf8Range.lowerBound {
                if lhs.utf8Range.upperBound == rhs.utf8Range.upperBound {
                    return lhs.index > rhs.index
                }
                return lhs.utf8Range.upperBound > rhs.utf8Range.upperBound
            }
            return lhs.utf8Range.lowerBound < rhs.utf8Range.lowerBound
        }

        private func removingCorrection(from violation: ReasonedRuleViolation) -> ReasonedRuleViolation {
            ReasonedRuleViolation(
                position: violation.position,
                reason: violation.reason,
                severity: violation.severity,
                correction: nil
            )
        }

        private func trackedViolation(
            position: AbsolutePosition,
            reason: String,
            correction: Correction?
        ) -> TrackedViolation {
            TrackedViolation(
                violation: ReasonedRuleViolation(
                    position: position,
                    reason: reason,
                    correction: correction?.ruleCorrection
                ),
                correctionUTF8Range: correction?.utf8Range
            )
        }

        private func violations(
            argumentPositions: [AbsolutePosition],
            arguments: [LabeledExprSyntax],
            callNode: FunctionCallExprSyntax
        ) -> [TrackedViolation] {
            guard let firstPosition = argumentPositions.first else { return [] }

            let firstLine = line(for: firstPosition)
            let allOnSameLine = argumentPositions.allSatisfy { line(for: $0) == firstLine }

            if allOnSameLine {
                let position: AbsolutePosition
                let reason: String
                if !configuration.allowsSingleLine {
                    position = argumentPositions[1]
                    reason = Reason.singleLineMultipleArgumentsNotAllowed
                } else if let max = configuration.maxNumberOfSingleLineParameters,
                          argumentPositions.count > max {
                    position = argumentPositions[max]
                    reason = Reason.tooManyArgumentsOnSingleLine(max: max)
                } else {
                    return []
                }

                return [
                    trackedViolation(
                        position: position,
                        reason: reason,
                        correction: correctSingleLine(
                            arguments: arguments,
                            callNode: callNode,
                            canAutoCorrect: canAutoCorrect(arguments: arguments, callNode: callNode)
                        )
                    ),
                ]
            }

            guard let violation = fullExpansionViolation(
                arguments: arguments,
                callNode: callNode
            ) else {
                return multilineViolations(
                    arguments: arguments,
                    callNode: callNode
                )
            }
            return [violation]
        }

        private func fullExpansionViolation(
            arguments: [LabeledExprSyntax],
            callNode: FunctionCallExprSyntax
        ) -> TrackedViolation? {
            guard
                arguments.count == 2,
                let rightParen = callNode.rightParen,
                let comma = arguments[0].trailingComma, comma.presence != .missing,
                !endsWithClosingToken(argument: arguments[0])
            else { return nil }

            let first = arguments[0]
            let second = arguments[1]
            let callStartLine = line(for: callNode.positionAfterSkippingLeadingTrivia)
            let firstStartLine = line(for: startPosition(of: first))
            let secondStart = startPosition(of: second)
            let secondStartLine = line(for: secondStart)
            let commaLine = line(for: comma.positionAfterSkippingLeadingTrivia)

            guard firstStartLine == callStartLine,
                  commaLine == secondStartLine,
                  firstStartLine != secondStartLine,
                  line(for: rightParen.positionAfterSkippingLeadingTrivia) == secondStartLine else { return nil }

            let canCorrect = canAutoCorrect(arguments: arguments, callNode: callNode)
            return trackedViolation(
                position: secondStart,
                reason: Reason.newlineRequiredAfterCommaInMultilineCall,
                correction: canCorrect ? correctFullyExpanded(
                    firstArgument: first,
                    lastArgument: second,
                    rightParen: rightParen,
                    baseIndent: baseIndent(for: callNode)
                ) : nil
            )
        }

        private func multilineViolations(
            arguments: [LabeledExprSyntax],
            callNode: FunctionCallExprSyntax
        ) -> [TrackedViolation] {
            var result: [TrackedViolation] = []
            let canCorrect = canAutoCorrect(arguments: arguments, callNode: callNode)
            let baseIndent = canCorrect ? baseIndent(for: callNode) : ""
            for index in arguments.indices.dropLast() {
                let currentArgument = arguments[index]
                let next = arguments[index + 1]

                guard let comma = currentArgument.trailingComma, comma.presence != .missing else { continue }

                let currentStartLine = line(for: startPosition(of: currentArgument))
                let nextStart = startPosition(of: next)
                let nextStartLine = line(for: nextStart)

                if currentStartLine == nextStartLine {
                    let correction: Correction? = if canCorrect {
                        correctNewlineAndIndent(
                            start: currentArgument.endPositionBeforeTrailingTrivia,
                            end: nextStart,
                            baseIndent: baseIndent
                        )
                    } else {
                        nil
                    }
                    result.append(
                        trackedViolation(
                            position: nextStart,
                            reason: Reason.eachArgumentMustStartOnOwnLine,
                            correction: correction
                        )
                    )
                } else if !endsWithClosingToken(argument: currentArgument) {
                    let commaLine = line(for: comma.positionAfterSkippingLeadingTrivia)
                    guard commaLine == nextStartLine else { continue }

                    let correction: Correction? = if !canCorrect {
                        nil
                    } else if let rightParen = callNode.rightParen,
                              index == arguments.count - 2,
                              line(for: rightParen.positionAfterSkippingLeadingTrivia) == nextStartLine {
                        correctCloseParen(
                            currentArgument: currentArgument,
                            lastArgument: next,
                            rightParen: rightParen,
                            baseIndent: baseIndent
                        )
                    } else {
                        correctNewlineAfterComma(
                            argument: currentArgument,
                            end: nextStart,
                            baseIndent: baseIndent
                        )
                    }

                    result.append(
                        trackedViolation(
                            position: nextStart,
                            reason: Reason.newlineRequiredAfterCommaInMultilineCall,
                            correction: correction
                        )
                    )
                }
            }
            return result
        }

        private func correctNewlineAndIndent(
            start: AbsolutePosition,
            end: AbsolutePosition,
            baseIndent: String
        ) -> Correction {
            Correction(
                start: start,
                end: end,
                replacement: "\n" + (baseIndent + oneLevel)
            )
        }

        private func correctNewlineAfterComma(
            argument: LabeledExprSyntax,
            end: AbsolutePosition,
            baseIndent: String
        ) -> Correction {
            Correction(
                start: argument.expression.endPositionBeforeTrailingTrivia,
                end: end,
                replacement: ",\n" + (baseIndent + oneLevel)
            )
        }

        private func normalizedText(argument: LabeledExprSyntax) -> String {
            argument.description.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\r\n", with: "\n")
                .replacingOccurrences(of: "\r", with: "\n")
        }

        private func commaSeparatedText(argument: LabeledExprSyntax, forceComma: Bool) -> String {
            var text = normalizedText(argument: argument)
            let hasSourceComma = argument.trailingComma.map { $0.presence != .missing } ?? false
            if hasSourceComma {
                while let last = text.last, last.isWhitespace || last == "," {
                    text.removeLast()
                }
            }
            if forceComma || hasSourceComma {
                text += ","
            }
            return text.indent(
                by: oneLevel,
                skipFirst: true,
                skipEmptyLines: false
            )
        }

        private func correctCloseParen(
            currentArgument: LabeledExprSyntax,
            lastArgument: LabeledExprSyntax,
            rightParen: TokenSyntax,
            baseIndent: String
        ) -> Correction {
            let lastArgumentText = commaSeparatedText(argument: lastArgument, forceComma: false)

            return Correction(
                start: currentArgument.expression.endPositionBeforeTrailingTrivia,
                end: rightParen.positionAfterSkippingLeadingTrivia,
                replacement: ",\n" + baseIndent + oneLevel + lastArgumentText + "\n" + baseIndent
            )
        }

        private func correctFullyExpanded(
            firstArgument: LabeledExprSyntax,
            lastArgument: LabeledExprSyntax,
            rightParen: TokenSyntax,
            baseIndent: String
        ) -> Correction {
            let indent = baseIndent + oneLevel
            let first = commaSeparatedText(argument: firstArgument, forceComma: true)
            let last = commaSeparatedText(argument: lastArgument, forceComma: false)

            return Correction(
                start: firstArgument.position,
                end: rightParen.endPositionBeforeTrailingTrivia,
                replacement: "\n" + indent + first + "\n" + indent + last
                + "\n" + baseIndent + ")"
            )
        }

        private func correctSingleLine(
            arguments: [LabeledExprSyntax],
            callNode: FunctionCallExprSyntax,
            canAutoCorrect: Bool
        ) -> Correction? {
            guard
                let firstArgument = arguments.first,
                canAutoCorrect,
                let rightParen = callNode.rightParen
            else { return nil }

            let baseIndent = baseIndent(for: callNode)
            let indent = baseIndent + oneLevel

            let argLines = arguments.enumerated().map { index, arg -> String in
                let argText = commaSeparatedText(argument: arg, forceComma: index < arguments.count - 1)
                return indent + argText
            }

            return Correction(
                start: firstArgument.position,
                end: rightParen.endPositionBeforeTrailingTrivia,
                replacement: "\n" + (argLines + [baseIndent + ")"]).joined(separator: "\n")
            )
        }

        private var indentationStyle: IndentationStyle {
            CurrentRule.configuration?.indentation ?? .default
        }

        private var oneLevel: String {
            indentationStyle.indentationString
        }

        private func endsWithClosingToken(argument: LabeledExprSyntax) -> Bool {
            guard let lastToken = argument.expression.lastToken(viewMode: .sourceAccurate) else { return false }
            return Self.closingTokensThatSkipNewlineAfterComma.contains(lastToken.tokenKind)
        }

        private func baseIndent(for callNode: FunctionCallExprSyntax) -> String {
            let lineNumber = line(for: callNode.positionAfterSkippingLeadingTrivia)
            guard lineNumber > 0, lineNumber <= file.lines.count else { return "" }
            let rawIndent = String(file.lines[lineNumber - 1].content.prefix(while: { $0.isWhitespace && $0 != "\r" }))
            let style = indentationStyle
            return style.indentation(for: style.levelCount(in: rawIndent))
        }

        private func canAutoCorrect(
            arguments: [LabeledExprSyntax],
            callNode: FunctionCallExprSyntax
        ) -> Bool {
            !arguments.contains(where: \.hasComments) && !callNode.hasCommentsAroundArguments
        }

        private func startPosition(of argument: LabeledExprSyntax) -> AbsolutePosition {
            if let label = argument.label, label.presence != .missing {
                label.positionAfterSkippingLeadingTrivia
            } else {
                argument.expression.positionAfterSkippingLeadingTrivia
            }
        }

        private func line(for position: AbsolutePosition) -> Int {
            let key = position.utf8Offset
            if let cached = lineCache[key] { return cached }
            let line = locationConverter.location(for: position).line
            lineCache[key] = line
            return line
        }
    }
}

private extension LabeledExprSyntax {
    var hasComments: Bool {
        tokens(viewMode: .sourceAccurate).contains { token in
            token.leadingTrivia.containsComments || token.trailingTrivia.containsComments
        }
    }
}

private extension FunctionCallExprSyntax {
    var hasCommentsAroundArguments: Bool {
        leftParen?.trailingTrivia.containsComments == true ||
            rightParen?.leadingTrivia.containsComments == true
    }

    /// Returns `true` when this call (or a call containing this call) appears inside a
    /// pattern-matching pattern (`if case`, `switch case`, `for case`, `catch`),
    /// where SwiftSyntax wraps expressions in `ExpressionPatternSyntax`.
    /// Walks up through intermediate call/argument nodes to detect nesting.
    var isInPatternMatchingPatternPosition: Bool {
        var node = Syntax(self)
        while let parent = node.parent {
            if parent.is(ExpressionPatternSyntax.self) {
                return true
            }
            if parent.is(LabeledExprSyntax.self) || parent.is(LabeledExprListSyntax.self)
                || parent.is(FunctionCallExprSyntax.self) {
                node = parent
                continue
            }
            if parent.is(DeclSyntax.self) {
                return false
            }
            return false
        }
        return false
    }
}
