import SwiftLintCore
import SwiftSyntax

@SwiftSyntaxRule(optIn: true)
struct VerticalParameterAlignmentOnCallRule: Rule {
    var configuration = SeverityConfiguration<Self>(.warning)

    static let description = RuleDescription(
        identifier: "vertical_parameter_alignment_on_call",
        name: "Vertical Parameter Alignment on Call",
        description: "Function parameters should be aligned vertically if they're in multiple lines in a method call",
        kind: .style,
        nonTriggeringExamples: #examples([
            """
            foo(param1: 1, param2: bar
                param3: false, param4: true)
            """,
            """
            foo(param1: 1, param2: bar)
            """,
            """
            résumé(name: "foo",
                   title: "bar")
            """,
            """
            foo(param1: 1, param2: bar
                param3: false,
                param4: true)
            """,
            """
            foo(
               param1: 1
            ) { _ in }
            """,
            """
            UIView.animate(withDuration: 0.4, animations: {
                blurredImageView.alpha = 1
            }, completion: { _ in
                self.hideLoading()
            })
            """,
            """
            UIView.animate(withDuration: 0.4, animations: {
                blurredImageView.alpha = 1
            },
            completion: { _ in
                self.hideLoading()
            })
            """,
            """
            UIView.animate(withDuration: 0.4, animations: {
                blurredImageView.alpha = 1
            } { _ in
                self.hideLoading()
            }
            """,
            """
            foo(param1: 1, param2: { _ in },
                param3: false, param4: true)
            """,
            """
            foo({ _ in
                   bar()
               },
               completion: { _ in
                   baz()
               }
            )
            """,
            """
            foo(param1: 1, param2: [
               0,
               1
            ], param3: 0)
            """,
            """
            myFunc(foo: 0,
                   bar: baz == 0)
            """,
            """
            UIViewPropertyAnimator.runningPropertyAnimator(
                withDuration: 2.0,
                delay: 0.0,
                options: [.curveEaseIn]
            ) {
                // animations
            } completion: { _ in
                // completion
            }
            """,
        ]),
        triggeringExamples: #examples([
            """
            foo(param1: 1, param2: bar,
                            ↓param3: false, param4: true)
            """,
            """
            foo(param1: 1, param2: bar,
             ↓param3: false, param4: true)
            """,
            """
            foo(param1: 1, param2: bar,
                   ↓param3: false,
                   ↓param4: true)
            """,
            """
            foo(param1: 1,
                   ↓param2: { _ in })
            """,
            """
            foo(param1: 1,
                param2: { _ in
            }, param3: 2,
             ↓param4: 0)
            """,
            """
            foo(param1: 1, param2: { _ in },
                   ↓param3: false, param4: true)
            """,
            """
            myFunc(foo: 0,
                    ↓bar: baz == 0)
            """,
            """
            myFunc(foo: 0, bar:
                    baz == 0, ↓baz: true)
            """,
        ])
    )
}

private extension VerticalParameterAlignmentOnCallRule {
    final class Visitor: ViolationsSyntaxVisitor<ConfigurationType> {
        override func visitPost(_ node: FunctionCallExprSyntax) {
            let arguments = node.arguments
            guard arguments.count > 1, let firstArg = arguments.first else {
                return
            }

            var referenceLocation = locationConverter.location(for: firstArg.positionAfterSkippingLeadingTrivia)
            lazy var referenceColumn = visualColumnConverter.column(for: referenceLocation)

            var visitedLines = Set<Int>()
            var previousArgumentWasMultiline = false

            let violatingPositions: [AbsolutePosition] = arguments
                .compactMap { argument -> AbsolutePosition? in
                    defer {
                        previousArgumentWasMultiline = isMultiline(argument: argument)
                    }

                    let position = argument.positionAfterSkippingLeadingTrivia
                    let location = locationConverter.location(for: position)
                    guard location.line > referenceLocation.line else {
                        return nil
                    }

                    let (firstVisit, _) = visitedLines.insert(location.line)
                    guard firstVisit else {
                        return nil
                    }
                    let column = visualColumnConverter.column(for: location)
                    guard column != referenceColumn else {
                        return nil
                    }

                    // if this is the first element on a new line after a closure with multiple lines,
                    // we reset the reference position
                    if previousArgumentWasMultiline {
                        referenceLocation = location
                        referenceColumn = column
                        return nil
                    }

                    return position
                }

            violations.append(contentsOf: violatingPositions)
        }

        private lazy var visualColumnConverter = VisualColumnConverter(
            locationConverter: locationConverter,
            tabWidth: CurrentRule.configuration?.tabWidth ?? GlobalConfiguration.defaultTabWidth
        )

        private func isMultiline(argument: LabeledExprListSyntax.Element) -> Bool {
            let expression = argument.expression
            let startPosition = locationConverter.location(for: expression.positionAfterSkippingLeadingTrivia)
            let endPosition = locationConverter.location(for: expression.endPositionBeforeTrailingTrivia)

            return endPosition.line > startPosition.line
        }
    }
}
