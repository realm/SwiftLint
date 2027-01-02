import Foundation
import SourceKittenFramework
import SwiftSyntax

// swiftlint:disable file_length

// workaround for https://bugs.swift.org/browse/SR-10121 so we can use `Self` in a closure
public protocol SwiftLintSyntaxVisitor: SyntaxVisitor {}
extension SyntaxVisitor: SwiftLintSyntaxVisitor {}

public extension SwiftLintSyntaxVisitor {
    func walk<T>(tree: some SyntaxProtocol, handler: (Self) -> T) -> T {
        walk(tree)
        return handler(self)
    }

    func walk<T>(file: SwiftLintFile, handler: (Self) -> [T]) -> [T] {
        walk(tree: file.syntaxTree, handler: handler)
    }
}

public extension SyntaxProtocol {
    func windowsOfThreeTokens() -> [(TokenSyntax, TokenSyntax, TokenSyntax)] {
        Array(tokens(viewMode: .sourceAccurate))
            .windows(ofCount: 3)
            .map { tokens in
                let previous = tokens[tokens.startIndex]
                let current = tokens[tokens.startIndex + 1]
                let next = tokens[tokens.startIndex + 2]
                return (previous, current, next)
            }
    }

    func isContainedIn(regions: [SourceRange], locationConverter: SourceLocationConverter) -> Bool {
        positionAfterSkippingLeadingTrivia.isContainedIn(regions: regions, locationConverter: locationConverter)
    }
}

public extension AbsolutePosition {
    func isContainedIn(regions: [SourceRange], locationConverter: SourceLocationConverter) -> Bool {
        regions.contains { region in
            region.contains(self, locationConverter: locationConverter)
        }
    }
}

public extension Range<AbsolutePosition> {
    func toSourceKittenByteRange() -> ByteRange {
        ByteRange(
            location: ByteCount(lowerBound),
            length: ByteCount(upperBound.utf8Offset) - ByteCount(lowerBound.utf8Offset)
        )
    }
}

public extension ClassDeclSyntax {
    func isXCTestCase(_ testParentClasses: Set<String>) -> Bool {
        guard let inheritanceList = inheritanceClause?.inheritedTypes else {
            return false
        }
        let inheritedTypes = inheritanceList.compactMap { $0.type.as(IdentifierTypeSyntax.self)?.name.text }
        return testParentClasses.intersection(inheritedTypes).isNotEmpty
    }
}

public extension ExprSyntax {
    var asFunctionCall: FunctionCallExprSyntax? {
        if let functionCall = `as`(FunctionCallExprSyntax.self) {
            return functionCall
        }
        if let tuple = `as`(TupleExprSyntax.self),
           let firstElement = tuple.elements.onlyElement,
           let functionCall = firstElement.expression.as(FunctionCallExprSyntax.self) {
            return functionCall
        }
        return nil
    }
}

public extension StringLiteralExprSyntax {
    var isEmptyString: Bool {
        segments.onlyElement?.trimmedLength == .zero
    }
}

public extension TokenKind {
    var isEqualityComparison: Bool {
        self == .binaryOperator("==") || self == .binaryOperator("!=")
    }
}

public extension DeclModifierListSyntax {
    var containsStaticOrClass: Bool {
        contains(keyword: .static) || contains(keyword: .class)
    }

    func containsPrivateOrFileprivate(setOnly: Bool = false) -> Bool {
        if !contains(keyword: .private), !contains(keyword: .fileprivate) {
            return false
        }
        let hasSet = contains { $0.detail?.detail.text == "set" }
        return setOnly ? hasSet : !hasSet
    }

    var accessLevelModifier: DeclModifierSyntax? {
        first { $0.asAccessLevelModifier != nil }
    }

    func accessLevelModifier(setter: Bool = false) -> DeclModifierSyntax? {
        first {
            if $0.asAccessLevelModifier == nil {
                return false
            }
            let hasSetDetail = $0.detail?.detail.tokenKind == .identifier("set")
            return setter ? hasSetDetail : !hasSetDetail
        }
    }

    func contains(keyword: Keyword) -> Bool {
        contains { $0.name.tokenKind == .keyword(keyword) }
    }

    func modifier(with keyword: Keyword) -> DeclModifierSyntax? {
        first { $0.name.tokenKind == .keyword(keyword) }
    }
}

public extension DeclModifierSyntax {
    var asAccessLevelModifier: TokenKind? {
        switch name.tokenKind {
        case .keyword(.open), .keyword(.public), .keyword(.package), .keyword(.internal),
             .keyword(.fileprivate), .keyword(.private):
            return name.tokenKind
        default:
            return nil
        }
    }

    var isStaticOrClass: Bool {
        name.tokenKind == .keyword(.static) || name.tokenKind == .keyword(.class)
    }
}

public extension AttributeSyntax {
    var attributeNameText: String {
        attributeName.as(IdentifierTypeSyntax.self)?.name.text ?? attributeName.description
    }
}

public extension AttributeListSyntax {
    func contains(attributeNamed attributeName: String) -> Bool {
        contains { $0.as(AttributeSyntax.self)?.attributeNameText == attributeName } == true
    }
}

public extension TokenKind {
    var isUnavailableKeyword: Bool {
        self == .keyword(.unavailable) || self == .identifier("unavailable")
    }
}

public extension VariableDeclSyntax {
    var isIBOutlet: Bool {
        attributes.contains(attributeNamed: "IBOutlet")
    }

    var weakOrUnownedModifier: DeclModifierSyntax? {
        modifiers.first { decl in
            decl.name.tokenKind == .keyword(.weak) ||
                decl.name.tokenKind == .keyword(.unowned)
        }
    }

    var isInstanceVariable: Bool {
        !modifiers.containsStaticOrClass
    }
}

public extension EnumDeclSyntax {
    /// True if this enum supports raw values
    var supportsRawValues: Bool {
        guard let inheritedTypeCollection = inheritanceClause?.inheritedTypes else {
            return false
        }

        let rawValueTypes: Set<String> = [
            "Int", "Int8", "Int16", "Int32", "Int64",
            "UInt", "UInt8", "UInt16", "UInt32", "UInt64",
            "Double", "Float", "Float80", "Decimal", "NSNumber",
            "NSDecimalNumber", "NSInteger", "String", "CGFloat",
        ]

        return inheritedTypeCollection.contains { element in
            guard let identifier = element.type.as(IdentifierTypeSyntax.self)?.name.text else {
                return false
            }

            return rawValueTypes.contains(identifier)
        }
    }

    /// True if this enum is a `CodingKey`. For that, it has to be named `CodingKeys`
    /// and must conform to the `CodingKey` protocol.
    var definesCodingKeys: Bool {
        guard let inheritedTypeCollection = inheritanceClause?.inheritedTypes,
              name.text == "CodingKeys" else {
            return false
        }

        return inheritedTypeCollection.contains { element in
            element.type.as(IdentifierTypeSyntax.self)?.name.text == "CodingKey"
        }
    }
}

public extension FunctionDeclSyntax {
    var isIBAction: Bool {
        attributes.contains(attributeNamed: "IBAction")
    }

    /// Returns the signature including arguments, e.g "setEditing(_:animated:)"
    var resolvedName: String {
        var name = name.text
        name += "("

        let params = signature.parameterClause.parameters.compactMap { param in
            param.firstName.text.appending(":")
        }

        name += params.joined()
        name += ")"
        return name
    }

    /// The maximum number of times this function calls the `super` implementation along any single execution path.
    /// Returns 0 if the function has no body.
    func numberOfCallsToSuper() -> Int {
        guard let body else {
            return 0
        }

        return SuperCallCounter(expectedFunctionName: name.text).count(Syntax(body)).maxCount
    }
}

public extension AccessorBlockSyntax {
    var getAccessor: AccessorDeclSyntax? {
        accessorsList.first { $0.accessorSpecifier.tokenKind == .keyword(.get) }
    }

    var setAccessor: AccessorDeclSyntax? {
        accessorsList.first { $0.accessorSpecifier.tokenKind == .keyword(.set) }
    }

    var specifiesGetAccessor: Bool {
        getAccessor != nil
    }

    var specifiesSetAccessor: Bool {
        setAccessor != nil
    }

    var accessorsList: AccessorDeclListSyntax {
        if case let .accessors(list) = accessors {
            return list
        }
        return AccessorDeclListSyntax([])
    }
}

public extension InheritanceClauseSyntax? {
    func contains(inheritedTypes: Set<String>) -> Bool {
        self?.inheritedTypes.contains { elem in
            guard let simpleType = elem.type.as(IdentifierTypeSyntax.self) else {
                return false
            }

            return inheritedTypes.contains(simpleType.name.text)
        } ?? false
    }
}

public extension Trivia {
    func containsNewlines() -> Bool {
        contains { piece in
            if case .newlines = piece {
                return true
            }
            return false
        }
    }

    var containsComments: Bool {
        isNotEmpty && contains { piece in
            !piece.isWhitespace && !piece.isNewline
        }
    }

    var isSingleSpace: Bool {
        self == .spaces(1)
    }

    var withFirstEmptyLineRemoved: Trivia {
        if let index = firstIndex(where: \.isNewline), index < endIndex {
            return Trivia(pieces: dropFirst(index + 1))
        }
        return self
    }

    var withTrailingEmptyLineRemoved: Trivia {
        if let index = pieces.lastIndex(where: \.isNewline), index < endIndex {
            if index == endIndex - 1 {
                return Trivia(pieces: dropLast(1))
            }
            if pieces.suffix(from: index + 1).allSatisfy(\.isHorizontalWhitespace) {
                return Trivia(pieces: prefix(upTo: index))
            }
        }
        return self
    }

    var withoutTrailingIndentation: Trivia {
        Trivia(pieces: reversed().drop(while: \.isHorizontalWhitespace).reversed())
    }
}

public extension TriviaPiece {
    var isHorizontalWhitespace: Bool {
        switch self {
        case .spaces, .tabs:
            return true
        default:
            return false
        }
    }
}

public extension IntegerLiteralExprSyntax {
    var isZero: Bool {
        guard case let .integerLiteral(number) = literal.tokenKind else {
            return false
        }
        return number.isZero
    }
}

public extension FloatLiteralExprSyntax {
    var isZero: Bool {
        guard case let .floatLiteral(number) = literal.tokenKind else {
            return false
        }
        return number.isZero
    }
}

public extension MemberAccessExprSyntax {
    var isBaseSelf: Bool {
        base?.as(DeclReferenceExprSyntax.self)?.isSelf == true
    }
}

public extension DeclReferenceExprSyntax {
    var isSelf: Bool {
        baseName.text == "self"
    }
}

public extension ClosureCaptureSyntax {
    var capturesSelf: Bool {
        name.text == "self"
    }

    var capturesWeakly: Bool {
        specifier?.specifier.text == "weak"
    }
}

public extension TypeSyntax {
    var isOptionalType: Bool {
        if `is`(OptionalTypeSyntax.self) {
            return true
        }
        if let type = `as`(IdentifierTypeSyntax.self) {
            return type.name.text == "Optional" && type.genericArgumentClause?.arguments.count == 1
        }
        return false
    }
}

private extension String {
    var isZero: Bool {
        if self == "0" { // fast path
            return true
        }

        var number = lowercased()
        for prefix in ["0x", "0o", "0b"] {
            number = number.deletingPrefix(prefix)
        }

        number = number.replacingOccurrences(of: "_", with: "")
        return Float(number) == 0
    }
}

private struct SuperCallCount {
    let exited: Int?
    let thrown: Int?
    let fallthroughCount: Int?

    static let zero = Self(exited: nil, thrown: nil, fallthroughCount: 0)

    var maxCount: Int {
        max(max(exited ?? 0, thrown ?? 0), fallthroughCount ?? 0)
    }

    func then(_ next: Self) -> Self {
        guard let fallthroughCount else {
            return self
        }
        return Self(
            exited: Self.optionalMax(exited, next.exited.map { fallthroughCount + $0 }),
            thrown: Self.optionalMax(thrown, next.thrown.map { fallthroughCount + $0 }),
            fallthroughCount: next.fallthroughCount.map { fallthroughCount + $0 }
        )
    }

    static func branch(_ lhs: Self, _ rhs: Self) -> Self {
        Self(
            exited: optionalMax(lhs.exited, rhs.exited),
            thrown: optionalMax(lhs.thrown, rhs.thrown),
            fallthroughCount: optionalMax(lhs.fallthroughCount, rhs.fallthroughCount)
        )
    }

    static func optionalMax(_ lhs: Int?, _ rhs: Int?) -> Int? {
        switch (lhs, rhs) {
        case let (lhs?, rhs?): max(lhs, rhs)
        case let (lhs?, nil): lhs
        case let (nil, rhs?): rhs
        case (nil, nil): nil
        }
    }
}

private struct SuperCallCounter {
    let expectedFunctionName: String

    func count(_ node: Syntax) -> SuperCallCount {
        if node.is(ClassDeclSyntax.self) || node.is(StructDeclSyntax.self) ||
            node.is(EnumDeclSyntax.self) || node.is(ActorDeclSyntax.self) ||
            node.is(ProtocolDeclSyntax.self) {
            return .zero
        }

        if let call = node.as(FunctionCallExprSyntax.self) {
            return countFunctionCall(call)
        }
        if let closure = node.as(ClosureExprSyntax.self) {
            let signatureCount = closure.signature.map { count(Syntax($0)) } ?? .zero
            let bodyCount = count(Syntax(closure.statements))
            return signatureCount.then(SuperCallCount(exited: nil, thrown: nil, fallthroughCount: bodyCount.maxCount))
        }
        if let funcDecl = node.as(FunctionDeclSyntax.self) {
            let bodyCount = funcDecl.body.map { count(Syntax($0)) } ?? .zero
            return SuperCallCount(exited: nil, thrown: nil, fallthroughCount: bodyCount.maxCount)
        }
        if let controlFlowCount = countControlFlow(node) {
            return controlFlowCount
        }
        return countChildren(of: node)
    }

    private func countControlFlow(_ node: Syntax) -> SuperCallCount? {
        if let returnStmt = node.as(ReturnStmtSyntax.self) {
            let exprCount = countChildren(of: Syntax(returnStmt))
            return SuperCallCount(
                exited: SuperCallCount.optionalMax(exprCount.exited, exprCount.fallthroughCount),
                thrown: exprCount.thrown,
                fallthroughCount: nil
            )
        }
        if let throwStmt = node.as(ThrowStmtSyntax.self) {
            let exprCount = count(Syntax(throwStmt.expression))
            return SuperCallCount(
                exited: exprCount.exited,
                thrown: SuperCallCount.optionalMax(exprCount.thrown, exprCount.fallthroughCount),
                fallthroughCount: nil
            )
        }
        if let tryExpr = node.as(TryExprSyntax.self) {
            let inner = count(Syntax(tryExpr.expression))
            guard tryExpr.questionOrExclamationMark == nil else {
                return inner
            }
            return SuperCallCount(
                exited: inner.exited,
                thrown: SuperCallCount.optionalMax(inner.thrown, inner.fallthroughCount),
                fallthroughCount: inner.fallthroughCount
            )
        }
        if let ifExpr = node.as(IfExprSyntax.self) {
            return countIfExpr(ifExpr)
        }
        if let guardStmt = node.as(GuardStmtSyntax.self) {
            let bodyCount = count(Syntax(guardStmt.body))
            let elseCount = SuperCallCount(
                exited: SuperCallCount.optionalMax(bodyCount.exited, bodyCount.fallthroughCount),
                thrown: bodyCount.thrown,
                fallthroughCount: nil
            )
            return count(Syntax(guardStmt.conditions)).then(.branch(elseCount, .zero))
        }
        return countOtherControlFlow(node)
    }

    private func countOtherControlFlow(_ node: Syntax) -> SuperCallCount? {
        if let switchExpr = node.as(SwitchExprSyntax.self) {
            return count(Syntax(switchExpr.subject)).then(countSwitchCases(switchExpr.cases))
        }
        if let ifConfig = node.as(IfConfigDeclSyntax.self) {
            return countIfConfig(ifConfig)
        }
        if let sequenceExpr = node.as(SequenceExprSyntax.self) {
            return countSequenceElements(Array(sequenceExpr.elements)[...])
        }
        if let ternary = node.as(TernaryExprSyntax.self) {
            return count(Syntax(ternary.condition))
                .then(.branch(count(Syntax(ternary.thenExpression)), count(Syntax(ternary.elseExpression))))
        }
        if let doStmt = node.as(DoStmtSyntax.self) {
            return countDoStmt(doStmt)
        }
        if let deferStmt = node.as(DeferStmtSyntax.self) {
            return SuperCallCount(exited: nil, thrown: nil, fallthroughCount: count(Syntax(deferStmt.body)).maxCount)
        }
        if let forStmt = node.as(ForStmtSyntax.self) {
            return count(Syntax(forStmt.sequence)).then(.branch(count(Syntax(forStmt.body)), .zero))
        }
        if let whileStmt = node.as(WhileStmtSyntax.self) {
            return count(Syntax(whileStmt.conditions)).then(.branch(count(Syntax(whileStmt.body)), .zero))
        }
        return nil
    }

    private func countSequenceElements(_ elements: ArraySlice<ExprSyntax>) -> SuperCallCount {
        guard let ternaryIndex = elements.firstIndex(where: { $0.is(UnresolvedTernaryExprSyntax.self) }),
              let unresolved = elements[ternaryIndex].as(UnresolvedTernaryExprSyntax.self) else {
            return elements.reduce(.zero) { acc, element in
                acc.then(count(Syntax(element)))
            }
        }
        let conditionCount = elements[..<ternaryIndex].reduce(SuperCallCount.zero) { acc, element in
            acc.then(count(Syntax(element)))
        }
        let thenCount = count(Syntax(unresolved.thenExpression))
        let elseCount = countSequenceElements(elements[elements.index(after: ternaryIndex)...])
        return conditionCount.then(.branch(thenCount, elseCount))
    }

    private func countDoStmt(_ node: DoStmtSyntax) -> SuperCallCount {
        let bodyCount = count(Syntax(node.body))
        guard node.catchClauses.isNotEmpty else {
            return bodyCount
        }
        let catchCount = node.catchClauses.reduce(nil as SuperCallCount?) { acc, clause in
            let clauseCount = count(Syntax(clause))
            return acc.map { .branch($0, clauseCount) } ?? clauseCount
        } ?? .zero
        let hasCatchAll = node.catchClauses.contains(where: isCatchAll)
        let normalPath = SuperCallCount(
            exited: bodyCount.exited,
            thrown: hasCatchAll ? nil : bodyCount.thrown,
            fallthroughCount: bodyCount.fallthroughCount
        )
        let throwingPath = SuperCallCount(exited: nil, thrown: nil, fallthroughCount: bodyCount.thrown ?? 0)
            .then(catchCount)
        return .branch(normalPath, throwingPath)
    }

    private func isCatchAll(_ clause: CatchClauseSyntax) -> Bool {
        clause.catchItems.isEmpty || clause.catchItems.contains { item in
            guard item.whereClause == nil else {
                return false
            }
            guard let pattern = item.pattern else {
                return true
            }
            let innerPattern = pattern.as(ValueBindingPatternSyntax.self)?.pattern ?? pattern
            return innerPattern.is(WildcardPatternSyntax.self) || innerPattern.is(IdentifierPatternSyntax.self)
        }
    }

    private func countFunctionCall(_ node: FunctionCallExprSyntax) -> SuperCallCount {
        let isSuperCall = if let expr = node.calledExpression.as(MemberAccessExprSyntax.self),
                             expr.base?.as(SuperExprSyntax.self) != nil,
                             expr.declName.baseName.text == expectedFunctionName {
            true
        } else {
            false
        }
        let childrenCount = countChildren(of: Syntax(node))
        return isSuperCall
            ? childrenCount.then(SuperCallCount(exited: nil, thrown: nil, fallthroughCount: 1))
            : childrenCount
    }

    private func countIfExpr(_ node: IfExprSyntax) -> SuperCallCount {
        let conditionsCount = count(Syntax(node.conditions))
        let bodyCount = count(Syntax(node.body))
        let elseCount = switch node.elseBody {
        case let .codeBlock(block):
            count(Syntax(block))
        case let .ifExpr(nestedIf):
            count(Syntax(nestedIf))
        case nil:
            SuperCallCount.zero
        }
        return conditionsCount.then(.branch(bodyCount, elseCount))
    }

    private func countSwitchCases(_ cases: SwitchCaseListSyntax) -> SuperCallCount {
        var result: SuperCallCount?
        var nextCaseCount: SuperCallCount?
        for element in cases.reversed() {
            let caseCount: SuperCallCount
            switch element {
            case let .switchCase(switchCase):
                let labelCount = count(Syntax(switchCase.label))
                let stmtCount = count(Syntax(switchCase.statements))
                let endsInFallthrough = switchCase.statements.last?.item.is(FallThroughStmtSyntax.self) == true
                if endsInFallthrough, let nextCaseCount {
                    caseCount = labelCount.then(stmtCount.then(nextCaseCount))
                } else {
                    caseCount = labelCount.then(stmtCount)
                }
            case let .ifConfigDecl(ifConfig):
                caseCount = countIfConfig(ifConfig)
            case let .macroExpansionDecl(macro):
                caseCount = count(Syntax(macro))
            }
            nextCaseCount = caseCount
            result = result.map { .branch($0, caseCount) } ?? caseCount
        }
        return result ?? .zero
    }

    private func countIfConfig(_ node: IfConfigDeclSyntax) -> SuperCallCount {
        var result: SuperCallCount?
        var hasElse = false
        for clause in node.clauses {
            if clause.poundKeyword.tokenKind == .poundElse {
                hasElse = true
            }
            let clauseCount: SuperCallCount
            switch clause.elements {
            case let .switchCases(switchCases):
                clauseCount = countSwitchCases(switchCases)
            case let elements?:
                clauseCount = count(Syntax(elements))
            case nil:
                clauseCount = .zero
            }
            result = result.map { .branch($0, clauseCount) } ?? clauseCount
        }
        if !hasElse {
            result = result.map { .branch($0, .zero) } ?? .zero
        }
        return result ?? .zero
    }

    private func countChildren(of node: Syntax) -> SuperCallCount {
        node.children(viewMode: .sourceAccurate).reduce(.zero) { acc, child in
            acc.then(count(child))
        }
    }
}
