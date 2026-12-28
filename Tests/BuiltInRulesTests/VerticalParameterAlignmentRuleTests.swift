import SwiftLintFramework
import TestHelpers
import Testing

@testable import SwiftLintBuiltInRules

@Suite(.rulesRegistered)
struct VerticalParameterAlignmentRuleTests {
    @Test
    func tabsCountAsOneColumnByDefault() {
        let code = """
            \tfunc foo(a: Void,
            \t\t\t b: Int) {}
            """
        #expect(declarationViolations(in: code, tabWidth: nil) == 1)
        #expect(declarationViolations(in: code, tabWidth: 4) == 0)
    }

    @Test(arguments: [
        """
        func foo(a: Void,
        \t\t b: [String: String] =
                 [:]) {}
        """,
        """
        \t// MARK: - Foo
        \tfunc foo(a: Void,
        \t\t\t b: Int) {}
        """,
        """
        \tinit(foo: Int,
        \t  \t bar: String) {}
        """,
        """
        \tfunc résumé(_ name: String,
        \t\t\t\ttitle: String) {}
        """,
    ])
    func alignedWithTabWidth4(code: String) {
        #expect(declarationViolations(in: code, tabWidth: 4) == 0)
    }

    @Test(arguments: [
        """
        \tfunc foo(a: Void,
        \t\t\t\tb: Int) {}
        """,
        """
        \tfunc foo(a: Void,
        \t\t\t  b: Int) {}
        """,
    ])
    func misalignedWithTabWidth4(code: String) {
        #expect(declarationViolations(in: code, tabWidth: 4) == 1)
    }

    @Test
    func tabWidth8() {
        let code = """
            \tfunc foo(a: Void,
            \t\t b: Int) {}
            """
        #expect(declarationViolations(in: code, tabWidth: 8) == 0)
        #expect(declarationViolations(in: code, tabWidth: 4) == 1)
    }

    @Test
    func callArgumentsRespectTabWidth() {
        let code = """
            \tfoo(a: 1,
            \t\tb: 2)
            """
        #expect(callViolations(in: code, tabWidth: nil) == 1)
        #expect(callViolations(in: code, tabWidth: 4) == 0)
        #expect(callViolations(in: code, tabWidth: 8) == 1)
    }

    private func declarationViolations(in code: String, tabWidth: Int?) -> Int {
        violationCount(in: code, ruleID: VerticalParameterAlignmentRule.identifier, tabWidth: tabWidth)
    }

    private func callViolations(in code: String, tabWidth: Int?) -> Int {
        violationCount(in: code, ruleID: VerticalParameterAlignmentOnCallRule.identifier, tabWidth: tabWidth)
    }

    private func violationCount(in code: String, ruleID: String, tabWidth: Int?) -> Int {
        let configuration = Configuration(rulesMode: .onlyConfiguration([ruleID]), tabWidth: tabWidth)
        return violations(Example(code: code), config: configuration).count
    }
}
