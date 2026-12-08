import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var engine = PlayerEngine()
    @State private var sutras: [Sutra] = Library.loadBundled()
    @State private var selectedID: String?

    var body: some View {
        NavigationSplitView {
            List(sutras, selection: $selectedID) { s in
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.title).font(.headline)
                    Text(s.hanja).font(.caption).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
                .tag(s.id)
            }
            .navigationTitle("경전")
            .navigationSplitViewColumnWidth(min: 170, ideal: 200)
        } detail: {
            if let s = engine.sutra {
                SutraDetailView(sutra: s).environmentObject(engine)
            } else {
                Text("왼쪽에서 경전을 선택해 주세요").foregroundStyle(.secondary)
            }
        }
        .onAppear { if selectedID == nil { selectedID = sutras.first?.id } }
        .onChange(of: selectedID) { id in
            if let s = sutras.first(where: { $0.id == id }) { engine.select(s) }
        }
        .onAppear {
            if let first = sutras.first, engine.sutra == nil { engine.select(first) }
        }
    }
}

struct SutraDetailView: View {
    let sutra: Sutra
    @EnvironmentObject var engine: PlayerEngine
    @State private var showImporter = false
    @State private var showTiming = false
    @State private var showSettings = false
    @State private var errorText: String?

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        header
                        ForEach(Array(sutra.lines.enumerated()), id: \.offset) { i, line in
                            if let sec = line.section {
                                Text(sec)
                                    .font(.subheadline.bold()).foregroundStyle(.orange)
                                    .padding(.top, 14)
                            }
                            LineRow(line: line, isCurrent: i == engine.index, phase: engine.phase)
                                .id(i)
                                .onTapGesture { engine.jump(to: i) }
                        }
                    }
                    .padding(24)
                }
                .onChange(of: engine.index) { i in
                    withAnimation { proxy.scrollTo(i, anchor: .center) }
                }
            }
            Divider()
            controlBar
        }
        .navigationTitle(sutra.title)
        .toolbar {
            ToolbarItemGroup {
                Button { showImporter = true } label: { Label("독송 음원 가져오기", systemImage: "square.and.arrow.down") }
                    .help("실제 독송 음원(mp3, m4a 등)을 가져옵니다")
                Button { showTiming = true } label: { Label("타이밍 맞추기", systemImage: "metronome") }
                    .disabled(!engine.hasAudio)
                    .help("음원의 각 줄 시작 지점을 표시합니다")
                if engine.hasAudio {
                    Button(role: .destructive) { engine.removeAudio() } label: { Label("음원 삭제", systemImage: "trash") }
                }
            }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.audio]) { result in
            switch result {
            case .success(let url):
                do { try engine.importAudio(url); showTiming = true }
                catch { errorText = error.localizedDescription }
            case .failure(let e): errorText = e.localizedDescription
            }
        }
        .sheet(isPresented: $showTiming) {
            if let url = Library.audioURL(for: sutra.id) {
                TimingEditorView(sutra: sutra, audioURL: url) { t in
                    Library.saveTimings(t, for: sutra.id)
                    engine.reloadAudio()
                }
            }
        }
        .alert("오류", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("확인") { errorText = nil }
        } message: { Text(errorText ?? "") }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(sutra.title).font(.system(size: 34, weight: .bold))
                Text(sutra.hanja).font(.title2).foregroundStyle(.secondary)
            }
            Text(sutra.summary).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 8) {
                Label("이 경전은 왜 독송할까요?", systemImage: "lightbulb").font(.headline)
                ForEach(sutra.why, id: \.self) { Text($0).fixedSize(horizontal: false, vertical: true) }
                Button("이 설명 듣기") { engine.speakIntro() }.buttonStyle(.link)
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))

            if !engine.hasTimings {
                Label(engine.hasAudio
                      ? "음원은 있지만 줄별 타이밍이 아직 없어요. 상단 [타이밍 맞추기]를 눌러 주세요."
                      : "아직 실제 독송 음원이 없어서, 한글 독음을 컴퓨터 목소리로 대신 읽어 드려요. 상단 [독송 음원 가져오기]로 실제 독송을 연결할 수 있어요.",
                      systemImage: "info.circle")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var controlBar: some View {
        HStack(spacing: 16) {
            Button { engine.previous() } label: { Image(systemName: "backward.fill") }
                .keyboardShortcut(.leftArrow, modifiers: [])
            Button { engine.togglePlay() } label: {
                Image(systemName: engine.isPlaying ? "pause.circle.fill" : "play.circle.fill").font(.system(size: 38))
            }
            .keyboardShortcut(.space, modifiers: [])
            Button { engine.next() } label: { Image(systemName: "forward.fill") }
                .keyboardShortcut(.rightArrow, modifiers: [])
            Button { engine.replayLine() } label: { Label("이 줄 다시", systemImage: "arrow.counterclockwise") }
            Button { engine.replayMeaning() } label: { Label("풀이만 다시", systemImage: "speaker.wave.2") }

            Spacer()
            Text(statusText).font(.callout).foregroundStyle(.secondary)
            Spacer()

            Toggle("음성 풀이", isOn: $engine.speakMeaning).toggleStyle(.switch)
            Toggle("자동 진행", isOn: $engine.autoAdvance).toggleStyle(.switch)
            Button { showSettings.toggle() } label: { Image(systemName: "gearshape") }
                .popover(isPresented: $showSettings) { SettingsView().environmentObject(engine) }
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(.bar)
    }

    private var statusText: String {
        if engine.isPaused { return "일시정지" }
        switch engine.phase {
        case .idle: return "\(engine.index + 1) / \(sutra.lines.count) 줄 · 재생 준비"
        case .chanting: return "독송 중…"
        case .explaining: return "뜻 풀이 중…"
        }
    }
}

struct LineRow: View {
    let line: SutraLine
    let isCurrent: Bool
    let phase: Phase

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(line.reading)
                .font(.system(size: isCurrent ? 26 : 20, weight: isCurrent ? .bold : .regular))
            if let h = line.hanja, !h.isEmpty {
                Text(h).font(.callout).foregroundStyle(.secondary)
            }
            if isCurrent {
                Text(line.meaning)
                    .font(.body)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(phase == .explaining ? Color.orange.opacity(0.22) : Color.secondary.opacity(0.10),
                                in: RoundedRectangle(cornerRadius: 8))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isCurrent ? Color.accentColor.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 12))
        .contentShape(Rectangle())
    }
}

struct SettingsView: View {
    @EnvironmentObject var engine: PlayerEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("음성 풀이 설정").font(.headline)
            Picker("목소리", selection: $engine.voiceID) {
                Text("시스템 기본 한국어").tag("")
                ForEach(PlayerEngine.koreanVoices, id: \.identifier) { v in
                    Text(v.name).tag(v.identifier)
                }
            }
            HStack {
                Text("풀이 속도")
                Slider(value: $engine.meaningRate, in: 0.35...0.6)
            }
            Text("더 자연스러운 목소리는 시스템 설정 > 손쉬운 사용 > 말하기 콘텐츠 > 시스템 음성 > 관리에서 한국어 고품질 음성을 내려받으세요.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(16).frame(width: 340)
    }
}
