import AppKit
import NotchPlayCore

/// Runs AppleScript in /usr/bin/osascript, one at a time, away from the main thread.
final class ScriptRunner: @unchecked Sendable {
    private let queue = DispatchQueue(label: "notchplay.scripts")

    func run(_ source: String, limit: Int = 20_000_000, done: @escaping @MainActor (String?) -> Void) {
        queue.async {
            let p = Process(), out = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", source]
            p.standardOutput = out
            p.standardError = FileHandle.nullDevice
            p.standardInput = FileHandle.nullDevice
            var text: String?
            do {
                try p.run()
                // long enough for the user to answer the permission question
                let timer = DispatchWorkItem { if p.isRunning { p.terminate() } }
                DispatchQueue.global().asyncAfter(deadline: .now() + 60, execute: timer)
                let data = out.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                timer.cancel()
                if p.terminationStatus == 0, data.count <= limit { text = String(data: data, encoding: .utf8) }
            } catch {}
            let result = text
            Task { @MainActor in done(result) }
        }
    }
}

@MainActor
final class NowPlaying: ObservableObject {
    @Published private(set) var track: Track?
    @Published private(set) var artwork: NSImage?
    /// False when a player did not answer, normally because permission to control it was refused.
    @Published private(set) var canControl = true

    private var tracks: [Player: Track] = [:]
    private var artworkFor: Track?
    private let scripts = ScriptRunner()
    private lazy var session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 10
        return URLSession(configuration: c)
    }()

    func start() {
        for p in Player.allCases {
            DistributedNotificationCenter.default().addObserver(forName: Notification.Name(p.notification), object: nil, queue: .main) { [weak self] n in
                let t = Parser.track(player: p, info: n.userInfo ?? [:], now: Date())
                MainActor.assumeIsolated { self?.set(t, for: p) }
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            let id = (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated {
                if let p = Player.allCases.first(where: { $0.bundleID == id }) { self?.set(nil, for: p) }
            }
        }
        Player.allCases.forEach(refresh)
    }

    /// Asking a player that is not running would start it, so only running ones are asked.
    private func running(_ p: Player) -> Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: p.bundleID).isEmpty }

    func refresh(_ p: Player) {
        guard running(p) else { return }
        scripts.run(Scripts.state(p)) { [weak self] text in
            guard let self else { return }
            if let text {
                self.canControl = true
                self.set(Parser.track(player: p, scriptOutput: text, now: Date()), for: p)
            } else if self.running(p) {
                self.canControl = false
            }
        }
    }

    func refreshCurrent() { if let p = track?.player { refresh(p) } }

    func send(_ c: Scripts.Command) {
        guard let p = track?.player, running(p) else { return }
        scripts.run(Scripts.command(c, p)) { [weak self] text in
            self?.canControl = text != nil
            self?.refresh(p)
        }
    }

    private func set(_ new: Track?, for p: Player) {
        var t = new
        if var n = t, n.position == nil, let old = tracks[p], old.isSameSong(as: n), let pos = old.position(at: n.stamp) {
            n.position = pos                         // Music does not send a position: keep counting
            t = n
        }
        tracks[p] = t
        track = Chooser.pick(Array(tracks.values))
        loadArtwork()
    }

    private func loadArtwork() {
        guard let t = track else { artwork = nil; artworkFor = nil; return }
        if t.isSameSong(as: artworkFor) { return }
        artworkFor = t
        artwork = nil
        guard running(t.player) else { return }
        scripts.run(Scripts.artwork(t.player)) { [weak self] text in
            guard let self, let text, t.isSameSong(as: self.track) else { return }
            if t.player == .music {
                if let d = Parser.artworkData(text) { self.artwork = NSImage(data: d) }
            } else if let url = Parser.artworkURL(text) {
                Task {
                    guard let (data, _) = try? await self.session.data(from: url), data.count < 8_000_000, t.isSameSong(as: self.track) else { return }
                    self.artwork = NSImage(data: data)
                }
            }
        }
    }
}
