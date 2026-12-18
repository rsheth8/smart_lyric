import SwiftUI

// Holiday Spirits weather for the hub and the stage: snow that keeps to the
// margins, a string of warm bulbs overhead, and a slow aurora. Everything is a
// pure function of `t` drawn in one Canvas, so nothing writes state per frame.

/// Layered winter atmosphere. `warmth` (0...1) rises in a chorus or finale:
/// the bulbs glow brighter and wider, the way a room warms when everyone sings.
struct WinterAtmosphere: View {
  let t: Double
  var warmth: Double = 0
  var snow: Double = 1
  var aurora: Double = 1
  var reduceMotion = false

  var body: some View {
    ZStack {
      if aurora > 0 { WinterAurora(t: reduceMotion ? 0 : t, strength: aurora, warmth: warmth) }
      if !reduceMotion && snow > 0 { WinterSnow(t: t, density: snow) }
      WinterLights(t: reduceMotion ? 0 : t, warmth: warmth)
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}

/// Slow snow, weighted to the left and right edges so the reading plane in the
/// middle stays clear.
struct WinterSnow: View {
  let t: Double
  var density: Double = 1

  var body: some View {
    Canvas { ctx, sz in
      let count = Int(70 * min(1.5, max(0, density)))
      for i in 0..<count {
        let fi = Double(i)
        let baseX = fmod(fi * 0.618033988749895, 1.0)
        let phase = fmod(fi * 0.381966011250105, 1.0)
        let speed = 0.010 + fmod(fi * 0.127, 1.0) * 0.016
        let swayAmp = 0.006 + fmod(fi * 0.293, 1.0) * 0.012
        let swayFreq = 0.15 + fmod(fi * 0.157, 1.0) * 0.25
        let radius = CGFloat(1.4 + fmod(fi * 0.235, 1.0) * 2.4)
        let baseAlpha = 0.16 + fmod(fi * 0.179, 1.0) * 0.30

        let yPct = fmod(phase + t * speed, 1.0)
        let xPct = baseX + swayAmp * sin(t * swayFreq + phase * .pi * 2)
        let edgeness = min(1, abs(xPct - 0.5) * 2.4)
        let fade = min(1.0, yPct * 10) * min(1.0, (1.0 - yPct) * 6)
        let alpha = baseAlpha * fade * (0.18 + 0.82 * edgeness * edgeness)

        let x = sz.width * max(0, min(1, xPct))
        let y = sz.height * yPct
        let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
        let tone = i % 7 == 0 ? Tokens.accentSoft : Tokens.text1
        ctx.fill(Path(ellipseIn: rect.insetBy(dx: -radius * 1.6, dy: -radius * 1.6)),
                 with: .color(tone.opacity(alpha * 0.18)))
        ctx.fill(Path(ellipseIn: rect), with: .color(tone.opacity(alpha)))
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}

/// A string of tiny warm bulbs along the top edge: the warmth inside.
struct WinterLights: View {
  let t: Double
  var warmth: Double = 0

  var body: some View {
    Canvas { ctx, sz in
      let count = 15
      let sag: CGFloat = 26
      let w = min(1, max(0, warmth))
      func point(_ u: CGFloat) -> CGPoint {
        CGPoint(x: sz.width * (0.04 + 0.92 * u), y: 16 + sag * 4 * u * (1 - u))
      }
      var wire = Path()
      wire.move(to: point(0))
      for step in 1...60 { wire.addLine(to: point(CGFloat(step) / 60)) }
      ctx.stroke(wire, with: .color(Tokens.text1.opacity(0.10)), lineWidth: 1.2)
      for i in 0..<count {
        let u = (CGFloat(i) + 0.5) / CGFloat(count)
        let p = point(u)
        let twinkle = 0.78 + 0.22 * sin(t * (0.6 + Double(i % 4) * 0.17) + Double(i) * 1.7)
        let radius: CGFloat = 22 + 14 * w
        let glow = CGRect(x: p.x - radius, y: p.y + 6 - radius, width: radius * 2, height: radius * 2)
        ctx.fill(Path(ellipseIn: glow), with: .radialGradient(
          Gradient(colors: [Tokens.ember.opacity((0.30 + 0.25 * w) * twinkle), .clear]),
          center: CGPoint(x: glow.midX, y: glow.midY), startRadius: 0, endRadius: radius))
        ctx.fill(Path(ellipseIn: CGRect(x: p.x - 3.5, y: p.y + 2, width: 7, height: 9)),
                 with: .color(Color(hex: 0xFFD9A0).opacity((0.85 + 0.15 * w) * twinkle)))
      }
    }
    .frame(height: 110)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}

/// Two soft ribbons of icy light drifting across the upper sky; they brighten
/// a little with `warmth`.
struct WinterAurora: View {
  let t: Double
  var strength: Double = 1
  var warmth: Double = 0

  var body: some View {
    Canvas { ctx, sz in
      let s = min(1, max(0, strength))
      let w = min(1, max(0, warmth))
      ctx.addFilter(.blur(radius: 46))
      for band in 0..<2 {
        let b = Double(band)
        var path = Path()
        let baseY = sz.height * (0.16 + 0.10 * b)
        let amp = sz.height * (0.05 + 0.02 * b)
        let thickness = sz.height * (0.07 - 0.02 * b)
        let steps = 48
        var top: [CGPoint] = []
        for k in 0...steps {
          let u = Double(k) / Double(steps)
          let freq: Double = .pi * 2 * (1.1 + 0.3 * b)
          let drift: Double = t * (0.09 + 0.04 * b) + b * 1.9
          let wave: Double = sin(u * freq + drift)
          let y: CGFloat = baseY + amp * CGFloat(wave)
          let x: CGFloat = sz.width * CGFloat(-0.05 + 1.1 * u)
          top.append(CGPoint(x: x, y: y))
        }
        path.move(to: top[0])
        for p in top.dropFirst() { path.addLine(to: p) }
        for p in top.reversed() { path.addLine(to: CGPoint(x: p.x, y: p.y + thickness)) }
        path.closeSubpath()
        let tone = band == 0 ? Tokens.accentStatic : Color(hex: 0x5FA8E8)
        let breathe = 0.75 + 0.25 * sin(t * 0.21 + b * 2.3)
        ctx.fill(path, with: .color(tone.opacity((0.10 + 0.06 * w) * s * breathe)))
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}

/// One word arriving on the stage: it condenses out of frost (blur, a small
/// rise, a little scale) with a short per-word stagger. The first word is
/// never delayed, so a line that appears right on its start is readable at once.
struct FrostEntrance: ViewModifier {
  let index: Int
  var enabled = true
  @State private var shown = false

  func body(content: Content) -> some View {
    content
      .opacity(shown || !enabled ? 1 : 0)
      .blur(radius: shown || !enabled ? 0 : 7)
      .offset(y: shown || !enabled ? 0 : 16)
      .scaleEffect(shown || !enabled ? 1 : 0.97)
      .onAppear {
        guard enabled, !shown else { return }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86).delay(min(0.30, Double(index) * 0.035))) {
          shown = true
        }
      }
  }
}

// MARK: - Frost

/// Window frost that grows in from the screen edges: dendrite ferns plus a
/// frosted-glass rim, like the frozen window on the Art Deco invitation.
/// `amount` 0 is clear glass, 1 is frozen over (the middle always stays clear
/// enough to read). Animatable, so a plain `.animation` can freeze and thaw it.
struct FrostOverlay: View, Animatable {
  var amount: Double
  var animatableData: Double {
    get { amount }
    set { amount = newValue }
  }

  var body: some View {
    let a = min(1, max(0, amount))
    Canvas { ctx, sz in
      guard a > 0.005 else { return }
      // Frosted rim: pale icy light thickest at the edges.
      let rim = min(sz.width, sz.height) * (0.10 + 0.22 * a)
      let ice = Color(hex: 0xDDF4FF)
      let edges: [(CGRect, UnitPoint, UnitPoint)] = [
        (CGRect(x: 0, y: 0, width: sz.width, height: rim), .top, .bottom),
        (CGRect(x: 0, y: sz.height - rim, width: sz.width, height: rim), .bottom, .top),
        (CGRect(x: 0, y: 0, width: rim, height: sz.height), .leading, .trailing),
        (CGRect(x: sz.width - rim, y: 0, width: rim, height: sz.height), .trailing, .leading),
      ]
      for (rect, from, to) in edges {
        let start = CGPoint(x: rect.minX + rect.width * from.x, y: rect.minY + rect.height * from.y)
        let end = CGPoint(x: rect.minX + rect.width * to.x, y: rect.minY + rect.height * to.y)
        ctx.fill(Path(rect), with: .linearGradient(
          Gradient(colors: [ice.opacity(0.20 * a), ice.opacity(0)]), startPoint: start, endPoint: end))
      }
      // Ferns: each segment appears once the frost front passes its depth.
      let reach = 0.08 + 0.92 * a
      let sx = sz.width, sy = sz.height
      var strong = Path(), fine = Path()
      for seg in FrostFerns.segments where seg.depth0 < reach {
        let k = min(1, (reach - seg.depth0) / max(0.0001, seg.depth1 - seg.depth0))
        let p0 = CGPoint(x: seg.x0 * sx, y: seg.y0 * sy)
        let p1 = CGPoint(x: (seg.x0 + (seg.x1 - seg.x0) * k) * sx, y: (seg.y0 + (seg.y1 - seg.y0) * k) * sy)
        if seg.level == 0 { strong.move(to: p0); strong.addLine(to: p1) } else { fine.move(to: p0); fine.addLine(to: p1) }
      }
      ctx.stroke(fine, with: .color(ice.opacity(0.30 * a)), lineWidth: 1)
      ctx.stroke(strong, with: .color(ice.opacity(0.45 * a)), lineWidth: 1.6)
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
    .ignoresSafeArea()
  }
}

/// Precomputed frost dendrites in unit coordinates. Built once, deterministic.
enum FrostFerns {
  struct Segment {
    let x0, y0, x1, y1: Double
    /// How far into the screen (0 = edge, 1 = full reach) the segment starts/ends.
    let depth0, depth1: Double
    let level: Int
  }

  static let segments: [Segment] = build()

  private static func build() -> [Segment] {
    var rng = SplitMix(seed: 0xF205_7ED)
    var out: [Segment] = []
    let aspect = 16.0 / 9.0
    let maxReach = 0.30 // fraction of the short side the frost reaches at full freeze
    func depth(_ x: Double, _ y: Double) -> Double {
      let edge = min(min(x, 1 - x) * aspect, min(y, 1 - y))
      return min(1, edge / maxReach)
    }
    func grow(_ x: Double, _ y: Double, _ angle: Double, _ length: Double, _ level: Int) {
      guard length > 0.004, level < 3 else { return }
      let steps = 4
      var cx = x, cy = y, ang = angle
      for s in 0..<steps {
        let l = length / Double(steps)
        let nx = cx + cos(ang) * l / aspect
        let ny = cy + sin(ang) * l
        out.append(Segment(x0: cx, y0: cy, x1: nx, y1: ny, depth0: depth(cx, cy), depth1: max(depth(cx, cy) + 0.001, depth(nx, ny)), level: level))
        // Side branches at roughly 60 degrees, like an ice crystal.
        if level < 2 && s < steps - 1 {
          let side = length * (0.38 - 0.08 * Double(s)) * (0.7 + 0.6 * rng.next())
          grow(nx, ny, ang + .pi / 3, side, level + 1)
          grow(nx, ny, ang - .pi / 3, side, level + 1)
        }
        cx = nx; cy = ny
        ang += (rng.next() - 0.5) * 0.35
      }
    }
    let roots = 26
    for i in 0..<roots {
      let u = (Double(i) + rng.next() * 0.8) / Double(roots)
      let len = 0.10 + rng.next() * 0.12
      let jitter = (rng.next() - 0.5) * 0.7
      // Distribute around the four edges, pointing inward.
      switch i % 4 {
      case 0: grow(u, 0, .pi / 2 + jitter, len, 0)
      case 1: grow(u, 1, -.pi / 2 + jitter, len, 0)
      case 2: grow(0, u, 0 + jitter, len, 0)
      default: grow(1, u, .pi + jitter, len, 0)
      }
    }
    return out
  }

  private struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> Double {
      state &+= 0x9E37_79B9_7F4A_7C15
      var z = state
      z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
      z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
      z ^= z >> 31
      return Double(z >> 11) / Double(1 << 53)
    }
  }
}

/// Ice glints on a held note: small four-point stars that twinkle along the
/// part of the word already sung, so a long note looks like it is icing over.
struct IceGlints: View {
  let t: Double
  let progress: Double
  let width: CGFloat
  let height: CGFloat

  var body: some View {
    Canvas { ctx, sz in
      let lit = max(0, min(1, progress))
      for i in 0..<7 {
        let fi = Double(i)
        let u = fmod(fi * 0.618033988749895 + 0.13, 1.0)
        guard u <= lit else { continue }
        let tw = max(0, sin(t * (3.1 + fi * 0.7) + fi * 2.1))
        guard tw > 0.05 else { continue }
        let x = sz.width * u
        let y = sz.height * (0.18 + 0.64 * fmod(fi * 0.381966, 1.0))
        let r = CGFloat(5 + 7 * tw)
        var star = Path()
        star.move(to: CGPoint(x: x, y: y - r)); star.addLine(to: CGPoint(x: x + r * 0.18, y: y - r * 0.18))
        star.addLine(to: CGPoint(x: x + r, y: y)); star.addLine(to: CGPoint(x: x + r * 0.18, y: y + r * 0.18))
        star.addLine(to: CGPoint(x: x, y: y + r)); star.addLine(to: CGPoint(x: x - r * 0.18, y: y + r * 0.18))
        star.addLine(to: CGPoint(x: x - r, y: y)); star.addLine(to: CGPoint(x: x - r * 0.18, y: y - r * 0.18))
        star.closeSubpath()
        ctx.fill(star, with: .color(Color.white.opacity(0.85 * tw)))
      }
    }
    .frame(width: width, height: height)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}
