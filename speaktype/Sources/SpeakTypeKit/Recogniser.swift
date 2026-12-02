import AVFoundation
@preconcurrency import Speech
import SpeakTypeCore

/// Microphone to text, on this Mac only. Audio is never written to disk.
final class Recogniser: @unchecked Sendable {
    // a new engine for each dictation: an old one still has the format of a microphone that may be gone
    private var engine: AVAudioEngine?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var changes: NSObjectProtocol?

    /// Takes a while with many languages, so not for the main thread.
    static func onDeviceLanguages() -> [String] {
        SFSpeechRecognizer.supportedLocales().filter { SFSpeechRecognizer(locale: $0)?.supportsOnDeviceRecognition == true }.map(\.identifier)
    }

    /// update(text, finished). `interrupted` is called when the microphone changes, `level` with the loudness, an error message goes to `failed`.
    @MainActor
    func start(language: String, punctuation: Bool, update: @escaping @MainActor (String, Bool) -> Void, level: @escaping @MainActor (Double) -> Void,
               interrupted: @escaping @MainActor () -> Void, failed: @escaping @MainActor (String) -> Void) {
        cancel()
        guard let r = SFSpeechRecognizer(locale: Locale(identifier: language)), r.supportsOnDeviceRecognition, r.isAvailable else {
            failed("\(language) cannot be recognised on this Mac")
            return
        }
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.requiresOnDeviceRecognition = true             // never send audio to a server
        req.shouldReportPartialResults = true
        req.addsPunctuation = punctuation
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            failed("No microphone")
            return
        }
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { @Sendable buffer, _ in   // audio thread
            req.append(buffer)
            guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
            var sum: Float = 0
            for i in 0..<Int(buffer.frameLength) { sum += samples[i] * samples[i] }
            let l = Loudness.level(meanSquare: sum / Float(buffer.frameLength))
            Task { @MainActor in level(l) }
        }
        do {
            engine.prepare()
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            failed("The microphone could not be started")
            return
        }
        self.engine = engine
        request = req
        changes = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { _ in MainActor.assumeIsolated { interrupted() } }
        task = r.recognitionTask(with: req) { @Sendable result, error in
            let text = result?.bestTranscription.formattedString, final = result?.isFinal ?? false, bad = error != nil
            Task { @MainActor in
                if let text { update(text, final) } else if bad { update("", true) }
            }
        }
    }

    /// Stops listening; the last words are still recognised.
    @MainActor
    func stop() {
        if let changes { NotificationCenter.default.removeObserver(changes) }
        changes = nil
        if let engine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        engine = nil
        request?.endAudio()
        request = nil
    }

    @MainActor
    func cancel() {
        stop()
        task?.cancel()
        task = nil
    }
}
