import Foundation

/// 경전 한 줄(한 문장 단위). 독송 후 잠시 멈추고 `meaning`을 음성으로 풀이한다.
struct SutraLine: Codable, Identifiable, Hashable {
    var section: String?      // 이 줄부터 새 단락이 시작될 때의 제목
    var reading: String       // 한글 독음 (실제 독송하는 소리)
    var hanja: String?        // 한자 원문
    var meaning: String       // 쉬운 풀이 (음성으로 읽어 줌)
    var id: String { reading + (hanja ?? "") }
}

struct Sutra: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var hanja: String
    var summary: String
    var why: [String]         // 이 경전을 왜 독송하는가
    var lines: [SutraLine]
}

/// 독송 음원의 줄별 시작 시각(초). starts[i] = i번째 줄이 시작되는 지점.
/// i번째 줄의 끝은 starts[i+1], 마지막 줄은 음원의 끝.
struct Timings: Codable {
    var starts: [Double]
}

enum Library {
    /// 앱에 포함된 경전 데이터
    static func loadBundled() -> [Sutra] {
        let fm = FileManager.default
        var candidates: [URL] = []
        if let r = Bundle.main.resourceURL { candidates.append(r.appendingPathComponent("sutras")) }
        candidates.append(Bundle.module.resourceURL!.appendingPathComponent("Resources/sutras"))
        for dir in candidates where fm.fileExists(atPath: dir.path) {
            let files = ((try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
                .filter { $0.pathExtension == "json" }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            let sutras = files.compactMap { try? JSONDecoder().decode(Sutra.self, from: Data(contentsOf: $0)) }
            if !sutras.isEmpty { return sutras }
        }
        return []
    }

    /// ~/Library/Application Support/BuddhaSutra/<id>/  (사용자가 가져온 음원과 타이밍 저장)
    static func userDir(for id: String) -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("BuddhaSutra/\(id)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func audioURL(for id: String) -> URL? {
        let dir = userDir(for: id)
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        return files.first { $0.deletingPathExtension().lastPathComponent == "audio" }
    }

    static func loadTimings(for id: String) -> Timings? {
        let url = userDir(for: id).appendingPathComponent("timings.json")
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Timings.self, from: data)
    }

    static func saveTimings(_ t: Timings, for id: String) {
        let url = userDir(for: id).appendingPathComponent("timings.json")
        if let data = try? JSONEncoder().encode(t) { try? data.write(to: url) }
    }

    static func importAudio(from src: URL, for id: String) throws {
        let dir = userDir(for: id)
        removeAudio(for: id)
        let dest = dir.appendingPathComponent("audio." + src.pathExtension.lowercased())
        let scoped = src.startAccessingSecurityScopedResource()
        defer { if scoped { src.stopAccessingSecurityScopedResource() } }
        try FileManager.default.copyItem(at: src, to: dest)
    }

    static func removeAudio(for id: String) {
        let dir = userDir(for: id)
        for f in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] {
            try? FileManager.default.removeItem(at: f)
        }
    }
}
