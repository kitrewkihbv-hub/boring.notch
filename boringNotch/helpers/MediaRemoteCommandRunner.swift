import Foundation

/// Commands use the same system-hosted adapter as the Now Playing metadata
/// stream. A successful exit means the command was sent, not that the media app
/// supports or acted on it.
enum MediaRemoteCommand {
    case play, pause, togglePlay, next, previous
    case seek(TimeInterval)
    case shuffle(Int), repeatMode(Int)

    func arguments(script: String, framework: String) -> [String]? {
        let prefix = [script, framework]
        switch self {
        case .play: return prefix + ["send", "0"]
        case .pause: return prefix + ["send", "1"]
        case .togglePlay: return prefix + ["send", "2"]
        case .next: return prefix + ["send", "4"]
        case .previous: return prefix + ["send", "5"]
        case .shuffle(let mode): return (1...3).contains(mode) ? prefix + ["shuffle", String(mode)] : nil
        case .repeatMode(let mode): return (1...3).contains(mode) ? prefix + ["repeat", String(mode)] : nil
        case .seek(let seconds):
            guard seconds.isFinite, seconds >= 0, seconds < Double(Int64.max) / 1_000_000 else { return nil }
            return prefix + ["seek", String(Int64((seconds * 1_000_000).rounded()))]
        }
    }
}

final class MediaRemoteCommandRunner {
    private let queue = DispatchQueue(label: "BoringNotch.NowPlayingCommands", qos: .userInitiated)
    private let executable: URL
    private let script: URL
    private let framework: URL

    init(executable: URL = URL(fileURLWithPath: "/usr/bin/perl"), script: URL, framework: URL) {
        self.executable = executable
        self.script = script
        self.framework = framework
    }

    func send(_ command: MediaRemoteCommand) async -> Bool {
        guard let arguments = command.arguments(script: script.path, framework: framework.path) else { return false }
        return await withCheckedContinuation { continuation in
            queue.async { [executable] in
                let task = Process()
                task.executableURL = executable
                task.arguments = arguments
                task.standardOutput = FileHandle.nullDevice
                task.standardError = FileHandle.nullDevice
                do {
                    try task.run()
                    let watchdog = DispatchWorkItem {
                        if task.isRunning { task.terminate() }
                    }
                    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 8, execute: watchdog)
                    task.waitUntilExit()
                    watchdog.cancel()
                    continuation.resume(returning: task.terminationReason == .exit && task.terminationStatus == 0)
                } catch {
                    continuation.resume(returning: false)
                }
            }
        }
    }
}
