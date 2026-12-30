import SwiftLintCore

@AutoConfigParser
struct OneDeclarationPerFileConfiguration: SeverityBasedRuleConfiguration {
    @ConfigurationElement(key: "severity")
    private(set) var severityConfiguration = SeverityConfiguration<Parent>(.warning)
    @ConfigurationElement(key: "allow_visibility")
    private(set) var allowVisibility: AccessControlLevel?
}
