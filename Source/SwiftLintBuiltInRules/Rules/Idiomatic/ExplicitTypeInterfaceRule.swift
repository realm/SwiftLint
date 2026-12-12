import SwiftLintCore
import SwiftSyntax

@SwiftSyntaxRule(optIn: true)
struct ExplicitTypeInterfaceRule: Rule {
    var configuration = ExplicitTypeInterfaceConfiguration()

    static let description = RuleDescription(
        identifier: "explicit_type_interface",
        name: "Explicit Type Interface",
        description: "Properties should have a type interface",
        kind: .idiomatic,
        nonTriggeringExamples: #examples([
            """
            class Foo {
              var myVar: Int? = 0
            }
            """,
            """
            class Foo {
              let myVar: Int? = 0, s: String = ""
            }
            """,
            """
            class Foo {
              static var myVar: Int? = 0
            }
            """,
            """
            class Foo {
              class var myVar: Int? = 0
            }
            """,
            """
            func f() {
                if case .failure(let error) = errorCompletion {}
            }
            """.asExample(excludeFromDocumentation: true),
        ]),
        triggeringExamples: #examples([
            """
            class Foo {
              var ↓myVar = 0
            }
            """,
            """
            class Foo {
              let ↓mylet = 0
            }
            """,
            """
            class Foo {
              static var ↓myStaticVar = 0
            }
            """,
            """
            class Foo {
              class var ↓myClassVar = 0
            }
            """,
            """
            class Foo {
              let ↓myVar = Int(0), ↓s = ""
            }
            """,
            """
            class Foo {
              let ↓myVar = Set<Int>(0)
            }
            """,
        ])
    )
}

private extension ExplicitTypeInterfaceRule {
    final class Visitor: ViolationsSyntaxVisitor<ConfigurationType> {
        override var skippableDeclarations: [any DeclSyntaxProtocol.Type] { [ProtocolDeclSyntax.self] }

        override func visitPost(_ node: VariableDeclSyntax) {
            if node.modifiers.contains(keyword: .class) {
                if configuration.allowedKinds.contains(.class) {
                    checkViolation(node)
                }
            } else if node.modifiers.contains(keyword: .static) {
                if configuration.allowedKinds.contains(.static) {
                    checkViolation(node)
                }
            } else if node.parent?.is(MemberBlockItemSyntax.self) == true {
                if configuration.allowedKinds.contains(.instance) {
                    checkViolation(node)
                }
            } else if node.parent?.is(CodeBlockItemSyntax.self) == true {
                if configuration.allowedKinds.contains(.local) {
                    checkViolation(node)
                }
            }
        }

        override func visitPost(_ node: OptionalBindingConditionSyntax) {
            // Bindings that only unwrap an existing name, like `if let value` or `guard let self = self`,
            // are not reported.
            guard configuration.includeOptionalBindings, configuration.allowedKinds.contains(.local),
                  let initializer = node.initializer,
                  !node.rebindsSameName else {
                return
            }
            checkViolation(
                typeAnnotation: node.typeAnnotation,
                initializer: initializer,
                position: node.pattern.positionAfterSkippingLeadingTrivia
            )
        }

        private func checkViolation(_ node: VariableDeclSyntax) {
            for binding in node.bindings {
                checkViolation(
                    typeAnnotation: binding.typeAnnotation,
                    initializer: binding.initializer,
                    position: binding.positionAfterSkippingLeadingTrivia
                )
            }
        }

        private func checkViolation(
            typeAnnotation: TypeAnnotationSyntax?,
            initializer: InitializerClauseSyntax?,
            position: AbsolutePosition
        ) {
            if configuration.allowRedundancy, let initializer,
               initializer.isTypeConstructor || initializer.isTypeReference {
                return
            }
            if typeAnnotation == nil {
                violations.append(position)
            }
        }
    }
}

private extension OptionalBindingConditionSyntax {
    var rebindsSameName: Bool {
        guard let name = pattern.as(IdentifierPatternSyntax.self)?.identifier.text,
              let value = initializer?.value.as(DeclReferenceExprSyntax.self) else {
            return false
        }
        return value.argumentNames == nil && value.baseName.text == name
    }
}

private extension InitializerClauseSyntax {
    var isTypeConstructor: Bool {
        if value.as(FunctionCallExprSyntax.self)?.callsPotentialType == true {
            return true
        }
        if let tryExpr = value.as(TryExprSyntax.self),
           tryExpr.expression.as(FunctionCallExprSyntax.self)?.callsPotentialType == true {
            return true
        }
        return false
    }

    var isTypeReference: Bool {
        value.as(MemberAccessExprSyntax.self)?.declName.baseName.tokenKind == .keyword(.self)
    }
}

private extension FunctionCallExprSyntax {
    var callsPotentialType: Bool {
        let name = calledExpression.debugDescription
        return name.first?.isUppercase == true || (name.first == "[" && name.last == "]")
    }
}
