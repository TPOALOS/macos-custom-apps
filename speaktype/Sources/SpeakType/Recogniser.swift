import AVFoundation
@preconcurrency import Speech
import SpeakTypeCore

/// Microphone to text, on this Mac only. Audio is never written to disk.
final class Recogniser: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?

    static func onDeviceLanguages() -> [String] {
        SFSpeechRecognizer.supportedLocales().filter { SFSpeechRecognizer(locale: $0)?.supportsOnDeviceRecognition == true }.map(\.identifier)
    }

    /// update(text, finished). An error message goes to `failed`.
    @MainActor
    func start(language: String, update: @escaping @MainActor (String, Bool) -> Void, failed: @escaping @MainActor (String) -> Void) {
        guard let r = SFSpeechRecognizer(locale: Locale(identifier: language)), r.supportsOnDeviceRecognition, r.isAvailable else {
            failed("\(language) cannot be recognised on this Mac")
            return
        }
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.requiresOnDeviceRecognition = true             // never send audio to a server
        req.shouldReportPartialResults = true
        req.addsPunctuation = true
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            failed("No microphone")
            return
        }
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { @Sendable buffer, _ in req.append(buffer) } // audio thread
        do {
            engine.prepare()
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            failed("The microphone could not be started")
            return
        }
        request = req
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
        guard engine.isRunning || request != nil else { return }
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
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
