import Foundation
import os

/// 記錄從行程啟動到各階段花了多久（Console 用 subsystem com.weiwei.omnidex、category launch 看）
enum LaunchTimer {
    private static let log = Logger(subsystem: "com.weiwei.omnidex", category: "launch")
    private static var marked: Set<String> = []
    private static let lock = NSLock()

    /// 行程啟動的時間（核心記錄的）
    private static let processStart: Date = {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0 else { return .now }
        let t = info.kp_proc.p_un.__p_starttime
        return Date(timeIntervalSince1970: Double(t.tv_sec) + Double(t.tv_usec) / 1_000_000)
    }()

    /// 每個階段只記第一次
    static func mark(_ stage: String) {
        lock.lock()
        let first = marked.insert(stage).inserted
        lock.unlock()
        guard first else { return }
        let ms = Int(Date.now.timeIntervalSince(processStart) * 1000)
        log.info("launch: \(stage, privacy: .public) at \(ms, privacy: .public) ms")
    }
}
