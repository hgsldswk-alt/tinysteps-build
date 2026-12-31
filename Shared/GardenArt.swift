import SwiftUI

enum Scenery {
    static let kinds = [
        "moss", "sprout", "daisy", "clover", "bamboo", "mushroom",
        "basin", "pine", "lantern", "koi", "cat", "maple",
        "bridge", "lotus", "rabbit", "cherry", "finch", "bell",
        "frog", "gate", "heron", "hydrangea", "turtle", "pagoda"
    ]
}

struct GardenScene: View {
    let pebbles: Int
    let piles: Int
    let items: [Placement]
    let onMove: ((String, Double, Double) -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    private struct Motion {
        let id: String
        let offset: CGSize
    }

    @GestureState private var drag: Motion? = nil

    init(pebbles: Int, piles: Int, items: [Placement],
         onMove: ((String, Double, Double) -> Void)? = nil) {
        self.pebbles = pebbles
        self.piles = piles
        self.items = items
        self.onMove = onMove
    }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let unit = min(size.width, size.height)
            let scale = max(0.14, 0.215 - CGFloat(max(0, items.count - 8)) * 0.005)
            let side = unit * scale
            let occupied = items.map { position($0, .zero, size, side) }
            ZStack(alignment: .topLeading) {
                ArtFill("GardenBed")
                GardenRocks(pebbles: pebbles, piles: piles, occupied: occupied, side: side)
                    .allowsHitTesting(false)
                ForEach(items) { item in
                    let moving = item.id == drag?.id
                    let delta = moving ? (drag?.offset ?? .zero) : .zero
                    let p = position(item, delta, size, side)
                    piece(item, size: size, side: side)
                        .shadow(color: .black.opacity(0.27), radius: side * 0.045,
                                x: side * 0.035, y: side * 0.058)
                        .scaleEffect(moving && !reduceMotion ? 1.09 : 1)
                        .position(p)
                        .zIndex(moving ? 2 : 1)
                        .transition(reduceMotion ? AnyTransition.identity : .scale(scale: 0.3).combined(with: .opacity))
                }
            }
            .animation(reduceMotion || onMove == nil ? nil : .spring(duration: 0.42, bounce: 0.36),
                       value: items.map(\.id))
            .frame(width: size.width, height: size.height)
            .overlay { Color.black.opacity(scheme == .dark ? 0.17 : 0).allowsHitTesting(false) }
            .clipShape(RoundedRectangle(cornerRadius: min(20, unit * 0.055), style: .continuous))
        }
    }

    private func position(_ item: Placement, _ delta: CGSize, _ size: CGSize, _ side: CGFloat) -> CGPoint {
        func clamp(_ value: Double, _ length: CGFloat, _ shift: CGFloat) -> CGFloat {
            let inset = side / 2 + length * 0.035
            let start = max(inset, min(length - inset, CGFloat(value) * length))
            return max(inset, min(length - inset, start + shift))
        }
        return CGPoint(x: clamp(item.x, size.width, delta.width),
                       y: clamp(item.y, size.height, delta.height))
    }

    @ViewBuilder
    private func piece(_ item: Placement, size: CGSize, side: CGFloat) -> some View {
        let sprite = SceneryView(kind: item.id).frame(width: side, height: side)
        if let onMove {
            sprite.frame(minWidth: 44, minHeight: 44)
                .background(Color.clear).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .global)
                    .updating($drag) { value, state, _ in
                        state = Motion(id: item.id, offset: value.translation)
                    }
                    .onEnded { value in
                        guard size.width > 0 && size.height > 0 else { return }
                        let p = position(item, value.translation, size, side)
                        onMove(item.id,Double(p.x / size.width),Double(p.y / size.height))
                    })
        } else {
            sprite
        }
    }
}

struct SceneryView: View {
    let kind: String
    var body: some View {
        ArtImage("Ornament_" + kind).accessibilityHidden(true)
    }
}

private struct GardenRocks: View {
    let pebbles: Int
    let piles: Int
    let occupied: [CGPoint]
    let side: CGFloat

    var body: some View {
        let rocks = (1...8).map { ArtCache.image("Rock\($0)") }
        let smile = ArtCache.image("PebbleSmile")
        Canvas { canvas, size in
            var context = canvas
            let unit = min(size.width, size.height)
            guard unit > 0, piles + pebbles > 0 else { return }
            let sprites = rocks.map { context.resolve($0) }
            let pebble = context.resolve(smile)
            if piles + pebbles <= 100 {
                context.addFilter(.shadow(color: .black.opacity(0.29), radius: unit * 0.006,
                                          x: unit * 0.006, y: unit * 0.009))
            }

            func draw(_ index: Int, _ point: CGPoint, _ width: CGFloat) {
                let stone = sprites[index % sprites.count]
                let x = point.x
                let y = point.y
                if index < piles {
                    let middle = sprites[(index + 3) % sprites.count]
                    context.draw(stone, in: CGRect(x: x - width * 0.50, y: y - width * 0.01,
                                                   width: width, height: width * 0.45))
                    context.draw(middle, in: CGRect(x: x - width * 0.40, y: y - width * 0.27,
                                                    width: width * 0.76, height: width * 0.35))
                    context.draw(pebble, in: CGRect(x: x - width * 0.16, y: y - width * 0.53,
                                                   width: width * 0.38, height: width * 0.33))
                } else {
                    let smiling = (index - piles) % 5 == 0 && width > 0.055 * unit
                    let height = width * (smiling ? 0.87 : 0.46)
                    context.draw(smiling ? pebble : stone, in: CGRect(x: x - width / 2, y: y - height / 2,
                                                                     width: width, height: height))
                }
            }

            let sand = CGRect(origin: .zero, size: size).insetBy(dx: size.width * 0.04, dy: size.height * 0.04)
            arrange(in: sand, draw: draw)
        }
        .accessibilityHidden(true)
    }

    private struct Spot {
        let point: CGPoint
        let radius: CGFloat
    }

    private func arrange(in sand: CGRect, draw: (Int, CGPoint, CGFloat) -> Void) {
        let total = piles + pebbles
        if total > 100 {
            let columns = max(1, Int(ceil(sqrt(CGFloat(total) * sand.width / sand.height))))
            let rows = (total + columns - 1) / columns
            let dx = sand.width / CGFloat(columns)
            let dy = sand.height / CGFloat(rows)
            for i in 0..<total {
                let x = sand.minX + (CGFloat(i % columns) + 0.50 + 0.06 * sin(CGFloat(i))) * dx
                let y = sand.minY + (CGFloat(i / columns) + 0.50 + 0.06 * cos(CGFloat(i))) * dy
                draw(i, CGPoint(x: x, y: y), min(dx, dy) * (i < piles ? 0.78 : 0.58))
            }
            return
        }

        var taken = occupied.map { Spot(point: $0, radius: side * 0.50) }
        let density = CGFloat(piles) + CGFloat(pebbles) * 0.13 + CGFloat(occupied.count) * 0.64
        let span = min(min(sand.width, sand.height) * 0.33, sqrt(sand.width * sand.height / max(1, density)) * 0.73)
        for i in 0..<total {
            let factor: CGFloat = i < piles ? (i == 0 ? 1.12 : 0.76 + CGFloat(i % 3) * 0.05)
                                           : 0.31 + CGFloat(i % 3) * 0.04
            let width = span * factor
            let spot = place(i, radius: width * 0.54, in: sand, taken: taken)
            taken.append(spot)
            draw(i, spot.point, width)
        }
    }

    private func place(_ index: Int, radius: CGFloat, in sand: CGRect, taken: [Spot]) -> Spot {
        let bounds = sand.insetBy(dx: radius, dy: radius)
        var best = CGPoint(x: bounds.midX, y: bounds.midY)
        var score = -CGFloat.infinity
        let attempts = 40
        for attempt in 0..<attempts {
            let seed = CGFloat(index * (attempts + 1) + attempt)
            let fx = (seed * 0.75487767 + 0.49).truncatingRemainder(dividingBy: 1)
            let fy = (seed * 0.56984029 + 0.46).truncatingRemainder(dividingBy: 1)
            let x = bounds.minX + bounds.width * fx
            let y = bounds.minY + bounds.height * fy
            var clearance = CGFloat.infinity
            for other in taken {
                let gap = hypot(x - other.point.x, y - other.point.y) - other.radius - radius
                clearance = min(clearance, gap)
                if clearance <= score { break }
            }
            if clearance > score {
                best = CGPoint(x: x, y: y)
                score = clearance
            }
            if score >= sand.height * 0.01 { break }
        }
        return Spot(point: best, radius: radius)
    }
}
