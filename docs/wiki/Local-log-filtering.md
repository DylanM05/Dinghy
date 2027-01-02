# Local log filtering

Use `LogFilterEngine.filter(_:query:)` to search a recent log snapshot without contacting the server. Set `LogFilterQuery.stream` to `stdout`, `stderr` or `combined` to search only that stream. Leave it unset to search all streams.

The filter trims spaces and newlines around the query and ignores case. It treats punctuation literally. An empty search returns every line in the selected streams, in the original order, including duplicates. The filter searches only the masked text returned by `fetchRecentLogs`.
