import AppKit
import Observation

/// 额度数据的来源。有两个互不相干的时钟：
/// - 拉取时钟：按设置的间隔运行 `agy -p "/usage"`，也可以手动触发。
/// - 显示时钟：每 60 秒用内存中的数据重算倒计时和更新时间，不运行 agy。
/// 最近一次拉取的结果存成额度文件，下次启动时先用它显示，不会出现空白。
@MainActor
@Observable
final class QuotaStore {
    static let directory = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Application Support/agy-usage")
    static let file = directory.appending(path: "quota.json")

    private(set) var groups: [QuotaGroup] = []
    private(set) var updatedAgo: String? // 例：12分钟前更新；从未拉取成功时没有
    private(set) var isRefreshing = false
    private(set) var errorMessage: String? // 最近一次拉取失败的原因；成功后清除，已有数据保留

    @ObservationIgnored private var entries: [String: QuotaEntry] = [:]
    @ObservationIgnored private var updatedAt: Date?
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var refreshClock: Task<Void, Never>?
    @ObservationIgnored private var displayClock: Task<Void, Never>?
    @ObservationIgnored private var intervalObservation: NSKeyValueObservation?
    @ObservationIgnored private var wakeObserver: NSObjectProtocol?

    init() {
        loadCache()
        render()
        refresh()
        startRefreshClock()
        startDisplayClock()

        // 回调可能不在主线程。
        intervalObservation = UserDefaults.standard.observe(\.refreshIntervalMinutes) { [weak self] _, _ in
            Task { @MainActor in self?.startRefreshClock() }
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshIfStale() }
        }
    }

    /// 运行 agy 拉取最新额度。正在拉取时忽略。
    func refresh() {
        guard !isRefreshing else { return }
        isRefreshing = true
        refreshTask = Task {
            let result = await AgyCLI.fetchUsage()
            isRefreshing = false
            switch result {
            case .success(let quota):
                entries = quota
                updatedAt = .now
                errorMessage = nil
                render()
                saveCache()
            case .failure(let error):
                errorMessage = error.message
            }
        }
    }

    /// 应用退出前调用：停掉所有定时任务，并终止正在运行的 agy，避免它变成孤儿进程。
    func stop() {
        refreshClock?.cancel()
        displayClock?.cancel()
        refreshTask?.cancel()
        intervalObservation = nil
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        AgyCLI.cancelRunningProcess()
    }

    // MARK: - 时钟

    /// 重新开始计时：旧的等待作废，按当前设置的间隔重新等。
    private func startRefreshClock() {
        refreshClock?.cancel()
        refreshClock = Task { [weak self] in
            while let interval = self?.refreshInterval {
                do { try await Task.sleep(for: .seconds(interval)) } catch { return }
                self?.refresh()
            }
        }
    }

    private func startDisplayClock() {
        displayClock = Task { [weak self] in
            while true {
                do { try await Task.sleep(for: .seconds(60)) } catch { return }
                guard let self else { return }
                render()
            }
        }
    }

    private var refreshInterval: TimeInterval {
        RefreshInterval.seconds(minutes: UserDefaults.standard.refreshIntervalMinutes)
    }

    /// 从睡眠中唤醒后，数据已经过期（或从未拉取成功）时立即拉取。
    private func refreshIfStale() {
        if let updatedAt, Date.now.timeIntervalSince(updatedAt) < refreshInterval { return }
        refresh()
    }

    // MARK: - 显示和缓存

    // 倒计时和更新时间按当前时间现算，所以即使数据没变也要定时重算。
    private func render() {
        let now = Date.now
        groups = buildGroups(entries, now: now)
        updatedAgo = updatedAt.map { updatedAgoText(from: $0, now: now) }
    }

    private func loadCache() {
        guard let file = (try? Data(contentsOf: Self.file)).flatMap(parseQuotaFile) else { return }
        entries = file.quota
        updatedAt = file.updatedAt.flatMap { try? Date($0, strategy: .iso8601) }
    }

    private func saveCache() {
        guard let updatedAt, let data = encodeQuotaFile(quota: entries, updatedAt: updatedAt) else { return }
        try? FileManager.default.createDirectory(at: Self.directory, withIntermediateDirectories: true)
        try? data.write(to: Self.file, options: .atomic)
    }
}
