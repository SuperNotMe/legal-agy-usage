import Foundation
import os

enum AgyCLIError: Error, Equatable {
    case binaryNotFound
    case failed // 启动失败、超时、退出码非 0、输出无法解析；细节写在日志里。

    /// 显示给用户的文字。
    var message: String {
        switch self {
        case .binaryNotFound: "未找到 agy 命令"
        case .failed: "无法获取额度"
        }
    }
}

/// 运行本机已安装的 agy，读取剩余额度。agy 自己负责登录和联网，应用不接触凭据。
enum AgyCLI {
    private static let log = Logger(subsystem: "io.github.supernotme.agy-usage", category: "AgyCLI")
    private static let arguments = ["-p", "/usage", "--output-format", "json", "--print-timeout", "20s"]
    /// agy 自己有 20 秒超时；这里是兜底，防止它卡住不退出。
    private static let timeout = Duration.seconds(25)
    /// 正在运行的 agy。同一时刻最多一个，由 QuotaStore 保证。
    private static let running = OSAllocatedUnfairLock<Process?>(initialState: nil)

    /// 运行 `agy -p "/usage"`。任务被取消时终止 agy。
    static func fetchUsage() async -> Result<[String: QuotaEntry], AgyCLIError> {
        guard let binary = findBinary() else { return .failure(.binaryNotFound) }
        let output = await withTaskCancellationHandler {
            await run(binary)
        } onCancel: {
            cancelRunningProcess()
        }
        guard let output else { return .failure(.failed) }
        guard let quota = parseUsageOutput(output) else {
            log.error("无法解析 agy 的输出")
            return .failure(.failed)
        }
        return .success(quota)
    }

    /// 终止正在运行的 agy。可以在任意线程调用；没有 agy 在运行时什么也不做。
    static func cancelRunningProcess() {
        running.withLock { process in
            if process?.isRunning == true { process?.terminate() }
        }
    }

    /// 按固定顺序查找 agy：Homebrew、`/usr/local`、`~/.local`，然后是 PATH 中的目录。
    /// 从 Finder 或 Dock 启动的应用 PATH 很短，所以不能只靠 PATH。
    static func findBinary(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        path: String = ProcessInfo.processInfo.environment["PATH"] ?? "",
        isExecutable: (String) -> Bool = FileManager.default.isExecutableFile(atPath:)
    ) -> URL? {
        let directories = ["/opt/homebrew/bin", "/usr/local/bin", home.appending(path: ".local/bin").path]
            + path.split(separator: ":").map(String.init)
        return directories
            .map { URL(filePath: $0).appending(path: "agy") }
            .first { isExecutable($0.path) }
    }

    /// 返回 agy 的标准输出；agy 没有正常退出时返回 nil。
    private static func run(_ binary: URL) async -> Data? {
        let process = Process()
        process.executableURL = binary
        process.arguments = arguments
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        process.standardInput = FileHandle.nullDevice
        process.environment = environment()
        let outputPipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        do {
            try process.run()
        } catch {
            log.error("无法启动 agy：\(error)")
            return nil
        }
        running.withLock { $0 = process }
        let watchdog = Task {
            try await Task.sleep(for: timeout)
            cancelRunningProcess()
        }
        defer {
            watchdog.cancel()
            running.withLock { $0 = nil }
        }

        // 同时读完两个管道。只读其中一个时，另一个写满后 agy 会被卡住，永远不退出。
        async let output = readToEnd(outputPipe)
        async let errorOutput = readToEnd(errorPipe)
        let (outputData, errorData) = await (output, errorOutput)
        process.waitUntilExit()

        guard process.terminationReason == .exit, process.terminationStatus == 0 else {
            log.error("agy 异常退出，状态 \(process.terminationStatus)：\(String(decoding: errorData, as: UTF8.self))")
            return nil
        }
        return outputData
    }

    /// 在后台线程读管道，不占用 Swift 并发的线程池。
    private static func readToEnd(_ pipe: Pipe) async -> Data {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                continuation.resume(returning: pipe.fileHandleForReading.readDataToEndOfFile())
            }
        }
    }

    /// 继承当前环境，并补上 Homebrew 的目录。`AGY_USAGE_REFRESHING` 供钩子脚本识别并跳过，避免递归触发。
    private static func environment() -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = [environment["PATH"], "/opt/homebrew/bin", "/usr/local/bin"]
            .compactMap { $0 }
            .joined(separator: ":")
        environment["AGY_USAGE_REFRESHING"] = "1"
        return environment
    }
}
