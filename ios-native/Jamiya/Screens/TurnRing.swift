import SwiftUI

/// The savings circle drawn as a circle: one coin per turn, gold once it has been collected.
struct TurnRing<Center: View>: View {
    let group: Jamiya
    var selected: Int?
    var onSelect: ((Int) -> Void)?
    @ViewBuilder let center: Center

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let n = max(group.rounds, 1)
            let coin = min(side * 0.15, .pi * side * 0.82 / CGFloat(n))
            let radius = side / 2 - coin / 2 - 3
            ZStack {
                Circle().stroke(.white.opacity(0.18), lineWidth: 2).frame(width: radius * 2, height: radius * 2)
                Circle()
                    .trim(from: 0, to: CGFloat(group.done) / CGFloat(n))
                    .stroke(Tone.gold, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: radius * 2, height: radius * 2)
                ForEach(0..<group.rounds, id: \.self) { i in
                    let angle = 2 * CGFloat.pi * CGFloat(i) / CGFloat(n) - .pi / 2
                    Coin(number: i + 1, state: state(i), chosen: selected == i, size: coin)
                        .contentShape(Circle())
                        .onTapGesture { onSelect?(i) }
                        .accessibilityElement()
                        .accessibilityLabel("الدور \(i + 1)")
                        .accessibilityAddTraits(selected == i ? [.isButton, .isSelected] : .isButton)
                        // Geometry is laid out left-to-right so the turns run clockwise.
                        .position(x: geo.size.width / 2 + radius * cos(angle), y: geo.size.height / 2 + radius * sin(angle))
                }
                center.frame(width: (radius - coin / 2) * 1.45).environment(\.layoutDirection, .rightToLeft)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .aspectRatio(1, contentMode: .fit)
    }

    private func state(_ i: Int) -> Coin.State {
        let done = group.role == .member ? group.myPayments[i] != nil : group.paidOut[i] != nil
        if done { return .done }
        if group.role == .member && i == group.myTurn - 1 { return .mine }
        return i == group.current ? .now : .ahead
    }
}

private struct Coin: View {
    enum State { case done, now, mine, ahead }
    let number: Int
    let state: State
    let chosen: Bool
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(fill)
            if state == .mine {
                Image(systemName: "star.fill").font(.system(size: size * 0.42)).foregroundStyle(Tone.deep)
            } else if size > 17 {
                Text("\(number)").font(.custom("IBMPlexSansArabic-Bold", fixedSize: size * 0.42)).foregroundStyle(ink)
            }
        }
        .frame(width: size, height: size)
        .overlay(Circle().strokeBorder(.white, lineWidth: chosen ? 3 : 0))
        .scaleEffect(chosen ? 1.22 : 1)
        .animation(.spring(response: 0.3), value: chosen)
    }

    private var fill: Color {
        switch state {
        case .done: return Tone.gold
        case .mine: return Color(hex: 0xFFD98A)
        case .now: return .white
        case .ahead: return Color(hex: 0x7B63E0)
        }
    }

    private var ink: Color {
        switch state {
        case .done: return Tone.goldInk
        case .now: return Tone.brand
        default: return .white
        }
    }
}
