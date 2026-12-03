import Foundation

struct TideFailure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

/// A phone feature the core can call by name. The core's call "storage.get" runs method "get"
/// of the module registered as "storage". Anything Swift can do can be offered this way.
protocol TideModule {
    /// Runs `method`. Call `reply` once, from any thread, with a JSON value. Throw to report a failure.
    func call(_ method: String, _ args: [String: Any], _ reply: @escaping (Any) -> Void) throws

    /// Starts a stream. Call `emit` for every event, from any thread, until the returned function is called.
    func listen(_ method: String, _ args: [String: Any], _ emit: @escaping (Any) -> Void) throws -> () -> Void
}

extension TideModule {
    func listen(_ method: String, _ args: [String: Any], _ emit: @escaping (Any) -> Void) throws -> () -> Void {
        throw TideFailure("\(method) is not a stream")
    }
}

/// Small strings kept across launches, in UserDefaults.
struct StorageModule: TideModule {
    private let store = UserDefaults.standard

    func call(_ method: String, _ args: [String: Any], _ reply: @escaping (Any) -> Void) throws {
        guard let name = args["key"] as? String else { throw TideFailure("storage needs a key") }
        let key = "tide." + name
        switch method {
        case "get":
            reply(store.string(forKey: key) ?? NSNull())
        case "set":
            store.set(args["value"] as? String ?? "", forKey: key)
            reply(NSNull())
        case "remove":
            store.removeObject(forKey: key)
            reply(NSNull())
        default:
            throw TideFailure("storage has no method \(method)")
        }
    }
}

/// Timers. `clock.every {"ms": 1000}` emits once per interval until stopped.
struct ClockModule: TideModule {
    func call(_ method: String, _ args: [String: Any], _ reply: @escaping (Any) -> Void) throws {
        guard method == "after" else { throw TideFailure("clock has no method \(method)") }
        let ms = (args["ms"] as? NSNumber)?.doubleValue ?? 0
        DispatchQueue.main.asyncAfter(deadline: .now() + ms / 1000) { reply(NSNull()) }
    }

    func listen(_ method: String, _ args: [String: Any], _ emit: @escaping (Any) -> Void) throws -> () -> Void {
        guard method == "every" else { throw TideFailure("clock has no stream \(method)") }
        let ms = max((args["ms"] as? NSNumber)?.doubleValue ?? 1, 1)
        let timer = Timer.scheduledTimer(withTimeInterval: ms / 1000, repeats: true) { _ in emit(NSNull()) }
        return { timer.invalidate() }
    }
}

/// The app's place on screen. `app.state` emits "active" or "background" on every change.
final class AppModule: TideModule {
    private var listeners: [UUID: (Any) -> Void] = [:]
    private var inFront = true

    func moved(inFront now: Bool) {
        guard now != inFront else { return }
        inFront = now
        for emit in listeners.values { emit(now ? "active" : "background") }
    }

    func call(_ method: String, _ args: [String: Any], _ reply: @escaping (Any) -> Void) throws {
        throw TideFailure("app has no method \(method)")
    }

    func listen(_ method: String, _ args: [String: Any], _ emit: @escaping (Any) -> Void) throws -> () -> Void {
        guard method == "state" else { throw TideFailure("app has no stream \(method)") }
        let id = UUID()
        listeners[id] = emit
        return { [weak self] in self?.listeners.removeValue(forKey: id) }
    }
}
