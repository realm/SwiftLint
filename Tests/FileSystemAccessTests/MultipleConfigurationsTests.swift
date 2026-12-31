import Foundation
import TestHelpers
import Testing

@testable import SwiftLintBuiltInRules
@testable import SwiftLintFramework

// swiftlint:disable file_length

private extension Configuration {
    func contains<T: Rule>(rule _: T.Type) -> Bool {
        rules.contains { $0 is T }
    }
}

@Suite(.rulesRegistered)
struct MultipleConfigurationsTests { // swiftlint:disable:this type_body_length
    // MARK: - Rules Merging
    @Test(.workingDirectory(Constants.Dir.level0))
    func merge() {
        let config0Merge2 = Constants.Config._0.merged(withChild: Constants.Config._2)

        #expect(!Constants.Config._0.contains(rule: ForceCastRule.self))
        #expect(Constants.Config._2.contains(rule: ForceCastRule.self))
        #expect(!config0Merge2.contains(rule: ForceCastRule.self))

        #expect(Constants.Config._0.contains(rule: TodoRule.self))
        #expect(Constants.Config._2.contains(rule: TodoRule.self))
        #expect(config0Merge2.contains(rule: TodoRule.self))

        #expect(!Constants.Config._3.contains(rule: TodoRule.self))
        #expect(!config0Merge2.merged(withChild: Constants.Config._3).contains(rule: TodoRule.self))
    }

    // MARK: - Merging Aspects
    @Test
    func warningThresholdMerging() {
        func configuration(forWarningThreshold warningThreshold: Int?) -> Configuration {
            Configuration(
                warningThreshold: warningThreshold,
                reporter: XcodeReporter.identifier
            )
        }
        #expect(configuration(forWarningThreshold: 3)
            .merged(withChild: configuration(forWarningThreshold: 2)).warningThreshold == 2)
        #expect(configuration(forWarningThreshold: nil)
            .merged(withChild: configuration(forWarningThreshold: 2)).warningThreshold == 2)
        #expect(configuration(forWarningThreshold: 3)
            .merged(withChild: configuration(forWarningThreshold: nil)).warningThreshold == 3)
        #expect(configuration(forWarningThreshold: nil)
            .merged(withChild: configuration(forWarningThreshold: nil)).warningThreshold == nil)
    }

    @Test
    func onlyRulesMerging() {
        let baseConfiguration = Configuration(
            rulesMode: .defaultConfiguration(
                disabled: [],
                optIn: [
                    ForceTryRule.identifier,
                    ForceCastRule.identifier,
                ]
            )
        )
        let onlyConfiguration = Configuration(rulesMode: .onlyConfiguration([TodoRule.identifier]))
        #expect(baseConfiguration.contains(rule: TodoRule.self))
        #expect(onlyConfiguration.rules.count == 1)
        #expect(onlyConfiguration.rules.first is TodoRule)

        let mergedConfiguration1 = baseConfiguration.merged(withChild: onlyConfiguration)
        #expect(mergedConfiguration1.rules.count == 1)
        #expect(mergedConfiguration1.rules.first is TodoRule)

        // Also test the other way around
        let mergedConfiguration2 = onlyConfiguration.merged(withChild: baseConfiguration)
        #expect(mergedConfiguration2.rules.count == 3) // 2 opt-ins + 1 from the only rules
        #expect(mergedConfiguration2.contains(rule: TodoRule.self))
        #expect(mergedConfiguration2.contains(rule: ForceCastRule.self))
        #expect(mergedConfiguration2.contains(rule: ForceTryRule.self))
    }

    @Test
    func onlyRuleMerging() {
        let ruleIdentifier = TodoRule.identifier
        let onlyRuleConfiguration = Configuration.onlyRuleConfiguration(ruleIdentifier)

        let emptyDefaultConfiguration = Configuration.emptyDefaultConfiguration()
        let mergedConfiguration1 = onlyRuleConfiguration.merged(withChild: emptyDefaultConfiguration)
        #expect(mergedConfiguration1.rules.count == 1)
        #expect(mergedConfiguration1.rules.first is TodoRule)

        let disabledDefaultConfiguration = Configuration.disabledDefaultConfiguration(ruleIdentifier)
        let mergedConfiguration2 = onlyRuleConfiguration.merged(withChild: disabledDefaultConfiguration)
        #expect(mergedConfiguration2.rules.isEmpty)

        let enabledOnlyConfiguration = Configuration.enabledOnlyConfiguration(ForceTryRule.identifier)
        let mergedConfiguration3 = onlyRuleConfiguration.merged(withChild: enabledOnlyConfiguration)
        #expect(mergedConfiguration3.rules.count == 1)
        #expect(mergedConfiguration3.rules.first is TodoRule)
    }

    @Test
    func customRulesMerging() {
        let mergedConfiguration = Constants.Config._0CustomRules.merged(
            withChild: Constants.Config._2CustomRules,
            rootDirectory: URL.cwd
        )
        guard let mergedCustomRules = mergedConfiguration.rules.customRules
            else {
            Issue.record("Custom rules are expected to be present")
            return
        }
        #expect(
            mergedCustomRules.configuration.customRuleConfigurations.contains { $0.identifier == "no_abc" }
        )
        #expect(
            mergedCustomRules.configuration.customRuleConfigurations.contains { $0.identifier == "no_abcd" }
        )
    }

    @Test
    func mergingAllowsDisablingParentsCustomRules() {
        let mergedConfiguration = Constants.Config._0CustomRules.merged(
            withChild: Constants.Config._2CustomRulesDisabled,
            rootDirectory: URL.cwd
        )
        guard let mergedCustomRules = mergedConfiguration.rules.customRules
            else {
            Issue.record("Custom rules are expected to be present")
            return
        }
        #expect(!mergedCustomRules.configuration.customRuleConfigurations.contains { $0.identifier == "no_abc" })
        #expect(mergedCustomRules.configuration.customRuleConfigurations.contains { $0.identifier == "no_abcd" })
    }

    @Test
    func customRulesMergingWithOnlyRulesCase1() {
        // The base configuration is in only rules mode
        // The child configuration is in the default rules mode
        // => all custom rules should be considered
        let mergedConfiguration = Constants.Config._0CustomRulesOnly.merged(
            withChild: Constants.Config._2CustomRules,
            rootDirectory: URL.cwd
        )
        guard let mergedCustomRules = mergedConfiguration.rules.customRules
            else {
            Issue.record("Custom rules are expected to be present")
            return
        }
        #expect(
            mergedCustomRules.configuration.customRuleConfigurations.contains { $0.identifier == "no_abc" }
        )
        #expect(
            mergedCustomRules.configuration.customRuleConfigurations.contains { $0.identifier == "no_abcd" }
        )
    }

    @Test
    func customRulesMergingWithOnlyRulesCase2() {
        // The base configuration is in only rules mode
        // The child configuration is in the only rules mode
        // => only the custom rules from the child configuration should be considered
        // (because custom rules from base configuration would require explicit mention as one of the `only_rules`)
        let mergedConfiguration = Constants.Config._0CustomRulesOnly.merged(
            withChild: Constants.Config._2CustomRulesOnly,
            rootDirectory: URL.cwd
        )
        guard let mergedCustomRules = mergedConfiguration.rules.customRules
            else {
            Issue.record("Custom rules are expected to be present")
            return
        }
        #expect(!mergedCustomRules.configuration.customRuleConfigurations.contains { $0.identifier == "no_abc" })
        #expect(mergedCustomRules.configuration.customRuleConfigurations.contains { $0.identifier == "no_abcd" })
    }

    @Test
    func customRulesReconfiguration() {
        // Custom Rule severity gets reconfigured to "error"
        let mergedConfiguration = Constants.Config._0CustomRulesOnly.merged(
            withChild: Constants.Config._2CustomRulesReconfig,
            rootDirectory: URL.cwd
        )
        guard let mergedCustomRules = mergedConfiguration.rules.customRules
            else {
            Issue.record("Custom rules are expected to be present")
            return
        }
        #expect(
            mergedCustomRules.configuration.customRuleConfigurations.filter { $0.identifier == "no_abc" }.count == 1
        )
        guard let customRule = (mergedCustomRules.configuration.customRuleConfigurations.first {
            $0.identifier == "no_abc"
        }) else {
            Issue.record("Custom rule is expected to be present")
            return
        }
        #expect(customRule.severityConfiguration.severity == .error)
    }

    // MARK: - Nested Configurations
    @Test(.workingDirectory(Constants.Dir.level0))
    func level0() {
        #expect(
            Constants.Config._0.configuration(for: SwiftLintFile(path: Constants.Swift._0)!)
                == Constants.Config._0
        )
    }

    @Test(.workingDirectory(Constants.Dir.level0))
    func level1() {
        #expect(
            Constants.Config._0.configuration(for: SwiftLintFile(path: Constants.Swift._1)!)
                == Constants.Config._0
        )
    }

    @Test
    func level2() {
        let config = Constants.Config._0.configuration(for: SwiftLintFile(path: Constants.Swift._2)!)
        var config2 = Constants.Config._2
        config2.fileGraph = Configuration.FileGraph(rootDirectory: Constants.Dir.level2)

        #expect(config == Constants.Config._0.merged(withChild: config2, rootDirectory: config.rootDirectory))
    }

    @Test
    func level3() {
        let config = Constants.Config._0.configuration(for: SwiftLintFile(path: Constants.Swift._3)!)
        var config3 = Constants.Config._3
        config3.fileGraph = Configuration.FileGraph(rootDirectory: Constants.Dir.level3)

        #expect(config == Constants.Config._0.merged(withChild: config3, rootDirectory: config.rootDirectory))
    }

    @Test
    func nestedConfigurationForOnePathPassedIn() {
        // If a path to one or more configuration files is specified, nested configurations should be ignored
        let config = Configuration(configurationFiles: [Constants.Yml._0])
        #expect(config.configuration(for: SwiftLintFile(path: Constants.Swift._3)!) == config)
    }

    @Test
    func parentConfigIsIgnoredAsNestedConfiguration() {
        // If a configuration has already been used to build the main config,
        // it should not again be regarded as a nested config
        #expect(
            Constants.Config.nested.configuration(for: SwiftLintFile(path: Constants.Swift.nestedSub)!)
                == Constants.Config.nested
        )
    }

    // MARK: - Child & Parent Configs
    @Test(
        .disabled(if: isRunningWithBazel),
        arguments: [Constants.Dir.childConfigTest1, Constants.Dir.childConfigTest2],
    )
    func validChildConfig(_ path: URL) {
        CurrentWorkingDirectory.$url.withValue(path) {
            assertEqualExceptForFileGraph(
                Configuration(configurationFiles: ["main.yml".url()]),
                Configuration(configurationFiles: ["expected.yml".url()])
            )
        }
    }

    @Test(arguments: [Constants.Dir.parentConfigTest1, Constants.Dir.parentConfigTest2])
    func validParentConfig(_ path: URL) {
        CurrentWorkingDirectory.$url.withValue(path) {
            assertEqualExceptForFileGraph(
                Configuration(configurationFiles: ["main.yml".url()]),
                Configuration(configurationFiles: ["expected.yml".url()])
            )
        }
    }

    @Test(
        .disabled(if: isRunningWithBazel),
        arguments: [Constants.Dir.childConfigTest1, Constants.Dir.childConfigTest2],
    )
    func commandLineChildConfigs(_ path: URL) {
        CurrentWorkingDirectory.$url.withValue(path) {
            assertEqualExceptForFileGraph(
                Configuration(
                    configurationFiles: [
                        "main.yml".url(),
                        "child1.yml".url(),
                        "child2.yml".url(),
                    ]
                ),
                Configuration(configurationFiles: ["expected.yml".url()])
            )
        }
    }

    @Test(
        arguments: [
            Constants.Dir.childConfigCycle1,
            Constants.Dir.childConfigCycle2,
            Constants.Dir.childConfigCycle3,
            Constants.Dir.parentConfigCycle1,
            Constants.Dir.parentConfigCycle2,
            Constants.Dir.parentConfigCycle3,
        ],
    )
    func configCycleDetection(_ path: URL) {
        CurrentWorkingDirectory.$url.withValue(path) {
            // If the cycle is properly detected, the config should equal the default config.
            #expect(Configuration(configurationFiles: []) == Configuration())
        }
    }

    @Test(.workingDirectory(Constants.Dir.childConfigCycle4))
    func commandLineConfigsCycleDetection() {
        // If the cycle is properly detected, the config should equal the default config.
        assertEqualExceptForFileGraph(
            Configuration(
                configurationFiles: ["main.yml".url(), "child.yml".url()],
                useDefaultConfigOnFailure: true
            ),
            Configuration()
        )
    }

    @Test
    func parentChildOptInAndDisable() {
        struct TestCase: Equatable {
            let optedInInParent: Bool
            let disabledInParent: Bool
            let optedInInChild: Bool
            let disabledInChild: Bool
            let isEnabled: Bool
            var message: String {
                "optedInInParent = \(optedInInParent) " +
                "disabledInParent = \(disabledInParent) " +
                "optedInInChild = \(optedInInChild) " +
                "disabledInChild = \(disabledInChild)"
            }
        }
        let testCases: [TestCase] = [
            // swiftlint:disable line_length
            TestCase(optedInInParent: false, disabledInParent: false, optedInInChild: false, disabledInChild: false, isEnabled: false),
            TestCase(optedInInParent: true, disabledInParent: false, optedInInChild: false, disabledInChild: false, isEnabled: true),
            TestCase(optedInInParent: false, disabledInParent: true, optedInInChild: false, disabledInChild: false, isEnabled: false),
            TestCase(optedInInParent: true, disabledInParent: true, optedInInChild: false, disabledInChild: false, isEnabled: false),
            TestCase(optedInInParent: false, disabledInParent: false, optedInInChild: true, disabledInChild: false, isEnabled: true),
            TestCase(optedInInParent: true, disabledInParent: false, optedInInChild: true, disabledInChild: false, isEnabled: true),
            TestCase(optedInInParent: false, disabledInParent: true, optedInInChild: true, disabledInChild: false, isEnabled: true),
            TestCase(optedInInParent: true, disabledInParent: true, optedInInChild: true, disabledInChild: false, isEnabled: true),
            TestCase(optedInInParent: false, disabledInParent: false, optedInInChild: false, disabledInChild: true, isEnabled: false),
            TestCase(optedInInParent: true, disabledInParent: false, optedInInChild: false, disabledInChild: true, isEnabled: false),
            TestCase(optedInInParent: false, disabledInParent: true, optedInInChild: false, disabledInChild: true, isEnabled: false),
            TestCase(optedInInParent: true, disabledInParent: true, optedInInChild: false, disabledInChild: true, isEnabled: false),
            TestCase(optedInInParent: false, disabledInParent: false, optedInInChild: true, disabledInChild: true, isEnabled: false),
            TestCase(optedInInParent: true, disabledInParent: false, optedInInChild: true, disabledInChild: true, isEnabled: false),
            TestCase(optedInInParent: false, disabledInParent: true, optedInInChild: true, disabledInChild: true, isEnabled: false),
            TestCase(optedInInParent: true, disabledInParent: true, optedInInChild: true, disabledInChild: true, isEnabled: false),
            // swiftlint:enable line_length
        ]
        #expect(testCases.unique.count == 4 * 4)
        let ruleType = ImplicitReturnRule.self
        #expect((ruleType as Any) is any OptInRule.Type)
        let ruleIdentifier = ruleType.identifier
        for testCase in testCases {
            let parentConfiguration = Configuration(rulesMode: .defaultConfiguration(
                disabled: testCase.disabledInParent ? [ruleIdentifier] : [],
                optIn: testCase.optedInInParent ? [ruleIdentifier] : []
            ))
            let childConfiguration = Configuration(rulesMode: .defaultConfiguration(
                disabled: testCase.disabledInChild ? [ruleIdentifier] : [],
                optIn: testCase.optedInInChild ? [ruleIdentifier] : []
            ))
            let mergedConfiguration = parentConfiguration.merged(withChild: childConfiguration)
            let isEnabled = mergedConfiguration.contains(rule: ruleType)
            #expect(isEnabled == testCase.isEnabled, Comment(rawValue: testCase.message))
        }
    }

    @Test
    func parentChildDisableForDefaultRule() {
        struct TestCase: Equatable {
            let disabledInParent: Bool
            let disabledInChild: Bool
            let isEnabled: Bool
            var message: String {
                "disabledInParent = \(disabledInParent) disabledInChild = \(disabledInChild)"
            }
        }
        let testCases: [TestCase] = [
            TestCase(disabledInParent: false, disabledInChild: false, isEnabled: true),
            TestCase(disabledInParent: true, disabledInChild: false, isEnabled: false),
            TestCase(disabledInParent: false, disabledInChild: true, isEnabled: false),
            TestCase(disabledInParent: true, disabledInChild: true, isEnabled: false),
        ]
        #expect(testCases.unique.count == 2 * 2)
        let ruleType = BlanketDisableCommandRule.self
        #expect(!(ruleType is any OptInRule.Type))
        let ruleIdentifier = ruleType.identifier
        for testCase in testCases {
            let parentConfiguration = Configuration(
                rulesMode: .defaultConfiguration(disabled: testCase.disabledInParent ? [ruleIdentifier] : [], optIn: [])
            )
            let childConfiguration = Configuration(
                rulesMode: .defaultConfiguration(disabled: testCase.disabledInChild ? [ruleIdentifier] : [], optIn: [])
            )
            let mergedConfiguration = parentConfiguration.merged(withChild: childConfiguration)
            let isEnabled = mergedConfiguration.contains(rule: ruleType)
            #expect(isEnabled == testCase.isEnabled, Comment(rawValue: testCase.message))
        }
    }

    @Test
    func parentOnlyRulesAndChildOptInAndDisabled() {
        struct TestCase: Equatable {
            let optedInInChild: Bool
            let disabledInChild: Bool
            let isEnabled: Bool
            var message: String {
                "optedInInChild = \(optedInInChild) disabledInChild = \(disabledInChild)"
            }
        }
        let testCases: [TestCase] = [
            TestCase(optedInInChild: false, disabledInChild: false, isEnabled: true),
            TestCase(optedInInChild: true, disabledInChild: false, isEnabled: true),
            TestCase(optedInInChild: false, disabledInChild: true, isEnabled: false),
            TestCase(optedInInChild: true, disabledInChild: true, isEnabled: false),
        ]
        #expect(testCases.unique.count == 2 * 2)
        let ruleType = ImplicitReturnRule.self
        #expect((ruleType as Any) is any OptInRule.Type)
        let ruleIdentifier = ruleType.identifier
        let parentConfiguration = Configuration(rulesMode: .onlyConfiguration([ruleIdentifier]))
        for testCase in testCases {
            let childConfiguration = Configuration(rulesMode: .defaultConfiguration(
                disabled: testCase.disabledInChild ? [ruleIdentifier] : [],
                optIn: testCase.optedInInChild ? [ruleIdentifier] : []
            ))
            let mergedConfiguration = parentConfiguration.merged(withChild: childConfiguration)
            let isEnabled = mergedConfiguration.contains(rule: ruleType)
            #expect(isEnabled == testCase.isEnabled, Comment(rawValue: testCase.message))
        }
    }

    // MARK: Warnings about configurations for disabled rules
    @Test
    func defaultConfigurationDisabledRuleWarnings() {
        let optInRuleType = ImplicitReturnRule.self
        #expect((optInRuleType as Any) is any OptInRule.Type)
        testDefaultConfigurationDisabledRuleWarnings(for: optInRuleType)

        let defaultRuleType = BlockBasedKVORule.self
        #expect(!((defaultRuleType as Any) is any OptInRule.Type))
        testDefaultConfigurationDisabledRuleWarnings(for: defaultRuleType)
    }

    private func testDefaultConfigurationDisabledRuleWarnings(for ruleType: any Rule.Type) {
        let ruleIdentifier = ruleType.identifier

        let parentConfigurations = [
            nil,
            Configuration.emptyDefaultConfiguration(),
            Configuration.optInDefaultConfiguration(ruleIdentifier),
            Configuration.optInDisabledDefaultConfiguration(ruleIdentifier),
            Configuration.disabledDefaultConfiguration(ruleIdentifier),
            Configuration.emptyOnlyConfiguration(),
            Configuration.enabledOnlyConfiguration(ruleIdentifier),
            Configuration.allEnabledConfiguration(),
        ]

        let configurations = [
            Configuration(rulesMode: .defaultConfiguration(disabled: [], optIn: [])),
            Configuration(rulesMode: .defaultConfiguration(disabled: [], optIn: [ruleIdentifier])),
            Configuration(rulesMode: .defaultConfiguration(disabled: [ruleIdentifier], optIn: [ruleIdentifier])),
            Configuration(rulesMode: .defaultConfiguration(disabled: [ruleIdentifier], optIn: [])),
        ]

        for parentConfiguration in parentConfigurations {
            for configuration in configurations {
                testParentConfiguration(parentConfiguration, configuration: configuration, ruleType: ruleType)
            }
        }
    }

    private func testParentConfiguration(
        _ parentConfiguration: Configuration?,
        configuration: Configuration,
        ruleType: any Rule.Type
    ) {
        guard case let .defaultConfiguration(disabledRules, optInRules) = configuration.rulesMode else {
            Issue.record("Configuration rulesMode was not the default")
            return
        }

        let mergedConfiguration = parentConfiguration?.merged(withChild: configuration) ?? configuration
        let isEnabled = mergedConfiguration.contains(rule: ruleType)
        let issue = Configuration.validateConfiguredRuleIsEnabled(
            parentConfiguration: parentConfiguration,
            disabledRules: disabledRules,
            optInRules: optInRules,
            ruleType: ruleType
        )
        #expect(isEnabled == (issue == nil))
        guard let issue else {
            return
        }
        let ruleIdentifier = ruleType.identifier

        guard disabledRules.isEmpty, optInRules.isEmpty else {
            #expect(issue == Issue.ruleDisabledInDisabledRules(ruleID: ruleIdentifier))
            return
        }

        if parentConfiguration == nil ||
            parentConfiguration == Configuration.emptyDefaultConfiguration() {
            #expect(issue == Issue.ruleNotEnabledInOptInRules(ruleID: ruleIdentifier))
        } else if parentConfiguration == Configuration.emptyOnlyConfiguration() {
            if ruleType is any OptInRule.Type {
                #expect(issue == Issue.ruleNotEnabledInOptInRules(ruleID: ruleIdentifier))
            } else {
                #expect(issue == Issue.ruleNotEnabledInParentOnlyRules(ruleID: ruleIdentifier))
            }
        } else if parentConfiguration == Configuration.optInDisabledDefaultConfiguration(ruleIdentifier) ||
            parentConfiguration == Configuration.disabledDefaultConfiguration(ruleIdentifier) {
            #expect(issue == Issue.ruleDisabledInParentConfiguration(ruleID: ruleIdentifier))
        }
    }

    @Test
    func onlyConfigurationDisabledRulesWarnings() {
        let optInRuleType = ImplicitReturnRule.self
        #expect((optInRuleType as Any) is any OptInRule.Type)
        testOnlyConfigurationDisabledRulesWarnings(ruleType: optInRuleType)

        let defaultRuleType = BlockBasedKVORule.self
        #expect(!((defaultRuleType as Any) is any OptInRule.Type))
        testOnlyConfigurationDisabledRulesWarnings(ruleType: defaultRuleType)
    }

    private func testOnlyConfigurationDisabledRulesWarnings(ruleType: any Rule.Type) {
        let issue = Configuration.validateConfiguredRuleIsEnabled(onlyRules: [], ruleType: ruleType)
        #expect(issue == Issue.ruleNotPresentInOnlyRules(ruleID: ruleType.identifier))
        #expect(
            Configuration.validateConfiguredRuleIsEnabled(onlyRules: [ruleType.identifier], ruleType: ruleType) == nil
        )
    }

    // MARK: - Remote Configs
    @Test(.temporaryDirectory(withFixture: Constants.Dir.remoteConfigChild))
    func validRemoteChildConfig() {
        let mockedNetworkResults = [
            "https://www.mock.com":
            """
            included:
              - Test/Test1/Test/Test
              - Test/Test2/Test/Test
            """,
        ]
        let remoteConfig = Configuration.FileGraph.FilePath.$mockedNetworkResults.withValue(mockedNetworkResults) {
            Configuration(configurationFiles: ["main.yml".url()])
        }
        assertEqualExceptForFileGraph(
            remoteConfig,
            Configuration(configurationFiles: ["expected.yml".url()])
        )
    }

    @Test(.temporaryDirectory(withFixture: Constants.Dir.remoteConfigParent))
    func validRemoteParentConfig() {
        let mockedNetworkResults = [
            "https://www.mock.com":
            """
            included:
              - Test/Test1
              - Test/Test2

            excluded:
              - Test/Test1/Test
              - Test/Test2/Test

            line_length: 80
            """,
        ]
        let remoteConfig = Configuration.FileGraph.FilePath.$mockedNetworkResults.withValue(mockedNetworkResults) {
            Configuration(configurationFiles: ["main.yml".url()])
        }
        assertEqualExceptForFileGraph(
            remoteConfig,
            Configuration(configurationFiles: ["expected.yml".url()])
        )
    }

    @Test(.temporaryDirectory(withFixture: Constants.Dir.remoteConfigLocalRef))
    func remoteConfigNotAllowedToReferenceLocalConfig() {
        let mockedNetworkResults = [
            "https://www.mock.com":
            """
            line_length: 60

            child_config: child.yml
            """,
        ]
        let remoteConfig = Configuration.FileGraph.FilePath.$mockedNetworkResults.withValue(mockedNetworkResults) {
            Configuration(configurationFiles: []) // Not specifying a file means the .swiftlint.yml will be used.
        }

        // If the remote file is not allowed to reference a local file, the config should equal the default config.
        #expect(remoteConfig == Configuration())
    }

    @Test(.temporaryDirectory(withFixture: Constants.Dir.remoteConfigCycle))
    func remoteConfigCycleDetection() {
        let mockedNetworkResults = [
            "https://www.mock.com":
            """
            child_config: https://www.mock.com
            """,
        ]
        let remoteConfig = Configuration.FileGraph.FilePath.$mockedNetworkResults.withValue(mockedNetworkResults) {
            Configuration(configurationFiles: []) // Not specifying a file means the .swiftlint.yml will be used.
        }
        // If the cycle is properly detected, the config should equal the default config.
        #expect(remoteConfig == Configuration())
    }

    // MARK: - Nested & Child Config Excluded Paths
    @Test(.temporaryDirectory)
    func nestedConfigWithParentConfigHonorsExcludedPaths() async throws {
        let root = URL.cwd
        let sub = root.appending(path: "Sub", directoryHint: .isDirectory)
        let generated = sub.appending(path: "Generated", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: generated, withIntermediateDirectories: true)

        try """
            allow_zero_lintable_files: true
            disabled_rules:
              - trailing_newline
            """.write(to: root.appending(path: ".swiftlint.yml"), atomically: true, encoding: .utf8)
        try """
            parent_config: ../.swiftlint.yml
            excluded:
              - WidgetExtension.swift
              - ./LocalExcluded.swift
              - Generated
              - "*.generated.swift"
            """.write(to: sub.appending(path: ".swiftlint.yml"), atomically: true, encoding: .utf8)

        for file in [
            sub.appending(path: "WidgetExtension.swift"),
            sub.appending(path: "LocalExcluded.swift"),
            generated.appending(path: "Gen.swift"),
            sub.appending(path: "Foo.generated.swift"),
            sub.appending(path: "Keep.swift"),
        ] {
            try "let value = 1\n".write(to: file, atomically: true, encoding: .utf8)
        }

        // Linting Sub with an absolute path from root (exact #3645 scenario).
        #expect(try await visitedFileNames(workingDirectory: root, paths: [sub]) == ["Keep.swift"])
        // Linting Sub with a relative path from root.
        #expect(try await visitedFileNames(workingDirectory: root, paths: ["Sub".url()]) == ["Keep.swift"])
        // Linting `.` from inside Sub.
        #expect(try await visitedFileNames(workingDirectory: sub, paths: [sub]) == ["Keep.swift"])
        // Passing an excluded file directly from root.
        #expect(
            try await visitedFileNames(
                workingDirectory: root,
                paths: [sub.appending(path: "WidgetExtension.swift")]
            ).isEmpty
        )
    }

    @Test(.temporaryDirectory)
    func nestedConfigHonorsExcludedGlobAndParentRelativePaths() async throws {
        let root = URL.cwd
        let sub = root.appending(path: "Sub", directoryHint: .isDirectory)
        let subDeep = sub.appending(path: "Deep", directoryHint: .isDirectory)
        let subGenerated = sub.appending(path: "Generated", directoryHint: .isDirectory)
        let other = root.appending(path: "Other", directoryHint: .isDirectory)
        for directory in [subDeep, subGenerated, other] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }

        let absExcluded = sub.appending(path: "AbsExcluded.swift")
        try "excluded:\n  - RootExcluded.swift\n".write(
            to: root.appending(path: ".swiftlint.yml"),
            atomically: true,
            encoding: .utf8
        )
        try """
            excluded:
              - "**/*.generated.swift"
              - Generated/*.swift
              - ../Sub/RelativeExcluded.swift
              - "\(absExcluded.path)"
            """.write(to: sub.appending(path: ".swiftlint.yml"), atomically: true, encoding: .utf8)

        for file in [
            root.appending(path: "RootExcluded.swift"),
            sub.appending(path: "RelativeExcluded.swift"),
            absExcluded,
            subDeep.appending(path: "Foo.generated.swift"),
            subGenerated.appending(path: "Gen.swift"),
            sub.appending(path: "Keep.swift"),
            other.appending(path: "OtherKeep.swift"),
        ] {
            try "let value = 1\n".write(to: file, atomically: true, encoding: .utf8)
        }

        // Root's excluded entry must be preserved when merging the nested config.
        let rootConfig = Configuration(configurationFiles: [])
        let nestedConfig = rootConfig.configuration(for: SwiftLintFile(path: sub.appending(path: "Keep.swift"))!)
        #expect(nestedConfig.excludedPaths.contains(root.appending(path: "RootExcluded.swift").standardizedFileURL))

        #expect(
            try await visitedFileNames(workingDirectory: root, paths: [root])
                == ["Keep.swift", "OtherKeep.swift"]
        )
    }

    @Test(.temporaryDirectory)
    func childConfigHonorsExcludedRelativeToChildDirectory() async throws {
        let root = URL.cwd
        let sub = root.appending(path: "Sub", directoryHint: .isDirectory)
        let generated = sub.appending(path: "Generated", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: generated, withIntermediateDirectories: true)

        try """
            child_config: Sub/.swiftlint.yml
            excluded:
              - RootExcluded.swift
            """.write(to: root.appending(path: ".swiftlint.yml"), atomically: true, encoding: .utf8)
        try """
            excluded:
              - WidgetExtension.swift
              - Generated
              - "*.generated.swift"
              - ../SharedExcluded.swift
            """.write(to: sub.appending(path: ".swiftlint.yml"), atomically: true, encoding: .utf8)

        for file in [
            root.appending(path: "RootExcluded.swift"),
            root.appending(path: "SharedExcluded.swift"),
            root.appending(path: "RootKeep.swift"),
            sub.appending(path: "WidgetExtension.swift"),
            generated.appending(path: "Gen.swift"),
            sub.appending(path: "Foo.generated.swift"),
            sub.appending(path: "SubKeep.swift"),
        ] {
            try "let value = 1\n".write(to: file, atomically: true, encoding: .utf8)
        }

        #expect(
            try await visitedFileNames(workingDirectory: root, paths: [root])
                == ["RootKeep.swift", "SubKeep.swift"]
        )
        #expect(try await visitedFileNames(workingDirectory: root, paths: [sub]) == ["SubKeep.swift"])
        #expect(try await visitedFileNames(workingDirectory: sub, paths: [sub]) == ["SubKeep.swift"])
    }

    @Test(.temporaryDirectory)
    func parentConfigChainHonorsExcludedRelativeToEachConfig() async throws {
        let root = URL.cwd
        let base = root.appending(path: "base", directoryHint: .isDirectory)
        let mid = root.appending(path: "mid", directoryHint: .isDirectory)
        let app = root.appending(path: "app", directoryHint: .isDirectory)
        for directory in [base, mid, app] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }

        try "excluded:\n  - BaseExcluded.swift\n".write(
            to: base.appending(path: ".swiftlint.yml"),
            atomically: true,
            encoding: .utf8
        )
        try "parent_config: ../base/.swiftlint.yml\nexcluded:\n  - MidExcluded.swift\n".write(
            to: mid.appending(path: ".swiftlint.yml"),
            atomically: true,
            encoding: .utf8
        )
        try """
            parent_config: ../mid/.swiftlint.yml
            excluded:
              - AppExcluded.swift
              - "*.generated.swift"
            """.write(to: app.appending(path: ".swiftlint.yml"), atomically: true, encoding: .utf8)

        for file in [
            base.appending(path: "BaseExcluded.swift"),
            base.appending(path: "BaseKeep.swift"),
            mid.appending(path: "MidExcluded.swift"),
            mid.appending(path: "MidKeep.swift"),
            app.appending(path: "AppExcluded.swift"),
            app.appending(path: "App.generated.swift"),
            app.appending(path: "AppKeep.swift"),
        ] {
            try "let value = 1\n".write(to: file, atomically: true, encoding: .utf8)
        }

        let appConfig = app.appending(path: ".swiftlint.yml")
        #expect(
            try await visitedFileNames(
                workingDirectory: root,
                paths: [root],
                configurationFiles: [appConfig]
            ) == ["AppKeep.swift", "BaseKeep.swift", "MidKeep.swift"]
        )
    }

    @Test(.temporaryDirectory)
    func nestedConfigHonorsExcludeByPrefixOption() async throws {
        let root = URL.cwd
        let sub = root.appending(path: "Sub", directoryHint: .isDirectory)
        let generated = sub.appending(path: "Generated", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: generated, withIntermediateDirectories: true)

        try "disabled_rules:\n  - trailing_newline\n".write(
            to: root.appending(path: ".swiftlint.yml"),
            atomically: true,
            encoding: .utf8
        )
        try "excluded:\n  - Generated\n".write(
            to: sub.appending(path: ".swiftlint.yml"),
            atomically: true,
            encoding: .utf8
        )

        try "let value = 1\n".write(to: generated.appending(path: "Gen.swift"), atomically: true, encoding: .utf8)
        try "let value = 1\n".write(to: sub.appending(path: "Keep.swift"), atomically: true, encoding: .utf8)

        #expect(
            try await visitedFileNames(
                workingDirectory: root,
                paths: [sub],
                useExcludingByPrefix: true
            ) == ["Keep.swift"]
        )
    }

    #if os(macOS)
    @Test(.temporaryDirectory)
    func nestedConfigExcludesWhenWorkingDirectoryAndArgDifferByPrivatePrefix() async throws {
        let basePath = URL.cwd.path
        let realRoot: URL
        let symlinkRoot: URL
        if basePath.hasPrefix("/private/") {
            realRoot = URL(filePath: basePath, directoryHint: .isDirectory)
            symlinkRoot = URL(
                filePath: String(basePath.dropFirst("/private".count)),
                directoryHint: .isDirectory
            )
        } else {
            let privatePath = "/private" + basePath
            guard FileManager.default.fileExists(atPath: privatePath) else {
                return
            }
            realRoot = URL(filePath: privatePath, directoryHint: .isDirectory)
            symlinkRoot = URL(filePath: basePath, directoryHint: .isDirectory)
        }
        let realSub = realRoot.appending(path: "Sub", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: realSub, withIntermediateDirectories: true)

        try """
            allow_zero_lintable_files: true
            disabled_rules:
              - trailing_newline
            """.write(to: realRoot.appending(path: ".swiftlint.yml"), atomically: true, encoding: .utf8)
        try "excluded:\n  - WidgetExtension.swift\n".write(
            to: realSub.appending(path: ".swiftlint.yml"),
            atomically: true,
            encoding: .utf8
        )
        try "let value = 1\n".write(
            to: realSub.appending(path: "WidgetExtension.swift"),
            atomically: true,
            encoding: .utf8
        )

        let symlinkFile = symlinkRoot.appending(path: "Sub/WidgetExtension.swift")
        #expect(try await visitedFileNames(workingDirectory: realRoot, paths: [symlinkFile]).isEmpty)
        let symlinkSub = symlinkRoot.appending(path: "Sub", directoryHint: .isDirectory)
        #expect(try await visitedFileNames(workingDirectory: realRoot, paths: [symlinkSub]).isEmpty)
    }
    #endif

    // MARK: - Helpers
    private func visitedFileNames(
        workingDirectory: URL,
        paths: [URL],
        configurationFiles: [URL] = [],
        useExcludingByPrefix: Bool = false
    ) async throws -> [String] {
        try await CurrentWorkingDirectory.$url.withValue(workingDirectory) {
            let config = Configuration(configurationFiles: configurationFiles)
            let options = LintOrAnalyzeOptions(
                mode: .lint,
                paths: paths,
                useSTDIN: false,
                configurationFiles: configurationFiles,
                strict: false,
                lenient: false,
                forceExclude: false,
                useExcludingByPrefix: useExcludingByPrefix,
                useScriptInputFiles: false,
                useScriptInputFileLists: false,
                benchmark: false,
                reporter: nil,
                baseline: nil,
                writeBaseline: nil,
                workingDirectory: nil,
                quiet: true,
                output: nil,
                progress: false,
                cachePath: nil,
                ignoreCache: true,
                enableAllRules: false,
                onlyRule: [],
                autocorrect: false,
                format: false,
                disableSourceKit: false,
                compilerLogPath: nil,
                compileCommands: nil,
                checkForUpdates: false
            )
            let files = try await config.visitLintableFiles(
                options: options,
                storage: RuleStorage(),
                visitorBlock: { _ in
                    // Only the set of visited files matters, not the violations found in them.
                }
            )
            return files.compactMap { $0.path?.lastPathComponent }.sorted()
        }
    }

    /// This helper function checks whether two configurations are equal except for their file graph.
    /// This is needed to test a child/parent merged config against an expected config.
    func assertEqualExceptForFileGraph(_ configuration1: Configuration, _ configuration2: Configuration) {
        #expect(
            configuration1.rulesWrapper.disabledRuleIdentifiers == configuration2.rulesWrapper.disabledRuleIdentifiers
        )
        #expect(
            configuration1.rules.map { type(of: $0).identifier } == configuration2.rules.map { type(of: $0).identifier }
        )
        #expect(
            Set(configuration1.rulesWrapper.allRulesWrapped.map {
                $0.rule.createConfigurationDescription().oneLiner()
            }) == Set(configuration2.rulesWrapper.allRulesWrapped.map {
                $0.rule.createConfigurationDescription().oneLiner()
            })
        )
        #expect(configuration1.includedPaths.map(\.path).sorted() == configuration2.includedPaths.map(\.path).sorted())
        #expect(configuration1.excludedPaths.map(\.path).sorted() == configuration2.excludedPaths.map(\.path).sorted())
    }
}

private extension Configuration {
    static func emptyDefaultConfiguration() -> Self {
        Configuration(rulesMode: .defaultConfiguration(disabled: [], optIn: []))
    }
    static func optInDefaultConfiguration(_ ruleIdentifier: String) -> Self {
        Configuration(rulesMode: .defaultConfiguration(disabled: [], optIn: [ruleIdentifier]))
    }
    static func optInDisabledDefaultConfiguration(_ ruleIdentifier: String) -> Self {
        Configuration(rulesMode: .defaultConfiguration(disabled: [ruleIdentifier], optIn: [ruleIdentifier]))
    }
    static func disabledDefaultConfiguration(_ ruleIdentifier: String) -> Self {
        Configuration(rulesMode: .defaultConfiguration(disabled: [ruleIdentifier], optIn: []))
    }
    static func emptyOnlyConfiguration() -> Self { Configuration(rulesMode: .onlyConfiguration([])) }
    static func enabledOnlyConfiguration(_ ruleIdentifier: String) -> Self {
        Configuration(rulesMode: .onlyConfiguration([ruleIdentifier]))
    }
    static func allEnabledConfiguration() -> Self { Configuration(rulesMode: .allCommandLine)}
    static func onlyRuleConfiguration(_ ruleIdentifier: String) -> Self {
        Configuration(rulesMode: .onlyCommandLine([ruleIdentifier]))
    }
}
