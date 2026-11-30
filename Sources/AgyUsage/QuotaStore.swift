import Foundation
import Observation

/// 读取额度文件，文件变化或每过 60 秒重新计算显示值。不启动 agy，不访问网络。
@MainActor
@Observable
final class QuotaStore {
    static let directory = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Application Support/agy-usage")
    static let file = directory.appending(path: "quota.json")

    private(set) var groups: [QuotaGroup] = []
    private(set) var updatedAgo: String? // 例：12分钟前更新；文件里没有 updated_at 时没有

    @ObservationIgnored private var directoryWatcher: DispatchSourceFileSystemObject?

    init() {
        reload()
        // 倒计时和更新时间按当前时间现算，所以即使文件没变也要定时刷新。
        Task { [weak self] in
            while true {
                try? await Task.sleep(for: .seconds(60))
                guard let self else { return }
                reload()
            }
        }
    }

    private func reload() {
        watchDirectoryIfNeeded()
        let file = (try? Data(contentsOf: Self.file)).flatMap(parseQuotaFile)
        let now = Date.now
        groups = file.map { buildGroups($0.quota, now: now) } ?? []
        let updatedAt = file?.updatedAt.flatMap { try? Date($0, strategy: .iso8601) }
        updatedAgo = updatedAt.map { updatedAgoText(from: $0, now: now) }
    }

    // 钩子脚本先写临时文件再改名覆盖，文件的 inode 会变，所以监听目录而不是文件。
    // 目录还不存在时（从未运行过 agy）先不监听，下一次定时刷新再试。
    private func watchDirectoryIfNeeded() {
        guard directoryWatcher == nil else { return }
        let descriptor = open(Self.directory.path, O_EVTONLY)
        guard descriptor >= 0 else { return }

        let watcher = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
        watcher.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.reload() }
        }
        watcher.setCancelHandler { close(descriptor) }
        watcher.resume()
        directoryWatcher = watcher
    }
}
