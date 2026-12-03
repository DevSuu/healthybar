import Foundation
import AVFoundation

final class AlarmAudioManager: NSObject, ObservableObject, AVAudioPlayerDelegate {
    static let shared = AlarmAudioManager()
    static let defaultNotificationSoundName = "default_alarm.wav"

    @Published var isPlayingPreview: Bool = false
    @Published var previewingSoundId: UUID? = nil
    @Published var isRecordingVoice: Bool = false
    @Published var recordingSeconds: Int = 0

    private var audioPlayer: AVAudioPlayer?
    private var voiceRecorder: AVAudioRecorder?
    private var currentRecordingURL: URL?
    private var recordingTimer: Timer?

    private let customOriginalsDir: URL = {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = docs.appendingPathComponent("CustomAlarms", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    private let librarySoundsDir: URL = {
        let lib = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first!
        let dir = lib.appendingPathComponent("Sounds", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    override private init() {
        super.init()
        ensureDefaultAlarmWavExists()
    }

    // MARK: - Import External Audio (.mp3, .m4a, .wav, .caf)
    func importAudioFile(from pickedURL: URL) throws -> CustomSoundItem {
        let hasAccess = pickedURL.startAccessingSecurityScopedResource()
        defer {
            if hasAccess { pickedURL.stopAccessingSecurityScopedResource() }
        }

        let soundId = UUID()
        let ext = pickedURL.pathExtension.isEmpty ? "mp3" : pickedURL.pathExtension.lowercased()
        let cleanTitle = pickedURL.deletingPathExtension().lastPathComponent
        let storedOriginalName = "\(soundId.uuidString).\(ext)"
        let storedOriginalURL = customOriginalsDir.appendingPathComponent(storedOriginalName)

        if FileManager.default.fileExists(atPath: storedOriginalURL.path) {
            try? FileManager.default.removeItem(at: storedOriginalURL)
        }
        try FileManager.default.copyItem(at: pickedURL, to: storedOriginalURL)

        let notifWavName = "\(soundId.uuidString).wav"
        let notifWavURL = librarySoundsDir.appendingPathComponent(notifWavName)

        let duration = convertAudioToNotificationWav(sourceURL: storedOriginalURL, destinationWavURL: notifWavURL)

        return CustomSoundItem(
            id: soundId,
            displayName: cleanTitle.isEmpty ? "Nhạc chuông tải lên" : cleanTitle,
            originalFileName: storedOriginalName,
            notificationWavName: FileManager.default.fileExists(atPath: notifWavURL.path) ? notifWavName : Self.defaultNotificationSoundName,
            durationSeconds: duration
        )
    }

    // MARK: - Direct Voice Recording for Alarm
    func startVoiceRecording(completion: @escaping (Bool) -> Void) {
        stopPlayback()
        AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
            DispatchQueue.main.async {
                guard let self = self, granted else {
                    completion(false)
                    return
                }
                do {
                    let session = AVAudioSession.sharedInstance()
                    try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
                    try session.setActive(true)

                    let tempName = "rec_\(UUID().uuidString).m4a"
                    let recURL = self.customOriginalsDir.appendingPathComponent(tempName)
                    let settings: [String: Any] = [
                        AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                        AVSampleRateKey: 22050,
                        AVNumberOfChannelsKey: 1,
                        AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
                    ]

                    let recorder = try AVAudioRecorder(url: recURL, settings: settings)
                    recorder.record(forDuration: 28.0)
                    self.voiceRecorder = recorder
                    self.currentRecordingURL = recURL
                    self.recordingSeconds = 0
                    self.isRecordingVoice = true

                    self.recordingTimer?.invalidate()
                    self.recordingTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] t in
                        guard let self = self else { t.invalidate(); return }
                        self.recordingSeconds += 1
                        if self.recordingSeconds >= 28 {
                            _ = self.finishVoiceRecording(customTitle: "Bản ghi âm báo thức")
                        }
                    }
                    completion(true)
                } catch {
                    completion(false)
                }
            }
        }
    }

    func finishVoiceRecording(customTitle: String) -> CustomSoundItem? {
        recordingTimer?.invalidate()
        recordingTimer = nil
        voiceRecorder?.stop()
        voiceRecorder = nil
        isRecordingVoice = false

        guard let recURL = currentRecordingURL, FileManager.default.fileExists(atPath: recURL.path) else {
            return nil
        }
        currentRecordingURL = nil

        let soundId = UUID()
        let notifWavName = "\(soundId.uuidString).wav"
        let notifWavURL = librarySoundsDir.appendingPathComponent(notifWavName)
        let duration = convertAudioToNotificationWav(sourceURL: recURL, destinationWavURL: notifWavURL)

        let title = customTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        return CustomSoundItem(
            id: soundId,
            displayName: title.isEmpty ? "Ghi âm báo thức" : title,
            originalFileName: recURL.lastPathComponent,
            notificationWavName: FileManager.default.fileExists(atPath: notifWavURL.path) ? notifWavName : Self.defaultNotificationSoundName,
            durationSeconds: max(1.0, duration)
        )
    }

    func deleteSoundFiles(_ item: CustomSoundItem) {
        stopPlayback()
        let orig = customOriginalsDir.appendingPathComponent(item.originalFileName)
        try? FileManager.default.removeItem(at: orig)
        if item.notificationWavName != Self.defaultNotificationSoundName {
            let wav = librarySoundsDir.appendingPathComponent(item.notificationWavName)
            try? FileManager.default.removeItem(at: wav)
        }
    }

    // MARK: - Playback & Preview
    func togglePreview(sound: CustomSoundItem?) {
        if isPlayingPreview && previewingSoundId == sound?.id {
            stopPlayback()
            return
        }
        playSound(sound: sound, loopIndefinitely: false)
    }

    func playAlarmLoop(sound: CustomSoundItem?) {
        playSound(sound: sound, loopIndefinitely: true)
    }

    func stopPlayback() {
        audioPlayer?.stop()
        audioPlayer = nil
        isPlayingPreview = false
        previewingSoundId = nil
    }

    private func playSound(sound: CustomSoundItem?, loopIndefinitely: Bool) {
        stopPlayback()
        let url: URL = {
            if let s = sound {
                let orig = customOriginalsDir.appendingPathComponent(s.originalFileName)
                if FileManager.default.fileExists(atPath: orig.path) { return orig }
                let wav = librarySoundsDir.appendingPathComponent(s.notificationWavName)
                if FileManager.default.fileExists(atPath: wav.path) { return wav }
            }
            return librarySoundsDir.appendingPathComponent(Self.defaultNotificationSoundName)
        }()

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.duckOthers])
            try session.setActive(true)

            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = self
            player.numberOfLoops = loopIndefinitely ? -1 : 0
            player.volume = 1.0
            player.prepareToPlay()
            player.play()
            audioPlayer = player
            isPlayingPreview = true
            previewingSoundId = sound?.id
        } catch {
            isPlayingPreview = false
        }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async {
            self.isPlayingPreview = false
            self.previewingSoundId = nil
        }
    }

    // MARK: - Audio -> <=28s 16-bit PCM WAV Converter for iOS Lock Screen Notifications
    private func convertAudioToNotificationWav(sourceURL: URL, destinationWavURL: URL) -> Double {
        do {
            let inputFile = try AVAudioFile(forReading: sourceURL)
            let inFormat = inputFile.processingFormat
            let totalDuration = Double(inputFile.length) / inFormat.sampleRate

            let targetSampleRate: Double = 22050.0
            let wavSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: targetSampleRate,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false
            ]

            if FileManager.default.fileExists(atPath: destinationWavURL.path) {
                try? FileManager.default.removeItem(at: destinationWavURL)
            }

            let outputFile = try AVAudioFile(forWriting: destinationWavURL, settings: wavSettings)
            let outProcFormat = outputFile.processingFormat

            guard let converter = AVAudioConverter(from: inFormat, to: outProcFormat) else {
                return totalDuration
            }

            let maxOutputFrames = AVAudioFrameCount(28.0 * targetSampleRate)
            var writtenFrames: AVAudioFrameCount = 0
            let chunkFrames: AVAudioFrameCount = 4096

            guard let inBuffer = AVAudioPCMBuffer(pcmFormat: inFormat, frameCapacity: chunkFrames),
                  let outBuffer = AVAudioPCMBuffer(pcmFormat: outProcFormat, frameCapacity: chunkFrames) else {
                return totalDuration
            }

            var reachedEOF = false
            while writtenFrames < maxOutputFrames && !reachedEOF {
                var convError: NSError?
                let status = converter.convert(to: outBuffer, error: &convError) { _, outStatus in
                    if reachedEOF {
                        outStatus.pointee = .endOfStream
                        return nil
                    }
                    do {
                        try inputFile.read(into: inBuffer)
                        if inBuffer.frameLength == 0 {
                            reachedEOF = true
                            outStatus.pointee = .endOfStream
                            return nil
                        }
                        outStatus.pointee = .haveData
                        return inBuffer
                    } catch {
                        reachedEOF = true
                        outStatus.pointee = .endOfStream
                        return nil
                    }
                }

                if outBuffer.frameLength > 0 {
                    let remaining = maxOutputFrames - writtenFrames
                    if outBuffer.frameLength > remaining {
                        outBuffer.frameLength = remaining
                    }
                    try outputFile.write(from: outBuffer)
                    writtenFrames += outBuffer.frameLength
                }

                if status == .endOfStream || status == .error || convError != nil {
                    break
                }
            }

            return totalDuration
        } catch {
            return 0.0
        }
    }

    // MARK: - Synthesize Default 24-Second Energetic Alarm WAV
    private func ensureDefaultAlarmWavExists() {
        let dest = librarySoundsDir.appendingPathComponent(Self.defaultNotificationSoundName)
        guard !FileManager.default.fileExists(atPath: dest.path) else { return }

        let sampleRate = 16000
        let seconds = 24
        let totalSamples = sampleRate * seconds
        var pcm = [Int16](repeating: 0, count: totalSamples)

        for i in 0..<totalSamples {
            let t = Double(i) / Double(sampleRate)
            let cyclePos = t.truncatingRemainder(dividingBy: 1.2)
            // Classic 3-pulse rising digital alarm pattern every 1.2s
            let activePulse: Double? = {
                if cyclePos < 0.14 { return 880.0 }
                if cyclePos >= 0.20 && cyclePos < 0.34 { return 1046.5 }
                if cyclePos >= 0.40 && cyclePos < 0.62 { return 1318.5 }
                return nil
            }()
            if let freq = activePulse {
                let wave = sin(2.0 * .pi * freq * t) + 0.35 * sin(2.0 * .pi * (freq * 2.0) * t)
                let clamped = max(-1.0, min(1.0, wave * 0.65))
                pcm[i] = Int16(clamped * Double(Int16.max))
            }
        }

        let wavData = buildWavHeaderAndBody(samples: pcm, sampleRate: sampleRate)
        try? wavData.write(to: dest, options: .atomic)
    }

    private func buildWavHeaderAndBody(samples: [Int16], sampleRate: Int) -> Data {
        let dataSize = UInt32(samples.count * 2)
        let fileSize = 36 + dataSize
        var data = Data()
        data.append("RIFF".data(using: .ascii)!)
        data.append(littleEndianBytes(fileSize))
        data.append("WAVE".data(using: .ascii)!)
        data.append("fmt ".data(using: .ascii)!)
        data.append(littleEndianBytes(UInt32(16)))
        data.append(littleEndianBytes(UInt16(1))) // PCM
        data.append(littleEndianBytes(UInt16(1))) // Mono
        data.append(littleEndianBytes(UInt32(sampleRate)))
        data.append(littleEndianBytes(UInt32(sampleRate * 2)))
        data.append(littleEndianBytes(UInt16(2)))
        data.append(littleEndianBytes(UInt16(16)))
        data.append("data".data(using: .ascii)!)
        data.append(littleEndianBytes(dataSize))
        samples.withUnsafeBytes { rawBuf in
            data.append(contentsOf: rawBuf)
        }
        return data
    }

    private func littleEndianBytes<T: FixedWidthInteger>(_ value: T) -> Data {
        var le = value.littleEndian
        return Data(bytes: &le, count: MemoryLayout<T>.size)
    }
}
