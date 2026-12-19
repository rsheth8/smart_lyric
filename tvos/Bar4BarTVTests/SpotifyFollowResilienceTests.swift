import XCTest
import Bar4BarCore
@testable import Bar4BarTV

/// Spotify follow behaviour that a party guest would notice: the lyrics must
/// not lurch when the TV remote pauses or resumes the phone, and a reconnect
/// that failed once must be retryable without pairing from scratch.
@MainActor
final class SpotifyFollowResilienceTests: XCTestCase {

  // MARK: - Pause / resume from the TV remote

  private final class FakeTime {
    var t: Double = 100
  }

  private func makeClock(time: FakeTime, playing: @escaping () -> Bool) -> StreamingClock {
    StreamingClock(isPlaying: playing, now: { time.t })
  }

  func testPauseHoldsThePlayheadInsteadOfSnappingBackToTheLastAnchor() {
    let time = FakeTime()
    var playing = true
    let clock = makeClock(time: time) { playing }
    clock.set(30)          // last hard anchor
    time.t += 8            // 8 s of free-running inside the deadband
    XCTAssertEqual(clock.position(), 38, accuracy: 0.001)

    clock.holdingPosition { playing = false }

    XCTAssertEqual(clock.position(), 38, accuracy: 0.001,
      "pausing must freeze where the words are, not jump back to 30 s")
    time.t += 5
    XCTAssertEqual(clock.position(), 38, accuracy: 0.001, "paused clock must not move")
  }

  func testResumeDoesNotLeapForwardByTheTimeSpentPaused() {
    let time = FakeTime()
    var playing = false
    let clock = makeClock(time: time) { playing }
    clock.set(42)          // paused at 42 s
    time.t += 30           // the room chats for 30 s

    clock.holdingPosition { playing = true }

    XCTAssertEqual(clock.position(), 42, accuracy: 0.001,
      "resuming must start from 42 s, not 72 s")
    time.t += 2
    XCTAssertEqual(clock.position(), 44, accuracy: 0.001)
  }

  /// The ordering the old code used, kept as a guard so nobody "simplifies"
  /// `holdingPosition` back into it.
  func testFlippingBeforeReadingIsTheBugThisGuardsAgainst() {
    let time = FakeTime()
    var playing = false
    let clock = makeClock(time: time) { playing }
    clock.set(42)
    time.t += 30
    playing = true
    clock.set(clock.now())
    XCTAssertEqual(clock.position(), 72, accuracy: 0.001)
  }

  // MARK: - Retry after a failed reconnect

  private let refreshKey = "bar4bar.spotify.refresh"

  override func tearDown() {
    Keychain.delete(refreshKey)
    super.tearDown()
  }

  private func waitForFailure(_ service: SpotifyService, timeout: TimeInterval = 15) async -> String? {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
      if case .failed(let message) = service.state { return message }
      try? await Task.sleep(for: .milliseconds(50))
    }
    return nil
  }

  /// A launch reconnect that hits a network blip lands in `.failed`. "Try
  /// again" (and re-entering the Spotify screen) call `connect()`, which used
  /// to ignore anything but `.disconnected`, so the saved sign-in was never
  /// retried and the only way forward was a fresh pairing.
  func testConnectFromFailedRetriesTheSavedSignIn() async throws {
    Keychain.delete(refreshKey)
    let service = SpotifyService()
    // Port 9 (discard) on loopback refuses immediately: a dead relay.
    service.configure(apiBase: URL(string: "http://127.0.0.1:9")!)

    // No saved sign-in: connect() pairs, and pairing fails against the dead relay.
    await service.connect()
    let pairingFailure = await waitForFailure(service)
    XCTAssertNotNil(pairingFailure, "pairing against a dead relay should fail")
    XCTAssertFalse(pairingFailure?.contains("reconnect to Spotify") ?? true)

    // A sign-in exists now. Retrying must attempt the reconnect.
    Keychain.write(refreshKey, "dummy-refresh-for-tests")
    await service.connect()

    guard case .failed(let message) = service.state else {
      return XCTFail("expected a failed reconnect, got \(service.state)")
    }
    XCTAssertTrue(message.contains("reconnect to Spotify"),
      "connect() from .failed should have retried the saved sign-in; state says: \(message)")
    XCTAssertNotNil(Keychain.read(refreshKey),
      "a network failure must not throw away the saved sign-in")
  }
}
