import Foundation

enum PMSetOutputParser {
    static func policy(from output: String) throws -> SleepPolicy {
        for line in output.split(whereSeparator: \.isNewline) {
            let fields = line.split(whereSeparator: \.isWhitespace)
            guard fields.count == 2 else { continue }

            switch (fields[0], fields[1]) {
            case ("SleepDisabled", "0"), ("disablesleep", "0"):
                return .allowSystemSleep
            case ("SleepDisabled", "1"), ("disablesleep", "1"):
                return .preventSystemSleep
            default:
                continue
            }
        }

        throw SleepPolicyError.policyUnreadable
    }
}
