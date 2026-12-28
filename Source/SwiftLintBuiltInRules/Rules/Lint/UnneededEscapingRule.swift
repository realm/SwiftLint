import SwiftLexicalLookup
import SwiftLintCore
import SwiftSyntax

@SwiftSyntaxRule(foldExpressions: true, correctable: true, optIn: true)
struct UnneededEscapingRule: Rule {
    var configuration = SeverityConfiguration<Self>(.warning)

    static let description = RuleDescription(
        identifier: "unneeded_escaping",
        name: "Unneeded Escaping",
        description: "The `@escaping` attribute should only be used when the closure actually escapes.",
        kind: .lint,
        nonTriggeringExamples: UnneededEscapingRuleExamples.nonTriggeringExamples,
        triggeringExamples: UnneededEscapingRuleExamples.triggeringExamples,
        corrections: UnneededEscapingRuleExamples.corrections
    )
}

private extension UnneededEscapingRule {
    final class Visitor: ViolationsSyntaxVisitor<ConfigurationType> {
        override var skippableDeclarations: [any DeclSyntaxProtocol.Type] {
            [ProtocolDeclSyntax.self]
        }

        override func visitPost(_ node: FunctionDeclSyntax) {
            checkFunction(parameters: node.signature.parameterClause, body: node.body?.statements)
        }

        override func visitPost(_ node: InitializerDeclSyntax) {
            checkFunction(parameters: node.signature.parameterClause, body: node.body?.statements)
        }

        override func visitPost(_ node: SubscriptDeclSyntax) {
            if case let .getter(items) = node.accessorBlock?.accessors {
                checkFunction(parameters: node.parameterClause, body: items)
            } else if let getter = node.accessorBlock?.getAccessor {
                checkFunction(parameters: node.parameterClause, body: getter.body?.statements)
            }
        }

        private func checkFunction(parameters: FunctionParameterClauseSyntax, body: CodeBlockItemListSyntax?) {
            guard let body else {
                return
            }
            for param in parameters.parameters {
                if let escapingAttr = param.type.attribute(named: "escaping") {
                    validate(
                        paramName: (param.secondName ?? param.firstName).text,
                        with: escapingAttr,
                        isAutoclosure: param.type.attribute(named: "autoclosure") != nil,
                        in: body
                    )
                }
            }
        }

        private func validate(paramName: String,
                              with attr: AttributeSyntax,
                              isAutoclosure: Bool,
                              in body: CodeBlockItemListSyntax) {
            if EscapeChecker(paramName: paramName, isAutoclosure: isAutoclosure)
                .walk(tree: body, handler: \.doesEscape) {
                return
            }
            let correctionEndPosition =
                if case let .spaces(count) = attr.trailingTrivia.first, count > 0 {
                    attr.endPositionBeforeTrailingTrivia.advanced(by: 1)
                } else {
                    attr.endPositionBeforeTrailingTrivia
                }
            violations.append(
                .init(
                    position: attr.positionAfterSkippingLeadingTrivia,
                    reason: "@escaping attribute not required as '\(paramName)' does not escape",
                    correction: .init(
                        start: attr.positionAfterSkippingLeadingTrivia,
                        end: correctionEndPosition,
                        replacement: ""
                    )
                )
            )
        }
    }
}

private final class EscapeChecker: SyntaxVisitor {
    private struct TupleMember: Hashable {
        let index: Int
        let label: String?
    }

    // An empty path denotes the value itself. Nonempty paths identify the tainted
    // members of a tuple, so reading an unrelated member does not cause an escape.
    private typealias Taint = Set<[TupleMember]>

    private var taintedVariables: [String: Taint] = [:]
    var doesEscape = false
    var inClosureContext = Stack<Bool>()
    let isAutoclosure: Bool

    init(paramName: String, isAutoclosure: Bool) {
        taintedVariables[paramName] = [[]]
        self.isAutoclosure = isAutoclosure
        super.init(viewMode: .sourceAccurate)
    }

    override func visitPost(_ node: CodeBlockItemListSyntax) {
        if case let .expr(returnExpr) = node.onlyElement?.item, isTainted(returnExpr) {
            doesEscape = true
        }
    }

    override func visitPost(_ node: VariableDeclSyntax) {
        for binding in node.bindings {
            guard let initializer = binding.initializer else {
                continue
            }
            let initializerTaint = taint(of: initializer.value)
            if binding.typeAnnotation != nil, !initializerTaint.isEmpty {
                // A type annotation requires a conversion to an escaping function value.
                doesEscape = true
            }
            mark(binding.pattern, with: initializerTaint)
        }
    }

    override func visitPost(_ node: InfixOperatorExprSyntax) {
        guard node.operator.is(AssignmentExprSyntax.self) else {
            return
        }
        let assignedTaint = taint(of: node.rightOperand)
        guard !assignedTaint.isEmpty else {
            return
        }
        if node.leftOperand.isLocalVariable {
            if let leftName = node.leftOperand.baseNameToken?.text {
                // A member assignment may change the shape of the original taint.
                let newTaint: Taint = node.leftOperand.is(DeclReferenceExprSyntax.self) ? assignedTaint : [[]]
                taintedVariables[leftName, default: []].formUnion(newTaint)
            }
        } else {
            doesEscape = true
        }
    }

    override func visitPost(_ node: ReturnStmtSyntax) {
        if let expr = node.expression, isTainted(expr) {
            doesEscape = true
        }
    }

    override func visitPost(_ node: FunctionCallExprSyntax) {
        for argument in node.arguments where isTainted(argument.expression) || usesTaintedCallee(argument.expression) {
            doesEscape = true
        }
    }

    override func visit(_: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
        inClosureContext.push(true)
        return .visitChildren
    }

    override func visitPost(_: ClosureExprSyntax) {
        inClosureContext.pop()
    }

    override func visitPost(_ node: DeclReferenceExprSyntax) {
        guard isTainted(ExprSyntax(node)) else {
            return
        }
        if (inClosureContext.peek() ?? false) || [.arrayElement, .dictionaryElement].contains(node.parent?.kind) {
            doesEscape = true
        }
    }

    override func visitPost(_ node: MemberAccessExprSyntax) {
        checkCollectionElement(ExprSyntax(node))
    }

    override func visitPost(_ node: TupleExprSyntax) {
        checkCollectionElement(ExprSyntax(node))
    }

    private func checkCollectionElement(_ expr: ExprSyntax) {
        if [.arrayElement, .dictionaryElement].contains(expr.parent?.kind), isTainted(expr) {
            doesEscape = true
        }
    }

    private func mark(_ pattern: PatternSyntax, with taint: Taint) {
        guard !taint.isEmpty else {
            return
        }
        if let identifier = pattern.as(IdentifierPatternSyntax.self) {
            taintedVariables[identifier.identifier.text, default: []].formUnion(taint)
        } else if let tuple = pattern.as(TuplePatternSyntax.self) {
            for (index, element) in tuple.elements.enumerated() {
                mark(element.pattern, with: project(taint, member: String(index)))
            }
        }
    }

    private func project(_ taint: Taint, member: String) -> Taint {
        Set(taint.compactMap { path in
            guard let first = path.first else {
                return []
            }
            return member == first.label || member == String(first.index) ? Array(path.dropFirst()) : nil
        })
    }

    private func isTainted(_ expr: ExprSyntax) -> Bool {
        !taint(of: expr).isEmpty
    }

    private func taint(of expr: ExprSyntax) -> Taint {
        if let declRef = expr.as(DeclReferenceExprSyntax.self) {
            return taintedVariables[declRef.baseName.text, default: []]
        }
        if let optChain = expr.as(OptionalChainingExprSyntax.self) {
            return taint(of: optChain.expression)
        }
        if let memberAccess = expr.as(MemberAccessExprSyntax.self), let base = memberAccess.base {
            let name = memberAccess.declName.baseName
            return project(taint(of: base), member: name.identifier?.name ?? name.text)
        }
        if let ternary = expr.as(TernaryExprSyntax.self) {
            return taint(of: ternary.thenExpression).union(taint(of: ternary.elseExpression))
        }
        if let tuple = expr.as(TupleExprSyntax.self) {
            if let element = tuple.elements.onlyElement, element.label == nil {
                return taint(of: element.expression)
            }
            return tuple.elements.enumerated().reduce(into: []) { result, element in
                let label = element.element.label.map { $0.identifier?.name ?? $0.text }
                let member = TupleMember(index: element.offset, label: label)
                result.formUnion(taint(of: element.element.expression).map { [member] + $0 })
            }
        }
        return []
    }

    private func usesTaintedCallee(_ expr: ExprSyntax) -> Bool {
        guard isAutoclosure,
              let callExpr = expr.as(FunctionCallExprSyntax.self),
              callExpr.arguments.isEmpty,
              callExpr.trailingClosure == nil,
              callExpr.additionalTrailingClosures.isEmpty else {
            return false
        }
        return isTainted(callExpr.calledExpression)
    }
}

private extension TypeSyntax {
    func attribute(named name: String) -> AttributeSyntax? {
        if let attributeType = `as`(AttributedTypeSyntax.self) {
            return attributeType.attributes
                .compactMap { $0.as(AttributeSyntax.self) }
                .first { $0.attributeName.as(IdentifierTypeSyntax.self)?.name.text == name }
        }
        return `as`(OptionalTypeSyntax.self)?
            .wrappedType
            .as(TupleTypeSyntax.self)?
            .elements.onlyElement?.type
            .attribute(named: name)
    }
}

private extension ExprSyntax {
    var baseNameToken: TokenSyntax? {
           `as`(DeclReferenceExprSyntax.self)?.baseName
        ?? `as`(MemberAccessExprSyntax.self)?.base?.baseNameToken
    }

    var isLocalVariable: Bool {
        guard !`is`(DiscardAssignmentExprSyntax.self) else {
            return true
        }
        if let baseNameToken {
            let results = lookup(.init(baseNameToken))
            return results.isNotEmpty && results.allSatisfy {
                switch $0 {
                case .fromScope: true
                default: false
                }
            }
        }
        return false
    }
}
