import SwiftUI
import UIKit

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
  var lightsOpacity: Double = 1
  /// Push the garland below a header; its cut top edge is feathered away.
  var lightsTop: CGFloat = 0

  var body: some View {
    ZStack {
      if aurora > 0 { WinterAurora(t: reduceMotion ? 0 : t, strength: aurora, warmth: warmth) }
      if !reduceMotion && snow > 0 { WinterSnow(t: t, density: snow) }
      WinterLights(t: reduceMotion ? 0 : t, warmth: warmth, opacity: lightsOpacity, top: lightsTop)
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}

/// Snow with depth: a far layer of fine grains, a middle layer of flakes, and
/// a few large out-of-focus flakes drifting close to the lens. Weighted to the
/// edges so the reading plane in the middle stays clear.
struct WinterSnow: View {
  let t: Double
  var density: Double = 1

  private struct Layer { let count: Int; let r0: Double; let r1: Double; let speed: Double; let alpha: Double; let soft: Bool; let seed: Double }
  private static let layers: [Layer] = [
    Layer(count: 46, r0: 0.9, r1: 1.7, speed: 0.012, alpha: 0.30, soft: false, seed: 0.11),
    Layer(count: 26, r0: 1.8, r1: 3.0, speed: 0.020, alpha: 0.42, soft: false, seed: 0.37),
    Layer(count: 7, r0: 9, r1: 16, speed: 0.034, alpha: 0.16, soft: true, seed: 0.73),
  ]

  var body: some View {
    Canvas { ctx, sz in
      let d = min(1.6, max(0, density))
      for layer in Self.layers {
        let count = Int(Double(layer.count) * d)
        for i in 0..<count {
          let fi = Double(i) + layer.seed * 97
          let baseX = fmod(fi * 0.618033988749895, 1.0)
          let phase = fmod(fi * 0.381966011250105, 1.0)
          let speed = layer.speed * (0.75 + 0.5 * fmod(fi * 0.127, 1.0))
          let sway = (0.004 + 0.010 * fmod(fi * 0.293, 1.0)) * (layer.soft ? 2 : 1)
          let swayFreq = 0.12 + 0.22 * fmod(fi * 0.157, 1.0)
          let radius = layer.r0 + (layer.r1 - layer.r0) * fmod(fi * 0.235, 1.0)
          let yPct = fmod(phase + t * speed, 1.0)
          let xPct = baseX + sway * sin(t * swayFreq + phase * .pi * 2)
          let edgeness = min(1, abs(xPct - 0.5) * 2.4)
          let fade = min(1.0, yPct * 8) * min(1.0, (1.0 - yPct) * 5)
          let weight = layer.soft ? 0.5 + 0.5 * edgeness : 0.15 + 0.85 * edgeness * edgeness
          let alpha = layer.alpha * fade * weight
          guard alpha > 0.01 else { continue }
          let c = CGPoint(x: sz.width * max(0, min(1, xPct)), y: sz.height * yPct)
          let r = CGFloat(radius)
          let rect = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
          if layer.soft {
            ctx.fill(Path(ellipseIn: rect), with: .radialGradient(
              Gradient(colors: [Tokens.text1.opacity(alpha), Tokens.text1.opacity(alpha * 0.45), .clear]),
              center: c, startRadius: 0, endRadius: r))
          } else {
            ctx.fill(Path(ellipseIn: rect.insetBy(dx: -r, dy: -r)), with: .radialGradient(
              Gradient(colors: [Tokens.text1.opacity(alpha * 0.35), .clear]),
              center: c, startRadius: 0, endRadius: r * 2))
            ctx.fill(Path(ellipseIn: rect), with: .color(Tokens.text1.opacity(alpha)))
          }
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}

/// The poster's own corner: screenprinted C9 bulbs on a twisted wire with a
/// frosted pine bough, cut from the invitation. It sways a touch and the bulbs
/// breathe; in a chorus they glow brighter.
struct WinterLights: View {
  let t: Double
  var warmth: Double = 0
  var width: CGFloat = 400
  var opacity: Double = 1
  var top: CGFloat = 0

  static let art: UIImage? = UIImage(named: "PosterLights")
  /// Bulb centres in the art, as fractions of its size.
  private static let bulbs: [CGPoint] = [CGPoint(x: 0.10, y: 0.12), CGPoint(x: 0.34, y: 0.37), CGPoint(x: 0.80, y: 0.69)]

  var body: some View {
    let w = min(1, max(0, warmth))
    if let art = Self.art {
      let height = width * art.size.height / art.size.width
      ZStack(alignment: .topLeading) {
        Image(uiImage: art).resizable().interpolation(.high)
          .frame(width: width, height: height)
        Canvas { ctx, sz in
          for (i, b) in Self.bulbs.enumerated() {
            let breathe = 0.65 + 0.35 * sin(t * (0.9 + 0.23 * Double(i)) + Double(i) * 2.1)
            let r = sz.width * (0.16 + 0.05 * w)
            let c = CGPoint(x: b.x * sz.width, y: b.y * sz.height + r * 0.15)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
              with: .radialGradient(Gradient(colors: [Color(hex: 0xFFB45A).opacity((0.22 + 0.28 * w) * breathe), .clear]),
                center: c, startRadius: 0, endRadius: r))
          }
        }
        .frame(width: width, height: height)
        .blendMode(.screen)
      }
      .mask {
        LinearGradient(stops: [.init(color: .clear, location: 0),
                               .init(color: .black, location: top > 0 ? 0.16 : 0)],
                       startPoint: .top, endPoint: .bottom)
      }
      .padding(.top, top)
      .rotationEffect(.degrees(0.8 * sin(t * 0.35)), anchor: .topTrailing)
      .opacity(opacity)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
      .allowsHitTesting(false)
      .accessibilityHidden(true)
    }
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
        ctx.fill(path, with: .color(tone.opacity((0.08 + 0.05 * w) * s * breathe)))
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

/// Window frost, like the frozen pane on the Art Deco invitation: a rendered
/// crystal texture that grows in from the edges (it starts scaled past the
/// screen and settles to the frame) while it fades up. `amount` 0 is clear
/// glass, 1 is frozen; the middle always stays clear enough to read.
/// Animatable, so a plain `.animation` freezes and thaws it.
struct FrostOverlay: View, Animatable {
  var amount: Double
  var animatableData: Double {
    get { amount }
    set { amount = newValue }
  }

  static let art: UIImage? = UIImage(named: "WindowFrost")

  var body: some View {
    let a = min(1, max(0, amount))
    let eased = a * a * (3 - 2 * a)
    ZStack {
      if a > 0.003, let art = Self.art {
        Image(uiImage: art).resizable().interpolation(.high)
          .scaleEffect(1 + 0.28 * (1 - eased))
          .opacity(0.92 * eased)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .ignoresSafeArea()
    .allowsHitTesting(false)
    .accessibilityHidden(true)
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
