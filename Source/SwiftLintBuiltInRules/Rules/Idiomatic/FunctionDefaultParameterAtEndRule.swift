import SwiftLintCore
import SwiftSyntax

@SwiftSyntaxRule(optIn: true)
struct FunctionDefaultParameterAtEndRule: Rule {
    var configuration = FunctionDefaultParameterAtEndConfiguration()

    static let description = RuleDescription(
        identifier: "function_default_parameter_at_end",
        name: "Function Default Parameter at End",
        description: "Prefer to locate parameters with defaults toward the end of the parameter list",
        kind: .idiomatic,
        nonTriggeringExamples: #examples([
            "func foo(baz: String, bar: Int = 0) {}",
            "func foo(x: String, y: Int = 0, z: CGFloat = 0) {}",
            "func foo(bar: String, baz: Int = 0, z: () -> Void) {}",
            "func foo(bar: String, z: () -> Void, baz: Int = 0) {}",
            "func foo(bar: Int = 0) {}",
            "func foo() {}",
            """
            class A: B {
              override func foo(bar: Int = 0, baz: String) {}
            """,
            "func foo(bar: Int = 0, completion: @escaping CompletionHandler) {}",
            """
            func foo(a: Int, b: CGFloat = 0) {
              let block = { (error: Error?) in }
            }
            """,
            """
            func foo(a: String, b: String? = nil,
                     c: String? = nil, d: @escaping AlertActionHandler = { _ in }) {}
            """,
            "override init?(for date: Date = Date(), coordinate: CLLocationCoordinate2D) {}",
            """
            func handleNotification(_ userInfo: NSDictionary,
                                    userInteraction: Bool = false,
                                    completionHandler: ((UIBackgroundFetchResult) -> Void)?) {}
            """,
            """
            func write(withoutNotifying tokens: [NotificationToken] =  {}, _ block: (() throws -> Int)) {}
            """,
            """
            func expect<T>(file: String = #file, _ expression: @autoclosure () -> (() throws -> T)) -> Expectation<T> {}
            """.asExample(excludeFromDocumentation: true),
            "func foo(bar: Int, baz: Int = 0, z: () -> Void) {}",
            "func foo(bar: Int, baz: Int = 0, z: () -> Void, x: Int = 0) {}",
            "func foo(isolation: isolated (any Actor)? = #isolation, bar: String) {}",
            "func foo<T>(type: T.Type = T.self, bar: String) {}"
                .asExample(configuration: ["ignore_first_metatype_parameter": true]),
            "func foo(type: any P.Type = S.self, bar: String) {}"
                .asExample(configuration: ["ignore_first_metatype_parameter": true]),
        ]),
        triggeringExamples: #examples([
            "func foo(↓bar: Int = 0, baz: String) {}",
            "private func foo(↓bar: Int = 0, baz: String) {}",
            "public init?(↓for date: Date = Date(), coordinate: CLLocationCoordinate2D) {}",
            "func foo(bar: Int, ↓baz: Int = 0, z: () -> Void, x: Int) {}",
            "func foo(isolation: isolated (any Actor)? = #isolation, bar: String) {}"
                .asExample(configuration: ["ignore_first_isolation_inheritance_parameter": false]),
            "func foo<T>(↓type: T.Type = T.self, bar: String) {}",
            "func foo<T>(bar: Int, ↓type: T.Type = T.self, baz: String) {}"
                .asExample(configuration: ["ignore_first_metatype_parameter": true]),
            "func foo(↓bar: Int = 0, baz: String) {}"
                .asExample(configuration: ["ignore_first_metatype_parameter": true]),
        ])
    )
}

private extension FunctionDefaultParameterAtEndRule {
    final class Visitor: ViolationsSyntaxVisitor<ConfigurationType> {
        override func visitPost(_ node: FunctionDeclSyntax) {
            if !node.modifiers.contains(keyword: .override) {
                collectViolations(for: node.signature)
            }
        }

        override func visitPost(_ node: InitializerDeclSyntax) {
            if !node.modifiers.contains(keyword: .override) {
                collectViolations(for: node.signature)
            }
        }

        private func collectViolations(for signature: FunctionSignatureSyntax) {
            let numberOfParameters = signature.parameterClause.parameters.count
            if numberOfParameters < 2 {
                return
            }
            var previousWithDefault = true
            for (index, param) in signature.parameterClause.parameters.reversed().enumerated() {
                if param.isClosure {
                    continue
                }
                let hasDefault = param.defaultValue != nil
                if !previousWithDefault, hasDefault {
                    if index + 1 == numberOfParameters, isIgnoredAsFirst(param) {
                        break // It's the last element anyway.
                    }
                    violations.append(param.positionAfterSkippingLeadingTrivia)
                }
                previousWithDefault = hasDefault
            }
        }

        private func isIgnoredAsFirst(_ param: FunctionParameterSyntax) -> Bool {
            configuration.ignoreFirstIsolationInheritanceParameter && param.isInheritedIsolation
                || configuration.ignoreFirstMetatypeParameter && param.type.isMetatype
        }
    }
}

private extension FunctionParameterSyntax {
    var isClosure: Bool {
        isEscaping || type.isFunctionType
    }

    var isEscaping: Bool {
        type.as(AttributedTypeSyntax.self)?.attributes.contains(attributeNamed: "escaping") == true
    }

    var isInheritedIsolation: Bool {
        defaultValue?.value.as(MacroExpansionExprSyntax.self)?.macroName.text == "isolation"
    }
}

private extension TypeSyntax {
    var isMetatype: Bool {
        if let existentialType = `as`(SomeOrAnyTypeSyntax.self) {
            existentialType.constraint.isMetatype
        } else {
            `is`(MetatypeTypeSyntax.self)
        }
    }

    var isFunctionType: Bool {
        if `is`(FunctionTypeSyntax.self) {
            true
        } else if let optionalType = `as`(OptionalTypeSyntax.self) {
            optionalType.wrappedType.isFunctionType
        } else if let tupleType = `as`(TupleTypeSyntax.self) {
            tupleType.elements.onlyElement?.type.isFunctionType == true
        } else if let attributedType = `as`(AttributedTypeSyntax.self) {
            attributedType.baseType.isFunctionType
        } else {
            false
        }
    }
}
