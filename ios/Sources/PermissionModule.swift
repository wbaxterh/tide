#if TIDE_NO_PERMISSIONS
// Apps without purpose strings must not link any protected API through this module.
struct PermissionModule: TideModule {
    func call(_ method: String, _ args: [String: Any], _ reply: @escaping (Any) -> Void) throws {
        reply("unavailable")
    }
}
#else
import AVFoundation
import Contacts
import CoreLocation
import Foundation

/// Check the purpose key before touching a protected API. Missing keys can terminate the app.
final class PermissionModule: NSObject, TideModule, CLLocationManagerDelegate {
    private var pending: ((Any) -> Void)?
    private var location: CLLocationManager?
    private let purposes = [
        "contacts": "NSContactsUsageDescription", "location": "NSLocationWhenInUseUsageDescription",
        "camera": "NSCameraUsageDescription", "microphone": "NSMicrophoneUsageDescription"
    ]

    func call(_ method: String, _ args: [String: Any], _ reply: @escaping (Any) -> Void) throws {
        guard method == "check" || method == "request",
              let name = args["name"] as? String, let key = purposes[name],
              let purpose = Bundle.main.object(forInfoDictionaryKey: key) as? String,
              !purpose.isEmpty else { return reply("unavailable") }
        // nil means the system has not yet asked. A check must never open a prompt.
        if let result = status(name) { return reply(result) }
        guard method == "request" else { return reply("denied") }
        guard pending == nil else { return reply("busy") }
        pending = reply
        switch name {
        case "location":
            location?.delegate = self
            location?.requestWhenInUseAuthorization()
        case "contacts":
            CNContactStore().requestAccess(for: .contacts) { _, _ in
                DispatchQueue.main.async { self.finish(self.status(name) ?? "unavailable") }
            }
        default:
            AVCaptureDevice.requestAccess(for: name == "camera" ? .video : .audio) { _ in
                DispatchQueue.main.async { self.finish(self.status(name) ?? "unavailable") }
            }
        }
    }

    private func status(_ name: String) -> String? {
        switch name {
        case "location":
            let manager = location ?? CLLocationManager()
            location = manager
            switch manager.authorizationStatus {
            case .notDetermined: return nil
            case .restricted: return "restricted"
            case .denied: return "denied"
            case .authorizedAlways, .authorizedWhenInUse:
                return manager.accuracyAuthorization == .fullAccuracy ? "granted" : "limited"
            @unknown default: return "unavailable"
            }
        case "contacts":
            let access = CNContactStore.authorizationStatus(for: .contacts)
            if #available(iOS 18.0, *), access == .limited { return "limited" }
            switch access {
            case .notDetermined: return nil
            case .restricted: return "restricted"
            case .denied: return "denied"
            case .authorized: return "granted"
            default: return "unavailable"
            }
        default:
            switch AVCaptureDevice.authorizationStatus(for: name == "camera" ? .video : .audio) {
            case .notDetermined: return nil
            case .restricted: return "restricted"
            case .denied: return "denied"
            case .authorized: return "granted"
            @unknown default: return "unavailable"
            }
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard manager === location, let result = status("location") else { return }
        location?.delegate = nil
        location = nil
        finish(result)
    }

    private func finish(_ result: String) {
        let reply = pending
        pending = nil
        reply?(result)
    }
}
#endif
