import SwiftLintCore
import SwiftSyntax

@SwiftSyntaxRule(correctable: true)
struct PrivateOverFilePrivateRule: Rule {
    var configuration = PrivateOverFilePrivateConfiguration()

    static let description = RuleDescription(
        identifier: "private_over_fileprivate",
        name: "Private over Fileprivate",
        description: "Prefer `private` over `fileprivate` declarations",
        kind: .idiomatic,
        nonTriggeringExamples: #examples([
            "extension String {}",
            "private extension String {}",
            "public protocol P {}",
            "open extension \n String {}",
            "internal extension String {}",
            "package typealias P = Int",
            """
            extension String {
              fileprivate func Something(){}
            }
            """,
            """
            class MyClass {
              fileprivate let myInt = 4
            }
            """,
            """
            actor MyActor {
              fileprivate let myInt = 4
            }
            """,
            """
            class MyClass {
              fileprivate(set) var myInt = 4
            }
            """,
            """
            struct Outer {
              struct Inter {
                fileprivate struct Inner {}
              }
            }
            """,
        ]),
        triggeringExamples: #examples([
            "↓fileprivate enum MyEnum {}",
            """
            ↓fileprivate class MyClass {
              fileprivate(set) var myInt = 4
            }
            """,
            """
            ↓fileprivate actor MyActor {
              fileprivate let myInt = 4
            }
            """,
            """
                ↓fileprivate func f() {}
                ↓fileprivate var x = 0
            """,
        ]),
        corrections: #corrections([
            "↓fileprivate enum MyEnum {}":
                "private enum MyEnum {}",
            "↓fileprivate enum MyEnum { fileprivate class A {} }":
                "private enum MyEnum { fileprivate class A {} }",
            "↓fileprivate class MyClass { fileprivate(set) var myInt = 4 }":
                "private class MyClass { fileprivate(set) var myInt = 4 }",
            "↓fileprivate actor MyActor { fileprivate(set) var myInt = 4 }":
                "private actor MyActor { fileprivate(set) var myInt = 4 }",
            // A `fileprivate extension` of a `private` type does not compile.
            "fileprivate enum MyEnum {}\nfileprivate extension MyEnum {}":
                "fileprivate enum MyEnum {}\nfileprivate extension MyEnum {}",
            "fileprivate struct S<T> {}\n#if DEBUG\nfileprivate extension S where T == Int {}\n#endif":
                "fileprivate struct S<T> {}\n#if DEBUG\nfileprivate extension S where T == Int {}\n#endif",
            "↓fileprivate enum Outer { enum Inner {} }\nfileprivate extension Outer.Inner {}":
                "private enum Outer { enum Inner {} }\nfileprivate extension Outer.Inner {}",
            "↓fileprivate enum MyEnum {}\nextension MyEnum { fileprivate func f() {} }":
                "private enum MyEnum {}\nextension MyEnum { fileprivate func f() {} }",
        ])
    )
}

private extension PrivateOverFilePrivateRule {
    final class Visitor: ViolationsSyntaxVisitor<ConfigurationType> {
        override var skippableDeclarations: [any DeclSyntaxProtocol.Type] { .all }

        private var typesWithFileprivateExtension = Set<String>()

        override func visit(_ node: SourceFileSyntax) -> SyntaxVisitorContinueKind {
            if !configuration.validateExtensions {
                typesWithFileprivateExtension = fileprivateExtendedTypeNames(in: node.statements)
            }
            return .visitChildren
        }

        override func visitPost(_ node: ActorDeclSyntax) {
            visit(withModifier: node)
        }

        override func visitPost(_ node: ClassDeclSyntax) {
            visit(withModifier: node)
        }

        override func visitPost(_ node: EnumDeclSyntax) {
            visit(withModifier: node)
        }

        override func visitPost(_ node: ExtensionDeclSyntax) {
            if configuration.validateExtensions {
                visit(withModifier: node)
            }
        }

        override func visitPost(_ node: FunctionDeclSyntax) {
            visit(withModifier: node)
        }

        override func visitPost(_ node: ProtocolDeclSyntax) {
            visit(withModifier: node)
        }

        override func visitPost(_ node: StructDeclSyntax) {
            visit(withModifier: node)
        }

        override func visitPost(_ node: TypeAliasDeclSyntax) {
            visit(withModifier: node)
        }

        override func visitPost(_ node: VariableDeclSyntax) {
            visit(withModifier: node)
        }

        private func visit(withModifier node: some WithModifiersSyntax) {
            if let modifier = node.modifiers.first(where: { $0.name.tokenKind == .keyword(.fileprivate) }) {
                // A `fileprivate extension` of a `private` type doesn't compile, so don't correct such types.
                if let name = (node as? any NamedDeclSyntax)?.name.text, typesWithFileprivateExtension.contains(name) {
                    violations.append(modifier.positionAfterSkippingLeadingTrivia)
                    return
                }
                violations.append(
                    at: modifier.positionAfterSkippingLeadingTrivia,
                    correction: .init(
                        start: modifier.positionAfterSkippingLeadingTrivia,
                        end: modifier.endPositionBeforeTrailingTrivia,
                        replacement: "private"
                    )
                )
            }
        }

        private func fileprivateExtendedTypeNames(in items: CodeBlockItemListSyntax) -> Set<String> {
            items.reduce(into: []) { names, item in
                if let ext = item.item.as(ExtensionDeclSyntax.self), ext.modifiers.contains(keyword: .fileprivate),
                   let name = ext.extendedType.as(IdentifierTypeSyntax.self)?.name.text {
                    names.insert(name)
                } else if let ifConfig = item.item.as(IfConfigDeclSyntax.self) {
                    for case let .statements(statements)? in ifConfig.clauses.map(\.elements) {
                        names.formUnion(fileprivateExtendedTypeNames(in: statements))
                    }
                }
            }
        }
    }
}
