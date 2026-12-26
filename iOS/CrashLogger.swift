import Foundation
import UIKit

/// 记录崩溃日志到 Documents/CrashLogs，只保留最近 7 天。
final class CrashLogger {
    static let shared = CrashLogger()
    let directory: URL
    private let retention: TimeInterval = 7 * 24 * 3600

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        directory = docs.appendingPathComponent("CrashLogs", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        cleanupOld()
    }

    func install() {
        NSSetUncaughtExceptionHandler { exception in
            let info = """
            Time: \(Date())
            Type: Exception
            Name: \(exception.name.rawValue)
            Reason: \(exception.reason ?? "-")
            UserInfo: \(String(describing: exception.userInfo))
            CallStack:
            \(exception.callStackSymbols.joined(separator: "\n"))
            """
            _ = CrashLogger.shared.save(info)
        }
        let signals: [Int32] = [SIGABRT, SIGILL, SIGSEGV, SIGFPE, SIGBUS, SIGTRAP]
        for sig in signals {
            signal(sig) { s in
                let info = """
                Time: \(Date())
                Type: Signal \(s)
                CallStack:
                \(Thread.callStackSymbols.joined(separator: "\n"))
                """
                _ = CrashLogger.shared.save(info)
                signal(s, SIG_DFL)
                raise(s)
            }
        }
    }

    @discardableResult
    func save(_ text: String) -> URL? {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyyMMdd-HHmmss"
        let name = "crash-\(fmt.string(from: Date())).log"
        let url = directory.appendingPathComponent(name)
        let header = "App: LLMChat \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")\niOS: \(UIDevice.current.systemVersion)\nDevice: \(UIDevice.current.model)\n"
        do {
            try (header + text).data(using: .utf8)?.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    func logFiles() -> [URL] {
        cleanupOld()
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return files
            .filter { $0.pathExtension == "log" }
            .sorted { a, b in
                let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return da > db
            }
    }

    func cleanupOld() {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        let cutoff = Date().addingTimeInterval(-retention)
        for f in files {
            let d = (try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            if d < cutoff { try? FileManager.default.removeItem(at: f) }
        }
    }

    func deleteAll() {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for f in files { try? FileManager.default.removeItem(at: f) }
    }
}
