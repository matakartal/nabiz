// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Foundation

/// Runs developer tools (git, xcrun, docker, brew) with the login shell's PATH, off the main actor.
enum Shell {
    struct Result: Sendable {
        let status: Int32
        let output: String
        var ok: Bool { status == 0 }
    }

    /// The login shell's PATH (Homebrew, ~/.local, npm globals live there, not in an app's PATH). Read once.
    static let path: String = {
        let fallback = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:\(NSHomeDirectory())/.local/bin"
        let found = run("/bin/zsh", ["-lc", "print -r -- $PATH"], usePath: false, timeout: 5)
        let login = found.ok ? found.output.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        return login.isEmpty ? fallback : login + ":" + fallback
    }()

    /// The full path of a command on the login PATH, or nil when it isn't installed.
    static func which(_ command: String) -> String? {
        if command.hasPrefix("/") { return FileManager.default.isExecutableFile(atPath: command) ? command : nil }
        for dir in path.split(separator: ":") {
            let candidate = "\(dir)/\(command)"
            if FileManager.default.isExecutableFile(atPath: candidate) { return candidate }
        }
        return nil
    }

    /// Blocking. `executable` is a path or a command name on the login PATH. Stops it after `timeout` seconds
    /// (`.infinity` waits as long as it runs).
    @discardableResult
    static func run(_ executable: String, _ arguments: [String], in folder: String? = nil, usePath: Bool = true,
                    timeout: TimeInterval = 30, stderr: Bool = false) -> Result {
        let resolved = executable.hasPrefix("/") ? executable : (which(executable) ?? "/usr/bin/env")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: resolved)
        process.arguments = resolved == "/usr/bin/env" ? [executable] + arguments : arguments
        if let folder { process.currentDirectoryURL = URL(fileURLWithPath: folder) }
        var environment = ProcessInfo.processInfo.environment
        if usePath { environment["PATH"] = path }
        environment["GIT_TERMINAL_PROMPT"] = "0"
        environment["GIT_OPTIONAL_LOCKS"] = "0"
        process.environment = environment
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = stderr ? pipe : FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        // Read as it comes instead of waiting for the end: a helper the tool started can keep the pipe open long
        // after the tool itself has gone, and that must not hold us.
        let output = OutputBuffer()
        let reader = pipe.fileHandleForReading
        reader.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                output.finish()
            } else {
                output.append(chunk)
            }
        }
        // Only the tool's name is logged, never its arguments: they can hold paths, names or text.
        let tool = URL(fileURLWithPath: resolved == "/usr/bin/env" ? executable : resolved).lastPathComponent
        do {
            try process.run()
        } catch {
            reader.readabilityHandler = nil
            Log.shell.error("\(tool, privacy: .public) couldn't start: \(error.localizedDescription, privacy: .public)")
            return Result(status: -1, output: "")
        }
        if !wait(exited, timeout) {
            // Ask politely first; a tool that ignores it (or is stuck in the kernel) is killed.
            Log.shell.error("\(tool, privacy: .public) still running after \(timeout, format: .fixed(precision: 1))s, stopping it")
            process.terminate()
            if !wait(exited, 2) {
                Log.shell.error("\(tool, privacy: .public) ignored the stop, killing it")
                kill(process.processIdentifier, SIGKILL)
                _ = wait(exited, 2)
            }
        }
        _ = output.waitForEnd(seconds: 1)
        reader.readabilityHandler = nil
        let status = process.isRunning ? -1 : process.terminationStatus
        return Result(status: status, output: String(decoding: output.data, as: UTF8.self))
    }

    /// True when the semaphore was signalled before the time ran out.
    private static func wait(_ semaphore: DispatchSemaphore, _ seconds: TimeInterval) -> Bool {
        guard seconds.isFinite else { semaphore.wait(); return true }
        return semaphore.wait(timeout: .now() + max(0, seconds)) == .success
    }

    /// A command's output, filled from the pipe's own queue and read once it ends (or we stop waiting).
    private final class OutputBuffer: @unchecked Sendable {
        private let lock = NSLock()
        private var buffer = Data()
        private let ended = DispatchSemaphore(value: 0)

        func append(_ chunk: Data) { lock.withLock { buffer.append(chunk) } }
        func finish() { ended.signal() }
        func waitForEnd(seconds: TimeInterval) -> Bool { ended.wait(timeout: .now() + seconds) == .success }
        var data: Data { lock.withLock { buffer } }
    }

    /// Async form for the main actor.
    static func runAsync(_ executable: String, _ arguments: [String], in folder: String? = nil, timeout: TimeInterval = 30,
                         stderr: Bool = false) async -> Result {
        await Task.detached(priority: .userInitiated) { run(executable, arguments, in: folder, timeout: timeout, stderr: stderr) }.value
    }

    /// Single-quoted for zsh.
    static func quote(_ text: String) -> String { "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'" }
}

/// Opens Terminal in a folder, optionally running a command there, without asking for Automation permission:
/// a small `.command` file that Terminal runs and then leaves a shell open.
@MainActor
enum TerminalLauncher {
    static func open(_ folder: String, run command: String? = nil, title: String? = nil) {
        guard let command else {
            NSWorkspace.shared.open([URL(fileURLWithPath: folder)], withApplicationAt: terminalURL, configuration: NSWorkspace.OpenConfiguration())
            return
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("NabizTerminal", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("\(UUID().uuidString.prefix(8)).command")
        var script = "#!/bin/zsh -l\n"
        if let title { script += "printf '\\e]0;%s\\a' \(Shell.quote(title))\n" }
        script += "cd \(Shell.quote(folder)) || exit 1\nrm -f \(Shell.quote(file.path))\n\(command)\nexec zsh -l\n"
        guard (try? script.write(to: file, atomically: true, encoding: .utf8)) != nil else { return }
        chmod(file.path, 0o700)
        NSWorkspace.shared.open([file], withApplicationAt: terminalURL, configuration: NSWorkspace.OpenConfiguration())
    }

    private static var terminalURL: URL {
        // Terminal runs a .command file as a script; other terminals open it as text.
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") ?? URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
    }
}
