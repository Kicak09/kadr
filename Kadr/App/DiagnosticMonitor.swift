import MetricKit
import UIKit
import os

extension DiagnosticLog {
    static let folder: URL = {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Diagnostics", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()
    static let shared = DiagnosticLog(url: folder.appendingPathComponent("journal.txt"))
}

/// Remembers which steps of the guide are done.
enum Guide {
    private static let key = "guide.finished"
    static var finished: Set<GuideStep> { Set((UserDefaults.standard.stringArray(forKey: key) ?? []).compactMap(GuideStep.init)) }

    static func mark(_ steps: Set<GuideStep>) {
        let before = finished
        let after = before.union(steps)
        guard after != before else { return }
        UserDefaults.standard.set(after.map(\.rawValue).sorted(), forKey: key)
        DiagnosticLog.shared.add("GUIDE", steps.subtracting(before).map(\.rawValue).sorted().joined(separator: ", "))
    }
}

/// Watches crashes, hangs, memory and heat while the app is used.
@MainActor
final class DiagnosticMonitor {
    static let shared = DiagnosticMonitor()

    private static let openKey = "journal.sessionIsOpen"
    private let log = DiagnosticLog.shared
    private let watch = MainThreadWatch(log: .shared)
    private let crashes = CrashCollector()
    private var observers: [any NSObjectProtocol] = []

    static var device: String {
        var system = utsname()
        uname(&system)
        let model = withUnsafeBytes(of: &system.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        let info = Bundle.main.infoDictionary
        let version = "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
        let memory = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824
        return "Kadr \(version), \(model), iPadOS \(UIDevice.current.systemVersion), \(String(format: "%.1f", memory)) GB RAM, heat \(heat)"
    }

    private static var heat: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: "none"
        case .fair: "fair"
        case .serious: "serious"
        case .critical: "critical"
        @unknown default: "unknown"
        }
    }

    func start() {
        guard observers.isEmpty else { return }
        log.setMemoryProbe { Int(os_proc_available_memory() / 1_048_576) }
        // Still open means that the app was on screen when it ended.
        if UserDefaults.standard.bool(forKey: Self.openKey) { log.add("CRASH", "the previous session ended without closing: crash, out of memory or stopped by the system") }
        log.add("START", Self.device)
        MXMetricManager.shared.add(crashes)
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { _ in
            DiagnosticLog.shared.add("MEMORY", "the system asks for memory")
        })
        observers.append(center.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { DiagnosticLog.shared.add("HEAT", Self.heat) }
        })
    }

    func setActive(_ value: Bool) {
        UserDefaults.standard.set(value, forKey: Self.openKey)
        watch.setActive(value)
        log.add("APP", value ? "on screen" : "in the background")
    }

    var crashReports: [String] { CrashCollector.reports() }
}

/// The system delivers the report of a crash at the next start.
private final class CrashCollector: NSObject, MXMetricManagerSubscriber {
    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for payload in payloads where !(payload.crashDiagnostics ?? []).isEmpty || !(payload.hangDiagnostics ?? []).isEmpty {
            let name = "crash-\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString.prefix(4)).json"
            try? payload.jsonRepresentation().write(to: DiagnosticLog.folder.appendingPathComponent(name))
            DiagnosticLog.shared.add("CRASH", "report received from the system")
        }
    }

    /// The three newest.
    static func reports() -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(at: DiagnosticLog.folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent > $1.lastPathComponent }.prefix(3)
            .compactMap { try? String(contentsOf: $0, encoding: .utf8) }
    }
}
