import SwiftLintCore
import SwiftSyntax

@SwiftSyntaxRule(optIn: true)
struct OverriddenSuperCallRule: Rule {
    var configuration = OverriddenSuperCallConfiguration()

    static let description = RuleDescription(
        identifier: "overridden_super_call",
        name: "Overridden Method Calls Super",
        description: "Some overridden methods should always call super.",
        kind: .lint,
        nonTriggeringExamples: #examples([
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {
                    super.viewWillAppear(animated)
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {
                    self.method1()
                    super.viewWillAppear(animated)
                    self.method2()
                }
            }
            """,
            """
            class VC: UIViewController {
                override func loadView() {
                }
            }
            """,
            """
            class Some {
                func viewWillAppear(_ animated: Bool) {
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewDidLoad() {
                defer {
                    super.viewDidLoad()
                    }
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {
                    if animated {
                        UIView.transition(
                            with: contextView,
                            duration: 0.25,
                            options: .curveEaseInOut,
                            animations: {
                                self.contextView.transform = .identity
                            },
                            completion: { _ in
                                super.viewWillAppear(true)
                            }
                        )
                    } else {
                        super.viewWillAppear(false)
                    }
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {
                    if animated {
                        super.viewWillAppear(true)
                    } else if isMovingToParent {
                        super.viewWillAppear(false)
                    } else {
                        super.viewWillAppear(animated)
                    }
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {
                    if animated {
                        super.viewWillAppear(true)
                        return
                    }
                    super.viewWillAppear(false)
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {
                    guard animated else {
                        super.viewWillAppear(false)
                        return
                    }
                    super.viewWillAppear(true)
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {
                    switch state {
                    case .a:
                        super.viewWillAppear(animated)
                    case .b:
                        self.method()
                        fallthrough
                    case .c:
                        super.viewWillAppear(false)
                    }
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {
                    #if DEBUG
                    super.viewWillAppear(animated)
                    #else
                    super.viewWillAppear(false)
                    #endif
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {
                    if animated {
                        if isMovingToParent {
                            super.viewWillAppear(true)
                        } else {
                            super.viewWillAppear(false)
                        }
                    } else {
                        super.viewWillAppear(false)
                    }
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {
                    class Nested: UIViewController {
                        override func viewWillAppear(_ animated: Bool) {
                            super.viewWillAppear(animated)
                        }
                    }
                    super.viewWillAppear(animated)
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {
                    do {
                        try something()
                        return
                    } catch {
                        super.viewWillAppear(false)
                    }
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {
                    guard animated else {
                        super.viewWillAppear(false)
                        fatalError()
                    }
                    super.viewWillAppear(true)
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {
                    do {
                        try work()
                        super.viewWillAppear(animated)
                    } catch {
                        super.viewWillAppear(false)
                    }
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {
                    do {
                        super.viewWillAppear(animated)
                        return
                    } catch {
                        super.viewWillAppear(false)
                    }
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {
                    do {
                        do {
                            try work()
                            return
                        } catch {
                            super.viewWillAppear(true)
                        }
                    } catch {
                        super.viewWillAppear(false)
                    }
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {
                    _ = animated ? super.viewWillAppear(true) : super.viewWillAppear(false)
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {
                    _ = animated
                        ? super.viewWillAppear(true)
                        : isMovingToParent ? super.viewWillAppear(false) : super.viewWillAppear(animated)
                }
            }
            """,
        ]),
        triggeringExamples: #examples([
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {↓
                    //Not calling to super
                    self.method()
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {↓
                    super.viewWillAppear(animated)
                    //Other code
                    super.viewWillAppear(animated)
                }
            }
            """,
            """
            class VC: UIViewController {
                override func didReceiveMemoryWarning() {↓
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {↓
                    if animated {
                        super.viewWillAppear(true)
                        super.viewWillAppear(false)
                    } else {
                        super.viewWillAppear(false)
                    }
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {↓
                    if animated {
                        super.viewWillAppear(true)
                    }
                    super.viewWillAppear(animated)
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {↓
                    if animated {
                        super.viewWillAppear(true)
                    } else {
                        self.method()
                    }
                    super.viewWillAppear(animated)
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {↓
                    switch state {
                    case .a:
                        super.viewWillAppear(animated)
                        fallthrough
                    case .b:
                        super.viewWillAppear(false)
                    }
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {↓
                    perform {
                        super.viewWillAppear(animated)
                        return
                    }
                    super.viewWillAppear(animated)
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {↓
                    class Nested: UIViewController {
                        override func viewWillAppear(_ animated: Bool) {
                            super.viewWillAppear(animated)
                        }
                    }
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {↓
                    do {
                        try something()
                        return
                    } catch {
                        super.viewWillAppear(false)
                        super.viewWillAppear(false)
                    }
                }
            }
            """,
            """
            class VC: UIViewController {
                override func viewWillAppear(_ animated: Bool) {↓
                    do {
                        super.viewWillAppear(animated)
                        try work()
                    } catch {
                        super.viewWillAppear(false)
                    }
                }
            }
            """,
        ])
    )
}

private extension OverriddenSuperCallRule {
    final class Visitor: ViolationsSyntaxVisitor<ConfigurationType> {
        override var skippableDeclarations: [any DeclSyntaxProtocol.Type] { [ProtocolDeclSyntax.self] }

        override func visitPost(_ node: FunctionDeclSyntax) {
            guard let body = node.body,
                  node.modifiers.contains(keyword: .override),
                  !node.modifiers.containsStaticOrClass,
                  case let name = node.resolvedName,
                  configuration.resolvedMethodNames.contains(name) else {
                return
            }

            let superCallsCount = node.numberOfCallsToSuper()
            if superCallsCount == 0 {
                violations.append(ReasonedRuleViolation(
                    position: body.leftBrace.endPositionBeforeTrailingTrivia,
                    reason: "Method '\(name)' should call to super function"
                ))
            } else if superCallsCount > 1 {
                violations.append(ReasonedRuleViolation(
                    position: body.leftBrace.endPositionBeforeTrailingTrivia,
                    reason: "Method '\(name)' should call to super only once"
                ))
            }
        }
    }
}
