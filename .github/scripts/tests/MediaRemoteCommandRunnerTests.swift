import Foundation

private var capturedDirectSeek: Double = -1

@main
struct MediaRemoteCommandRunnerTests {
    static func main() async throws {
        func expect(_ command: MediaRemoteCommand, _ expected: [String]?) {
            let result = command.arguments(script: "/script with spaces", framework: "/framework")
            precondition(result == expected, "Unexpected arguments: \(String(describing: result))")
        }
        let prefix = ["/script with spaces", "/framework"]
        expect(.play, prefix + ["send", "0"])
        expect(.pause, prefix + ["send", "1"])
        expect(.togglePlay, prefix + ["send", "2"])
        expect(.next, prefix + ["send", "4"])
        expect(.previous, prefix + ["send", "5"])
        expect(.shuffle(3), prefix + ["shuffle", "3"])
        expect(.repeatMode(1), prefix + ["repeat", "1"])
        expect(.seek(12.5), prefix + ["seek", "12500000"])
        expect(.seek(-1), nil)
        expect(.seek(.nan), nil)
        expect(.seek(.infinity), nil)
        expect(.seek(Double.greatestFiniteMagnitude), nil)
        expect(.shuffle(4), nil)

        let start = Date(timeIntervalSince1970: 1_000)
        let pending = PendingMediaSeek(position: 90, started: start, wasPlaying: true, playbackRate: 1)
        precondition(pending.shouldWait(at: start.addingTimeInterval(1), actualPosition: 10, duration: 120))
        precondition(!pending.shouldWait(at: start.addingTimeInterval(1), actualPosition: 91, duration: 120))
        precondition(!pending.shouldWait(at: start.addingTimeInterval(3), actualPosition: 12, duration: 120))
        precondition(pending.displayedPosition(at: start.addingTimeInterval(2), duration: 91) == 91)
        let paused = PendingMediaSeek(position: 20, started: start, wasPlaying: false, playbackRate: 1)
        precondition(paused.displayedPosition(at: start.addingTimeInterval(2), duration: 100) == 20)

        let original = MediaTimelineSample(position: 20, timestamp: start)
        let receive = start.addingTimeInterval(10)
        let seekWithoutTimestamp = MediaTimelineSample.merge(previous: original, previousPlaying: true, previousRate: 1,
            elapsed: 90, timestamp: nil, playing: nil, isDiff: true, receivedAt: receive)
        precondition(seekWithoutTimestamp.position == 90 && seekWithoutTimestamp.timestamp == receive)
        let timestampOnly = MediaTimelineSample.merge(previous: original, previousPlaying: true, previousRate: 1,
            elapsed: nil, timestamp: receive, playing: nil, isDiff: true, receivedAt: receive)
        precondition(timestampOnly.position == 20 && timestampOnly.timestamp == start)
        let pause = MediaTimelineSample.merge(previous: original, previousPlaying: true, previousRate: 1,
            elapsed: nil, timestamp: nil, playing: false, isDiff: true, receivedAt: receive)
        precondition(pause.position == 30 && pause.timestamp == receive)
        let resume = MediaTimelineSample.merge(previous: pause, previousPlaying: false, previousRate: 1,
            elapsed: nil, timestamp: nil, playing: true, isDiff: true, receivedAt: receive.addingTimeInterval(5))
        precondition(resume.position == 30 && resume.timestamp == receive.addingTimeInterval(5))

        let fakeSetter: DirectMediaRemoteSeek.Setter = { position in capturedDirectSeek = position }
        let directSeek = DirectMediaRemoteSeek(setter: fakeSetter)
        precondition(directSeek.send(12.5) && capturedDirectSeek == 12.5)
        precondition(!directSeek.send(-1) && capturedDirectSeek == 12.5)
        precondition(!directSeek.send(.nan) && capturedDirectSeek == 12.5)
        precondition(!directSeek.send(.infinity) && capturedDirectSeek == 12.5)

        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("island media commands \(UUID().uuidString)")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let script = dir.appendingPathComponent("mock adapter.sh")
        let output = dir.appendingPathComponent("command log")
        try """
        #!/bin/sh
        printf '%s %s\\n' "$2" "$3" >> "$1"
        if [ "$2" = send ] && [ "$3" = 1 ]; then exit 2; fi
        """.write(to: script, atomically: true, encoding: .utf8)
        let runner = MediaRemoteCommandRunner(executable: URL(fileURLWithPath: "/bin/sh"), script: script, framework: output)
        let next = await runner.send(.next)
        let prev = await runner.send(.previous)
        let shuffle = await runner.send(.shuffle(3))
        let seek = await runner.send(.seek(12.5))
        let rejected = await runner.send(.pause)
        let invalid = await runner.send(.seek(-1))
        precondition(next && prev && shuffle && seek && !rejected && !invalid, "Incorrect command result")
        let log = try String(contentsOf: output, encoding: .utf8)
        precondition(log == "send 4\nsend 5\nshuffle 3\nseek 12500000\nsend 1\n", "Commands were not forwarded correctly: \(log)")
        print("Media command mapping, execution, error, and seek unit checks passed.")
    }
}
