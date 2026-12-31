import SwiftUI

enum Palette {
    static func rgb(_ number: Int) -> UIColor {
        UIColor(red: CGFloat((number >> 16) & 255) / 255, green: CGFloat((number >> 8) & 255) / 255,
                blue: CGFloat(number & 255) / 255, alpha: 1)
    }
    static func pair(_ day: Int, _ night: Int) -> Color {
        Color(uiColor: UIColor { traits in rgb(traits.userInterfaceStyle == .dark ? night : day) })
    }
    static let paper = pair(0xF0E2CF, 0x221D19)
    static let panel = pair(0xFFFCF8, 0x342D27)
    static let ink = pair(0x493222, 0xFFF5E7)
    static let actionText = pair(0x19130F, 0xFFFCF9)
    static let umber = pair(0x704626, 0xF5CB9D)
    static let soft = pair(0x705742, 0xDAC5B1)
    static let soil = Color(uiColor: rgb(0x392B21))
    static let edge = pair(0xE0D4C7, 0x56493D)
    static func tint(_ theme: Int) -> Color {
        switch theme {
        case 1: return pair(0x844620, 0xF1BF83)
        case 2: return pair(0x315F70, 0xACD7E6)
        case 3: return pair(0x83455D, 0xEAB5C1)
        default: return pair(0x51592B, 0xD2DB9D)
        }
    }
    static func button(_ theme: Int) -> Color {
        Color(uiColor: rgb([0xF68648, 0xF4C378, 0xA0D3DD, 0xF2B5B5][(0...3).contains(theme) ? theme : 0]))
    }
}

struct DeskSurface: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Palette.paper.overlay {
            ArtFill("LinenDesk").opacity(scheme == .dark ? 0.075 : 0.84)
        }
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct PaperSurface: View {
    var radius: CGFloat = 24
    var stacked = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            if stacked {
                shape.fill(Palette.edge).padding(.horizontal, 11).offset(y: 10)
                    .shadow(color: Palette.soil.opacity(0.28), radius: 10, y: 8)
                shape.fill(Palette.panel).padding(.horizontal, 5).offset(y: 5)
                    .shadow(color: .black.opacity(0.20), radius: 3, y: 2)
            }
            shape.fill(Palette.panel)
                .overlay {
                    ArtCache.image("PaperWeave").resizable(resizingMode: .tile)
                        .opacity(scheme == .dark ? 0.035 : 0.74).clipShape(shape)
                }
                .overlay {
                    shape.strokeBorder(.white.opacity(scheme == .dark ? 0.12 : 0.9), lineWidth: 1)
                }
                .shadow(color: .black.opacity(stacked ? 0.19 : 0.11), radius: stacked ? 6 : 5, y: 4)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct StitchedSurface: View {
    let theme: Int
    var pressed = false
    @Environment(\.colorSchemeContrast) private var contrast

    private var hue: Double {
        switch theme {
        case 1: return 23
        case 2: return 178
        case 3: return -37
        default: return 0
        }
    }

    var body: some View {
        ArtCache.image("KnockFabric")
            .renderingMode(.original)
            .resizable(capInsets: EdgeInsets(top: 13, leading: 21, bottom: 13, trailing: 21))
            .hueRotation(.degrees(hue))
            .brightness(contrast == .increased ? -0.24 : theme == 0 ? -0.105 : -0.17)
            .shadow(color: Palette.soil.opacity(pressed ? 0.15 : 0.33),
                    radius: pressed ? 2 : 5, y: pressed ? 1 : 5)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct MainAction: ButtonStyle {
    @EnvironmentObject private var store: StepsStore
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduce

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline.bold())
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.34), radius: 1, y: 1)
            .padding(.horizontal, 18).padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background { StitchedSurface(theme: store.pro ? store.data.theme : 0, pressed: configuration.isPressed) }
            .opacity(enabled ? 1 : 0.55)
            .scaleEffect(configuration.isPressed && !reduce ? 0.976 : 1)
            .offset(y: configuration.isPressed && !reduce ? 2 : 0)
            .animation(reduce ? nil : .spring(duration: 0.2), value: configuration.isPressed)
            .contentShape(Rectangle())
    }
}

struct PaperAction: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduce

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body.weight(.semibold))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 8).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(Palette.umber)
            .background { PaperSurface(radius: 15) }
            .opacity(enabled ? (configuration.isPressed ? 0.82 : 1) : 0.48)
            .offset(y: configuration.isPressed && !reduce ? 2 : 0)
            .contentShape(Rectangle())
    }
}

extension View {
    func paperCard(_ padding: CGFloat = 18) -> some View {
        self.padding(padding).background { PaperSurface() }
    }
    func compactAction() -> some View {
        self.font(.subheadline.weight(.semibold)).padding(.horizontal, 12)
            .frame(minHeight: 44).background { PaperSurface(radius: 20) }
            .contentShape(Capsule())
    }
    func pageWidth(_ width: CGFloat = 600) -> some View {
        self.frame(maxWidth: width).padding(.horizontal, 20).padding(.vertical, 12)
            .frame(maxWidth: .infinity)
    }
    func marker(_ id: String) -> some View {
        self.accessibilityElement(children: .contain).accessibilityIdentifier(id)
    }
}

struct RoundIcon: View {
    let icon: String
    let label: String
    init(_ icon: String, _ label: String) { self.icon = icon; self.label = label }
    var body: some View {
        Image(systemName: icon).font(.body.weight(.semibold)).frame(width: 44, height: 44)
            .background { PaperSurface(radius: 22) }.accessibilityLabel(label)
    }
}

struct CategoryIcon: View {
    var category: Category
    var body: some View {
        let index = Category.allCases.firstIndex(of: category) ?? 0
        let c = Palette.tint([0, 2, 1, 2, 1, 3, 0][index])
        Image(systemName: category.icon).font(.headline).foregroundStyle(c)
            .frame(width: 40, height: 40).background(c.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
            .accessibilityHidden(true)
    }
}

struct PageTitle<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: () -> Trailing
    var body: some View {
        HStack {
            Text(title).font(.system(.largeTitle, design: .rounded, weight: .bold))
                .minimumScaleFactor(0.74).foregroundStyle(Palette.ink)
            Spacer()
            trailing()
        }
    }
}

struct PlanRow: View {
    let plan: Plan
    @EnvironmentObject private var store: StepsStore
    var body: some View {
        Button { store.path.append(.editor(plan, .preview)) } label: {
            HStack(spacing: 13) {
                CategoryIcon(category: plan.category)
                VStack(alignment: .leading, spacing: 4) {
                    Text(plan.title).font(.headline).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                    Text(fmt("%d 步 · %d 分钟", plan.steps.count, plan.minutes))
                        .font(.caption).foregroundStyle(Palette.soft)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.bold())
            }.contentShape(Rectangle())
        }.accessibilityIdentifier("template." + plan.id)
    }
}
