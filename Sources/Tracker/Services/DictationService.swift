import AVFoundation
import Observation
import Speech
import TrackerCore

/// Turns speech into text with Apple's recogniser, on the phone itself where the language allows it.
/// Needs only the two usage texts in Tracker-Info.plist, so it works with a free Apple ID.
@MainActor @Observable
final class DictationService {
    enum State { case idle, starting, listening, finishing }

    private(set) var state = State.idle

    @ObservationIgnored private var onText: (String) -> Void = { _ in }
    @ObservationIgnored private var onProblem: (String) -> Void = { _ in }
    @ObservationIgnored private var heard = DictationText()
    @ObservationIgnored private var engine: AVAudioEngine?
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private var recognizer: SFSpeechRecognizer?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    /// Goes up with every start and stop, so late results and answers for an earlier recording are ignored.
    @ObservationIgnored private var session = 0

    /// Starts listening. [onText] gets [existing] with everything heard so far after it; [onProblem] is told why
    /// listening could not start or stopped early.
    func start(after existing: String, onText: @escaping (String) -> Void, onProblem: @escaping (String) -> Void) async {
        guard state == .idle else { return }
        state = .starting
        session += 1
        let current = session
        heard = DictationText(existing: existing)
        self.onText = onText
        self.onProblem = onProblem
        var allowed = await Self.speechAllowed()
        if allowed { allowed = await AVAudioApplication.requestRecordPermission() }
        // Leaving the screen while the permission question was up cancels the start.
        guard session == current else { return }
        guard allowed else {
            return fail("To dictate, allow Microphone and Speech Recognition for Tracker in the Settings app.")
        }
        guard let recognizer = SFSpeechRecognizer() ?? SFSpeechRecognizer(locale: Locale(identifier: "en-GB")), recognizer.isAvailable else {
            return fail("Speech recognition isn't available right now.")
        }
        do { try listen(with: recognizer) } catch { fail("Couldn't start the microphone: \(error.localizedDescription)") }
    }

    /// Stops the microphone and waits briefly for the last words to be recognised.
    func finish() async {
        guard state == .listening else { return cancel() }
        state = .finishing
        stopAudio()
        request?.endAudio()
        let current = session
        for _ in 0..<30 {
            guard session == current, state == .finishing else { return }
            try? await Task.sleep(for: .milliseconds(50))
        }
        if session == current { cancel() }
    }

    /// Stops at once and keeps the text heard so far.
    func cancel() {
        session += 1
        stopAudio()
        task?.cancel()
        task = nil
        request = nil
        recognizer = nil
        state = .idle
    }

    private func fail(_ message: String) {
        cancel()
        onProblem(message)
    }

    private func listen(with recognizer: SFSpeechRecognizer) throws {
        let audio = AVAudioSession.sharedInstance()
        try audio.setCategory(.record, mode: .measurement)
        try audio.setActive(true, options: .notifyOthersOnDeactivation)

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.taskHint = .dictation
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition

        let engine = AVAudioEngine()
        self.engine = engine
        self.request = request
        self.recognizer = recognizer
        // A format without channels makes installTap crash instead of throwing.
        let format = engine.inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw APIError.server("no microphone found", status: 0)
        }
        Self.feed(engine.inputNode, format: format, into: request)
        engine.prepare()
        try engine.start()

        let current = session
        task = Self.recognise(request, with: recognizer) { [weak self] result in
            Task { @MainActor in self?.receive(result, session: current) }
        }
        // A phone call, or headphones being connected, stops the audio without telling the recogniser.
        observers = [AVAudioSession.interruptionNotification, .AVAudioEngineConfigurationChange].map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.session == current, self.state == .listening else { return }
                    await self.finish()
                }
            }
        }
        state = .listening
    }

    private func receive(_ r: Heard, session: Int) {
        guard session == self.session else { return }
        if let words = r.words {
            heard.hear(words, phraseEnded: r.phraseEnded)
            onText(heard.text)
        }
        guard r.ended else { return }
        if let error = r.error, state == .listening { fail("Dictation stopped: \(error)") } else { cancel() }
    }

    private func stopAudio() {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = []
        guard let engine else { return }
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        self.engine = nil
        // Lets music that was playing carry on.
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: called back off the main thread, so these must not belong to the main actor

    private struct Heard: Sendable {
        var words: String?
        var phraseEnded: Bool
        var ended: Bool
        var error: String?
    }

    private nonisolated static func speechAllowed() async -> Bool {
        await withCheckedContinuation { done in
            SFSpeechRecognizer.requestAuthorization { done.resume(returning: $0 == .authorized) }
        }
    }

    private nonisolated static func feed(_ input: AVAudioInputNode, format: AVAudioFormat, into request: SFSpeechAudioBufferRecognitionRequest) {
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in request.append(buffer) }
    }

    private nonisolated static func recognise(_ request: SFSpeechAudioBufferRecognitionRequest, with recognizer: SFSpeechRecognizer,
                                              report: @escaping @Sendable (Heard) -> Void) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            report(Heard(words: result?.bestTranscription.formattedString,
                         phraseEnded: result?.speechRecognitionMetadata != nil,
                         ended: error != nil || result?.isFinal == true,
                         error: error?.localizedDescription))
        }
    }
}
