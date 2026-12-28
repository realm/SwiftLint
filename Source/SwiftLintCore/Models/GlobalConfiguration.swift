/// Global configuration values made available to rules during linting.
public struct GlobalConfiguration: Hashable, Sendable {
    /// The indentation style rules should assume when checking code.
    public let indentation: IndentationStyle
    /// The number of columns between two tab stops, used by rules that compare visual columns.
    public let tabWidth: Int

    /// The tab width if none is explicitly provided.
    public static let defaultTabWidth = 1

    /// Creates a global configuration value.
    public init(indentation: IndentationStyle, tabWidth: Int = defaultTabWidth) {
        self.indentation = indentation
        self.tabWidth = tabWidth
    }
}
