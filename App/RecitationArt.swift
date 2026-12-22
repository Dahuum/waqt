import SwiftUI

enum NightPalette {
    static let ink = Color(red: 0.015, green: 0.063, blue: 0.088)
    static let lagoon = Color(red: 0.025, green: 0.25, blue: 0.26)
    static let gold = Color(red: 1, green: 0.83, blue: 0.52)
    static let pearl = Color(red: 0.99, green: 0.97, blue: 0.88)
    static let mint = Color(red: 0.53, green: 0.96, blue: 0.84)
}

/// Interlocking eight-point stars drawn in the same coordinate system at any size.
private struct Rosette: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let radius = min(rect.width, rect.height) / 2
        for i in 0..<4 {
            for point in 0..<16 {
                let angle = Double(point) * .pi / 8 + Double(i) * .pi / 16
                let r = radius * (point.isMultiple(of: 2) ? 1 : 0.68)
                let p = CGPoint(x: rect.midX + r * CGFloat(cos(angle)),
                                y: rect.midY + r * CGFloat(sin(angle)))
                if point == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
            path.closeSubpath()
        }
        return path
    }
}

struct RecitationSky: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var drift = false

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height
            ZStack {
                NightPalette.ink
                RadialGradient(colors: [NightPalette.lagoon, NightPalette.ink.opacity(0)],
                               center: .center, startRadius: 0, endRadius: width * 0.92)
                    .opacity(0.76)
                    .offset(y: height * (drift ? -0.07 : 0.05))
                Rosette().stroke(NightPalette.mint.opacity(0.1), lineWidth: 0.7)
                    .frame(width: width * 1.45, height: width * 1.45)
                    .rotationEffect(.degrees(drift ? 16 : 0))
                    .position(x: width / 2, y: 0)
                Canvas { context, size in
                    for i in 0..<48 {
                        let x = CGFloat(i * 73 % 101) / 101 * size.width
                        let y = CGFloat(i * i * 17 % 103) / 103 * size.height
                        let d: CGFloat = i.isMultiple(of: 5) ? 2 : 1
                        context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: d, height: d)),
                                     with: .color(NightPalette.gold.opacity(0.32)))
                    }
                }
                .offset(y: drift ? -14 : 0)
            }
            .onAppear {
                if !reduce {
                    withAnimation(.easeInOut(duration: 13).repeatForever(autoreverses: true)) { drift = true }
                }
            }
        }
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct AyahSeal: View {
    let number: Int
    var body: some View {
        HStack(spacing: 14) {
            Rectangle().fill(LinearGradient(colors: [.clear, NightPalette.gold.opacity(0.6)],
                                              startPoint: .leading, endPoint: .trailing))
                .frame(width: 64, height: 1)
            ZStack {
                Rosette().stroke(NightPalette.gold.opacity(0.68), lineWidth: 0.8)
                Text(String(number)).font(.system(.headline, design: .serif))
            }.frame(width: 62, height: 62)
            Rectangle().fill(LinearGradient(colors: [NightPalette.gold.opacity(0.6), .clear],
                                              startPoint: .leading, endPoint: .trailing))
                .frame(width: 64, height: 1)
        }
        .foregroundStyle(NightPalette.gold)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Ayah \(number)")
    }
}

// Lay out the entire ayah once, including hidden words. Nothing already
// revealed shifts when the next word arrives. Rows run right to left.
struct AyahLines: Layout {
    private let gap: CGFloat = 9

    struct Cache {
        var width: CGFloat = -1
        var height: CGFloat = 0
        var frames: [CGRect] = []
    }

    func makeCache(subviews: Subviews) -> Cache { Cache() }

    // Share measurement and placement. SwiftUI invalidates this cache when
    // the text, font size or subviews change.
    private func measure(_ views: Subviews, width: CGFloat, cache: inout Cache) {
        guard width != cache.width || views.count != cache.frames.count else { return }
        cache = Cache(width: width)
        var begin = 0
        var used: CGFloat = 0
        var height: CGFloat = 0
        func finishLine(_ layout: inout Cache) {
            guard begin < layout.frames.count else { return }
            var x = (width + used) / 2
            for index in begin..<layout.frames.count {
                let size = layout.frames[index].size
                x -= size.width
                layout.frames[index].origin = CGPoint(x: x, y: layout.height + (height - size.height) / 2)
                x -= gap
            }
            layout.height += height + 5
            begin = layout.frames.count
            used = 0
            height = 0
        }
        for view in views {
            let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if used + gap + size.width > width { finishLine(&cache) }
            if used > 0 { used += gap }
            used += size.width
            height = max(height, size.height)
            cache.frames.append(CGRect(origin: .zero, size: size))
        }
        finishLine(&cache)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        let width = proposal.width ?? 340
        measure(subviews, width: width, cache: &cache)
        return CGSize(width: width, height: cache.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        measure(subviews, width: bounds.width, cache: &cache)
        for i in subviews.indices {
            let frame = cache.frames[i].offsetBy(dx: bounds.minX, dy: bounds.minY)
            subviews[i].place(at: frame.origin, anchor: .topLeading, proposal: ProposedViewSize(frame.size))
        }
    }
}

struct RevealingWord: View, Equatable {
    let text: String
    let visible: Bool
    let uncertain: Bool
    let leadingWord: Bool
    let fontSize: CGFloat
    let reduce: Bool

    var body: some View {
        let accent = leadingWord && !uncertain && !reduce
        Text(verbatim: text)
            .font(.custom("ScheherazadeNew-Regular", size: fontSize, relativeTo: .body))
            .foregroundColor(uncertain ? NightPalette.gold : (accent ? NightPalette.mint : NightPalette.pearl))
            .fixedSize(horizontal: false, vertical: true)
            .shadow(color: accent ? NightPalette.mint.opacity(0.28) : .clear, radius: accent ? 6 : 0)
            .animation(reduce ? nil : .easeOut(duration: 0.25), value: accent)
            .opacity(visible ? 1 : 0)
            .offset(x: visible || reduce ? 0 : 5, y: visible || reduce ? 0 : 3)
            .animation(reduce || !visible ? nil : .easeOut(duration: 0.20), value: visible)
            .accessibilityHidden(!visible)
    }
}

struct ListeningMeter: View {
    @ObservedObject var meter: LiveMeter
    let saving: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let sample = meter.sample
        HStack(spacing: 12) {
            HStack(spacing: 3) {
                ForEach(0..<13, id: \.self) { bar in
                    Capsule().fill(NightPalette.mint)
                        .frame(width: 3, height: 28)
                        .scaleEffect(x: 1, y: amplitude(bar, level: sample.level))
                }
            }
            .accessibilityHidden(true)
            .animation(reduce ? nil : .easeOut(duration: 0.12), value: sample.level)
            Text(saving ? "Recording" : "Listening")
            Text(String(format: "%d:%02d", Int(sample.seconds) / 60, Int(sample.seconds) % 60))
                .monospacedDigit().foregroundStyle(NightPalette.mint)
        }
        .font(.subheadline.weight(.medium))
    }

    private func amplitude(_ index: Int, level: Float) -> CGFloat {
        if reduce { return 0.25 }
        let envelope = 1 - CGFloat(abs(index - 6)) / 8
        return 0.13 + CGFloat(level) * envelope * (index.isMultiple(of: 2) ? 0.85 : 0.55)
    }
}

struct LiveStartStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduce

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .background {
                Capsule().fill(LinearGradient(
                    colors: [Color(red: 0.025, green: 0.39, blue: 0.39), NightPalette.lagoon],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 1))
            }
            .opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed && !reduce ? 0.98 : 1)
            .animation(reduce ? nil : .easeOut(duration: 0.14), value: configuration.isPressed)
    }
}
