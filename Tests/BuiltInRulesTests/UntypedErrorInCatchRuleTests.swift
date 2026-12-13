import TestHelpers
import Testing

@testable import SwiftLintBuiltInRules

@Suite(.rulesRegistered)
struct UntypedErrorInCatchRuleTests {
    @Test(arguments: ["let scopedError", "(let scopedError)"])
    func preservesCustomErrorName(binding: String) {
        let contents = "do { try foo() } catch \(binding) { print(scopedError) }"
        let file = SwiftLintFile(contents: contents)
        let rule = UntypedErrorInCatchRule()

        #expect(rule.validate(file: file).count == 1)
        #expect(rule.correct(file: file) == 0)
        #expect(file.contents == contents)
    }
}
