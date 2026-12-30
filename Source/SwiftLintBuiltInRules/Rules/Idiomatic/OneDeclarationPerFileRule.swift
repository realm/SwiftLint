import SwiftLintCore
import SwiftSyntax

@SwiftSyntaxRule(optIn: true)
struct OneDeclarationPerFileRule: Rule {
    var configuration = OneDeclarationPerFileConfiguration()

    static let description = RuleDescription(
        identifier: "one_declaration_per_file",
        name: "One Declaration per File",
        description: "Only a single declaration is allowed in a file",
        kind: .idiomatic,
        nonTriggeringExamples: #examples([
            """
                    actor Foo {}
                    """,
            """
                    class Foo {}
                    extension Foo {}
                    """,
            """
                    struct S {
                        struct N {}
                    }
                    """,
            """
            struct Foo {}
            private struct Helper {}
            """.asExample(configuration: ["allow_visibility": "private"]),
            """
            private struct Helper {}
            struct Foo {}
            """.asExample(configuration: ["allow_visibility": "private"]),
            """
            public class Foo {}
            fileprivate struct HelperA {}
            private enum HelperB {}
            """.asExample(configuration: ["allow_visibility": "fileprivate"]),
        ]),
        triggeringExamples: #examples([
            """
                    class Foo {}
                    ↓class Bar {}
                    """,
            """
                    protocol Foo {}
                    ↓enum Bar {}
                    """,
            """
                    struct Foo {}
                    ↓struct Bar {}
                    """,
            """
            public struct Foo {}
            private struct Helper {}
            fileprivate ↓struct Bar {}
            """.asExample(configuration: ["allow_visibility": "private"]),
            """
            public struct Foo {}
            fileprivate struct Helper {}
            ↓struct Bar {}
            """.asExample(configuration: ["allow_visibility": "fileprivate"]),
        ])
    )
}

private extension OneDeclarationPerFileRule {
    final class Visitor: ViolationsSyntaxVisitor<ConfigurationType> {
        private var declarationVisited = false
        override var skippableDeclarations: [any DeclSyntaxProtocol.Type] { .all }

        override func visitPost(_ node: ActorDeclSyntax) {
            appendViolationIfNeeded(node: node.actorKeyword, modifiers: node.modifiers)
        }

        override func visitPost(_ node: ClassDeclSyntax) {
            appendViolationIfNeeded(node: node.classKeyword, modifiers: node.modifiers)
        }

        override func visitPost(_ node: StructDeclSyntax) {
            appendViolationIfNeeded(node: node.structKeyword, modifiers: node.modifiers)
        }

        override func visitPost(_ node: EnumDeclSyntax) {
            appendViolationIfNeeded(node: node.enumKeyword, modifiers: node.modifiers)
        }

        override func visitPost(_ node: ProtocolDeclSyntax) {
            appendViolationIfNeeded(node: node.protocolKeyword, modifiers: node.modifiers)
        }

        func appendViolationIfNeeded(node: TokenSyntax, modifiers: DeclModifierListSyntax) {
            if let allowVisibility = configuration.allowVisibility {
                let accessLevel = modifiers.accessLevelModifier(setter: false)
                    .flatMap { AccessControlLevel(description: $0.name.text) } ?? .internal
                if accessLevel <= allowVisibility {
                    return
                }
            }
            if declarationVisited {
                violations.append(node.positionAfterSkippingLeadingTrivia)
            }
            declarationVisited = true
        }
    }
}
