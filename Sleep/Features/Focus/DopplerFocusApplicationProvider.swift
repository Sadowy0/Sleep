import Foundation

struct DopplerFocusApplicationProvider: Sendable {
    enum ProviderError: Error, Sendable {
        case unavailable
        case noApplications
    }

    static let instancesURL = URL(fileURLWithPath: "/Applications/Doppler/Instances")

    func loadTarget(completion: @escaping @MainActor @Sendable (Result<FocusApplicationTarget, ProviderError>) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            let result: Result<FocusApplicationTarget, ProviderError>
            if !Self.isDirectory(Self.instancesURL) {
                result = .failure(.unavailable)
            } else if let target = Self.target(in: Self.instancesURL) {
                result = .success(target)
            } else {
                result = .failure(.noApplications)
            }
            DispatchQueue.main.async { completion(result) }
        }
    }

    static func target(in instancesURL: URL) -> FocusApplicationTarget? {
        var applications: [String: String] = [:]
        for instanceURL in directories(in: instancesURL) {
            let applicationRoots = [
                instanceURL.appendingPathComponent("Applications", isDirectory: true),
                instanceURL.appendingPathComponent("Browser/Application", isDirectory: true),
                instanceURL.appendingPathComponent("terminal-app", isDirectory: true)
            ]
            for applicationRoot in applicationRoots {
                for appURL in applicationBundles(in: applicationRoot) {
                    guard let bundleIdentifier = bundleIdentifier(at: appURL) else { continue }
                    applications[appURL.standardizedFileURL.path] = bundleIdentifier
                }
            }
        }

        let paths = applications.keys.sorted()
        let bundleIdentifiers = Set(applications.values).sorted()
        guard let primaryIdentifier = bundleIdentifiers.first else { return nil }
        return FocusApplicationTarget(
            bundleIdentifier: primaryIdentifier,
            displayName: "Doppler",
            bundleIdentifiers: bundleIdentifiers,
            applicationPaths: paths,
            dopplerInstanceApplicationsRootPath: instancesURL.standardizedFileURL.path
        )
    }

    private static func directories(in url: URL) -> [URL] {
        guard isDirectory(url),
              let children = try? FileManager.default.contentsOfDirectory(
                  at: url,
                  includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                  options: [.skipsHiddenFiles]
              ) else { return [] }
        return children.filter(isDirectory)
    }

    private static func isDirectory(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]) else {
            return false
        }
        return values.isDirectory == true && values.isSymbolicLink != true
    }

    private static func applicationBundles(in applicationsURL: URL) -> [URL] {
        guard isDirectory(applicationsURL) else { return [] }
        guard let enumerator = FileManager.default.enumerator(
            at: applicationsURL,
            includingPropertiesForKeys: [.isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        var applications: [URL] = []
        while let url = enumerator.nextObject() as? URL {
            if (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true {
                enumerator.skipDescendants()
            } else if url.pathExtension == "app" {
                applications.append(url)
                enumerator.skipDescendants()
            }
        }
        return applications
    }

    private static func bundleIdentifier(at appURL: URL) -> String? {
        let infoURL = appURL.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: infoURL),
              let value = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let info = value as? [String: Any],
              let bundleIdentifier = info["CFBundleIdentifier"] as? String,
              bundleIdentifier.contains("."),
              bundleIdentifier.unicodeScalars.allSatisfy({
                  !CharacterSet.controlCharacters.contains($0)
                      && !CharacterSet.whitespaces.contains($0)
              }) else { return nil }
        return bundleIdentifier
    }
}
