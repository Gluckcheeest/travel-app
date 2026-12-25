import AVFoundation
import Observation
import Speech

/// Голос в текст. Запись не сохраняется.
@Observable
final class Dictation {
    private(set) var on = false
    private(set) var text = ""
    private(set) var level: Float = 0
    var problem: String?
    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?

    @MainActor
    func start() async {
        problem = nil; text = ""
        let speech = await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) } }
        guard speech == .authorized, await AVAudioApplication.requestRecordPermission() else { problem = L("Разреши микрофон и распознавание речи в Настройках iPhone."); return }
        guard let r = SFSpeechRecognizer(locale: Locale(identifier: "ru-RU")), r.isAvailable else { problem = L("Распознавание речи сейчас недоступно. Проверь интернет."); return }
        do {
            let s = AVAudioSession.sharedInstance()
            try s.setCategory(.record, mode: .measurement, options: .duckOthers)
            try s.setActive(true, options: .notifyOthersOnDeactivation)
            let q = SFSpeechAudioBufferRecognitionRequest()
            q.shouldReportPartialResults = true
            q.addsPunctuation = true
            if r.supportsOnDeviceRecognition { q.requiresOnDeviceRecognition = true }
            request = q
            let format = engine.inputNode.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { problem = L("Микрофон недоступен."); return }
            engine.inputNode.removeTap(onBus: 0)
            engine.inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] b, _ in
                q.append(b)
                guard let d = b.floatChannelData?[0], b.frameLength > 0 else { return }
                var sum: Float = 0
                for i in 0..<Int(b.frameLength) { sum += d[i] * d[i] }
                let v = min(1, sqrt(sum / Float(b.frameLength)) * 12)
                DispatchQueue.main.async { self?.level = v }
            }
            engine.prepare()
            try engine.start()
            on = true
            task = r.recognitionTask(with: q) { [weak self] res, err in
                DispatchQueue.main.async {
                    if let res { self?.text = res.bestTranscription.formattedString }
                    if err != nil || res?.isFinal == true { self?.stop() }
                }
            }
        } catch { problem = L("Не удалось включить микрофон."); stop() }
    }

    func stop() {
        guard engine.isRunning || on else { return }
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        request = nil
        on = false; level = 0
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
