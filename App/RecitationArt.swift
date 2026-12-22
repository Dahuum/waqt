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
    let level: Float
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
                    .opacity(0.65 + Double(level) * 0.35)
                    .offset(y: height * (drift ? -0.07 : 0.05))
                    .animation(reduce ? nil : .easeOut(duration: 0.35), value: level)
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

    private func rows(_ views: Subviews, width: CGFloat) -> [[(Int, CGSize)]] {
        var result = [[(Int, CGSize)]]()
        var used: CGFloat = 0
        for i in views.indices {
            let size = views[i].sizeThatFits(ProposedViewSize(width: width, height: nil))
            if result.isEmpty || used + size.width > width {
                result.append([])
                used = 0
            }
            result[result.count - 1].append((i, size))
            used += size.width + gap
        }
        return result
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 340
        let height = rows(subviews, width: width).reduce(CGFloat.zero) { sum, line in
            sum + (line.map { $0.1.height }.max() ?? 0) + 6
        }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in rows(subviews, width: bounds.width) {
            let width = line.reduce(-gap) { $0 + $1.1.width + gap }
            let height = line.map { $0.1.height }.max() ?? 0
            var x = bounds.midX + width / 2
            for (i, size) in line {
                x -= size.width
                subviews[i].place(at: CGPoint(x: x, y: y + (height - size.height) / 2),
                                  anchor: .topLeading, proposal: ProposedViewSize(size))
                x -= gap
            }
            y += height + 6
        }
    }
}

struct RevealingWord: View {
    let text: String
    let visible: Bool
    let uncertain: Bool
    let upcoming: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("reader.fontSize") private var size = 32
    @State private var illuminated = false
    @State private var emerged = false

    var body: some View {
        Text(verbatim: text)
            .font(.custom("ScheherazadeNew-Regular", size: CGFloat(size) + 5, relativeTo: .body))
            .foregroundColor(uncertain || illuminated ? NightPalette.gold : NightPalette.pearl)
            .fixedSize(horizontal: false, vertical: true)
            .shadow(color: NightPalette.gold.opacity(illuminated ? 0.85 : 0), radius: 12)
            .blur(radius: emerged || reduce ? 0 : 9)
            .opacity((reduce ? visible : emerged) ? 1 : 0)
            .scaleEffect(emerged || reduce ? 1 : 0.88, anchor: .trailing)
            .offset(y: emerged || reduce ? 0 : 11)
            .animation(reduce ? nil : .spring(response: 0.48, dampingFraction: 0.83), value: emerged)
            .overlay {
                if upcoming {
                    Capsule().fill(NightPalette.mint.opacity(0.85)).frame(width: 17, height: 3)
                        .shadow(color: NightPalette.mint, radius: 7)
                }
            }
            .accessibilityHidden(!visible)
            .task(id: visible) {
                guard visible, !reduce else { emerged = visible; illuminated = false; return }
                await Task.yield()
                guard !Task.isCancelled else { return }
                emerged = true
                illuminated = true
                do { try await Task.sleep(nanoseconds: 260_000_000) } catch { return }
                withAnimation(.easeOut(duration: 0.5)) { illuminated = false }
            }
    }
}
