import Foundation

struct ShellResult {
    let output: String
    let exitCode: Int32
}

enum Shell {
    @discardableResult
    static func run(_ command: String, arguments: [String] = []) -> ShellResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: command)
        process.arguments = arguments

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        do {
            try process.run()
        } catch {
            return ShellResult(output: error.localizedDescription, exitCode: -1)
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let output = String(data: data, encoding: .utf8) ?? ""
        process.waitUntilExit()
        return ShellResult(output: output.trimmingCharacters(in: .whitespacesAndNewlines), exitCode: process.terminationStatus)
    }

    /// Run a shell script with administrator privileges via osascript
    @discardableResult
    static func runPrivileged(script: String) -> ShellResult {
        let escaped = script
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let osascript = "do shell script \"\(escaped)\" with administrator privileges"
        let result = run("/usr/bin/osascript", arguments: ["-e", osascript])
        return result
    }
}
