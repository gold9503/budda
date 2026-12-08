import AVFoundation
import SwiftUI

/// 음원을 들으면서 "각 줄이 시작되는 순간"에 스페이스바를 눌러 줄별 타이밍을 만드는 화면.
@MainActor
final class TimingRecorder: ObservableObject {
    @Published var starts: [Double] = []
    @Published var position: Double = 0
    @Published var isPlaying = false
    let player: AVAudioPlayer
    private var timer: Timer?

    init?(url: URL) {
        guard let p = try? AVAudioPlayer(contentsOf: url) else { return nil }
        player = p
        p.prepareToPlay()
    }

    var duration: Double { player.duration }

    func toggle() {
        if player.isPlaying { player.pause(); isPlaying = false; timer?.invalidate() }
        else {
            player.play(); isPlaying = true
            timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.position = self.player.currentTime
                    if !self.player.isPlaying { self.isPlaying = false; self.timer?.invalidate() }
                }
            }
        }
    }

    /// 사람 반응 지연(약 0.15초)을 보정해서 기록
    func mark(total: Int) {
        guard starts.count < total else { return }
        starts.append(max(0, player.currentTime - 0.15))
    }

    func undo() { _ = starts.popLast() }
    func stop() { player.pause(); timer?.invalidate() }
}

struct TimingEditorView: View {
    let sutra: Sutra
    let audioURL: URL
    var onSave: (Timings) -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var rec: TimingRecorder

    init(sutra: Sutra, audioURL: URL, onSave: @escaping (Timings) -> Void) {
        self.sutra = sutra
        self.audioURL = audioURL
        self.onSave = onSave
        _rec = StateObject(wrappedValue: TimingRecorder(url: audioURL)!)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("타이밍 맞추기 — \(sutra.title)").font(.title2.bold())
            Text("음원을 재생하고, 아래에 표시된 줄을 스님이 독송하기 시작하는 순간 [스페이스바]를 누르세요. 한 줄씩 차례로 진행됩니다. 잘못 눌렀다면 [되돌리기].")
                .foregroundStyle(.secondary)

            ProgressView(value: rec.position, total: max(rec.duration, 1))
            Text(String(format: "%.1f / %.1f초   ·   %d / %d줄", rec.position, rec.duration, rec.starts.count, sutra.lines.count))
                .font(.caption).monospacedDigit()

            if rec.starts.count < sutra.lines.count {
                let line = sutra.lines[rec.starts.count]
                VStack(alignment: .leading, spacing: 4) {
                    Text("다음에 시작할 줄").font(.caption).foregroundStyle(.secondary)
                    Text(line.reading).font(.title.bold())
                    if let h = line.hanja, !h.isEmpty { Text(h).foregroundStyle(.secondary) }
                }
                .padding().frame(maxWidth: .infinity, alignment: .leading)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
            } else {
                Label("모든 줄을 표시했어요. [저장]을 눌러 주세요.", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green).font(.headline)
            }

            HStack {
                Button(rec.isPlaying ? "일시정지" : "재생") { rec.toggle() }
                Button("이 줄 시작! (스페이스바)") { rec.mark(total: sutra.lines.count) }
                    .keyboardShortcut(.space, modifiers: [])
                    .buttonStyle(.borderedProminent)
                Button("되돌리기") { rec.undo() }
                Spacer()
                Button("취소") { rec.stop(); dismiss() }
                Button("저장") {
                    rec.stop()
                    onSave(Timings(starts: rec.starts))
                    dismiss()
                }
                .disabled(rec.starts.count != sutra.lines.count)
            }
        }
        .padding(24)
        .frame(width: 620)
    }
}
