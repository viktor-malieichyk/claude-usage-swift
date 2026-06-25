import SwiftUI

struct MenuView: View {
    @EnvironmentObject var monitor: UsageMonitor

    var body: some View {
        Group {
            // ── Session ──────────────────────────────────────────────────────
            Button("Session (5h)   \(blockBar(monitor.sessionPct))  \(monitor.sessionPct)%") {
                guard let d = monitor.sessionResetsAt else { return }
                addCalendarReminder(title: "Claude session resets (5h)", date: d)
            }
            .disabled(monitor.sessionResetsAt == nil)

            if let d = monitor.sessionResetsAt {
                Button("  📅  Resets \(relative(d))  ·  \(absolute(d))") {
                    addCalendarReminder(title: "Claude session resets (5h)", date: d)
                }
            }

            Divider()

            // ── Weekly ───────────────────────────────────────────────────────
            Button("Weekly · all models   \(blockBar(monitor.weeklyPct))  \(monitor.weeklyPct)%") {
                guard let d = monitor.weeklyResetsAt else { return }
                addCalendarReminder(title: "Claude weekly limit resets", date: d)
            }
            .disabled(monitor.weeklyResetsAt == nil)

            if let d = monitor.weeklyResetsAt {
                Button("  📅  Resets \(relative(d))  ·  \(absolute(d))") {
                    addCalendarReminder(title: "Claude weekly limit resets", date: d)
                }
            }

            Divider()

            // ── Footer ───────────────────────────────────────────────────────
            if monitor.creditsEnabled, let used = monitor.usedCredits {
                let cap = monitor.creditLimit.map { " / $\(String(format: "%.2f", $0))" } ?? ""
                Button("Usage credits: $\(String(format: "%.2f", used))\(cap)") {
                    NSWorkspace.shared.open(URL(string: "https://claude.ai/settings/billing")!)
                }
            } else {
                Button("Usage credits: off") {
                    NSWorkspace.shared.open(URL(string: "https://claude.ai/settings/billing")!)
                }
            }

            if let err = monitor.errorMessage {
                Text("⚠ \(err)")
            } else if let updated = monitor.lastUpdated {
                Button("Updated \(updated.formatted(date: .omitted, time: .shortened))") {
                    Task { await monitor.refresh() }
                }
                .disabled(monitor.isLoading)
            }

            Divider()

            // ── Actions ──────────────────────────────────────────────────────
            Button("Open Claude.ai Usage") {
                NSWorkspace.shared.open(URL(string: "https://claude.ai/settings/usage")!)
            }
            Button(monitor.isLoading ? "Refreshing…" : "Refresh") {
                Task { await monitor.refresh() }
            }
            .disabled(monitor.isLoading)

            Divider()
            Button("Quit") { NSApp.terminate(nil) }
        }
        .onAppear {
            Task { await monitor.refresh() }
        }
    }

    // MARK: - Calendar (.ics)

    private func addCalendarReminder(title: String, date: Date) {
        let ics = makeICS(title: title, date: date)
        let tmp = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("claude-reminder-\(UUID().uuidString).ics")
        guard (try? ics.write(to: tmp, atomically: true, encoding: .utf8)) != nil else { return }
        NSWorkspace.shared.open(tmp)
    }

    private func makeICS(title: String, date: Date) -> String {
        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        df.timeZone = TimeZone(abbreviation: "UTC")
        let start = df.string(from: date)
        let end   = df.string(from: date.addingTimeInterval(300))
        let uid   = UUID().uuidString
        return """
        BEGIN:VCALENDAR
        VERSION:2.0
        PRODID:-//Claude Usage//EN
        BEGIN:VEVENT
        UID:\(uid)
        DTSTART:\(start)
        DTEND:\(end)
        SUMMARY:\(title)
        DESCRIPTION:Claude API limit resets — you can resume full-speed usage.
        BEGIN:VALARM
        ACTION:DISPLAY
        DESCRIPTION:\(title)
        TRIGGER:-PT0M
        END:VALARM
        BEGIN:VALARM
        ACTION:DISPLAY
        DESCRIPTION:\(title) in 10 minutes
        TRIGGER:-PT10M
        END:VALARM
        END:VEVENT
        END:VCALENDAR
        """
    }

    // MARK: - Helpers

    private func blockBar(_ pct: Int, width: Int = 10) -> String {
        let filled = max(0, min(width, Int(Double(pct) / 100 * Double(width))))
        return String(repeating: "▓", count: filled) + String(repeating: "▁", count: width - filled)
    }

    private func barColor(_ pct: Int) -> Color {
        pct >= 90 ? .red : pct >= 75 ? .orange : .green
    }

    private func relative(_ date: Date) -> String {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f.localizedString(for: date, relativeTo: Date())
    }

    private func absolute(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).hour().minute())
    }
}
