import Foundation
import CoreGraphics

private func motionPhase(at date: Date, from start: Date, duration: TimeInterval) -> CGFloat {
    if date >= start.addingTimeInterval(duration) { return 1 }
    return CGFloat(min(1, max(0, date.timeIntervalSince(start) / duration)))
}

struct KnockFlight {
    static let duration: TimeInterval = 0.45
    let source: Journey
    let start: Date
    var isFinal: Bool { source.steps.count == 1 }
    var done: Int { source.done.count + 1 }
    var presentationDuration: TimeInterval { Self.duration + (isFinal ? 0.08 : 0) }

    func phase(at date: Date) -> CGFloat {
        motionPhase(at: date, from: start, duration: Self.duration)
    }

    func canFinish(at date: Date) -> Bool {
        date >= start.addingTimeInterval(presentationDuration)
    }
}

struct ProgressSlots {
    let done: Int
    let total: Int
    let inFlight: Bool

    var indices: Range<Int> {
        let first = max(0, min(done - 4, total - 9))
        return first..<min(total, first + 9)
    }

    func isTarget(_ index: Int) -> Bool { done > 0 && index == done - 1 }

    func showsStone(_ index: Int) -> Bool {
        index < done && !(inFlight && isTarget(index))
    }
}

struct PebblePose {
    static let slotSize: CGFloat = 18
    let center: CGPoint
    let size: CGFloat
    let degrees: Double

    init(from start: CGPoint, to end: CGPoint, phase: CGFloat) {
        let t = min(1, max(0, phase))
        let travel = min(1, t / 0.85)
        let rebound = max(0, (t - 0.85) / 0.15)
        let arc = sin(CGFloat.pi * travel)
        let x = start.x + (end.x - start.x) * travel + 66 * arc
        let y = start.y + (end.y - start.y) * travel * travel
        center = t == 1 ? end : CGPoint(x: x, y: y - 96 * arc - 12 * sin(.pi * rebound))
        size = 44 + (Self.slotSize - 44) * travel + 5 * sin(4 * .pi * travel)
        degrees = 360 * Double(travel)
    }
}

struct HomeTurn {
    enum Kind { case page, card }
    let kind: Kind
    let source: Journey
    let backward: Bool
    let start: Date
    var duration: TimeInterval { kind == .page ? 0.32 : 0.30 }

    init?(from old: Journey, to new: Journey, previousPage: Bool, start: Date) {
        if old.id != new.id {
            kind = .page
            backward = previousPage
        } else if old.steps.first?.id != new.steps.first?.id {
            kind = .card
            backward = new.done.count < old.done.count
        } else {
            return nil
        }
        source = old
        self.start = start
    }

    func phase(at date: Date) -> CGFloat {
        motionPhase(at: date, from: start, duration: duration)
    }

    static func eased(_ phase: CGFloat) -> CGFloat {
        let t = min(1, max(0, phase))
        return t * t * (3 - 2 * t)
    }

    func pose(incoming: Bool, phase: CGFloat) -> HomePose {
        let progress = Self.eased(phase)
        if kind == .page {
            let direction: CGFloat = backward ? -1 : 1
            return HomePose(x: direction * ((incoming ? 1 : 0) - progress))
        }

        let front = incoming != backward
        let depth = incoming ? 1 - progress : progress
        let lift = 4 * depth * (1 - depth)
        let side: CGFloat = front ? 1 : -1
        let rise: CGFloat = front ? 20 : 5
        return HomePose(x: side * (0.08 * depth + 0.09 * lift),
                        y: 12 * depth - rise * lift,
                        scale: 1 - 0.10 * depth, degrees: Double(side * (3 * depth + 2 * lift)),
                        opacity: Double(min(1, (1 - depth) * 2)), zIndex: front ? 1 : 0)
    }
}

struct HomePose: Equatable {
    var x: CGFloat = 0
    var y: CGFloat = 0
    var scale: CGFloat = 1
    var degrees: Double = 0
    var opacity: Double = 1
    var zIndex: Double = 0
}
