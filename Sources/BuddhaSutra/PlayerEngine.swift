import AVFoundation
import SwiftUI

enum Phase { case idle, chanting, explaining }

/// 독송(실제 음원 또는 TTS) → 한 줄 끝에서 멈춤 → 음성 풀이 → 다음 줄 의 흐름을 관리한다.
@MainActor
final class PlayerEngine: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    // 상태
    @Published private(set) var sutra: Sutra?
    @Published private(set) var index = 0
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var isPaused = false
    @Published private(set) var hasAudio = false
    @Published private(set) var hasTimings = false

    // 설정 (UserDefaults에 저장)
    @Published var speakMeaning: Bool { didSet { UserDefaults.standard.set(speakMeaning, forKey: "speakMeaning") } }
    @Published var autoAdvance: Bool { didSet { UserDefaults.standard.set(autoAdvance, forKey: "autoAdvance") } }
    @Published var meaningRate: Double { didSet { UserDefaults.standard.set(meaningRate, forKey: "meaningRate") } }
    @Published var voiceID: String { didSet { UserDefaults.standard.set(voiceID, forKey: "voiceID") } }

    private let synth = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private var timings: Timings?
    private var timer: Timer?
    private var segmentEnd: TimeInterval = 0
    private var activeUtterance: AVSpeechUtterance?
    private var finishedAll = false
    private var introMode = false

    var isPlaying: Bool { phase != .idle && !isPaused }
    var currentLine: SutraLine? {
        guard let s = sutra, s.lines.indices.contains(index) else { return nil }
        return s.lines[index]
    }
    /// 실제 음원 + 타이밍이 모두 있으면 실제 독송, 아니면 TTS 독송으로 대체
    private var useRealAudio: Bool { player != nil && hasTimings }

    static var koreanVoices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("ko") }
    }

    override init() {
        let d = UserDefaults.standard
        d.register(defaults: ["speakMeaning": true, "autoAdvance": true, "meaningRate": 0.48])
        speakMeaning = d.bool(forKey: "speakMeaning")
        autoAdvance = d.bool(forKey: "autoAdvance")
        meaningRate = d.double(forKey: "meaningRate")
        voiceID = d.string(forKey: "voiceID") ?? ""
        super.init()
        synth.delegate = self
    }

    // MARK: 경전 선택 / 음원 로딩

    func select(_ s: Sutra) {
        stopAll()
        sutra = s
        index = 0
        finishedAll = false
        reloadAudio()
    }

    func reloadAudio() {
        guard let s = sutra else { return }
        player = nil
        if let url = Library.audioURL(for: s.id), let p = try? AVAudioPlayer(contentsOf: url) {
            p.prepareToPlay()
            player = p
        }
        timings = Library.loadTimings(for: s.id)
        if let t = timings, t.starts.count != s.lines.count { timings = nil }   // 줄 수가 다르면 무효
        hasAudio = player != nil
        hasTimings = timings != nil
    }

    // MARK: 재생 제어

    func togglePlay() {
        if phase == .idle {
            if finishedAll { index = 0; finishedAll = false }
            startLine(index)
        } else if isPaused {
            resume()
        } else {
            pause()
        }
    }

    func pause() {
        guard phase != .idle else { return }
        isPaused = true
        player?.pause()
        synth.pauseSpeaking(at: .immediate)
    }

    private func resume() {
        isPaused = false
        if phase == .chanting && useRealAudio {
            player?.play()
            startWatching()
        } else {
            synth.continueSpeaking()
        }
    }

    func next() { guard let s = sutra, index + 1 < s.lines.count else { return }; jump(to: index + 1) }
    func previous() { jump(to: max(0, index - 1)) }

    func jump(to i: Int) {
        let wasActive = phase != .idle && !isPaused
        stopAll()
        index = i
        finishedAll = false
        if wasActive { startLine(i) }
    }

    /// 현재 줄을 처음부터 다시 (독송 → 풀이)
    func replayLine() { stopAll(); startLine(index) }

    /// "왜 독송하는가" 설명을 음성으로 듣기
    func speakIntro() {
        guard let s = sutra else { return }
        stopAll()
        phase = .explaining
        speak(s.title + ". " + s.why.joined(separator: " "), rate: Float(meaningRate), pitch: 1.0)
        introMode = true
    }

    /// 풀이만 다시 듣기
    func replayMeaning() {
        guard let line = currentLine else { return }
        stopAll()
        phase = .explaining
        speak(line.meaning, rate: Float(meaningRate), pitch: 1.0)
    }

    // MARK: 내부 흐름

    private func startLine(_ i: Int) {
        guard let s = sutra, s.lines.indices.contains(i) else { return }
        stopAll()
        index = i
        isPaused = false
        phase = .chanting
        if useRealAudio, let p = player, let t = timings {
            p.currentTime = t.starts[i]
            segmentEnd = i + 1 < t.starts.count ? t.starts[i + 1] : p.duration
            p.play()
            startWatching()
        } else {
            // 음원이 없을 때는 한글 독음을 TTS로 천천히 읽어 준다 (실제 독송 소리가 아님)
            speak(s.lines[i].reading, rate: 0.36, pitch: 0.8)
        }
    }

    private func startWatching() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.03, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkAudioEnd() }
        }
    }

    private func checkAudioEnd() {
        guard phase == .chanting, !isPaused, let p = player else { return }
        if p.currentTime >= segmentEnd - 0.02 || !p.isPlaying {
            p.pause()
            timer?.invalidate()
            chantFinished()
        }
    }

    private func chantFinished() {
        guard let line = currentLine else { return }
        if speakMeaning {
            phase = .explaining
            speak(line.meaning, rate: Float(meaningRate), pitch: 1.0)
        } else {
            lineFinished()
        }
    }

    private func lineFinished() {
        guard let s = sutra else { return }
        if index + 1 < s.lines.count {
            if autoAdvance {
                startLine(index + 1)
            } else {
                index += 1
                phase = .idle
            }
        } else {
            phase = .idle
            finishedAll = true
        }
    }

    private func speak(_ text: String, rate: Float, pitch: Float) {
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(identifier: voiceID) ?? AVSpeechSynthesisVoice(language: "ko-KR")
        u.rate = rate
        u.pitchMultiplier = pitch
        u.postUtteranceDelay = 0.4
        activeUtterance = u
        synth.speak(u)
    }

    func stopAll() {
        timer?.invalidate()
        player?.pause()
        activeUtterance = nil
        introMode = false
        synth.stopSpeaking(at: .immediate)
        phase = .idle
        isPaused = false
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            guard utterance === self.activeUtterance else { return }
            self.activeUtterance = nil
            if self.introMode { self.introMode = false; self.phase = .idle; return }
            if self.phase == .chanting { self.chantFinished() } else { self.lineFinished() }
        }
    }

    // MARK: 음원 가져오기

    func importAudio(_ url: URL) throws {
        guard let s = sutra else { return }
        stopAll()
        try Library.importAudio(from: url, for: s.id)
        Library.saveTimings(Timings(starts: []), for: s.id)  // 이전 타이밍 무효화
        reloadAudio()
    }

    func removeAudio() {
        guard let s = sutra else { return }
        stopAll()
        Library.removeAudio(for: s.id)
        reloadAudio()
    }
}
