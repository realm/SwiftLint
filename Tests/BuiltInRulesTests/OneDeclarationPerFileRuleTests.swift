@testable import SwiftLintBuiltInRules
import TestHelpers
import Testing

@Suite(.rulesRegistered)
struct OneDeclarationPerFileRuleTests {
    private func violations(for source: String, configuration: Any? = nil) throws -> [StyleViolation] {
        let rule =
            if let configuration {
                try OneDeclarationPerFileRule(configuration: configuration)
            } else {
                OneDeclarationPerFileRule()
            }
        return rule.validate(file: SwiftLintFile(contents: source))
    }

    @Test
    func defaultConfigurationFlagsPrivateDeclarations() throws {
        let source = """
            public struct Foo {}
            private struct Bar {}
            """
        try #expect(violations(for: source).count == 1)
    }

    @Test
    func allowVisibilityPrivateIgnoresPrivateOnly() throws {
        let config = ["allow_visibility": "private"]
        let nonTriggering = """
            private struct HelperA {}
            public struct Main {}
            private class HelperB {}
            private enum HelperC {}
            private actor HelperD {}
            private protocol HelperE {}
            """
        try #expect(violations(for: nonTriggering, configuration: config).isEmpty)

        let triggering = """
            public struct Main {}
            private struct Helper {}
            fileprivate struct Extra {}
            """
        try #expect(violations(for: triggering, configuration: config).count == 1)
    }

    @Test
    func allowVisibilityFileprivateIgnoresPrivateAndFileprivate() throws {
        let config = ["allow_visibility": "fileprivate"]
        let nonTriggering = """
            private struct HelperA {}
            fileprivate class HelperB {}
            struct Main {}
            fileprivate enum HelperC {}
            """
        try #expect(violations(for: nonTriggering, configuration: config).isEmpty)

        let triggering = """
            struct Main {}
            fileprivate struct Helper {}
            internal struct Extra {}
            """
        try #expect(violations(for: triggering, configuration: config).count == 1)
    }

    @Test
    func allowVisibilityInternalIgnoresImplicitAndExplicitInternal() throws {
        let config = ["allow_visibility": "internal"]
        let nonTriggering = """
            private struct A {}
            fileprivate struct B {}
            struct C {}
            internal struct D {}
            public struct Main {}
            """
        try #expect(violations(for: nonTriggering, configuration: config).isEmpty)

        let triggering = """
            public struct Main {}
            struct Helper {}
            package struct Extra {}
            """
        try #expect(violations(for: triggering, configuration: config).count == 1)
    }

    @Test
    func allowVisibilityPackagePublicOpen() throws {
        let packageSource = """
            package struct A {}
            internal struct B {}
            public struct Main {}
            public struct Extra {}
            """
        try #expect(violations(for: packageSource, configuration: ["allow_visibility": "package"]).count == 1)

        let publicSource = """
            public struct A {}
            public struct B {}
            open class Main {}
            open class Extra {}
            """
        try #expect(violations(for: publicSource, configuration: ["allow_visibility": "public"]).count == 1)

        try #expect(violations(for: publicSource, configuration: ["allow_visibility": "open"]).isEmpty)
    }

    @Test
    func invalidAllowVisibilityThrows() {
        #expect(throws: Issue.self) {
            _ = try OneDeclarationPerFileRule(configuration: ["allow_visibility": "invalid"])
        }
    }
}
