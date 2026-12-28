import SwiftSyntax

@SwiftSyntaxRule
struct VerticalParameterAlignmentRule: Rule {
    var configuration = SeverityConfiguration<Self>(.warning)

    static let description = RuleDescription(
        identifier: "vertical_parameter_alignment",
        name: "Vertical Parameter Alignment",
        description: "Function parameters should be aligned vertically if they're in multiple lines in a declaration",
        kind: .style,
        nonTriggeringExamples: VerticalParameterAlignmentRuleExamples.nonTriggeringExamples,
        triggeringExamples: VerticalParameterAlignmentRuleExamples.triggeringExamples
    )
}

private extension VerticalParameterAlignmentRule {
    final class Visitor: ViolationsSyntaxVisitor<ConfigurationType> {
        override func visitPost(_ node: FunctionDeclSyntax) {
            violations.append(contentsOf: violations(for: node.signature.parameterClause.parameters))
        }

        override func visitPost(_ node: InitializerDeclSyntax) {
            violations.append(contentsOf: violations(for: node.signature.parameterClause.parameters))
        }

        private lazy var visualColumnConverter = VisualColumnConverter(
            locationConverter: locationConverter,
            tabWidth: CurrentRule.configuration?.tabWidth ?? GlobalConfiguration.defaultTabWidth
        )

        private func violations(for params: FunctionParameterListSyntax) -> [AbsolutePosition] {
            guard params.count > 1 else {
                return []
            }

            let paramLocations = params.map { param -> (position: AbsolutePosition, location: SourceLocation) in
                let position = param.positionAfterSkippingLeadingTrivia
                return (position, locationConverter.location(for: position))
            }

            guard let firstParamLoc = paramLocations.first else { return [] }

            lazy var firstParamColumn = visualColumnConverter.column(for: firstParamLoc.location)
            var violations: [AbsolutePosition] = []
            for (index, paramLoc) in paramLocations.enumerated()
                where index > 0 && paramLoc.location.line > firstParamLoc.location.line {
                let previousParamLoc = paramLocations[index - 1]
                if previousParamLoc.location.line < paramLoc.location.line,
                   visualColumnConverter.column(for: paramLoc.location) != firstParamColumn {
                    violations.append(paramLoc.position)
                }
            }

            return violations
        }
    }
}
