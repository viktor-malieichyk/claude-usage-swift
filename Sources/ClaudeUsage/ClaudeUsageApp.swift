import SwiftUI
import Darwin

// Keep lock fd alive for the process lifetime (not closed by ARC)
private var _lockFd: Int32 = -1

@main
struct ClaudeUsageApp: App {
    @StateObject private var monitor = UsageMonitor()

    init() {
        // Single-instance enforcement: first launch wins the exclusive lock
        let path = "/tmp/com.viktor.claude-usage-bar.lock"
        _lockFd = open(path, O_CREAT | O_RDWR, 0o644)
        if _lockFd < 0 || flock(_lockFd, LOCK_EX | LOCK_NB) != 0 {
            exit(0)
        }
    }

    var body: some Scene {
        MenuBarExtra {
            MenuView()
                .environmentObject(monitor)
        } label: {
            Text(monitor.menubarTitle)
        }
        .menuBarExtraStyle(.menu)
    }
}
