import XCTest
@testable import Bar4BarCore

/// Parity with the JS reference (`app/pulse.js`) through the shared vectors.
/// Regenerate with `node scripts/gen-pulse-vectors.mjs`.
final class StagePulseTests: XCTestCase {

  private struct Vectors: Decodable {
    struct Word: Decodable { let text: String; let start: Double; let end: Double }
    struct Line: Decodable { let start: Double; let end: Double; let words: [Word] }
    struct Pulse: Decodable { let energy, bass, mid, high, hit: Double }
    struct LyricCase: Decodable { let t: Double; let pulse: Pulse }
    struct SmoothCase: Decodable { let dt: Double; let target: Pulse; let pulse: Pulse }
    let lines: [Line]
    let lyric: [LyricCase]
    let smooth: [SmoothCase]
  }

  private func vectors() throws -> Vectors {
    let url = try XCTUnwrap(Bundle.module.url(forResource: "pulse-vectors", withExtension: "json", subdirectory: "Fixtures"))
    return try JSONDecoder().decode(Vectors.self, from: Data(contentsOf: url))
  }

  private func lines(_ v: Vectors) -> [LyricLine] {
    v.lines.map { l in
      LyricLine(start: l.start, end: l.end, words: l.words.map { LyricWord(text: $0.text, start: $0.start, end: $0.end) })
    }
  }

  private func assertPulse(_ got: StagePulse, _ want: Vectors.Pulse, _ label: String) {
    let tol = 2e-6 // vectors are rounded to 1e-6
    XCTAssertEqual(got.energy, want.energy, accuracy: tol, "energy \(label)")
    XCTAssertEqual(got.bass, want.bass, accuracy: tol, "bass \(label)")
    XCTAssertEqual(got.mid, want.mid, accuracy: tol, "mid \(label)")
    XCTAssertEqual(got.high, want.high, accuracy: tol, "high \(label)")
    XCTAssertEqual(got.hit, want.hit, accuracy: tol, "hit \(label)")
  }

  func testLyricPulseMatchesJS() throws {
    let v = try vectors()
    let ls = lines(v)
    XCTAssertGreaterThan(v.lyric.count, 10)
    for c in v.lyric {
      assertPulse(StagePulse.lyric(lines: ls, t: c.t), c.pulse, "at t=\(c.t)")
    }
  }

  func testSmoothingMatchesJS() throws {
    let v = try vectors()
    var state = StagePulse.zero
    for (i, c) in v.smooth.enumerated() {
      let target = StagePulse(energy: c.target.energy, bass: c.target.bass, mid: c.target.mid, high: c.target.high, hit: c.target.hit)
      state = state.smoothed(toward: target, dt: c.dt)
      assertPulse(state, c.pulse, "step \(i)")
    }
  }

  func testAgreesWithExistingWordImpact() {
    // The pulse's hit is the same kick StageDirection already uses for light.
    let demo = DemoTimeline.barForBar().lines
    for t in stride(from: 0.0, through: 30.0, by: 0.05) {
      let li = DisplayMath.resolveActiveLine(demo, t: t)
      let impact = StageDirection.wordImpact(lines: demo, t: t, activeLi: li)
      XCTAssertGreaterThanOrEqual(StagePulse.lyric(lines: demo, t: t).hit + 1e-9, impact, "t=\(t)")
    }
  }

  func testRestsWithoutLyrics() {
    XCTAssertEqual(StagePulse.lyric(lines: [], t: 3), .zero)
    XCTAssertEqual(StagePulse.lyric(lines: DemoTimeline.barForBar().lines, t: .nan), .zero)
    XCTAssertEqual(StagePulse.zero.meterBands, [0, 0, 0, 0, 0])
  }
}
