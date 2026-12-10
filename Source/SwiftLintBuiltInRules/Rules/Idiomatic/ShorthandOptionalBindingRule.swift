import SwiftLintCore
import SwiftSyntax

@SwiftSyntaxRule(explicitRewriter: true, optIn: true)
struct ShorthandOptionalBindingRule: Rule {
    var configuration = SeverityConfiguration<Self>(.warning)

    static let description = RuleDescription(
        identifier: "shorthand_optional_binding",
        name: "Shorthand Optional Binding",
        description: "Use shorthand syntax for optional binding",
        kind: .idiomatic,
        minSwiftVersion: .fiveDotSeven,
        nonTriggeringExamples: #examples([
            """
                if let i {}
                if let i = a {}
                guard let i = f() else {}
                if var i = i() {}
                if let i = i as? Foo {}
                guard let `self` = self else {}
                while var i { i = nil }
                """,
            """
                if let i,
                   var i = a,
                   j > 0 {}
                """.asExample(excludeFromDocumentation: true),
        ]),
        triggeringExamples: #examples([
            """
                if ↓let i = i {}
                if ↓let self = self {}
                if ↓var `self` = `self` {}
                if i > 0, ↓let j = j {}
                if ↓let i = i, ↓var j = j {}
                """,
            """
                if ↓let i = i,
                   ↓var j = j,
                   j > 0 {}
                """.asExample(excludeFromDocumentation: true),
            """
                guard ↓let i = i else {}
                guard ↓let self = self else {}
                guard ↓var `self` = `self` else {}
                guard i > 0, ↓let j = j else {}
                guard ↓let i = i, ↓var j = j else {}
                """,
            """
                while ↓var i = i { i = nil }
                """,
        ]),
        corrections: #corrections([
            """
                if ↓let i = i {}
                """: """
                    if let i {}
                    """,
            """
                if ↓let self = self {}
                """: """
                    if let self {}
                    """,
            """
                if ↓var `self` = `self` {}
                """: """
                    if var `self` {}
                    """,
            """
                guard ↓let i = i, ↓var j = j  , ↓let k  =k else {}
                """: """
                    guard let i, var j  , let k else {}
                    """,
            """
                while j > 0, ↓var i = i   { i = nil }
                """: """
                    while j > 0, var i   { i = nil }
                    """,
            """
                if ↓let i: Int = i {}
                """: """
                    if let i: Int {}
                    """,
        ]),
        deprecatedAliases: ["if_let_shadowing"]
    )
}

private extension ShorthandOptionalBindingRule {
    final class Visitor: ViolationsSyntaxVisitor<ConfigurationType> {
        override func visitPost(_ node: OptionalBindingConditionSyntax) {
            if node.isShadowingOptionalBinding {
                violations.append(node.bindingSpecifier.positionAfterSkippingLeadingTrivia)
            }
        }
    }

    final class Rewriter: ViolationsSyntaxRewriter<ConfigurationType> {
        override func visit(_ node: OptionalBindingConditionSyntax) -> OptionalBindingConditionSyntax {
            guard node.isShadowingOptionalBinding else {
                return super.visit(node)
            }
            numberOfCorrections += 1
            var newNode = node.with(\.initializer, nil)
            if let typeAnnotation = node.typeAnnotation {
                newNode = newNode.with(\.typeAnnotation, typeAnnotation.with(\.trailingTrivia, node.trailingTrivia))
            } else {
                newNode = newNode.with(\.pattern, node.pattern.with(\.trailingTrivia, node.trailingTrivia))
            }
            return super.visit(newNode)
        }
    }
}

private extension OptionalBindingConditionSyntax {
    var isShadowingOptionalBinding: Bool {
        if let id = pattern.as(IdentifierPatternSyntax.self),
           let value = initializer?.value.as(DeclReferenceExprSyntax.self),
           id.identifier.text == value.baseName.text {
            return true
        }
        return false
    }
}
