import SwiftSyntax

/// Converts positions into visual columns, i.e. the columns they are displayed at in an editor. Grapheme clusters
/// count as one column each and tabs advance to the next tab stop.
public final class VisualColumnConverter {
    private let locationConverter: SourceLocationConverter
    private let tabWidth: Int
    private lazy var sourceLines = locationConverter.sourceLines

    /// Creates a converter.
    ///
    /// - parameter locationConverter: The location converter of the file the positions belong to.
    /// - parameter tabWidth:          The number of columns between two tab stops.
    public init(locationConverter: SourceLocationConverter, tabWidth: Int) {
        self.locationConverter = locationConverter
        self.tabWidth = tabWidth
    }

    /// The 1-based visual column of a position.
    ///
    /// - parameter location: The location of the position as obtained from the location converter.
    ///
    /// - returns: The visual column of the position.
    public func column(for location: SourceLocation) -> Int {
        guard sourceLines.indices.contains(location.line - 1),
              let prefix = String(sourceLines[location.line - 1].utf8.prefix(location.column - 1)) else {
            return location.column
        }
        return prefix.reduce(into: 1) { column, character in
            if character == "\t" {
                column += tabWidth - (column - 1) % tabWidth
            } else {
                column += 1
            }
        }
    }
}
