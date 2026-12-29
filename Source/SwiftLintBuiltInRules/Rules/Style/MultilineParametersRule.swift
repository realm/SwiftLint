import Foundation
import SourceKittenFramework
import SwiftLintCore
import SwiftSyntax

@SwiftSyntaxRule(correctable: true, optIn: true)
struct MultilineParametersRule: Rule {
    var configuration = MultilineParametersConfiguration()

    enum Reason {
        static let singleLineMultipleParametersNotAllowed =
            "Single-line functions with multiple parameters are not allowed"

        static func tooManyParametersOnSingleLine(max: Int) -> String {
            "Too many parameters on a single line (max: \(max))"
        }

        static let eachParameterMustStartOnOwnLine =
            "In multi-line functions, each parameter must start on its own line"
    }

    static let description = RuleDescription(
        identifier: "multiline_parameters",
        name: "Multiline Parameters",
        description: "Function, method, and initializer parameters should be either on the same line or one per line",
        kind: .style,
        nonTriggeringExamples: MultilineParametersRuleExamples.nonTriggeringExamples,
        triggeringExamples: MultilineParametersRuleExamples.triggeringExamples,
        corrections: MultilineParametersRuleExamples.corrections
    )
}

private extension MultilineParametersRule {
    final class Visitor: ViolationsSyntaxVisitor<ConfigurationType> {
        private var lineCache: [Int: Int] = [:]
        private lazy var disabledRegions = file.regions()
            .filter { $0.areRulesDisabled(ruleIDs: MultilineParametersRule.description.allIdentifiers) }

        override init(configuration: ConfigurationType, file: SwiftLintFile) {
            super.init(configuration: configuration, file: file)
            lineCache.reserveCapacity(64)
        }

        override func visitPost(_ node: FunctionDeclSyntax) {
            violations.append(
                contentsOf: violations(for: node.signature, declNode: node)
            )
        }

        override func visitPost(_ node: InitializerDeclSyntax) {
            violations.append(
                contentsOf: violations(for: node.signature, declNode: node)
            )
        }

        private func violations(
            for signature: FunctionSignatureSyntax,
            declNode: some SyntaxProtocol,
            includeCorrection: Bool = true
        ) -> [ReasonedRuleViolation] {
            let parameters = Array(signature.parameterClause.parameters)
            guard parameters.count > 1 else { return [] }

            let parameterPositions = parameters.map(\.positionAfterSkippingLeadingTrivia)
            let firstLine = line(for: parameterPositions[0])
            let allOnSameLine = parameterPositions.allSatisfy { line(for: $0) == firstLine }

            if allOnSameLine {
                let position: AbsolutePosition
                let reason: String
                if !configuration.allowsSingleLine {
                    position = parameterPositions[1]
                    reason = Reason.singleLineMultipleParametersNotAllowed
                } else if let max = configuration.maxNumberOfSingleLineParameters,
                          parameterPositions.count > max {
                    position = parameterPositions[max]
                    reason = Reason.tooManyParametersOnSingleLine(max: max)
                } else {
                    return []
                }

                let correction = includeCorrection
                    ? fullExpansionCorrection(
                        parameters: parameters,
                        parameterClause: signature.parameterClause,
                        declNode: declNode
                    )
                    : nil
                return [
                    ReasonedRuleViolation(
                        position: position,
                        reason: reason,
                        correction: correction
                    ),
                ]
            }

            return multilineViolations(
                parameters: parameters,
                parameterClause: signature.parameterClause,
                declNode: declNode,
                includeCorrection: includeCorrection
            )
        }

        private func multilineViolations(
            parameters: [FunctionParameterSyntax],
            parameterClause: FunctionParameterClauseSyntax,
            declNode: some SyntaxProtocol,
            includeCorrection: Bool
        ) -> [ReasonedRuleViolation] {
            var result: [ReasonedRuleViolation] = []
            var correction: ReasonedRuleViolation.ViolationCorrection?

            for index in parameters.indices.dropLast() {
                let current = parameters[index]
                let next = parameters[index + 1]
                let currentLine = line(for: current.positionAfterSkippingLeadingTrivia)
                let nextPosition = next.positionAfterSkippingLeadingTrivia
                let nextLine = line(for: nextPosition)

                if currentLine == nextLine {
                    if result.isEmpty, includeCorrection {
                        correction = fullExpansionCorrection(
                            parameters: parameters,
                            parameterClause: parameterClause,
                            declNode: declNode
                        )
                    }
                    result.append(
                        ReasonedRuleViolation(
                            position: nextPosition,
                            reason: Reason.eachParameterMustStartOnOwnLine,
                            correction: correction
                        )
                    )
                    correction = nil
                }
            }
            return result
        }

        private func normalizedText(parameter: FunctionParameterSyntax) -> String {
            parameter.description.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\r\n", with: "\n")
                .replacingOccurrences(of: "\r", with: "\n")
        }

        private func commaSeparatedText(
            parameter: FunctionParameterSyntax,
            forceComma: Bool,
            targetIndent: String
        ) -> String {
            var text = normalizedText(parameter: parameter)
            let hasSourceComma = parameter.trailingComma.map { $0.presence != .missing } ?? false
            if hasSourceComma {
                while let last = text.last, last.isWhitespace || last == "," {
                    text.removeLast()
                }
            }
            if forceComma || hasSourceComma {
                text += ","
            }
            return reindent(
                text,
                from: rawIndent(for: parameter),
                to: targetIndent
            )
        }

        private func reindent(_ text: String, from sourceIndent: String, to targetIndent: String) -> String {
            guard sourceIndent != targetIndent else { return text }
            var lines = text.components(separatedBy: "\n")
            guard lines.count > 1 else { return text }

            let addition: String
            let removal: String
            if targetIndent.hasPrefix(sourceIndent) {
                addition = String(targetIndent.dropFirst(sourceIndent.count))
                removal = ""
            } else if sourceIndent.hasPrefix(targetIndent) {
                addition = ""
                removal = String(sourceIndent.dropFirst(targetIndent.count))
            } else {
                addition = targetIndent
                removal = sourceIndent
            }

            for index in lines.indices.dropFirst() {
                if lines[index].hasPrefix(removal) {
                    lines[index].removeFirst(removal.count)
                }
                lines[index] = addition + lines[index]
            }
            return lines.joined(separator: "\n")
        }

        private func fullExpansionCorrection(
            parameters: [FunctionParameterSyntax],
            parameterClause: FunctionParameterClauseSyntax,
            declNode: some SyntaxProtocol
        ) -> ReasonedRuleViolation.ViolationCorrection? {
            guard
                parameterClause.leftParen.presence != .missing,
                parameterClause.rightParen.presence != .missing,
                !parameterClause.hasComments,
                !shouldSuppressCorrection(for: declNode)
            else { return nil }

            let baseIndent = baseIndent(for: declNode)
            let indent = baseIndent + oneLevel

            let paramLines = parameters.enumerated().map { index, param -> String in
                let paramText = commaSeparatedText(
                    parameter: param,
                    forceComma: index < parameters.count - 1,
                    targetIndent: indent
                )
                return indent + paramText
            }

            return ReasonedRuleViolation.ViolationCorrection(
                start: parameterClause.leftParen.endPositionBeforeTrailingTrivia,
                end: parameterClause.rightParen.endPositionBeforeTrailingTrivia,
                replacement: "\n" + (paramLines + [baseIndent + ")"]).joined(separator: "\n")
            )
        }

        private func shouldSuppressCorrection(for declNode: some SyntaxProtocol) -> Bool {
            let declStart = declNode.positionAfterSkippingLeadingTrivia
            let declEnd = declNode.endPositionBeforeTrailingTrivia

            func isInsideParameterClause(of signature: FunctionSignatureSyntax) -> Bool {
                let parameterClause = signature.parameterClause
                return parameterClause.positionAfterSkippingLeadingTrivia <= declStart &&
                    declEnd <= parameterClause.endPositionBeforeTrailingTrivia
            }

            var node = Syntax(declNode)
            while let parent = node.parent {
                if let function = parent.as(FunctionDeclSyntax.self),
                   isInsideParameterClause(of: function.signature),
                   hasCorrectableViolation(for: function.signature, declNode: function) {
                    return true
                }
                if let initializer = parent.as(InitializerDeclSyntax.self),
                   isInsideParameterClause(of: initializer.signature),
                   hasCorrectableViolation(for: initializer.signature, declNode: initializer) {
                    return true
                }
                node = parent
            }
            return false
        }

        private func hasCorrectableViolation(
            for signature: FunctionSignatureSyntax,
            declNode: some SyntaxProtocol
        ) -> Bool {
            guard
                signature.parameterClause.leftParen.presence != .missing,
                signature.parameterClause.rightParen.presence != .missing,
                !signature.parameterClause.hasComments
            else { return false }
            return violations(for: signature, declNode: declNode, includeCorrection: false).contains { violation in
                let location = Location(file: file, position: violation.position)
                return !disabledRegions.contains { $0.contains(location) }
            }
        }

        private var indentationStyle: IndentationStyle {
            CurrentRule.configuration?.indentation ?? .default
        }

        private var oneLevel: String {
            indentationStyle.indentationString
        }

        private func rawIndent(for node: some SyntaxProtocol) -> String {
            let lineNumber = line(for: node.positionAfterSkippingLeadingTrivia)
            guard lineNumber > 0, lineNumber <= file.lines.count else { return "" }
            return String(file.lines[lineNumber - 1].content.prefix { $0.isWhitespace && $0 != "\r" })
        }

        private func baseIndent(for node: some SyntaxProtocol) -> String {
            let rawIndent = rawIndent(for: node)
            let style = indentationStyle
            return style.indentation(for: style.levelCount(in: rawIndent))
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

private extension FunctionParameterClauseSyntax {
    var hasComments: Bool {
        tokens(viewMode: .sourceAccurate).contains { token in
            token.leadingTrivia.containsComments ||
                (token != rightParen && token.trailingTrivia.containsComments)
        }
    }
}
