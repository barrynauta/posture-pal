import SwiftUI
import UIKit

/// A character: ready-cut frames from the Frames folder (made by tools/frames.py).
struct Pal {
    struct Info: Decodable {
        var sequence: [Int]     // which picture at each step
        var posed: Bool         // far-apart poses: switch, do not fade
        var seconds: Double     // one visit
        var bubbleAt: Double    // 0 to 1: when the line appears
        var hero: Int           // the picture that stands for the character
    }

    static let names = ["bear", "owl", "panda-bamboo", "panda-martial-arts"]
    static let random = "random"

    let name: String
    let info: Info
    let frames: [UIImage]

    static func title(_ name: String) -> String {
        let words = name.replacingOccurrences(of: "-", with: " ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }

    static func resolve(_ name: String, turn: Int) -> String {
        if name == random { return names[abs(turn) % names.count] }
        return names.contains(name) ? name : names[0]
    }

    static func folder(_ name: String) -> URL? {
        Bundle.main.resourceURL?.appendingPathComponent("Frames/\(name)", isDirectory: true)
    }

    static func heroURL(_ name: String) -> URL? {
        guard let folder = folder(name), let info = info(folder) else { return nil }
        return folder.appendingPathComponent(String(format: "%02d.png", info.hero))
    }

    private static func info(_ folder: URL) -> Info? {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("info.json")) else { return nil }
        return try? JSONDecoder().decode(Info.self, from: data)
    }

    /// Only the last character is kept, which is enough and light on a watch.
    @MainActor private static var last: Pal?

    @MainActor static func load(_ name: String) -> Pal? {
        if let last, last.name == name { return last }
        guard let folder = folder(name), let info = info(folder), let top = info.sequence.max() else { return nil }
        let frames = (0...max(top, info.hero)).compactMap {
            UIImage(contentsOfFile: folder.appendingPathComponent(String(format: "%02d.png", $0)).path)
        }
        guard frames.count == max(top, info.hero) + 1 else { return nil }
        last = Pal(name: name, info: info, frames: frames)
        return last
    }

    /// The pictures to draw at a moment of the visit, with their opacity.
    func layers(at progress: Double) -> [(id: Int, image: UIImage, opacity: Double)] {
        let n = info.sequence.count
        let pos = min(max(progress, 0), 1) * Double(n - 1)
        let i = min(Int(pos), n - 1)
        let current = (id: 0, image: frames[info.sequence[i]], opacity: 1.0)
        guard !info.posed, i + 1 < n, info.sequence[i + 1] != info.sequence[i] else { return [current] }
        let fade = min(max((pos - Double(i) - 0.5) / 0.5, 0), 1)
        return fade < 0.01 ? [current] : [current, (id: 1, image: frames[info.sequence[i + 1]], opacity: fade)]
    }
}

/// Plays one visit each time `start` changes; before and after it the figure stands still.
struct PalStage: View {
    let character: String
    let line: String
    let start: Date?

    @State private var playing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let pal = Pal.load(character)
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !playing)) { time in
            let progress = progress(pal, at: time.date)
            VStack(spacing: 4) {
                Text(line)
                    .font(.system(.headline, design: .rounded))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.7)
                    .opacity(progress >= (pal?.info.bubbleAt ?? 0) ? 1 : 0)
                ZStack {
                    if let pal {
                        ForEach(pal.layers(at: progress), id: \.id) { layer in
                            Image(uiImage: layer.image).resizable().scaledToFit().opacity(layer.opacity)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Pal.title(character)) says: \(line)")
        .task(id: start) {
            guard start != nil, !reduceMotion, let pal else { playing = false; return }
            playing = true
            try? await Task.sleep(for: .seconds(pal.info.seconds + 0.2))
            if !Task.isCancelled { playing = false }
        }
    }

    private func progress(_ pal: Pal?, at now: Date) -> Double {
        guard let pal, let start, !reduceMotion else { return 1 }
        return min(max(now.timeIntervalSince(start) / pal.info.seconds, 0), 1)
    }
}
