import AppKit
import AVFoundation
import Carbon.HIToolbox
import ServiceManagement
import Speech
import SpeakTypeCore

/// A small label at the bottom of the screen while listening.
@MainActor
final class Panel {
    private let panel: NSPanel
    private let label = NSTextField(wrappingLabelWithString: "")

    init() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 460, height: 64), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isReleasedWhenClosed = false
        let box = NSVisualEffectView(frame: panel.contentLayoutRect)
        box.material = .hudWindow
        box.state = .active
        box.wantsLayer = true
        box.layer?.cornerRadius = 14
        box.layer?.masksToBounds = true
        label.alignment = .center
        label.maximumNumberOfLines = 2
        label.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(label)
        NSLayoutConstraint.activate([label.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 18), label.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -18),
                                     label.centerYAnchor.constraint(equalTo: box.centerYAnchor)])
        panel.contentView = box
    }

    func show(_ text: String) {
        label.stringValue = text
        if !panel.isVisible, let s = NSScreen.main {
            panel.setFrameOrigin(NSPoint(x: s.visibleFrame.midX - panel.frame.width / 2, y: s.visibleFrame.minY + 60))
            panel.orderFrontRegardless()
        }
    }

    func hide(after seconds: TimeInterval = 0) {
        guard seconds > 0 else { panel.orderOut(nil); return }
        let shown = label.stringValue
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [self] in if label.stringValue == shown { panel.orderOut(nil) } }
    }
}

@MainActor
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let recogniser = Recogniser()
    private let panel = Panel()
    private var phase = Phase.idle
    private var run = 0                                     // late answers of an earlier dictation are ignored
    private var text = Transcript()
    private var item: NSStatusItem!
    private var hotKey: HotKey?
    private var limit: Timer?
    private lazy var languages = Language.offer(preferred: Locale.preferredLanguages, onDevice: Recogniser.onDeviceLanguages())
    private var language: String? {
        get { UserDefaults.standard.string(forKey: "language").flatMap { languages.contains($0) ? $0 : nil } ?? languages.first }
        set { UserDefaults.standard.set(newValue, forKey: "language") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        hotKey = HotKey(id: 1, key: kVK_ANSI_D, modifiers: controlKey | optionKey) { [weak self] in self?.press() }
        show()
    }

    private func show() {
        item.button?.image = NSImage(systemSymbolName: phase == .idle ? "mic" : "mic.fill", accessibilityDescription: phase == .idle ? "SpeakType" : "SpeakType, listening")
    }

    private func press() {
        switch Press.next(phase) {
        case .start: begin()
        case .stop: finish()
        case .cancel: reset()
        case .ignore: break
        }
    }

    private func reset(_ message: String? = nil) {
        run += 1
        recogniser.cancel()
        limit?.invalidate()
        phase = .idle
        text = Transcript()
        if let message { panel.show(message); panel.hide(after: 3) } else { panel.hide() }
        show()
    }

    private func begin() {
        guard let language else { panel.show("No language can be recognised on this Mac"); panel.hide(after: 3); return }
        run += 1
        let mine = run
        phase = .preparing
        text = Transcript()
        show()
        Task { @MainActor in
            let speech = await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { @Sendable s in c.resume(returning: s) } }
            let mic = await AVCaptureDevice.requestAccess(for: .audio)
            guard mine == run, phase == .preparing else { return }
            guard speech == .authorized, mic else {
                reset("Allow the microphone and speech recognition in System Settings, Privacy")
                return
            }
            phase = .listening
            show()
            panel.show("Listening \u{2026}")
            limit = Timer.scheduledTimer(withTimeInterval: Limits.maxSeconds, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.finish() } }
            recogniser.start(language: language) { [weak self] t, final in self?.heard(t, final, mine) } failed: { [weak self] m in
                if mine == self?.run { self?.reset(m) }
            }
        }
    }

    private func heard(_ t: String, _ final: Bool, _ mine: Int) {
        guard mine == run, phase == .listening || phase == .finishing else { return }
        text.hear(t)
        if final { deliver() } else { panel.show(Text.tail(text.text)) }
    }

    private func finish() {
        guard phase == .listening else { return }
        phase = .finishing
        limit?.invalidate()
        recogniser.stop()
        let mine = run
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in if mine == self?.run, self?.phase == .finishing { self?.deliver() } }
    }

    private func deliver() {
        let result = text.text
        reset()
        guard !result.isEmpty else { panel.show("Nothing heard"); panel.hide(after: 1.5); return }
        switch Paster.paste(result) {
        case .pasted: break
        case .copied: panel.show("Copied. Press \u{2318}V. To type by itself, allow Accessibility"); panel.hide(after: 4)
        case .refused: panel.show("Not typed: a password field is active"); panel.hide(after: 4)
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let d = NSMenuItem(title: phase == .idle ? "Dictate" : "Stop", action: #selector(menuPress), keyEquivalent: "d")
        d.keyEquivalentModifierMask = [.control, .option]
        d.target = self
        menu.addItem(d)
        if hotKey == nil { menu.addItem(NSMenuItem(title: "The shortcut is used by another app", action: nil, keyEquivalent: "")) }
        menu.addItem(.separator())
        for l in languages {
            let i = NSMenuItem(title: Locale.current.localizedString(forIdentifier: l) ?? l, action: #selector(choose(_:)), keyEquivalent: "")
            i.target = self
            i.representedObject = l
            i.state = l == language ? .on : .off
            menu.addItem(i)
        }
        menu.addItem(.separator())
        if !Paster.trusted {
            let t = NSMenuItem(title: "Allow Typing \u{2026}", action: #selector(trust), keyEquivalent: "")
            t.target = self
            menu.addItem(t)
        }
        menu.addItem(loginItem())
        menu.addItem(NSMenuItem(title: "Quit SpeakType", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func menuPress() { press() }
    @objc private func choose(_ sender: NSMenuItem) { language = sender.representedObject as? String }
    @objc private func trust() { Paster.askForTrust() }

    private func loginItem() -> NSMenuItem {
        let i = NSMenuItem(title: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
        i.target = self
        i.state = SMAppService.mainApp.status == .enabled ? .on : .off
        return i
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
        } catch { NSAlert(error: error).runModal() }
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = App()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
