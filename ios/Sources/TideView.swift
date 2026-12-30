import SwiftUI

// Keep the native activity-indicator role and the visible caption on one
// accessibility stop even when the spinner sits beside a separate Text.
private struct TideSpinner: UIViewRepresentable {
    let label: String
    let accent: Color

    func makeUIView(context: Context) -> UIActivityIndicatorView {
        let spinner = UIActivityIndicatorView(style: .medium)
        spinner.isAccessibilityElement = true
        spinner.startAnimating()
        return spinner
    }

    func updateUIView(_ spinner: UIActivityIndicatorView, context: Context) {
        spinner.accessibilityLabel = label
        spinner.color = UIColor(accent)
    }
}

/// The colors of the iOS renderer. The same values as the iOS skin in preview/tide-preview.css.
struct TidePalette {
    var background, label, muted, accent, onAccent, control: Color
    let tint, mid, fill, rule, hairline: Color
    let dangerBackground, danger, dangerText: Color

    static func of(_ scheme: ColorScheme) -> TidePalette {
        scheme == .dark
            ? TidePalette(
                background: .black, label: .white, muted: Color(hex: 0xEBEBF5, opacity: 0.6),
                accent: Color(hex: 0xA99BFF), onAccent: .black, control: Color(hex: 0x787880, opacity: 0.24),
                tint: Color(hex: 0x1C1B33), mid: Color(hex: 0x343078), fill: Color(hex: 0x4E47B0),
                rule: .white, hairline: Color(hex: 0x38383A),
                dangerBackground: Color(hex: 0xFF453A, opacity: 0.22), danger: Color(hex: 0xFF6961),
                dangerText: Color(hex: 0xFF453A))
            : TidePalette(
                background: .white, label: .black, muted: Color(hex: 0x3C3C43, opacity: 0.74),
                accent: Color(hex: 0x5B4BDB), onAccent: .white, control: Color(hex: 0x787880, opacity: 0.12),
                tint: Color(hex: 0xEEECFB), mid: Color(hex: 0xD3CCFF), fill: Color(hex: 0xB4A7FF),
                rule: .black, hairline: Color(hex: 0xC6C6C8),
                // Both reds are darker than the system's, which are under 4.5 to 1 as text.
                dangerBackground: Color(hex: 0xFF3B30, opacity: 0.16), danger: Color(hex: 0xB3000F),
                dangerText: Color(hex: 0xD70015))
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity)
    }
}

/// The width of one cell of the nearest square grid, so its buttons can size their text to it.
private struct TideCellKey: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}

private struct TideTokens {
    let accent, onAccent, card, border: Color
    let radius: CGFloat
    let ink, muted: Color?
    let inset, scale: CGFloat

    init(_ node: TideNode, _ scheme: ColorScheme, parent: TideTokens?) {
        let mode = scheme == .dark ? "dark" : "light"
        func color(_ name: String) -> Color {
            Color(hex: UInt32(clamping: Int(node.number(mode + name))))
        }
        accent = color("Accent")
        onAccent = color("OnAccent")
        card = color("Card")
        border = color("Border")
        radius = CGFloat(node.number("radius"))
        ink = node.props[mode + "Ink"] == nil ? parent?.ink : color("Ink")
        muted = node.props[mode + "Muted"] == nil ? parent?.muted : color("Muted")
        inset = node.props["inset"] == nil ? (parent?.inset ?? 16) : CGFloat(node.number("inset"))
        scale = node.props["typeScale"] == nil ? (parent?.scale ?? 1) : CGFloat(node.number("typeScale"))
    }
}

private struct TideTokensKey: EnvironmentKey {
    static let defaultValue: TideTokens? = nil
}

extension EnvironmentValues {
    fileprivate var tideTokens: TideTokens? {
        get { self[TideTokensKey.self] }
        set { self[TideTokensKey.self] = newValue }
    }

    var tideCell: CGFloat? {
        get { self[TideCellKey.self] }
        set { self[TideCellKey.self] = newValue }
    }
}

/// Where every node was laid out, in points, by its path from the root. Off unless the app is
/// launched with `-tide.layout YES`: scripts/fidelity.py reads it to measure the browser preview.
enum TideLayout {
    static var on = false
    private static var boxes: [String: [CGFloat]] = [:]

    static func put(_ path: [Int], _ frame: CGRect) {
        boxes[path.map(String.init).joined(separator: "/")] = [frame.minX, frame.minY, frame.width, frame.height]
    }

    static func json() -> Data {
        (try? JSONSerialization.data(withJSONObject: boxes.mapValues { $0.map { Double($0) } })) ?? Data("{}".utf8)
    }
}

private struct Reported: ViewModifier {
    let path: [Int]

    func body(content: Content) -> some View {
        if TideLayout.on {
            content.background(GeometryReader { geometry in
                let frame = geometry.frame(in: .named("tide"))
                Color.clear
                    .onAppear { TideLayout.put(path, frame) }
                    .onChange(of: frame) { TideLayout.put(path, $0) }
            })
        } else {
            content
        }
    }
}

/// A screen reader says a node's `label` when it has one, and its text otherwise. It is told
/// apart from that when a button is the selected one of several, or a text is a heading.
/// Gives a view a name for a screen reader, when there is one to give.
private struct Named: ViewModifier {
    let name: String

    func body(content: Content) -> some View {
        if name.isEmpty { content } else { content.accessibilityLabel(name) }
    }
}

private struct Spoken: ViewModifier {
    let node: TideNode
    /// Called with the name of an action chosen from VoiceOver's rotor.
    var act: (String) -> Void = { _ in }

    func body(content: Content) -> some View {
        let words = node.text("label")
        var traits: AccessibilityTraits = []
        if node.flag("selected") { traits.insert(.isSelected) }
        if node.flag("heading") { traits.insert(.isHeader) }
        let actions = node.text("actions").split(separator: "\n").map(String.init)
        return Group {
            if words.isEmpty {
                content.accessibilityAddTraits(traits)
            } else {
                content.accessibilityLabel(words).accessibilityAddTraits(traits)
            }
        }
        .accessibilityActions {
            ForEach(actions, id: \.self) { name in
                Button(name) { act(name) }
            }
        }
    }
}

/// Lays children out in equal columns. Every edge is the exact position rounded to a pixel, so
/// a width that does not divide evenly spreads its spare pixels and never adds up down the grid.
struct TideGrid: Layout {
    let columns: Int
    let gap: CGFloat
    let square: Bool
    let scale: CGFloat

    private func edge(_ index: Int, _ unit: CGFloat) -> CGFloat {
        (CGFloat(index) * unit * scale).rounded() / scale
    }

    private func tops(_ width: CGFloat, _ subviews: Subviews) -> [CGFloat] {
        let unit = (width + gap) / CGFloat(columns)
        let rows = (subviews.count + columns - 1) / columns
        var tops: [CGFloat] = [0]
        for row in 0..<rows {
            var tall: CGFloat = 0
            if square {
                tall = edge(row + 1, unit) - edge(row, unit) - gap
            } else {
                for column in 0..<columns where row * columns + column < subviews.count {
                    let wide = edge(column + 1, unit) - edge(column, unit) - gap
                    let size = subviews[row * columns + column].sizeThatFits(ProposedViewSize(width: wide, height: nil))
                    tall = max(tall, size.height)
                }
            }
            tops.append(tops[row] + tall + gap)
        }
        return tops
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let width = proposal.width, width.isFinite, width > 0 else { return CGSize(width: 10, height: 10) }
        return CGSize(width: width, height: max(0, (tops(width, subviews).last ?? gap) - gap))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let unit = (bounds.width + gap) / CGFloat(columns)
        let tops = tops(bounds.width, subviews)
        for (index, subview) in subviews.enumerated() {
            let column = index % columns
            let row = index / columns
            let wide = edge(column + 1, unit) - edge(column, unit) - gap
            let tall = tops[row + 1] - tops[row] - gap
            subview.place(
                at: CGPoint(x: bounds.minX + edge(column, unit), y: bounds.minY + tops[row]),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: wide, height: tall))
        }
    }
}

/// Draws a Tide screen with SwiftUI.
struct TideView: View {
    @ObservedObject var screen: TideScreen

    var body: some View {
        if let root = screen.root {
            TideNodeView(node: root, path: [], screen: screen)
                .coordinateSpace(name: "tide")
        }
    }
}

struct TideNodeView: View {
    @ObservedObject var node: TideNode
    let path: [Int]
    let screen: TideScreen
    var ruled = false

    @Environment(\.colorScheme) private var scheme
    @Environment(\.tideCell) private var cell

    @Environment(\.tideTokens) private var tokens

    private var palette: TidePalette {
        var colors = TidePalette.of(scheme)
        if let tokens {
            colors.accent = tokens.accent
            colors.onAccent = tokens.onAccent
            colors.label = tokens.ink ?? colors.label
            colors.muted = tokens.muted ?? colors.muted
        }
        return colors
    }

    var body: some View {
        // A disabled control is dimmed and refuses touches. The system announces it as dimmed.
        content
            .disabled(node.flag("disabled"))
            .opacity(node.flag("disabled") ? 0.4 : 1)
            .modifier(Reported(path: path))
    }

    private func children(ruled: Bool = false) -> some View {
        ForEach(Array(node.children.enumerated()), id: \.element.id) { index, child in
            TideNodeView(node: child, path: path + [index], screen: screen, ruled: ruled)
        }
    }

    @ViewBuilder private var content: some View {
        switch node.kind {
        case "Column" where node.flag("dialog"):
            Color.clear.frame(height: 0)
                .alert(node.text("text"), isPresented: .constant(true)) {
                    Button(node.children[0].text("text"), role: .cancel) {
                        screen.send(path + [0], "Tap")
                    }
                    Button(node.children[1].text("text"), role: .destructive) {
                        screen.send(path + [1], "Tap")
                    }
                } message: {
                    Text(node.text("detail"))
                }
        case "Column":
            let card = node.flag("card")
            let shape = RoundedRectangle(cornerRadius: tokens?.radius ?? 16)
            let scope = node.props["lightAccent"] == nil ? tokens : TideTokens(node, scheme, parent: tokens)
            VStack(alignment: .leading, spacing: CGFloat(node.number("spacing"))) { children() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(card ? (scope?.inset ?? 16) : 0)
                .background {
                    if card { shape.fill(tokens?.card ?? Color(uiColor: .secondarySystemBackground)) }
                    if node.flag("summary") { shape.fill(palette.accent.opacity(0.08)) }
                }
                .overlay {
                    if card { shape.strokeBorder(node.flag("summary") ? palette.accent : (tokens?.border ?? palette.hairline)) }
                }
                .environment(\.tideTokens, scope)
                .tint(scope?.accent)
        case "Row":
            HStack(alignment: .center, spacing: max(CGFloat(node.number("spacing")), 2)) { children() }
        case "List":
            // A list scrolls only when it fills: then the screen is fixed and has a height to
            // give it. Otherwise it is as tall as its children and the screen scrolls.
            if path.count == 1 && node.fillsScreen {
                ScrollView { VStack(alignment: .leading, spacing: 0) { children() } }
            } else {
                VStack(alignment: .leading, spacing: 0) { children() }
            }
        case "Grid":
            TideGridView(node: node, path: path, screen: screen, ruled: ruled)
        case "Text":
            text
        case "Button":
            if ruled { flatCell } else { button }
        case "TextField":
            let name = node.text("text")
            let error = node.text("error")
            let feedback = error.isEmpty ? node.text("help") : error
            let shape = RoundedRectangle(cornerRadius: tokens?.radius ?? 10)
            VStack(alignment: .leading, spacing: 4) {
                // The label is the field's name. The field says it, so the text is for the eye only.
                if !name.isEmpty {
                    Text(name).font(.caption).foregroundStyle(palette.muted).accessibilityHidden(true)
                }
                let hint = node.text("placeholder")
                // The field is one line. UIKit cuts a placeholder that does not fit, which at the
                // larger text sizes is most of them, so the hint is drawn here and shrinks to fit.
                TextField("", text: Binding(
                    get: { node.text("value") },
                    set: { screen.send(path, "Input", text: $0) }))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 38)
                    .overlay(alignment: .leading) {
                        if node.text("value").isEmpty && !hint.isEmpty {
                            Text(hint)
                                .foregroundStyle(Color(uiColor: .placeholderText))
                                .lineLimit(1)
                                .minimumScaleFactor(0.5)
                                .padding(.horizontal, 12)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                    .background(shape.fill(palette.control))
                    .overlay {
                        if !error.isEmpty { shape.strokeBorder(palette.dangerText) }
                    }
                    .accessibilityHint(feedback.isEmpty ? (name.isEmpty ? "" : hint) : feedback)
                    .modifier(Named(name: name.isEmpty ? hint : name))
                    .modifier(Spoken(node: node))
                if !feedback.isEmpty {
                    Text(feedback)
                        .font(.caption)
                        .foregroundColor(error.isEmpty ? palette.muted : palette.dangerText)
                }
            }
        case "Toggle":
            VStack(spacing: 4) {
                // The switch says the label, so the text above it is for the eye only.
                Text(node.text("text")).font(.caption).lineLimit(1).accessibilityHidden(true)
                Toggle(node.text("text"), isOn: Binding(
                    get: { node.flag("on") },
                    set: { screen.send(path, "Switch", flag: $0) }))
                    .labelsHidden()
                    .modifier(Spoken(node: node))
            }
            .frame(maxWidth: .infinity)
        case "Progress":
            if node.props["percent"] != nil {
                let percent = node.number("percent")
                ProgressView(value: percent, total: 100) {
                    HStack {
                        Text(node.text("text"))
                        Spacer()
                        Text("\(Int(percent))%").monospacedDigit().accessibilityHidden(true)
                    }
                }
                .tint(palette.accent)
                .accessibilityLabel(Text(node.text("text")))
                .accessibilityValue(Text("\(Int(percent))%"))
            } else {
                HStack(spacing: 10) {
                    TideSpinner(label: node.text("text"), accent: palette.accent).fixedSize()
                    Text(node.text("text")).accessibilityHidden(true)
                }
            }
        case "Image":
            if node.text("url").isEmpty {
                Text(node.text("label"))
            } else {
                TideImage(node: node).id(node.text("url"))
            }
        case "Spacer":
            Color.clear.frame(width: 8, height: 8)
        default:
            Text("? \(node.kind)").foregroundColor(palette.dangerText)
        }
    }

    @ScaledMetric(relativeTo: .title) private var titleSize: CGFloat = 28
    @ScaledMetric(relativeTo: .headline) private var sectionSize: CGFloat = 17
    @ScaledMetric(relativeTo: .largeTitle) private var metricSize: CGFloat = 34

    private var textFont: Font {
        let scale = tokens?.scale ?? 1
        switch node.text("style") {
        case "title": return .system(size: titleSize * scale, weight: .bold)
        case "section": return .system(size: sectionSize * scale, weight: .semibold)
        case "caption": return .caption
        case "metric": return .system(size: metricSize * scale, weight: .bold).monospacedDigit()
        default: return node.text("tone") == "strong" ? .largeTitle.bold() : .body
        }
    }

    private var text: some View {
        let tone = node.text("tone")
        let color: Color
        switch tone {
        case "muted": color = palette.muted
        case "accent": color = palette.accent
        case "danger": color = palette.dangerText
        case "success": color = Color(hex: scheme == .dark ? 0x77EDAC : 0x00663D)
        default: color = palette.label
        }
        let align: Alignment
        switch node.text("align") {
        case "center": align = .center
        case "end": align = .trailing
        default: align = .leading
        }
        let badge = node.flag("badge")
        return Text(node.text("text"))
            // Text styles, not fixed sizes, so text follows the system's Dynamic Type setting.
            .font(textFont)
            .foregroundColor(badge ? palette.onAccent : color)
            .padding(.horizontal, badge ? 10 : 0)
            .padding(.vertical, badge ? 4 : 0)
            .background { if badge { Capsule().fill(palette.accent) } }
            .frame(maxWidth: .infinity, alignment: align)
            .modifier(Spoken(node: node))
    }

    private var button: some View {
        let tone = node.text("tone")
        let shade = node.text("shade")
        var background = palette.control
        var foreground = palette.accent
        switch tone {
        case "accent":
            background = palette.accent
            foreground = palette.onAccent
        case "danger":
            background = palette.dangerBackground
            foreground = palette.danger
        case "success":
            background = Color(hex: 0x00663D)
            foreground = .white
        case "strong":
            foreground = palette.label
        case "muted":
            foreground = palette.muted.opacity(0.45)
        default:
            break
        }
        if tone != "accent" && tone != "danger" && tone != "success" {
            switch shade {
            // The accent is too close to the two deeper shades to be read on them.
            case "fill":
                background = palette.fill
                foreground = palette.label
            case "mid":
                background = palette.mid
                foreground = palette.label
            case "tint": background = palette.tint
            default: break
            }
        }
        let variant = node.text("variant")
        if variant == "outline" || variant == "ghost" { background = .clear }
        let shape = RoundedRectangle(cornerRadius: tokens?.radius ?? 10)
        // Inside a square grid a button fills its cell and sizes its text to it.
        let size: CGFloat = cell.map { max($0 * 0.5, 1) } ?? 17
        return Button(action: { screen.send(path, "Tap") }) {
            Text(node.text("text"))
                // In a grid the text is sized to its cell. Elsewhere it follows Dynamic Type, and
                // wraps onto as many lines as it needs: with a limit, the largest sizes cut it off.
                .font(cell == nil
                    ? .body.weight(tone == "strong" || tone == "success" ? .bold : .regular)
                    : .system(size: size, weight: tone == "strong" || tone == "success" ? .bold : .regular))
                .lineLimit(cell == nil ? nil : 1)
                .multilineTextAlignment(.center)
                .foregroundColor(foreground)
                .frame(maxWidth: .infinity, minHeight: cell == nil ? 38 : 0, maxHeight: cell == nil ? nil : .infinity)
                .background(shape.fill(background))
                .overlay { if variant == "outline" { shape.strokeBorder(palette.accent) } }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .modifier(Spoken(node: node, act: { screen.send(path, "Act", text: $0) }))
    }

    /// A button inside a ruled grid: a flat cell. Tone colors the text, shade the background.
    private var flatCell: some View {
        let tone = node.text("tone")
        let shade = node.text("shade")
        let notes = tone == "muted"
        var background = palette.background
        if tone == "success" {
            background = Color(hex: 0x00663D)
        } else if shade == "fill" {
            background = palette.fill
        } else if tone == "danger" {
            background = palette.dangerBackground
        } else if shade == "mid" {
            background = palette.mid
        } else if shade == "tint" {
            background = palette.tint
        }
        let foreground: Color
        switch tone {
        case "danger": foreground = palette.dangerText
        case "success": foreground = .white
        case "accent": foreground = palette.accent
        case "muted": foreground = palette.muted
        default: foreground = palette.label
        }
        let size = max((cell ?? 32) * (notes ? 0.25 : 0.5), 1)
        return Button(action: { screen.send(path, "Tap") }) {
            Text(node.text("text"))
                .font(notes
                    ? .system(size: size, weight: .medium, design: .monospaced)
                    : .system(size: size, weight: tone == "strong" || tone == "success" ? .bold : .regular))
                .multilineTextAlignment(.center)
                .foregroundColor(foreground)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(background)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .modifier(Spoken(node: node, act: { screen.send(path, "Act", text: $0) }))
    }
}

/// A grid measures its own width so its cells can size their text.
struct TideGridView: View {
    @ObservedObject var node: TideNode
    let path: [Int]
    let screen: TideScreen
    let ruled: Bool

    @State private var width: CGFloat = 0
    @Environment(\.displayScale) private var scale
    @Environment(\.colorScheme) private var scheme
    @Environment(\.tideCell) private var outer

    var body: some View {
        let columns = max(Int(node.number("columns")), 1)
        let gap = CGFloat(node.number("spacing"))
        let square = node.flag("square")
        let lines = node.flag("ruled")
        let palette = TidePalette.of(scheme)
        let cell: CGFloat? = square ? max((width - gap * CGFloat(columns - 1)) / CGFloat(columns), 0) : outer
        TideGrid(columns: columns, gap: gap, square: square, scale: scale) {
            ForEach(Array(node.children.enumerated()), id: \.element.id) { index, child in
                TideNodeView(node: child, path: path + [index], screen: screen, ruled: lines)
            }
        }
        .environment(\.tideCell, cell)
        .background(GeometryReader { geometry in
            Color.clear
                .onAppear { width = geometry.size.width }
                .onChange(of: geometry.size.width) { width = $0 }
        })
        // A ruled grid shows its background through its gaps. Nested in another, it draws the lighter line.
        .padding(lines && !ruled ? gap : 0)
        .background(lines ? (ruled ? palette.hairline : palette.rule) : Color.clear)
    }
}
