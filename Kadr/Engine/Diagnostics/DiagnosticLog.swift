import Foundation

/// A small journal on the iPad: what was done, how long it took, what went wrong. It never leaves the device by itself.
final class DiagnosticLog: @unchecked Sendable {
    let url: URL
    private let limit: Int
    private let queue = DispatchQueue(label: "pl.kadr.journal", qos: .utility)
    private let lock = NSLock()
    private var memoryProbe: (@Sendable () -> Int)?

    init(url: URL, limit: Int = 400_000) {
        self.url = url
        self.limit = limit
    }

    /// Megabytes left before the system closes the app; 0 = unknown.
    func setMemoryProbe(_ probe: @escaping @Sendable () -> Int) { lock.withLock { memoryProbe = probe } }

    func add(_ kind: String, _ text: String) {
        let date = Date()
        let memory = lock.withLock { memoryProbe }?() ?? 0
        let line = "\(Date.ISO8601FormatStyle(includingFractionalSeconds: true).format(date)) \(memory > 0 ? "\(memory)MB " : "")[\(kind)] \(text.replacingOccurrences(of: "\n", with: " / "))\n"
        queue.async { [self] in append(line) }
    }

    /// Everything written so far.
    func text() -> String { queue.sync { (try? String(contentsOf: url, encoding: .utf8)) ?? "" } }

    private func append(_ line: String) {
        let data = Data(line.utf8)
        guard let file = try? FileHandle(forWritingTo: url) else {
            try? data.write(to: url)
            return
        }
        defer { try? file.close() }
        guard let size = try? file.seekToEnd() else { return }
        try? file.write(contentsOf: data)
        if Int(size) + data.count > limit { shorten() }
    }

    /// Keeps the newer half.
    private func shorten() {
        guard let data = try? Data(contentsOf: url) else { return }
        let half = data.suffix(limit / 2)
        let start = half.firstIndex(of: 10).map { $0 + 1 } ?? half.startIndex
        try? Data(half[start...]).write(to: url, options: .atomic)
    }
}

/// Counts the frames of one playback.
final class RenderMeter: @unchecked Sendable {
    static let shared = RenderMeter()

    struct Report: Sendable, Equatable {
        var frames = 0
        var late = 0
        var totalMilliseconds = 0.0
        var worstMilliseconds = 0.0
        /// Texts that were drawn again because something in them changed
        var texts = 0
        /// Pictures that were not ready when a frame needed them
        var waits = 0
        var error: String?
        var average: Double { totalMilliseconds / Double(max(frames, 1)) }
    }

    private let lock = NSLock()
    private var report = Report()
    private var tempo = 1.0

    /// A film that runs twice as fast leaves half the time for a frame.
    func setTempo(_ value: Double) { lock.withLock { tempo = max(value, 1) } }

    func add(seconds: Double, budget: Double) {
        lock.withLock {
            report.frames += 1
            report.totalMilliseconds += seconds * 1000
            report.worstMilliseconds = max(report.worstMilliseconds, seconds * 1000)
            if seconds > budget / tempo { report.late += 1 }
        }
    }

    func drewText() { lock.withLock { report.texts += 1 } }
    func waited() { lock.withLock { report.waits += 1 } }

    func fail(_ error: String) { lock.withLock { if report.error == nil { report.error = error } } }

    /// Returns the numbers and starts again.
    func take() -> Report {
        lock.withLock {
            defer { report = Report() }
            return report
        }
    }
}

/// Notices when the interface stops answering.
final class MainThreadWatch: @unchecked Sendable {
    private let log: DiagnosticLog
    private let queue = DispatchQueue(label: "pl.kadr.watch", qos: .utility)
    private var timer: (any DispatchSourceTimer)?
    private var asked: DispatchTime?
    /// Seconds of work of the whole app when the question was asked, and of the main thread at its last answer
    private var (appWork, mainWork) = (0.0, 0.0)
    private var round = 0
    private var hasWarned = false
    private var isActive = false

    init(log: DiagnosticLog) { self.log = log }

    /// Off while the app is in the background, where standing still is normal.
    func setActive(_ value: Bool) {
        queue.async { [self] in
            guard value != isActive else { return }
            isActive = value
            asked = nil
            round += 1
            timer?.cancel()
            timer = nil
            guard value else { return }
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now() + 0.25, repeating: 0.25)
            timer.setEventHandler { [weak self] in self?.ask() }
            timer.resume()
            self.timer = timer
        }
    }

    private func ask() {
        if let asked {
            // Written while it lasts, because a long hang can end with the system closing the app.
            if !hasWarned, seconds(since: asked) > 3 {
                hasWarned = true
                log.add("HANG", String(format: "screen has not answered for 3 s, still waiting (processor: app %.1f s)", Self.work(CLOCK_PROCESS_CPUTIME_ID) - appWork))
            }
            return
        }
        let (now, current) = (DispatchTime.now(), round)
        asked = now
        hasWarned = false
        appWork = Self.work(CLOCK_PROCESS_CPUTIME_ID)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let (main, app) = (Self.work(CLOCK_THREAD_CPUTIME_ID), Self.work(CLOCK_PROCESS_CPUTIME_ID))
            self.queue.async {
                let worked = main - self.mainWork
                self.mainWork = main
                guard self.round == current else { return }
                self.asked = nil
                let delay = self.seconds(since: now)
                // Much work here is slow code; little work means that it waited for something, or that the iPad was busy.
                if delay > 0.4 { self.log.add("HANG", String(format: "screen stood still for %.1f s (processor: main thread %.1f s, app %.1f s)", delay, min(worked, delay), app - self.appWork)) }
            }
        }
    }

    /// Processor time in seconds
    private static func work(_ clock: clockid_t) -> Double {
        var time = timespec()
        clock_gettime(clock, &time)
        return Double(time.tv_sec) + Double(time.tv_nsec) / 1e9
    }

    private func seconds(since start: DispatchTime) -> Double { Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1e9 }
}
