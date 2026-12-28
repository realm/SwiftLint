import SwiftLintCore
import SwiftSyntax

@SwiftSyntaxRule(optIn: true)
struct MultilineSwitchCasePatternsRule: Rule {
    var configuration = SeverityConfiguration<Self>(.warning)

    static let description = RuleDescription(
        identifier: "multiline_switch_case_patterns",
        name: "Multiline Switch Case Patterns",
        description: "When a switch case pattern list spans multiple lines, each pattern should start on its own line",
        kind: .style,
        nonTriggeringExamples: #examples([
            """
            switch value {
            case .first, .second, .third:
                break
            default:
                break
            }
            """,
            """
            switch (type, status) {
            case (.buy, .completed), // Buy
                 (.sell, .completed):
                break
            }
            """,
            """
            switch value {
            case let .item(x, y)
                where x > y:
                break
            }
            """,
        ]),
        triggeringExamples: #examples([
            """
            switch value {
            case .first, ↓.second,
                 .third:
                break
            }
            """,
            """
            switch value {
            case .first,
                 .second, ↓.third:
                break
            }
            """,
            """
            switch value {
            case let .first(x)
                where x > 0, ↓let .second(x):
                break
            }
            """,
            """
            switch (type, status) {
            case (.buy, .completed), ↓(.buy, .pending), ↓(.sell, .completed), ↓(.sell, .pending),
                 (.buyOrder, .completed), ↓(.sellOrder, .completed):
                break
            }
            """,
        ])
    )
}

private extension MultilineSwitchCasePatternsRule {
    final class Visitor: ViolationsSyntaxVisitor<ConfigurationType> {
        override func visitPost(_ node: SwitchCaseItemListSyntax) {
            guard node.count > 1,
                  node.startLocation(converter: locationConverter).line !=
                    node.endLocation(converter: locationConverter).line else {
                return
            }

            for (previous, current) in zip(node, node.dropFirst()) {
                let previousLine = previous.endLocation(converter: locationConverter).line
                if current.startLocation(converter: locationConverter).line == previousLine {
                    violations.append(current.positionAfterSkippingLeadingTrivia)
                }
            }
        }
    }
}
