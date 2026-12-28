import SwiftSyntax

@SwiftSyntaxRule(correctable: true, optIn: true)
struct TestCaseAccessibilityRule: Rule {
    var configuration = TestCaseAccessibilityConfiguration()

    static let description = RuleDescription(
        identifier: "test_case_accessibility",
        name: "Test Case Accessibility",
        description: "Test cases should only contain private non-test members",
        kind: .lint,
        nonTriggeringExamples: TestCaseAccessibilityRuleExamples.nonTriggeringExamples,
        triggeringExamples: TestCaseAccessibilityRuleExamples.triggeringExamples,
        corrections: TestCaseAccessibilityRuleExamples.corrections
    )
}

private extension TestCaseAccessibilityRule {
    final class Visitor: ViolationsSyntaxVisitor<ConfigurationType> {
        override var skippableDeclarations: [any DeclSyntaxProtocol.Type] { .all }

        override func visitPost(_ node: ClassDeclSyntax) {
            guard !configuration.testParentClasses.isDisjoint(with: node.inheritedTypes) else {
                return
            }
            violations.append(
                contentsOf: XCTestClassVisitor(configuration: configuration, file: file)
                    .walk(tree: node.memberBlock, handler: \.violations)
            )
        }
    }

    final class XCTestClassVisitor: ViolationsSyntaxVisitor<ConfigurationType> {
        override var skippableDeclarations: [any DeclSyntaxProtocol.Type] { .all }

        override func visitPost(_ node: VariableDeclSyntax) {
            guard !node.modifiers.containsPrivateOrFileprivate(),
                  !XCTestHelpers.isXCTestVariable(node) else {
                return
            }

            for binding in node.bindings {
                guard let pattern = binding.pattern.as(IdentifierPatternSyntax.self),
                      case let name = pattern.identifier.text,
                      !configuration.allowedPrefixes.contains(where: name.hasPrefix) else {
                    continue
                }

                violations.append(
                    violation(at: node.bindingSpecifier,
                              modifiers: node.modifiers,
                              keyword: node.bindingSpecifier)
                )
                return
            }
        }

        override func visitPost(_ node: FunctionDeclSyntax) {
            guard hasViolation(modifiers: node.modifiers, identifierToken: node.name),
                  !XCTestHelpers.isXCTestFunction(node) else {
                return
            }

            violations.append(
                violation(at: node.firstToken(viewMode: .sourceAccurate),
                          modifiers: node.modifiers,
                          keyword: node.funcKeyword)
            )
        }

        override func visitPost(_ node: ClassDeclSyntax) {
            if hasViolation(modifiers: node.modifiers, identifierToken: node.name) {
                violations.append(
                    violation(at: node.classKeyword, modifiers: node.modifiers, keyword: node.classKeyword)
                )
            }
        }

        override func visitPost(_ node: EnumDeclSyntax) {
            if hasViolation(modifiers: node.modifiers, identifierToken: node.name) {
                violations.append(
                    violation(at: node.enumKeyword, modifiers: node.modifiers, keyword: node.enumKeyword)
                )
            }
        }

        override func visitPost(_ node: StructDeclSyntax) {
            if hasViolation(modifiers: node.modifiers, identifierToken: node.name) {
                violations.append(
                    violation(at: node.structKeyword, modifiers: node.modifiers, keyword: node.structKeyword)
                )
            }
        }

        override func visitPost(_ node: ActorDeclSyntax) {
            if hasViolation(modifiers: node.modifiers, identifierToken: node.name) {
                violations.append(
                    violation(at: node.actorKeyword, modifiers: node.modifiers, keyword: node.actorKeyword)
                )
            }
        }

        override func visitPost(_ node: TypeAliasDeclSyntax) {
            if hasViolation(modifiers: node.modifiers, identifierToken: node.name) {
                violations.append(
                    violation(at: node.typealiasKeyword, modifiers: node.modifiers, keyword: node.typealiasKeyword)
                )
            }
        }

        /// Makes the declaration private. Other access-level modifiers, including setter ones like
        /// `private(set)`, are dropped, and `private` goes after any attributes.
        private func violation(at token: TokenSyntax?,
                               modifiers: DeclModifierListSyntax,
                               keyword: TokenSyntax) -> ReasonedRuleViolation {
            let keywordPosition = keyword.positionAfterSkippingLeadingTrivia
            let kept = modifiers.filter { $0.asAccessLevelModifier == nil }.map(\.trimmedDescription)
            return ReasonedRuleViolation(
                position: token?.positionAfterSkippingLeadingTrivia ?? keywordPosition,
                correction: .init(
                    start: modifiers.first?.positionAfterSkippingLeadingTrivia ?? keywordPosition,
                    end: keywordPosition,
                    replacement: (["private"] + kept).joined(separator: " ") + " "
                )
            )
        }

        private func hasViolation(modifiers: DeclModifierListSyntax, identifierToken: TokenSyntax) -> Bool {
               !modifiers.containsPrivateOrFileprivate()
            && !configuration.allowedPrefixes.contains(where: identifierToken.text.hasPrefix)
        }
    }
}

private extension ClassDeclSyntax {
    var inheritedTypes: [String] {
        inheritanceClause?.inheritedTypes.compactMap { type in
            type.type.as(IdentifierTypeSyntax.self)?.name.text
        } ?? []
    }
}

private enum XCTestHelpers {
    private static let testVariableNames: Set = [
        "allTests"
    ]

    static func isXCTestFunction(_ function: FunctionDeclSyntax) -> Bool {
        guard !function.modifiers.contains(keyword: .override) else {
            return true
        }

        return !function.modifiers.containsStaticOrClass &&
        function.name.text.hasPrefix("test") &&
        function.signature.parameterClause.parameters.isEmpty
    }

    static func isXCTestVariable(_ variable: VariableDeclSyntax) -> Bool {
        guard !variable.modifiers.contains(keyword: .override) else {
            return true
        }

        return
            variable.modifiers.containsStaticOrClass &&
            variable.bindings
                .compactMap { $0.pattern.as(IdentifierPatternSyntax.self)?.identifier.text }
                .allSatisfy(testVariableNames.contains)
    }
}
