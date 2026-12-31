import SwiftUI

struct PebbleView: View {
    var body: some View {
        ArtImage("PebbleSmile")
            .shadow(color: .black.opacity(0.24), radius: 1.6, x: 1, y: 2)
            .accessibilityHidden(true)
    }
}

private struct TrayBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        ArtFill("TrayScene")
            .brightness(scheme == .dark ? -0.17 : 0)
            .mask(fade(0.05, 0.93, from: .top, to: .bottom))
            .mask(fade(0.06, 0.94, from: .leading, to: .trailing))
    }

    private func fade(_ start: CGFloat, _ end: CGFloat, from: UnitPoint, to: UnitPoint) -> LinearGradient {
        LinearGradient(stops: [
            .init(color: .clear, location: 0), .init(color: .black, location: start),
            .init(color: .black, location: end), .init(color: .clear, location: 1)
        ], startPoint: from, endPoint: to)
    }
}

struct BoulderView: View {
    let progress: Double
    let sleeping: Bool
    let impactPhase: CGFloat
    let stepCount: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(progress: Double, sleeping: Bool = false, impactPhase: CGFloat = 1, stepCount: Int = 1) {
        self.progress = progress
        self.sleeping = sleeping
        self.impactPhase = impactPhase
        self.stepCount = max(1, stepCount)
    }

    var body: some View {
        ZStack {
            TrayBackdrop()
            figures
        }
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .accessibilityHidden(true).allowsHitTesting(false)
    }

    @ViewBuilder private var figures: some View {
        #if WIDGET_EXTENSION
        pose()
        #else
        if reduceMotion {
            pose()
        } else if sleeping && !ProcessInfo.processInfo.arguments.contains("-demo") {
            TimelineView(.animation(minimumInterval: 1.0 / 15)) { time in
                pose(breath: CGFloat(sin(time.date.timeIntervalSinceReferenceDate * 2.2)))
            }
        } else {
            pose(phase: impactPhase)
        }
        #endif
    }

    private func pose(phase: CGFloat = 1, breath: CGFloat = 0) -> some View {
        let t = min(1, max(0, (phase - 0.14) / 0.68))
        let remaining = (1 - t) * (1 - t) * (1 + 2 * t)
        let sizeProgress = CGFloat(progress) - remaining / CGFloat(stepCount)
        return StonePair(progress: min(1, max(0, sizeProgress)), sleeping: sleeping,
                         phase: phase, breath: breath)
    }
}

struct StonePairPose: Equatable {
    let shake: CGFloat
    let groundY: CGFloat
    let pebbleBaseY: CGFloat
    let compression: CGFloat
    let shadowScale: CGFloat
    let shadowOpacity: Double
    let contactOpacity: Double

    init(phase: CGFloat, tray: CGSize) {
        let t = min(1, max(0, phase))
        let takeoff: CGFloat = 0.12
        let landing: CGFloat = takeoff + 1 / 1.45
        let air = (t - takeoff) / (landing - takeoff)
        let lift: CGFloat = air > 0 && air < 1 ? sin(air * .pi) : 0
        let settle = max(0, (t - landing) / (1 - landing))
        compression = 4 * settle * (1 - settle)
        shake = sin(t * 7 * .pi) * pow(1 - t, 2)
        groundY = tray.height * 0.56
        pebbleBaseY = groundY - lift * tray.width * 0.037
        shadowScale = 1 - 0.34 * lift + 0.22 * compression
        shadowOpacity = 0.30 - 0.18 * Double(lift)
        contactOpacity = 0.30 * Double(max(0, 1 - 4 * lift))
    }
}

private struct StonePair: View {
    let progress: CGFloat
    let sleeping: Bool
    let phase: CGFloat
    let breath: CGFloat

    private var expression: String {
        if sleeping { return "StoneSleep" }
        #if !WIDGET_EXTENSION
        if phase < 0.22 { return "StoneHit" }
        #endif
        if progress >= 0.8 { return "StoneHappy" }
        return progress < 0.45 ? "StoneWorried" : "StoneCalm"
    }

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let width = w * (0.30 - 0.12 * progress)
            let tiny = w * 0.098
            let pose = StonePairPose(phase: phase, tray: proxy.size)
            let shake = pose.shake
            ZStack(alignment: .topLeading) {
                stone(expression, width: width, pressure: 1 + breath * 0.023 - abs(shake) * 0.12)
                    .background(alignment: .bottom) {
                        groundShadow(width: width)
                            .offset(x: width * 0.05, y: width * 0.035)
                    }
                    .rotationEffect(.degrees(Double(shake) * 6), anchor: .bottom)
                    .position(x: w * (0.495 + shake * 0.015), y: h * 0.46 - width / 2)
                groundShadow(width: tiny, spread: pose.shadowScale, opacity: pose.shadowOpacity)
                    .position(x: w * 0.65 + tiny * 0.05, y: pose.groundY)
                stone("PebbleSmile", width: tiny, pressure: 1 - pose.compression * 0.10,
                      contactOpacity: pose.contactOpacity)
                    .rotationEffect(.degrees(Double(shake) * -10))
                    .position(x: w * 0.65, y: pose.pebbleBaseY - tiny / 2)
                #if !WIDGET_EXTENSION
                if phase < 1 { SandImpact(width: w, height: h, phase: phase) }
                #endif
            }
            .frame(width: w, height: h, alignment: .topLeading)
        }
    }

    private func groundShadow(width: CGFloat, spread: CGFloat = 1, opacity: Double = 0.30) -> some View {
        Ellipse().fill(.black.opacity(opacity))
            .frame(width: width * 0.86 * spread, height: width * 0.16)
            .blur(radius: width * 0.042)
    }

    private func stone(_ name: String, width: CGFloat, pressure: CGFloat, contactOpacity: Double = 0.30) -> some View {
        ArtImage(name).frame(width: width, height: width, alignment: .bottom)
            .scaleEffect(x: 1, y: pressure, anchor: .bottom)
            .shadow(color: .black.opacity(contactOpacity), radius: width * 0.08, x: width * 0.13, y: width * 0.06)
    }
}

#if !WIDGET_EXTENSION
private struct SandImpact: View {
    let width: CGFloat
    let height: CGFloat
    let phase: CGFloat

    var body: some View {
        let air = max(0, (phase - 0.1) / 0.9)
        let dust = max(0, (phase - 0.32) / 0.68)
        ZStack(alignment: .topLeading) {
            ForEach(0..<8, id: \.self) { i in
                fragment(i, time: air)
            }
            ForEach(0..<2, id: \.self) { i in
                let direction: CGFloat = i == 0 ? -1 : 1
                ArtImage("SandPuff")
                    .frame(width: width * (0.12 + dust * 0.24))
                    .scaleEffect(x: direction, y: 1)
                    .opacity(0.8 * sin(Double(dust) * .pi))
                    .position(x: width * (0.49 + direction * (0.075 + dust * 0.12)),
                              y: height * (0.47 - dust * 0.08))
            }
        }
        .frame(width: width, height: height, alignment: .topLeading)
    }

    private func fragment(_ i: Int, time: CGFloat) -> some View {
        let side: CGFloat = i.isMultiple(of: 2) ? 1 : -1
        let speed = CGFloat(i / 2) * 0.043 + 0.12
        let lift = 0.10 + CGFloat((i * 3) % 5) * 0.026
        let x = width * (0.495 + side * (0.075 + time * speed))
        let y = height * (0.30 + 0.31 * time * time - lift * 4 * time * (1 - time))
        return ArtImage("Shard\(i % 4 + 1)")
            .frame(width: width * (0.027 + CGFloat(i % 3) * 0.009))
            .rotationEffect(.degrees(Double(time * side * (280 + CGFloat(i) * 17))))
            .opacity(Double(min(1, time * 12, (1 - time) * 4)))
            .position(x: x, y: y)
    }
}
#endif

struct CairnView: View {
    let count: Int
    let animate: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start: Date?

    init(count: Int, animate: Bool = true) {
        self.count = count
        self.animate = animate
    }

    var body: some View {
        let n = max(1, min(count, 60))
        let slots = layout(n)
        ZStack {
            TrayBackdrop()
            #if WIDGET_EXTENSION
            pile(slots, elapsed: 10)
            #else
            if let start, animate && !reduceMotion {
                TimelineView(.animation(minimumInterval: 1.0 / 60)) { frame in
                    pile(slots, elapsed: max(0, CGFloat(frame.date.timeIntervalSince(start))))
                }
            } else {
                pile(slots, elapsed: 10)
            }
            #endif
        }
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .accessibilityHidden(true).allowsHitTesting(false)
        #if !WIDGET_EXTENSION
        .task(id: animate && !reduceMotion ? n : 0) {
            guard animate && !reduceMotion else { start = nil; return }
            start = Date()
            try? await Task.sleep(for: .milliseconds(120 * n + 940))
            if !Task.isCancelled { start = nil }
        }
        #endif
    }

    private struct Slot {
        let x: CGFloat
        let base: CGFloat
        let width: CGFloat
        let height: CGFloat
    }

    private func pile(_ slots: [Slot], elapsed: CGFloat) -> some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let sun = (elapsed - CGFloat(slots.count) * 0.12 - 0.22) / 0.64
            ZStack(alignment: .topLeading) {
                ForEach(slots.indices, id: \.self) { i in
                    let slot = slots[i]
                    let t = min(1, max(0, (elapsed - CGFloat(i) * 0.12) / 0.32))
                    let drop = pow(max(0, 1 - t / 0.66), 2) * 0.58
                    let hop = t > 0.66 ? sin((t - 0.66) / 0.34 * .pi) * 0.027 : 0
                    let name = i == slots.count - 1 ? "PebbleSmile" : "Rock\(i % 8 + 1)"
                    ArtImage(name)
                        .frame(width: w * slot.width, height: h * slot.height, alignment: .bottom)
                        .shadow(color: .black.opacity(0.32), radius: w * 0.006, x: w * 0.004, y: h * 0.009)
                        .opacity(Double(min(1, t * 4)))
                        .position(x: w * slot.x, y: h * (slot.base - slot.height / 2 - drop - hop))
                }
            }
            .frame(width: w, height: h, alignment: .topLeading)
            .overlay {
                if sun > 0 && sun < 1 {
                    LinearGradient(colors: [.clear, .white.opacity(0.52), .clear],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(width: w * 0.19).rotationEffect(.degrees(20))
                        .offset(x: (sun - 0.5) * w)
                }
            }
            .clipped()
        }
    }

    private func layout(_ n: Int) -> [Slot] {
        if n == 1 { return [Slot(x: 0.5, base: 0.64, width: 0.23, height: 0.36)] }
        var rows = [1]
        if n <= 5 {
            rows = [Int](repeating: 1, count: n)
        } else {
            while rows.reduce(0, +) + rows.count + 1 <= n {
                rows.insert(rows.count + 1, at: 0)
            }
            for i in 0..<(n - rows.reduce(0, +)) { rows[i % (rows.count - 1)] += 1 }
        }
        let cap: CGFloat = n <= 5 ? 0.22 : 0.15
        let baseWidth = 0.62 / CGFloat(rows[0])
        let step = min(0.21, (0.68 - cap) / CGFloat(rows.count - 1), baseWidth * 0.66)
        var result: [Slot] = []
        for (row, length) in rows.enumerated() {
            let top = row == rows.count - 1
            let base = 0.72 - CGFloat(row) * step
            let width = top ? cap * 0.64 : min(baseWidth, step * 1.6)
            for column in 0..<length {
                let x = 0.5 + (CGFloat(column) - CGFloat(length - 1) / 2) * width
                result.append(Slot(x: x, base: base, width: width,
                                   height: top ? cap : step * 1.21))
            }
        }
        return result
    }
}
