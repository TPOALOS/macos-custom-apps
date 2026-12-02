import AppKit
import Common
import NotchPlayCore

/// Runs AppleScript in /usr/bin/osascript, one at a time, away from the main thread.
final class ScriptRunner: @unchecked Sendable {
    private let queue = DispatchQueue(label: "notchplay.scripts", qos: .userInitiated)

    /// `read` turns the answer into something, still away from the main thread.
    func run<T: Sendable>(_ source: String, limit: Int = 20_000_000, read: @escaping @Sendable (String) -> T, done: @escaping @MainActor (T?) -> Void) {
        queue.async {
            let p = Process(), out = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", source]
            p.standardOutput = out
            p.standardError = FileHandle.nullDevice
            p.standardInput = FileHandle.nullDevice
            var result: T?
            do {
                try p.run()
                // long enough for the user to answer the permission question
                let timer = DispatchWorkItem { if p.isRunning { p.terminate() } }
                DispatchQueue.global().asyncAfter(deadline: .now() + 60, execute: timer)
                let data = out.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                timer.cancel()
                if p.terminationStatus == 0, data.count <= limit { result = String(data: data, encoding: .utf8).map(read) }
            } catch {}
            let answer = result
            Task { @MainActor in done(answer) }
        }
    }
}

/// A small copy of a cover, and its colour. Covers can be 3000 pixels wide, too much to scale in every frame.
struct Artwork: @unchecked Sendable {
    let image: CGImage
    let accent: Accent.Pixel?

    init?(_ data: Data) {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 320, kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceShouldCacheImmediately: true]
        guard let s = CGImageSourceCreateWithData(data as CFData, nil), let i = CGImageSourceCreateThumbnailAtIndex(s, 0, options as CFDictionary) else { return nil }
        image = i
        accent = Self.colour(i)
    }

    private static func colour(_ image: CGImage) -> Accent.Pixel? {
        let n = 24
        var bytes = [UInt8](repeating: 0, count: n * n * 4)
        let ok = bytes.withUnsafeMutableBytes { b in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let c = CGContext(data: b.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            c.draw(image, in: CGRect(x: 0, y: 0, width: n, height: n))
            return true
        }
        guard ok else { return nil }
        return Accent.pick(stride(from: 0, to: bytes.count, by: 4).map { .init(Double(bytes[$0]) / 255, Double(bytes[$0 + 1]) / 255, Double(bytes[$0 + 2]) / 255) })
    }
}

@MainActor
final class NowPlaying: ObservableObject {
    @Published private(set) var track: Track?
    @Published private(set) var artwork: Artwork?
    /// False when a player did not answer, normally because permission to control it was refused.
    @Published private(set) var canControl = true

    private var tracks: [Player: Track] = [:]
    private var artworkFor: Track?
    private var asked: [Player: Int] = [:]
    private let scripts = ScriptRunner()
    private let observers = Observers()
    private lazy var session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 10
        return URLSession(configuration: c)
    }()

    func start() {
        for p in Player.allCases {
            let token = DistributedNotificationCenter.default().addObserver(forName: Notification.Name(p.notification), object: nil, queue: .main) { [weak self] n in
                let t = Parser.track(player: p, info: n.userInfo ?? [:], now: Date())
                MainActor.assumeIsolated {
                    self?.asked[p, default: 0] += 1          // newer than any answer still on its way
                    self?.set(t, for: p)
                }
            }
            observers.add(token, in: DistributedNotificationCenter.default())
        }
        let token = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            let id = (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated {
                guard let p = Player.allCases.first(where: { $0.bundleID == id }) else { return }
                self?.asked[p, default: 0] += 1
                self?.set(nil, for: p)
            }
        }
        observers.add(token, in: NSWorkspace.shared.notificationCenter)
        Prefs.players.forEach(refresh)
    }

    func stop() {
        observers.removeAll()
        session.invalidateAndCancel()
    }

    /// The players in the settings have changed.
    func choose() {
        for p in Prefs.players where tracks[p] == nil { refresh(p) }
        publish()
    }

    /// Asking a player that is not running would start it, so only running ones are asked.
    private func running(_ p: Player) -> Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: p.bundleID).isEmpty }

    func refresh(_ p: Player) {
        guard running(p) else { return }
        asked[p, default: 0] += 1
        let mine = asked[p]
        scripts.run(Scripts.state(p), read: { Parser.track(player: p, scriptOutput: $0, now: Date()) }) { [weak self] answer in
            guard let self, self.running(p) else { return }
            if let answer {
                self.canControl = true
                if self.asked[p] == mine { self.set(answer, for: p) }
            } else {
                self.canControl = false
            }
        }
    }

    func refreshCurrent() { if let p = track?.player { refresh(p) } }

    func send(_ c: Scripts.Command) {
        guard let t = track, running(t.player) else { return }
        let p = t.player
        if c == .playPause { set(t.toggled(at: Date()), for: p) }
        scripts.run(Scripts.command(c, p), read: { $0 }) { [weak self] text in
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
        publish()
    }

    private func publish() {
        track = Chooser.pick(Array(tracks.values), players: Prefs.players)
        loadArtwork()
    }

    private func loadArtwork() {
        guard let t = track else { artwork = nil; artworkFor = nil; return }
        if t.isSameSong(as: artworkFor) { return }
        artworkFor = t                               // the old cover stays until the new one is there
        guard running(t.player) else { artwork = nil; return }
        if t.player == .music {
            scripts.run(Scripts.artwork(.music), read: { Parser.artworkData($0).flatMap(Artwork.init) }) { [weak self] in self?.show($0 ?? nil, for: t) }
        } else {
            scripts.run(Scripts.artwork(.spotify), read: { Parser.artworkURL($0) }) { [weak self] url in
                guard let self else { return }
                guard let url = url ?? nil else { self.show(nil, for: t); return }
                Task {
                    let data = try? await self.session.data(from: url).0
                    let art = await Task.detached { data.flatMap { $0.count < 8_000_000 ? Artwork($0) : nil } }.value
                    self.show(art, for: t)
                }
            }
        }
    }

    private func show(_ art: Artwork?, for t: Track) {
        guard t.isSameSong(as: track) else { return }
        artwork = art
        if art == nil { artworkFor = nil }           // asked again later, perhaps with permission
    }
}
