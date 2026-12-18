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
