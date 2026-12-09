import AppKit
import AVFoundation
import Foundation
import Speech

@MainActor
final class SpeechManager: ObservableObject {
    @Published var isListening: Bool = false
    @Published var audioLevel: Float = 0
    @Published var statusError: String?

    private var speechRecognizer: SFSpeechRecognizer?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var audioEngine = AVAudioEngine()
    private var sleepObserver: NSObjectProtocol?

    private var prefixText: String = ""
    private var onTextUpdate: ((String) -> Void)?

    init() {
        self.speechRecognizer = SFSpeechRecognizer(locale: Locale.current)
            ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))

        // Automatically stop live microphone input before system sleep so the app
        // can never hold an audio assertion that prevents the Mac from sleeping.
        self.sleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.stop()
            }
        }
    }

    deinit {
        if let observer = sleepObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
    }

    func toggle(currentText: String, onUpdate: @escaping (String) -> Void) {
        if isListening {
            stop()
        } else {
            start(currentText: currentText, onUpdate: onUpdate)
        }
    }

    func start(currentText: String, onUpdate: @escaping (String) -> Void) {
        statusError = nil
        prefixText = currentText
        onTextUpdate = onUpdate

        Task {
            let speechGranted = await requestSpeechAuthorization()
            guard speechGranted else {
                statusError = "Enable Speech Recognition in System Settings → Privacy & Security."
                return
            }

            let micGranted = await requestMicrophoneAuthorization()
            guard micGranted else {
                statusError = "Enable Microphone access in System Settings → Privacy & Security."
                return
            }

            beginAudioSession()
        }
    }

    func stop() {
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionRequest = nil
        recognitionTask = nil
        isListening = false
        audioLevel = 0
    }

    private func beginAudioSession() {
        stop()

        guard let recognizer = speechRecognizer, recognizer.isAvailable else {
            statusError = "Speech recognition is currently unavailable on this Mac."
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if #available(macOS 13.0, *) {
            request.addsPunctuation = true
        }
        self.recognitionRequest = request

        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)
        guard recordingFormat.sampleRate > 0 && recordingFormat.channelCount > 0 else {
            statusError = "No active microphone input detected."
            return
        }

        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
            request.append(buffer)

            if let channelData = buffer.floatChannelData?[0] {
                let frameLength = Int(buffer.frameLength)
                var sum: Float = 0
                for i in 0..<frameLength {
                    let sample = channelData[i]
                    sum += sample * sample
                }
                let rms = sqrt(sum / max(Float(frameLength), 1))
                let normalized = min(max(rms * 8.0, 0.0), 1.0)
                Task { @MainActor [weak self] in
                    self?.audioLevel = normalized
                }
            }
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            statusError = "Could not start microphone: \(error.localizedDescription)"
            stop()
            return
        }

        isListening = true

        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor [weak self] in
                guard let self else { return }

                if let result {
                    let spoken = result.bestTranscription.formattedString
                    let combined = Self.combine(prefix: self.prefixText, spoken: spoken)
                    self.onTextUpdate?(combined)
                }

                if let error {
                    let nsErr = error as NSError
                    let isCancel = nsErr.domain == "kAFAssistantErrorDomain" && (nsErr.code == 216 || nsErr.code == 209)
                    if self.isListening && !isCancel {
                        self.statusError = error.localizedDescription
                    }
                    self.stop()
                } else if result?.isFinal == true {
                    self.stop()
                }
            }
        }
    }

    private static func combine(prefix: String, spoken: String) -> String {
        let trimmedSpoken = spoken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSpoken.isEmpty else { return prefix }
        if prefix.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return trimmedSpoken
        }
        if prefix.hasSuffix(" ") || prefix.hasSuffix("\n") {
            return prefix + trimmedSpoken
        }
        return prefix + " " + trimmedSpoken
    }

    private func requestSpeechAuthorization() async -> Bool {
        let current = SFSpeechRecognizer.authorizationStatus()
        if current == .authorized { return true }
        if current == .denied || current == .restricted { return false }
        return await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }

    private func requestMicrophoneAuthorization() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return true
        case .denied, .restricted:
            return false
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .audio)
        @unknown default:
            return false
        }
    }
}
