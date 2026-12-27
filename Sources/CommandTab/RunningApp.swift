import AppKit

extension NSRunningApplication {
    private static var found: [String: pid_t] = [:]

    /// The process that owns the app's windows. macOS reports -1 for an app whose launcher replaced itself
    /// with another program, such as Steam and Emacs; its process is then looked up by that program.
    var pid: pid_t {
        let reported = processIdentifier
        guard reported == -1, let path = executableURL?.path else { return reported }
        if let pid = Self.found[path], Self.path(of: pid) == path { return pid }
        let pid = Self.processes().first { Self.path(of: $0) == path } ?? reported
        Self.found[path] = pid
        return pid
    }

    private static func processes() -> [pid_t] {
        var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        return Array(pids.prefix(max(0, Int(count))))
    }

    private static func path(of pid: pid_t) -> String? {
        var buffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        return length > 0 ? String(decoding: buffer.prefix(Int(length)), as: UTF8.self) : nil
    }
}
