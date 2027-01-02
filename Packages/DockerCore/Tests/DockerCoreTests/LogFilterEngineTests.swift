import XCTest
@testable import DockerCore

final class LogFilterEngineTests: XCTestCase {
    func testEmptyQueryPreservesOrderAndDuplicates() {
        let line = ContainerLogLine(stream: .stdout, text: "same")
        let lines = [line, ContainerLogLine(stream: .stderr, text: "other"), line]
        XCTAssertTrue(LogFilterQuery(searchText: " \n ").isEmpty)
        XCTAssertEqual(LogFilterEngine.filter(lines, query: .init(searchText: " \n ")), lines)
    }

    func testTextIsTrimmedCaseInsensitiveAndLiteral() {
        let lines = [
            ContainerLogLine(stream: .stdout, text: "A [ERROR].* occurred"),
            ContainerLogLine(stream: .stdout, text: "error occurred")
        ]
        XCTAssertEqual(LogFilterEngine.filter(lines, query: .init(searchText: "  [error].*\n")), [lines[0]])
    }

    func testStreamsAndTextCombineIncludingCombinedStream() {
        let lines = [
            ContainerLogLine(stream: .stdout, text: "Warning"),
            ContainerLogLine(stream: .stderr, text: "WARNING"),
            ContainerLogLine(stream: .combined, text: "warning"),
            ContainerLogLine(stream: .combined, text: "other")
        ]
        for (stream, index) in [(ContainerLogStream.stdout, 0), (.stderr, 1), (.combined, 2)] {
            let query = LogFilterQuery(searchText: "warning", stream: stream)
            XCTAssertFalse(query.isEmpty)
            XCTAssertEqual(LogFilterEngine.filter(lines, query: query), [lines[index]])
        }
        XCTAssertEqual(LogFilterEngine.filter(lines, query: .init(searchText: "warning")), Array(lines.prefix(3)))
        XCTAssertEqual(LogFilterEngine.filter(lines, query: .init(stream: .combined)), Array(lines.suffix(2)))
    }

    func testDemoSnapshotFilteringAndClearing() throws {
        let lines = DemoActivity.logs
        let query = LogFilterQuery(searchText: " SLOW ", stream: .stderr)
        let warning = try XCTUnwrap(lines.first { $0.stream == .stderr && $0.text.contains("Slow response") })
        XCTAssertEqual(LogFilterEngine.filter(lines, query: query), [warning])
        XCTAssertTrue(LogFilterEngine.filter(lines, query: .init(searchText: "slow", stream: .stdout)).isEmpty)
        XCTAssertTrue(LogFilterEngine.filter(lines, query: .init(stream: .combined)).isEmpty)
        XCTAssertEqual(LogFilterEngine.filter(lines, query: .init()), lines)
    }

    func testRedactedTextIsPreserved() {
        let line = ContainerLogLine(stream: .combined, text: "token=[REDACTED]")
        XCTAssertEqual(LogFilterEngine.filter([line], query: .init(searchText: "redacted")), [line])
        XCTAssertTrue(LogFilterEngine.filter([line], query: .init(searchText: "secret")).isEmpty)
    }
}
