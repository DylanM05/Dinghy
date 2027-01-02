import Foundation

let containerLogsByteLimit = 1_048_576

public enum ContainerLogStream: String, Sendable, Hashable {
    case stdout, stderr, combined
}

public struct ContainerLogLine: Sendable, Hashable {
    public let stream: ContainerLogStream
    public let text: String
}

public enum ContainerLogsError: Error, Equatable, Sendable {
    case unavailable
    case invalidContainerID
    case malformedResponse
    case responseTooLarge
}

public extension PortainerInventoryClient {
    /// Returns a bounded, redacted snapshot. Log timestamps are retained in the text.
    func fetchRecentLogs(in environment: PortainerEnvironment, containerID: String, tail: Int = 100) async throws -> [ContainerLogLine] {
        let count = min(500, max(1, tail))
        let data: Data
        do {
            data = try await containerData(in: environment, containerID: containerID, resource: "logs", query: [
                URLQueryItem(name: "follow", value: "0"), URLQueryItem(name: "stdout", value: "1"),
                URLQueryItem(name: "stderr", value: "1"), URLQueryItem(name: "timestamps", value: "1"),
                URLQueryItem(name: "tail", value: String(count))
            ])
        } catch is CancellationError {
            throw CancellationError()
        } catch ContainerLogsError.responseTooLarge {
            try Task.checkCancellation()
            throw ContainerLogsError.responseTooLarge
        } catch PortainerContainerPathError.invalidContainerID {
            throw ContainerLogsError.invalidContainerID
        } catch {
            try Task.checkCancellation()
            throw ContainerLogsError.unavailable
        }
        guard data.count <= containerLogsByteLimit else { throw ContainerLogsError.responseTooLarge }
        return try decodeContainerLogs(data, limit: count)
    }
}

private func decodeContainerLogs(_ data: Data, limit: Int) throws -> [ContainerLogLine] {
    let bytes = [UInt8](data)
    var pending: [ContainerLogStream: [UInt8]] = [:]
    var lastByte: [ContainerLogStream: Int] = [:]
    var tail: [(offset: Int, stream: ContainerLogStream, bytes: [UInt8])] = []
    var next = 0

    func emit(_ bytes: [UInt8], _ stream: ContainerLogStream, at offset: Int) {
        if tail.count < limit {
            tail.append((offset, stream, bytes))
        } else {
            tail[next] = (offset, stream, bytes)
            next = (next + 1) % limit
        }
    }

    func append(_ payload: ArraySlice<UInt8>, _ stream: ContainerLogStream) throws {
        guard !payload.isEmpty else { return }
        var buffer = pending.removeValue(forKey: stream) ?? []
        for (index, byte) in payload.enumerated() {
            if index.isMultiple(of: 4096) { try Task.checkCancellation() }
            if byte == 10 {
                emit(buffer, stream, at: payload.startIndex + index)
                buffer = []
            } else {
                buffer.append(byte)
            }
        }
        if !buffer.isEmpty {
            pending[stream] = buffer
            lastByte[stream] = payload.endIndex - 1
        }
    }
    // Check reserved bytes too, since plain TTY text can start with a control byte.
    if let first = bytes.first, (first <= 3 || bytes.count >= 4),
       bytes.dropFirst().prefix(3).allSatisfy({ $0 == 0 }) {
        var offset = 0
        while offset < bytes.count {
            guard bytes.count - offset >= 8, (1...2).contains(bytes[offset]),
                  bytes[offset + 1] == 0, bytes[offset + 2] == 0, bytes[offset + 3] == 0 else {
                throw ContainerLogsError.malformedResponse
            }
            let length = (Int(bytes[offset + 4]) << 24) | (Int(bytes[offset + 5]) << 16) | (Int(bytes[offset + 6]) << 8) | Int(bytes[offset + 7])
            offset += 8
            guard length <= bytes.count - offset else { throw ContainerLogsError.malformedResponse }
            try append(bytes[offset..<(offset + length)], bytes[offset - 8] == 2 ? .stderr : .stdout)
            offset += length
        }
    } else {
        guard !bytes.contains(0) else { throw ContainerLogsError.malformedResponse }
        try append(bytes[...], .combined)
    }
    // A stream's last partial line can precede complete lines on the other stream.
    for (stream, bytes) in pending {
        if let offset = lastByte[stream] { tail.append((offset, stream, bytes)) }
    }
    let lines = try tail.sorted { $0.offset < $1.offset }.suffix(limit).map { _, stream, bytes in
        try Task.checkCancellation()
        var text = String(decoding: bytes, as: UTF8.self)
        if text.hasSuffix("\r") { text.removeLast() }
        return ContainerLogLine(stream: stream, text: redactLog(text))
    }
    try Task.checkCancellation()
    return lines
}

private func redactLog(_ text: String) -> String {
    // Remove terminal escapes before matching, so color codes cannot hide a key or value.
    let ansi = #"\x1B(?:\[[0-?]*[ -/]*[@-~]|\][^\x07\x1B]*(?:\x07|\x1B\\)|[ -/]*[0-~]|.)"#
    let normalized = text.replacingOccurrences(of: "\u{9B}", with: "\u{1B}[")
    let clean = normalized.replacingOccurrences(of: ansi, with: "", options: .regularExpression)
    // A truncated or empty field can obscure where the next credential starts.
    let pattern = #"(?is)(\b(?:authorization|(?:x[-_])?api[-_ ]?key|(?:access[-_ ]?|refresh[-_ ]?)?token|password|passwd)\b[\"']?\s*[:=]\s*).*"#
    return clean.replacingOccurrences(of: pattern, with: "$1[REDACTED]", options: .regularExpression)
}
