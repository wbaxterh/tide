import Foundation
import SwiftUI

/// The MoonBit core. Two functions, UTF-8 JSON both ways. Main thread only.
enum TideCore {
    static func firstFrame() -> [String: Any] {
        take(tide_ios_first_frame())
    }

    static func handle(_ request: [String: Any]) -> [String: Any] {
        let data = (try? JSONSerialization.data(withJSONObject: request)) ?? Data("{}".utf8)
        return data.withUnsafeBytes { bytes in
            take(tide_ios_handle(bytes.bindMemory(to: CChar.self).baseAddress, Int32(data.count)))
        }
    }

    private static func take(_ text: UnsafeMutablePointer<CChar>?) -> [String: Any] {
        guard let text else { return [:] }
        defer { free(text) }
        let data = Data(bytes: text, count: strlen(text))
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }
}

/// One node of the screen. Published, so a patch redraws only the views that show it.
final class TideNode: ObservableObject, Identifiable {
    let kind: String
    let key: String?
    @Published var props: [String: Any] = [:]
    @Published var events: [String] = []
    @Published var children: [TideNode] = []

    init(_ json: [String: Any]) {
        kind = json["kind"] as? String ?? ""
        key = json["key"] as? String
        for (name, value) in json["props"] as? [String: Any] ?? [:] {
            props[name] = TideNode.prop(value)
        }
        events = json["events"] as? [String] ?? []
        children = (json["children"] as? [[String: Any]] ?? []).map(TideNode.init)
    }

    /// A prop crosses as a tagged pair: ["Str", "x"], ["Num", 1] or ["Flag", true].
    static func prop(_ value: Any) -> Any {
        guard let pair = value as? [Any], pair.count == 2, let tag = pair[0] as? String else { return "" }
        switch tag {
        case "Str": return pair[1] as? String ?? ""
        case "Num": return (pair[1] as? NSNumber)?.doubleValue ?? 0
        default: return (pair[1] as? NSNumber)?.boolValue ?? false
        }
    }

    func text(_ name: String) -> String { props[name] as? String ?? "" }
    func number(_ name: String) -> Double { props[name] as? Double ?? 0 }
    func flag(_ name: String) -> Bool { props[name] as? Bool ?? false }

    /// Whether this node is a list that asks to be the part of the screen that scrolls.
    var fillsScreen: Bool { kind == "List" && flag("fill") }
}

/// The renderer's copy of the screen. It changes only by applying patches from the core.
final class TideScreen: ObservableObject {
    @Published private(set) var root: TideNode?
    private var version = 0
    private let modules: [String: TideModule]
    private var streams: [Int: () -> Void] = [:]

    init(modules: [String: TideModule]) {
        self.modules = modules
    }

    /// Whether the screen stays fixed because a child of its root column is a list that fills.
    var isFixed: Bool {
        guard let root, root.kind == "Column" else { return false }
        return root.children.contains { $0.fillsScreen }
    }

    func start() {
        let frame = TideCore.firstFrame()
        version = frame["version"] as? Int ?? 0
        root = (frame["tree"] as? [String: Any]).map(TideNode.init)
        run(frame)
    }

    func send(_ path: [Int], _ event: String, text: String? = nil, flag: Bool? = nil) {
        var request: [String: Any] = ["version": version, "path": path, "event": event]
        if let text { request["text"] = text }
        if let flag { request["flag"] = flag }
        exchange(request)
    }

    /// Taps the node with this key, as a test or an agent would.
    func tap(_ key: String) {
        guard let root, let path = TideScreen.find(root, key, []) else {
            NSLog("Tide: no node has key %@", key)
            return
        }
        send(path, "Tap")
    }

    /// The screen as indented text, the same shape `outline()` gives in tests.
    func outline() -> String {
        guard let root else { return "" }
        var lines: [String] = []
        func walk(_ node: TideNode, _ depth: Int) {
            let key = node.key.map { " #\($0)" } ?? ""
            let text = node.props["text"].map { " \"\($0)\"" } ?? ""
            lines.append(String(repeating: "  ", count: depth) + node.kind + key + text)
            node.children.forEach { walk($0, depth + 1) }
        }
        walk(root, 0)
        return lines.joined(separator: "\n")
    }

    private static func find(_ node: TideNode, _ key: String, _ path: [Int]) -> [Int]? {
        if node.key == key { return path }
        for (index, child) in node.children.enumerated() {
            if let found = find(child, key, path + [index]) { return found }
        }
        return nil
    }

    private func exchange(_ request: [String: Any]) {
        let reply = TideCore.handle(request)
        version = reply["version"] as? Int ?? version
        if let error = reply["error"] {
            NSLog("Tide refused: %@", String(describing: error))
        } else {
            for patch in reply["patches"] as? [[Any]] ?? [] { apply(patch) }
        }
        run(reply)
    }

    /// Opens and closes the streams the core asked for, and runs its calls.
    private func run(_ message: [String: Any]) {
        for stream in message["listen"] as? [[String: Any]] ?? [] {
            guard let id = stream["id"] as? Int, let name = stream["name"] as? String else { continue }
            let (module, method) = TideScreen.split(name)
            do {
                guard let target = modules[module] else { throw TideFailure("no module for \(name)") }
                streams[id] = try target.listen(method, stream["args"] as? [String: Any] ?? [:]) { [weak self] value in
                    DispatchQueue.main.async {
                        guard let self, self.streams[id] != nil else { return }
                        self.exchange(["signal": id, "value": value])
                    }
                }
            } catch {
                NSLog("Tide: %@ would not start: %@", name, String(describing: error))
            }
        }
        for id in message["unlisten"] as? [Int] ?? [] {
            streams.removeValue(forKey: id)?()
        }
        for call in message["calls"] as? [[String: Any]] ?? [] {
            guard let id = call["id"] as? Int, let name = call["name"] as? String else { continue }
            let wantsReply = call["reply"] as? Bool ?? false
            let (module, method) = TideScreen.split(name)
            var answered = false
            let answer: ([String: Any]) -> Void = { [weak self] result in
                DispatchQueue.main.async {
                    guard wantsReply, !answered else { return }
                    answered = true
                    self?.exchange(result)
                }
            }
            do {
                guard let target = modules[module] else { throw TideFailure("no module for \(name)") }
                try target.call(method, call["args"] as? [String: Any] ?? [:]) { value in
                    answer(["result": id, "ok": value])
                }
            } catch {
                NSLog("Tide: %@ failed: %@", name, String(describing: error))
                answer(["result": id, "error": String(describing: error)])
            }
        }
    }

    private static func split(_ name: String) -> (String, String) {
        guard let dot = name.firstIndex(of: ".") else { return (name, "") }
        return (String(name[..<dot]), String(name[name.index(after: dot)...]))
    }

    private func apply(_ patch: [Any]) {
        guard patch.count == 2, let kind = patch[0] as? String, let body = patch[1] as? [String: Any] else { return }
        let path = body["path"] as? [Int] ?? []
        switch kind {
        case "Replace":
            guard let element = (body["element"] as? [String: Any]).map(TideNode.init) else { return }
            if path.isEmpty {
                root = element
            } else if let parent = node(at: Array(path.dropLast())), let last = path.last {
                parent.children[last] = element
            }
        case "SetProp":
            if let name = body["name"] as? String, let value = body["value"] {
                node(at: path)?.props[name] = TideNode.prop(value)
            }
        case "RemoveProp":
            if let name = body["name"] as? String { node(at: path)?.props.removeValue(forKey: name) }
        case "SetEvents":
            node(at: path)?.events = body["events"] as? [String] ?? []
        case "Insert":
            if let index = body["index"] as? Int, let element = (body["element"] as? [String: Any]).map(TideNode.init) {
                node(at: path)?.children.insert(element, at: index)
            }
        case "Remove":
            if let index = body["index"] as? Int { node(at: path)?.children.remove(at: index) }
        case "Reorder":
            if let parent = node(at: path), let order = body["order"] as? [Int] {
                let old = parent.children
                parent.children = order.map { old[$0] }
            }
        default:
            break
        }
    }

    private func node(at path: [Int]) -> TideNode? {
        var node = root
        for index in path { node = node?.children[index] }
        return node
    }
}
