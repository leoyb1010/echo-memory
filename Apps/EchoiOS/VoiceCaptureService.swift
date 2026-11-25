import AVFoundation
import Foundation
import Observation
import Speech

/// 音频实时线程安全桥接器（NSLock 同步保护非 Sendable 的 CoreAudio/Speech 缓冲与文件句柄，零数据竞争、零 @preconcurrency 掩盖）
private final class AudioTapBridge: @unchecked Sendable {
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var file: AVAudioFile?
    private var lastUITick: CFAbsoluteTime = 0
    private var bins: [Float] = []

    func configure(request: SFSpeechAudioBufferRecognitionRequest, file: AVAudioFile?) {
        lock.lock()
        defer { lock.unlock() }
        self.request = request
        self.file = file
        self.bins = []
        self.lastUITick = 0
    }

    func process(buffer: AVAudioPCMBuffer, onLevel: @Sendable @escaping (Float) -> Void) {
        let rms = Self.computeRMS(buffer: buffer)
        let normalized = min(1.0, rms * 6.5)

        var shouldEmit = false
        lock.lock()
        request?.append(buffer)
        try? file?.write(from: buffer)
        if bins.count < 240 {
            bins.append(normalized)
        }
        let now = CFAbsoluteTimeGetCurrent()
        if now - lastUITick >= 0.05 { // 节流至 20Hz，避免实时线程高频分配 Task
            lastUITick = now
            shouldEmit = true
        }
        lock.unlock()

        if shouldEmit {
            onLevel(normalized)
        }
    }

    func finishAndDrain() -> [Float] {
        lock.lock()
        let req = request
        let drainedBins = bins
        request = nil
        file = nil
        bins = []
        lock.unlock()

        req?.endAudio()
        return drainedBins
    }

    private static func computeRMS(buffer: AVAudioPCMBuffer) -> Float {
        guard let channel = buffer.floatChannelData?[0] else { return 0 }
        let frames = Int(buffer.frameLength)
        guard frames > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<frames {
            let v = channel[i]
            sum += v * v
        }
        return sqrt(sum / Float(frames))
    }
}

/// iOS 端侧按住录音、真实音频落盘、24 段声纹包络提取与 150ms 柔和低通扫频浮出回放服务
@Observable
@MainActor
final class VoiceCaptureService {
    var isRecording = false
    var isPlayingBack = false
    var liveAmplitude: CGFloat = 0
    var transcript = ""
    var permissionDenied = false

    private var wantsRecording = false
    private var audioEngine: AVAudioEngine?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var tempAudioURL: URL?
    private let bridge = AudioTapBridge()
    private var interruptionObserver: NSObjectProtocol?

    private var playbackEngine: AVAudioEngine?
    private var playbackSweepTask: Task<Void, Never>?

    init() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isRecording else { return }
                self.wantsRecording = false
                _ = self.stopAndCollect()
            }
        }
    }

    func beginPressAndRecord() async {
        wantsRecording = true
        guard !isRecording else { return }

        let micAllowed = await AVAudioApplication.requestRecordPermission()
        guard wantsRecording else { return }
        guard micAllowed else {
            permissionDenied = true
            wantsRecording = false
            return
        }

        let speechStatus = await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { status in
                cont.resume(returning: status)
            }
        }
        guard wantsRecording else { return }
        guard speechStatus == .authorized else {
            permissionDenied = true
            wantsRecording = false
            return
        }

        permissionDenied = false
        transcript = ""

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            guard wantsRecording else {
                try? session.setActive(false, options: .notifyOthersOnDeactivation)
                return
            }

            let engine = AVAudioEngine()
            let inputNode = engine.inputNode
            let format = inputNode.outputFormat(forBus: 0)
            guard format.sampleRate > 0 && format.channelCount > 0 else {
                wantsRecording = false
                try? session.setActive(false, options: .notifyOthersOnDeactivation)
                return
            }

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.requiresOnDeviceRecognition = true

            let outURL = FileManager.default.temporaryDirectory.appendingPathComponent("echo-voice-\(UUID().uuidString).caf")
            let audioFile = try? AVAudioFile(forWriting: outURL, settings: format.settings)
            tempAudioURL = audioFile != nil ? outURL : nil

            bridge.configure(request: request, file: audioFile)
            let capturedBridge = bridge
            let emitLevel: @Sendable (Float) -> Void = { [weak self] level in
                Task { @MainActor [weak self] in
                    self?.liveAmplitude = CGFloat(level)
                }
            }
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                capturedBridge.process(buffer: buffer, onLevel: emitLevel)
            }

            engine.prepare()
            try engine.start()

            let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN")) ?? SFSpeechRecognizer()
            recognitionTask = recognizer?.recognitionTask(with: request) { [weak self] result, _ in
                if let text = result?.bestTranscription.formattedString {
                    Task { @MainActor [weak self] in
                        self?.transcript = text
                    }
                }
            }

            audioEngine = engine
            isRecording = true
        } catch {
            wantsRecording = false
            _ = stopAndCollect()
        }
    }

    /// 优雅收尾录音：先停麦并通知转写流结束，宽限 120ms 接住尾字回调后再彻底释放会话
    func finishRecordingGracefully() async -> (text: String, envelope24: [Float], audioFileURL: URL?) {
        wantsRecording = false
        if let engine = audioEngine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        let bins = bridge.finishAndDrain()
        audioEngine = nil
        isRecording = false
        liveAmplitude = 0

        try? await Task.sleep(nanoseconds: 120_000_000)

        recognitionTask?.cancel()
        recognitionTask = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)

        let savedURL = tempAudioURL
        tempAudioURL = nil
        return (transcript.trimmingCharacters(in: .whitespacesAndNewlines), downsampleTo24(bins), savedURL)
    }

    @discardableResult
    func stopAndCollect() -> (text: String, envelope24: [Float], audioFileURL: URL?) {
        wantsRecording = false
        if let engine = audioEngine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        let bins = bridge.finishAndDrain()
        recognitionTask?.cancel()

        audioEngine = nil
        recognitionTask = nil
        isRecording = false
        liveAmplitude = 0

        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)

        let savedURL = tempAudioURL
        tempAudioURL = nil
        return (transcript.trimmingCharacters(in: .whitespacesAndNewlines), downsampleTo24(bins), savedURL)
    }

    /// 150ms 水下低通滤波扫频（600Hz → 18kHz）真实留声回放
    func playVoiceWithUnderwaterSweep(url: URL) {
        stopPlayback()
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)

            let file = try AVAudioFile(forReading: url)
            let engine = AVAudioEngine()
            let player = AVAudioPlayerNode()
            let eq = AVAudioUnitEQ(numberOfBands: 1)

            let band = eq.bands[0]
            band.filterType = .lowPass
            band.frequency = 600
            band.bypass = false

            engine.attach(player)
            engine.attach(eq)
            engine.connect(player, to: eq, format: file.processingFormat)
            engine.connect(eq, to: engine.mainMixerNode, format: file.processingFormat)

            try engine.start()
            playbackEngine = engine
            isPlayingBack = true

            player.scheduleFile(file, at: nil) { [weak self] in
                Task { @MainActor [weak self] in
                    self?.stopPlayback()
                }
            }
            player.play()

            playbackSweepTask = Task { @MainActor in
                let steps = 10
                for step in 1...steps {
                    guard !Task.isCancelled else { return }
                    try? await Task.sleep(nanoseconds: 15_000_000)
                    let t = Float(step) / Float(steps)
                    band.frequency = 600 + (18_000 - 600) * (t * t)
                }
                band.bypass = true
            }
        } catch {
            stopPlayback()
        }
    }

    func stopPlayback() {
        playbackSweepTask?.cancel()
        playbackSweepTask = nil
        playbackEngine?.stop()
        playbackEngine = nil
        isPlayingBack = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func downsampleTo24(_ raw: [Float]) -> [Float] {
        guard !raw.isEmpty else { return Array(repeating: 0.35, count: 24) }
        var out: [Float] = []
        let step = max(1, raw.count / 24)
        for i in stride(from: 0, to: raw.count, by: step).prefix(24) {
            let slice = raw[i..<min(raw.count, i + step)]
            let avg = slice.reduce(0, +) / Float(max(1, slice.count))
            out.append(max(0.12, min(1.0, avg)))
        }
        while out.count < 24 { out.append(0.25) }
        return out
    }
}
