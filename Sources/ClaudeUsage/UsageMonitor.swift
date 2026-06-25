import Foundation

// MARK: - API response types

struct UsageResponse: Decodable {
    let fiveHour:   Window?
    let sevenDay:   Window?
    let extraUsage: ExtraUsage?

    enum CodingKeys: String, CodingKey {
        case fiveHour   = "five_hour"
        case sevenDay   = "seven_day"
        case extraUsage = "extra_usage"
    }

    struct Window: Decodable {
        let utilization: Double?
        let resetsAt:    String?
        enum CodingKeys: String, CodingKey {
            case utilization
            case resetsAt = "resets_at"
        }
    }

    struct ExtraUsage: Decodable {
        let isEnabled:    Bool?
        let usedCredits:  Double?
        let monthlyLimit: Double?
        enum CodingKeys: String, CodingKey {
            case isEnabled    = "is_enabled"
            case usedCredits  = "used_credits"
            case monthlyLimit = "monthly_limit"
        }
    }
}

// MARK: - Observable model

@MainActor
final class UsageMonitor: ObservableObject {
    @Published var sessionPct: Int       = 0
    @Published var weeklyPct:  Int       = 0
    @Published var sessionResetsAt: Date?
    @Published var weeklyResetsAt:  Date?
    @Published var creditsEnabled: Bool  = false
    @Published var usedCredits:    Double?
    @Published var creditLimit:    Double?
    @Published var lastUpdated: Date?
    @Published var isLoading:   Bool     = false
    @Published var errorMessage: String?

    private var timer: Timer?

    var menubarTitle: String {
        guard lastUpdated != nil else { return "✳" }
        return "✳ \(sessionPct)%" + (sessionPct >= 80 ? " ⚠" : "")
    }

    init() {
        scheduleTimer()
        Task { await refresh() }
    }

    func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        do {
            let cookies = try CookieStore.loadClaude()
            guard let orgId      = cookies["lastActiveOrg"], !orgId.isEmpty,
                  let sessionKey = cookies["sessionKey"],    !sessionKey.isEmpty
            else {
                errorMessage = "No session cookies — is Claude.app installed and logged in?"
                isLoading = false
                return
            }
            let deviceId = cookies["anthropic-device-id"] ?? ""
            let usage = try await fetchUsage(orgId: orgId, sessionKey: sessionKey, deviceId: deviceId)
            apply(usage)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    // MARK: - Private

    private func apply(_ r: UsageResponse) {
        sessionPct      = Int(r.fiveHour?.utilization ?? 0)
        weeklyPct       = Int(r.sevenDay?.utilization ?? 0)
        sessionResetsAt = parseISO(r.fiveHour?.resetsAt)
        weeklyResetsAt  = parseISO(r.sevenDay?.resetsAt)
        creditsEnabled  = r.extraUsage?.isEnabled ?? false
        usedCredits     = r.extraUsage?.usedCredits
        creditLimit     = r.extraUsage?.monthlyLimit
        lastUpdated     = Date()
        errorMessage    = nil
    }

    private func fetchUsage(orgId: String, sessionKey: String, deviceId: String) async throws -> UsageResponse {
        let url = URL(string: "https://claude.ai/api/organizations/\(orgId)/usage")!
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.setValue("sessionKey=\(sessionKey); anthropic-device-id=\(deviceId)", forHTTPHeaderField: "Cookie")
        req.setValue("application/json",                                           forHTTPHeaderField: "Accept")
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)",           forHTTPHeaderField: "User-Agent")
        req.setValue("https://claude.ai/",                                         forHTTPHeaderField: "Referer")
        let (data, _) = try await URLSession.shared.data(for: req)
        return try JSONDecoder().decode(UsageResponse.self, from: data)
    }

    private func scheduleTimer() {
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            Task { await self?.refresh() }
        }
    }

    private func parseISO(_ str: String?) -> Date? {
        guard let str else { return nil }
        let withFrac = ISO8601DateFormatter()
        withFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return withFrac.date(from: str) ?? ISO8601DateFormatter().date(from: str)
    }
}
