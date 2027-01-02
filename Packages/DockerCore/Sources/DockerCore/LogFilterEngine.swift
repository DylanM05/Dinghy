import Foundation

public struct LogFilterQuery: Equatable, Sendable {
    public var searchText: String
    public var stream: ContainerLogStream?

    public init(searchText: String = "", stream: ContainerLogStream? = nil) {
        self.searchText = searchText
        self.stream = stream
    }

    public var isEmpty: Bool {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && stream == nil
    }
}

public enum LogFilterEngine {
    public static func filter(_ lines: [ContainerLogLine], query: LogFilterQuery) -> [ContainerLogLine] {
        let needle = query.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if needle.isEmpty && query.stream == nil { return lines }
        return lines.filter { line in
            (query.stream == nil || line.stream == query.stream) &&
            (needle.isEmpty || line.text.range(of: needle, options: [.caseInsensitive, .literal]) != nil)
        }
    }
}
