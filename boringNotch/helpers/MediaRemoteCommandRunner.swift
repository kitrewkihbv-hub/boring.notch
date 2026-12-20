import Foundation
import Darwin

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

/// Seeking from the long-running app avoids losing asynchronous requests when
/// a short-lived adapter exits. This private API may not work on every macOS
/// version; resolving and calling it does not prove that the player acted.
final class DirectMediaRemoteSeek {
    typealias Setter = @convention(c) (Double) -> Void
    private let handle: UnsafeMutableRawPointer?
    private let setter: Setter

    init?() {
        let path = "/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote"
        guard let handle = dlopen(path, RTLD_LAZY | RTLD_LOCAL) else { return nil }
        guard let symbol = dlsym(handle, "MRMediaRemoteSetElapsedTime") else {
            dlclose(handle)
            return nil
        }
        self.handle = handle
        self.setter = unsafeBitCast(symbol, to: Setter.self)
    }

    // Inject a fake function in tests; no system player is changed.
    init(setter: @escaping Setter) {
        self.handle = nil
        self.setter = setter
    }

    @discardableResult
    func send(_ position: TimeInterval) -> Bool {
        guard position.isFinite && position >= 0 else { return false }
        setter(position)
        return true
    }

    deinit {
        if let handle { dlclose(handle) }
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

/// Keep a requested position visible briefly while waiting for the player to
/// report it; never treat a sent command as proof that the player accepted it.
struct PendingMediaSeek {
    let position: TimeInterval
    let started: Date
    let wasPlaying: Bool
    let playbackRate: Double

    func displayedPosition(at now: Date, duration: TimeInterval) -> TimeInterval {
        let elapsed = max(0, now.timeIntervalSince(started))
        let advance = wasPlaying && playbackRate.isFinite ? elapsed * max(0, playbackRate) : 0
        return min(max(0, position + advance), max(0, duration))
    }

    func shouldWait(at now: Date, actualPosition: TimeInterval, duration: TimeInterval) -> Bool {
        let elapsed = now.timeIntervalSince(started)
        guard elapsed >= 0 && elapsed < 3 else { return false }
        return abs(actualPosition - displayedPosition(at: now, duration: duration)) > 2
    }
}

/// MediaRemote sends partial updates. An elapsed value is only meaningful with
/// its own timestamp; a timestamp-only diff must not reset an older position.
struct MediaTimelineSample {
    let position: TimeInterval
    let timestamp: Date

    static func merge(previous: MediaTimelineSample, previousPlaying: Bool, previousRate: Double,
                      elapsed: TimeInterval?, timestamp: Date?, playing: Bool?, isDiff: Bool,
                      receivedAt: Date) -> MediaTimelineSample {
        if let elapsed, elapsed.isFinite, elapsed >= 0 {
            return MediaTimelineSample(position: elapsed, timestamp: timestamp ?? receivedAt)
        }
        guard isDiff else { return MediaTimelineSample(position: 0, timestamp: timestamp ?? receivedAt) }
        if let playing, playing != previousPlaying {
            let delta = max(0, receivedAt.timeIntervalSince(previous.timestamp))
            let rate = previousRate.isFinite ? max(0, previousRate) : 0
            let current = previous.position + (previousPlaying ? delta * rate : 0)
            return MediaTimelineSample(position: current, timestamp: receivedAt)
        }
        return previous
    }
}
