import AppKit
import GrabTextCore
import Vision

enum Reader {
    /// Lets the user draw a rectangle with the system's own tool. nil when it was cancelled.
    static func capture() async -> CGImage? {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: file) }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        p.arguments = ["-i", "-x", file.path]          // -x: without the camera sound
        let ran = await withCheckedContinuation { c in
            p.terminationHandler = { _ in c.resume(returning: true) }
            do { try p.run() } catch {
                p.terminationHandler = nil
                c.resume(returning: false)
            }
        }
        guard ran, let data = try? Data(contentsOf: file), let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    static func languages(fast: Bool = false) -> [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = fast ? .fast : .accurate
        return (try? request.supportedRecognitionLanguages()) ?? []
    }

    /// Recognises text on this Mac.
    static func read(_ image: CGImage, language: String?, fast: Bool) throws -> [Piece] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = fast ? .fast : .accurate
        request.usesLanguageCorrection = !fast
        if let language, languages(fast: fast).contains(language) { request.recognitionLanguages = [language] } else { request.automaticallyDetectsLanguage = true }
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { r in r.topCandidates(1).first.map { Piece($0.string, r.boundingBox) } }
    }
}
