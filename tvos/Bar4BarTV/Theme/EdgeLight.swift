import SwiftUI
import Bar4BarCore

/// A soft rim of light around the screen that breathes with the singer: it
/// flicks up on every sung word and stays lit through a held note. It cannot
/// hear the stream, so it follows the lyric word timings instead of audio.
/// Icy cyan in a verse, warm orange in a chorus.
struct EdgeLight: View {
  /// 0...1 from `EdgeLight.level(words:t:)`.
  var level: Double
  /// 0 icy, 1 warm.
  var warmth: Double

  static func level(words: [LyricWord], t: Double) -> Double {
    guard let i = words.lastIndex(where: { $0.start <= t }) else { return 0 }
    let w = words[i]
    let since = t - w.start
    // Each word start lands as a quick flick that decays over ~0.4 s.
    let hit = exp(-max(0, since) / 0.38)
    // A held note (long word, still being sung) keeps a steady glow.
    let held = (w.end - w.start) > 0.7 && t < w.end
      ? 0.55 * min(1, since / 0.25) : 0
    // Fades out once the line has gone quiet.
    let quiet = t > w.end + 0.6 ? max(0, 1 - (t - w.end - 0.6) / 0.8) : 1
    return min(1, max(hit * 0.9, held)) * quiet
  }

  var body: some View {
    let l = min(1, max(0, level))
    let w = min(1, max(0, warmth))
    let tone = Color(
      red: 0.22 + 0.74 * w,
      green: 0.80 - 0.20 * w,
      blue: 0.92 - 0.70 * w)
    let a = 0.08 + 0.30 * l
    GeometryReader { geo in
      let depth = min(geo.size.width, geo.size.height) * (0.10 + 0.05 * l)
      ZStack {
        edge(tone.opacity(a), .top, .bottom).frame(height: depth)
          .frame(maxHeight: .infinity, alignment: .top)
        edge(tone.opacity(a), .bottom, .top).frame(height: depth)
          .frame(maxHeight: .infinity, alignment: .bottom)
        edge(tone.opacity(a * 0.8), .leading, .trailing).frame(width: depth)
          .frame(maxWidth: .infinity, alignment: .leading)
        edge(tone.opacity(a * 0.8), .trailing, .leading).frame(width: depth)
          .frame(maxWidth: .infinity, alignment: .trailing)
      }
    }
    .blendMode(.screen)
    .ignoresSafeArea()
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }

  private func edge(_ c: Color, _ from: UnitPoint, _ to: UnitPoint) -> some View {
    LinearGradient(stops: [.init(color: c, location: 0),
                           .init(color: c.opacity(0.35), location: 0.35),
                           .init(color: .clear, location: 1)],
                   startPoint: from, endPoint: to)
  }
}
