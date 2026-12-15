import Foundation

/// How the music moves right now, as a few 0...1 levels the stage draws from.
///
/// Swift port of `app/pulse.js` (`lyricPulse`, `smoothPulse`). The Apple TV
/// cannot hear the song, so here the pulse comes from lyric timing alone: word
/// starts are the hits, word density is the energy, held notes are the sustain.
/// It follows the performance we actually know and never drifts from the vocal.
///
/// Both ports are checked against the same vectors
/// (`test/pulse-vectors.json`, mirrored in this package's test fixtures), so
/// keep the constants and math identical to the JS.
public struct StagePulse: Equatable, Sendable {
  public var energy: Double
  public var bass: Double
  public var mid: Double
  public var high: Double
  public var hit: Double

  public init(energy: Double = 0, bass: Double = 0, mid: Double = 0, high: Double = 0, hit: Double = 0) {
    self.energy = energy
    self.bass = bass
    self.mid = mid
    self.high = high
    self.hit = hit
  }

  public static let zero = StagePulse()

  // MARK: - Lyric pulse

  /// Seconds a word-start kick lasts. Same as `StageDirection.wordImpactWindow`.
  public static let hitWindow = 0.3
  /// Look-back window for word density.
  public static let densityWindow = 2.0
  /// Word starts per second that count as full energy.
  public static let densityFull = 4.0
  /// A word at least this long is a held note.
  public static let holdMin = 0.6
  /// Held-note length that reaches full sustain.
  public static let holdFull = 1.5

  /// Pulse from lyric timing alone. Pure function of (lines, t).
  public static func lyric(lines: [LyricLine], t: Double) -> StagePulse {
    guard !lines.isEmpty, t.isFinite else { return .zero }
    var hit = 0.0
    var starts = 0
    var hold = 0.0
    let from = t - densityWindow
    for line in lines {
      if line.start > t { break } // lines are time-ordered
      if line.end < from && line.end < t - hitWindow { continue }
      for word in line.words {
        guard word.start <= t else { continue }
        let age = t - word.start
        if age < hitWindow {
          let u = 1 - age / hitWindow
          hit = max(hit, u * u) // fast attack, soft falloff
        }
        if word.start > from { starts += 1 }
        let dur = word.end - word.start
        if t <= word.end && dur >= holdMin {
          hold = max(hold, clamp01(dur / holdFull))
        }
      }
    }
    let density = clamp01(Double(starts) / densityWindow / densityFull)
    return StagePulse(
      energy: max(density, 0.6 * hold),
      bass: hit,
      mid: max(0.7 * density, 0.8 * hold),
      high: density * (1 - 0.5 * hold),
      hit: hit
    )
  }

  // MARK: - Smoothing

  /// Rise fast so hits land on the beat; fall slowly so motion breathes.
  public static let attackTau = 0.035
  public static let releaseTau = 0.22
  /// Hits fall faster than sustained levels, or every kick blurs into the next.
  public static let hitReleaseTau = 0.12

  /// Move toward `target` over `dt` seconds. Frame-rate independent.
  public func smoothed(toward target: StagePulse, dt: Double) -> StagePulse {
    let step = min(max(dt.isFinite ? dt : 0, 0), 0.25)
    func follow(_ a: Double, _ b: Double, hit: Bool) -> Double {
      let tau = b > a ? Self.attackTau : (hit ? Self.hitReleaseTau : Self.releaseTau)
      return a + (b - a) * (1 - exp(-step / tau))
    }
    return StagePulse(
      energy: follow(energy, target.energy, hit: false),
      bass: follow(bass, target.bass, hit: false),
      mid: follow(mid, target.mid, hit: false),
      high: follow(high, target.high, hit: false),
      hit: follow(hit, target.hit, hit: true)
    )
  }

  /// Five meter levels, bass to treble, for the stage EQ.
  public var meterBands: [Double] {
    [bass, (bass + mid) / 2, mid, (mid + high) / 2, high]
  }

  private static func clamp01(_ x: Double) -> Double { x <= 0 ? 0 : (x >= 1 ? 1 : x) }
}
