import XCTest
import Bar4BarCore

/// Pins the party invariant: a lyric line becomes the active line exactly at its
/// start on the cue clock (never earlier, never later), its first word lights at
/// that start, and no word of a line runs past the next line's start.
final class LineStartSyncTests: XCTestCase {
  /// Line-only LRC in the shape LRCLIB serves, including a blank timestamp that
  /// marks the end of the vocal before an instrumental break.
  private let lineOnlyLRC = """
  [00:08.40]Snow on the window, glasses in hand
  [00:12.10]Turn up the record, everybody stand
  [00:15.95]Hold me close tonight
  [00:34.20]Midnight in Minneapolis, nobody goes home
  [00:38.00]
  [00:52.30]One more song
  [00:52.30]One more song
  [00:55.00]Sing it till the morning comes around again for everyone here
  """

  private let epsilon = 0.001

  private func assertLineStartInvariant(_ lines: [LyricLine], file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertFalse(lines.isEmpty, file: file, line: line)
    for i in lines.indices {
      let l = lines[i]
      XCTAssertTrue(l.start.isFinite && l.end.isFinite, "line \(i) not finite", file: file, line: line)
      XCTAssertGreaterThanOrEqual(l.end, l.start, "line \(i) ends before it starts", file: file, line: line)
      if i > 0 { XCTAssertGreaterThanOrEqual(l.start, lines[i - 1].start, "lines unsorted at \(i)", file: file, line: line) }

      // Active line flips exactly at the line start. Duplicate starts collapse
      // onto the last line sharing that start, so compare by start time.
      let atStart = DisplayMath.resolveActiveLine(lines, t: l.start)
      XCTAssertEqual(lines[atStart].start, l.start, "line \(i) not active at its start", file: file, line: line)
      let justBefore = DisplayMath.resolveActiveLine(lines, t: l.start - epsilon)
      XCTAssertTrue(justBefore < 0 || lines[justBefore].start < l.start, "line \(i) active before its start", file: file, line: line)

      guard let first = l.words.first, let last = l.words.last else { continue }
      let nextStart = lines[(i + 1)...].first(where: { $0.start > l.start })?.start ?? .infinity
      XCTAssertLessThanOrEqual(abs(first.start - l.start), 1e-6, "first word of line \(i) not at line start", file: file, line: line)
      XCTAssertLessThanOrEqual(last.end, nextStart + 1e-6, "line \(i) words run past next line start", file: file, line: line)
      XCTAssertLessThanOrEqual(last.end, l.end + 1e-6, "line \(i) words run past line end", file: file, line: line)
      var cursor = l.start
      for (wi, w) in l.words.enumerated() {
        XCTAssertTrue(w.start.isFinite && w.end.isFinite, "line \(i) word \(wi) not finite", file: file, line: line)
        XCTAssertGreaterThanOrEqual(w.start, cursor - 1e-6, "line \(i) word \(wi) goes backwards", file: file, line: line)
        XCTAssertGreaterThanOrEqual(w.end, w.start, "line \(i) word \(wi) negative span", file: file, line: line)
        cursor = w.start
      }
    }
  }

  func testLineOnlyLRCActivatesEachLineExactlyAtItsStart() {
    let tl = LRC.parse(lineOnlyLRC)
    XCTAssertEqual(tl.lines.count, 7)
    XCTAssertFalse(tl.hasWordTiming)
    assertLineStartInvariant(tl.lines)
  }

  func testLineStartsAreTakenVerbatimFromTheFile() {
    let tl = LRC.parse(lineOnlyLRC)
    XCTAssertEqual(tl.lines.map(\.start), [8.4, 12.1, 15.95, 34.2, 52.3, 52.3, 55.0])
  }

  /// "Hold me close tonight" is followed by 18 s of instrumental. Before the fix
  /// its words were spread across the whole gap, so the last word wiped for
  /// over ten seconds: the highlight ran far behind the singer.
  func testEstimatedWordsDoNotDragAcrossALongInstrumentalGap() {
    let tl = LRC.parse(lineOnlyLRC)
    let hold = tl.lines[2]
    XCTAssertEqual(hold.text, "Hold me close tonight")
    // The line itself still holds the stage until the next line starts.
    XCTAssertEqual(hold.end, 34.2, accuracy: 1e-9)
    XCTAssertEqual(hold.words.first!.start, 15.95, accuracy: 1e-9)
    XCTAssertLessThanOrEqual(hold.words.last!.end, 15.95 + 6, "sung span not capped: \(hold.words.map { ($0.text, $0.start, $0.end) })")
    XCTAssertLessThan(hold.words.last!.start, 15.95 + 4)
  }

  /// A blank `[mm:ss]` row is the author's own "vocal ends here" marker.
  func testBlankTimestampEndsThePreviousLine() {
    let tl = LRC.parse(lineOnlyLRC)
    let midnight = tl.lines[3]
    XCTAssertEqual(midnight.end, 38.0, accuracy: 1e-9)
    XCTAssertLessThanOrEqual(midnight.words.last!.end, 38.0 + 1e-9)
    XCTAssertEqual(DisplayMath.resolveActiveLine(tl.lines, t: 52.3 - epsilon), 3)
  }

  /// Normal-paced lines are untouched: words still fill to the next line start.
  func testNormalLinesStillFillTheirSpan() {
    let tl = LRC.parse(lineOnlyLRC)
    XCTAssertEqual(tl.lines[0].words.last!.end, 12.1, accuracy: 1e-9)
    XCTAssertEqual(tl.lines[1].words.last!.end, 15.95, accuracy: 1e-9)
  }

  func testRichsyncLineOnlyEntriesKeepTheInvariant() {
    let body = #"[{"ts":4.0,"x":"Pour another round"},{"ts":24.0,"x":"Cheers to the cold"},{"ts":27.5,"te":30.0,"x":"Last call"}]"#
    let tl = Richsync.parse(body)
    assertLineStartInvariant(tl.lines)
    XCTAssertEqual(tl.lines[0].end, 24.0, accuracy: 1e-9)
    XCTAssertLessThanOrEqual(tl.lines[0].words.last!.end, 4.0 + 6)
  }

  func testPredictorAndEstimateStartAtLineStartAndEndInsideSpan() {
    let samples: [[String]] = [
      ["Hold"],
      ["Hold", "me"],
      ["Snow", "on", "the", "window,", "glasses", "in", "hand"],
      ["Sing", "it", "till", "the", "morning", "comes", "around", "again", "for", "everyone", "here", "tonight", "and", "every", "night", "after", "that", "one", "more", "time", "please"],
    ]
    for tokens in samples {
      for (start, end) in [(10.0, 10.3), (10.0, 13.5), (10.0, 40.0)] {
        for words in [WordTimingPredictor.shared.wordsAcrossSpan(tokens: tokens, start: start, end: end),
                      Estimate.wordsAcrossSpan(tokens: tokens, start: start, end: end)] {
          XCTAssertEqual(words.count, tokens.count)
          XCTAssertEqual(words.first!.start, start, accuracy: 1e-9)
          XCTAssertLessThanOrEqual(words.last!.end, end + 1e-9)
          var cursor = start
          for w in words {
            XCTAssertTrue(w.start.isFinite && w.end.isFinite)
            XCTAssertGreaterThanOrEqual(w.start, cursor - 1e-9)
            XCTAssertGreaterThanOrEqual(w.end, w.start - 1e-9)
            cursor = w.start
          }
        }
      }
    }
  }

  func testSungSpanCapNeverMovesStartAndNeverExceedsTheLine() {
    let tokens = ["Hold", "me", "close", "tonight"]
    XCTAssertEqual(Estimate.sungSpanEnd(tokens: tokens, start: 10, end: 12), 12)
    let capped = Estimate.sungSpanEnd(tokens: tokens, start: 10, end: 40)
    XCTAssertGreaterThan(capped, 12)
    XCTAssertLessThan(capped, 16)
    XCTAssertEqual(Estimate.sungSpanEnd(tokens: [], start: 10, end: 40), 40)
  }

  /// Drive the stage director frame by frame and check it never shows a line
  /// later than its start, and only shows the next line early (read-ahead)
  /// once the current line has finished.
  func testStageDirectorFollowsLineStartsFrameByFrame() {
    let tl = LRC.parse(lineOnlyLRC)
    let lines = tl.lines
    var director = PhraseDirector()
    var t = 0.0
    var seenStart = Set<Int>()
    while t < 62 {
      let cue = t + DisplayMath.singerLead
      let sample = StageSample(playback: t, audible: t, cue: cue, playing: true, timingRevision: 0)
      let out = director.advance(timeline: tl, sections: [], choreography: nil, sample: sample)
      let active = DisplayMath.resolveActiveLine(lines, t: cue)
      if active >= 0 {
        XCTAssertGreaterThanOrEqual(lines[out.line].start, lines[active].start, "stage behind at cue \(cue)")
        if lines[out.line].start > lines[active].start {
          XCTAssertGreaterThanOrEqual(cue, lines[active].end, "stage read ahead before line \(active) ended at cue \(cue)")
        }
        if !seenStart.contains(active) {
          seenStart.insert(active)
          XCTAssertEqual(lines[out.line].start, lines[active].start, "line \(active) not on stage at its first frame")
        }
      }
      t += 1.0 / 60
    }
  }
}
