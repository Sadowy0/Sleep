import Foundation

enum PMSetOutputParser {
    static func policy(from output: String) throws -> SleepPolicy {
        for line in output.split(whereSeparator: \.isNewline) {
            let fields = line.split(whereSeparator: \.isWhitespace)
            guard fields.count >= 2 else { continue }

            let key = fields[0].trimmingCharacters(in: CharacterSet(charactersIn: ":"))
            let value = fields[1]

            if key.caseInsensitiveCompare("SleepDisabled") == .orderedSame ||
                key.caseInsensitiveCompare("disablesleep") == .orderedSame {
                switch value {
                case "0":
                    return .allowSystemSleep
                case "1":
                    return .preventSystemSleep
                default:
                    continue
                }
            }
        }

        throw SleepPolicyError.policyUnreadable
    }
}
