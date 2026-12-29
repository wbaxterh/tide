import SwiftUI

/// The core is one per process, so the screen, its streams and the modules are too.
final class TideHost: ObservableObject {
    let app = AppModule()
    let screen: TideScreen
    private var reporter: Timer?

    init() {
        #if targetEnvironment(simulator)
        // `-tide.reset YES` starts from nothing, so a test always meets the same first screen.
        if UserDefaults.standard.bool(forKey: "tide.reset"), let bundle = Bundle.main.bundleIdentifier {
            let saved = UserDefaults.standard.persistentDomain(forName: bundle) ?? [:]
            for key in saved.keys where key.hasPrefix("tide.") { UserDefaults.standard.removeObject(forKey: key) }
        }
        #endif
        screen = TideScreen(modules: ["storage": StorageModule(), "clock": ClockModule(),
                                      "http": HttpModule(), "app": app,
                                      "permission": PermissionModule()])
        screen.start()
        #if targetEnvironment(simulator)
        check()
        #endif
    }

    #if targetEnvironment(simulator)
    /// For scripts/ios-check.sh. `-tide.layout YES` writes the screen as text and where every
    /// node was laid out to Documents once a second. `-tide.tap a,b` taps those keys after launch.
    private func check() {
        let arguments = UserDefaults.standard
        if let keys = arguments.string(forKey: "tide.tap") {
            for (index, key) in keys.split(separator: ",").enumerated() {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5 + 0.3 * Double(index)) { [screen] in
                    screen.tap(String(key))
                }
            }
        }
        guard arguments.bool(forKey: "tide.layout"),
              let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        else { return }
        TideLayout.on = true
        reporter = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [screen] _ in
            try? TideLayout.json().write(to: folder.appendingPathComponent("tide-layout.json"), options: .atomic)
            try? Data(screen.outline().utf8).write(to: folder.appendingPathComponent("tide-outline.txt"), options: .atomic)
        }
    }
    #endif
}

@main
struct SudokuApp: App {
    @StateObject private var host = TideHost()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Root(screen: host.screen)
        }
        .onChange(of: phase) { now in
            host.app.moved(inFront: now != .background)
        }
    }
}

private struct Root: View {
    @ObservedObject var screen: TideScreen

    var body: some View {
        if let node = screen.root { PageRoot(node: node, screen: screen) }
    }
}

private struct PageRoot: View {
    @ObservedObject var node: TideNode
    let screen: TideScreen
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        let inset = CGFloat(node.props["inset"] as? Double ?? 12)
        let back = node.props["backKey"] as? String
        let depth = node.props["depth"] as? Double ?? (back == nil ? 0 : 1)
        let token = scheme == .dark ? "darkBackground" : "lightBackground"
        let background = (node.props[token] as? Double).map { Color(hex: UInt32($0)) }
            ?? TidePalette.of(scheme).background
        // A screen taller than the phone scrolls, as it does on Android and in the preview,
        // unless the app gave the scrolling to a list: then the screen is fixed.
        Group {
            if screen.isFixed {
                TideView(screen: screen).padding(inset).frame(maxHeight: .infinity, alignment: .top)
            } else {
                ScrollView {
                    TideView(screen: screen).padding(inset)
                }
            }
        }
        .id(depth)
        .transition(.move(edge: .trailing))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: depth)
        .overlay(alignment: .leading) {
            if let back {
                Color.clear.frame(width: 16)
                    .contentShape(Rectangle())
                    .gesture(DragGesture().onEnded { drag in
                        let delta = drag.translation
                        let distance = direction == .rightToLeft ? -delta.width : delta.width
                        if distance > 64 && distance > abs(delta.height) && node.text("backKey") == back {
                            screen.tap(back)
                        }
                    })
                    .accessibilityHidden(true)
            }
        }
        .background(background.ignoresSafeArea())
    }
}
