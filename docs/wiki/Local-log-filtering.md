# Local log filtering

`LogFilterEngine.filter(_:query:)` filters an existing `ContainerLogLine` snapshot locally. `LogFilterQuery` accepts a text query and an optional stream. Text is trimmed and matched as a case-insensitive literal substring; an empty query matches every line. A stream selection matches that exact stream, including `combined`; `nil` includes all streams. Text and stream conditions both apply when provided.

The result preserves input order, duplicates, and text unchanged. Filtering operates on the already-redacted snapshot returned by `fetchRecentLogs`; it does not fetch logs or recover redacted content.
