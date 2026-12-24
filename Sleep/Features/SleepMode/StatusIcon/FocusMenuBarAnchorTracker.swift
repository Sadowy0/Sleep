import AppKit
import ApplicationServices
import Foundation

struct FocusMenuBarAnchorSnapshot: Equatable, Sendable {
    var placement: SleepMenuBarBadgePlacement = .focus
    let hostRunning: Bool
    let accessibilityTrusted: Bool
    let focusSlotAXRects: [CGRect]
    var glyph: FocusMenuBarGlyph = .unknown
    var detectedSymbolName: String? = nil
    var onScreenMenuBarAXRects: [CGRect]? = nil
    var focusDatabaseAccessDenied: Bool = false
    var focusDatabaseStatus: String = "unused"
}

/// Read-only Accessibility probe for macOS system Focus or Battery menu-bar icon bounds.
/// Prefers `com.apple.MenuBarAgent` (macOS 27+) and falls back to `com.apple.controlcenter`.
enum FocusMenuBarAnchorTracker {
    private static let hostBundleIdentifiers = [
        "com.apple.MenuBarAgent",
        "com.apple.controlcenter"
    ]
    private static let focusIdentifier = "com.apple.menuextra.focusmode"
    private static let batteryIdentifier = "com.apple.menuextra.battery"
    private static let elementTimeout: Float = 0.15
    private static let maxTraversalDepth = 3
    private static let maxVisitedNodes = 80
    // Protected by probeLock because probes run on a single serial background queue.
    nonisolated(unsafe) private static var cachedElement: AXUIElement?
    nonisolated(unsafe) private static var cachedHostPID: pid_t = 0
    nonisolated(unsafe) private static var cachedIdentifier = ""
    nonisolated(unsafe) private static var cachedAssertionsMTime: Date?
    nonisolated(unsafe) private static var cachedActiveModeID: String?
    nonisolated(unsafe) private static var cachedAssertionsReadable = true
    nonisolated(unsafe) private static var cachedAssertionsRetryAfter: Date = .distantPast
    nonisolated(unsafe) private static var cachedAssertionsStatus = "unused"
    nonisolated(unsafe) private static var cachedModesMTime: Date?
    nonisolated(unsafe) private static var cachedModeMap: [String: (symbol: String, name: String)] = [:]
    private static let probeLock = NSLock()

    static func invalidateDatabaseCache() {
        probeLock.lock()
        cachedAssertionsMTime = nil; cachedAssertionsRetryAfter = .distantPast; cachedModesMTime = nil
        probeLock.unlock()
    }

    static func invalidateAnchorCache() { clearCache() }

    static func probe(placement: SleepMenuBarBadgePlacement = .focus) -> FocusMenuBarAnchorSnapshot {
        let targetIdentifier = placement == .battery ? batteryIdentifier : focusIdentifier
        let menuBarRects = onScreenMenuBarAXRects()
        let hostApps = hostBundleIdentifiers.flatMap { identifier in
            NSRunningApplication.runningApplications(withBundleIdentifier: identifier).filter { !$0.isTerminated }
        }
        guard !hostApps.isEmpty else {
            clearCache()
            return FocusMenuBarAnchorSnapshot(placement: placement, hostRunning: false, accessibilityTrusted: AXIsProcessTrusted(), focusSlotAXRects: [], onScreenMenuBarAXRects: menuBarRects)
        }
        guard AXIsProcessTrusted() else {
            clearCache()
            return FocusMenuBarAnchorSnapshot(placement: placement, hostRunning: true, accessibilityTrusted: false, focusSlotAXRects: [], onScreenMenuBarAXRects: menuBarRects)
        }
        if let cached = readCachedRect(validHostPIDs: Set(hostApps.map(\.processIdentifier)), expectedIdentifier: targetIdentifier, placement: placement) {
            return FocusMenuBarAnchorSnapshot(placement: placement, hostRunning: true, accessibilityTrusted: true, focusSlotAXRects: [cached.rect], glyph: cached.glyph, detectedSymbolName: cached.symbolName, onScreenMenuBarAXRects: menuBarRects, focusDatabaseAccessDenied: cached.dbDenied, focusDatabaseStatus: cached.dbStatus)
        }
        var rects: [CGRect] = []
        var resolved: (glyph: FocusMenuBarGlyph, symbolName: String?, dbDenied: Bool, dbStatus: String) = (.unknown, nil, false, "unused")
        for app in hostApps {
            if let found = menuExtraItem(for: app.processIdentifier, identifier: targetIdentifier) {
                cache(element: found.element, hostPID: app.processIdentifier, identifier: targetIdentifier)
                rects.append(found.rect)
                if placement == .focus { resolved = focusGlyph(for: found.element) }
                break
            }
        }
        if rects.isEmpty { clearCache() }
        return FocusMenuBarAnchorSnapshot(placement: placement, hostRunning: true, accessibilityTrusted: true, focusSlotAXRects: rects, glyph: resolved.glyph, detectedSymbolName: resolved.symbolName, onScreenMenuBarAXRects: menuBarRects, focusDatabaseAccessDenied: resolved.dbDenied, focusDatabaseStatus: resolved.dbStatus)
    }

    static func onScreenMenuBarAXRects() -> [CGRect]? {
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]],
              !windows.isEmpty else { return nil }
        return windows.compactMap { window in
            let owner = (window[kCGWindowOwnerName as String] as? String) ?? ""
            guard owner == "Window Server" || owner == "MenuBarAgent",
                  (window[kCGWindowLayer as String] as? Int) == 24,
                  ((window[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 0) > 0.01,
                  let bounds = window[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                  rect.height >= 15, rect.height <= 64, rect.width >= 100 else {
                return nil
            }
            return rect
        }
    }

    private static func readCachedRect(
        validHostPIDs: Set<pid_t>,
        expectedIdentifier: String,
        placement: SleepMenuBarBadgePlacement
    ) -> (rect: CGRect, glyph: FocusMenuBarGlyph, symbolName: String?, dbDenied: Bool, dbStatus: String)? {
        probeLock.lock()
        let element = cachedElement
        let pid = cachedHostPID
        let identifier = cachedIdentifier
        probeLock.unlock()
        guard let element, validHostPIDs.contains(pid), identifier == expectedIdentifier else { return nil }
        AXUIElementSetMessagingTimeout(element, elementTimeout)
        guard stringAttribute(element, kAXIdentifierAttribute as CFString) == expectedIdentifier,
              let rect = rectAttribute(element),
              rect.width > 4, rect.width < 120, rect.height > 4, rect.height < 60 else {
            clearCache()
            return nil
        }
        guard placement == .focus else { return (rect, .unknown, nil, false, "battery") }
        let resolved = focusGlyph(for: element)
        return (rect, resolved.glyph, resolved.symbolName, resolved.dbDenied, resolved.dbStatus)
    }

    private static func focusGlyph(
        for element: AXUIElement
    ) -> (glyph: FocusMenuBarGlyph, symbolName: String?, dbDenied: Bool, dbStatus: String) {
        let info = glyphInfo(for: element)
        let axGlyph = FocusMenuBarGlyph.resolve(labels: info.labels)
        if axGlyph != .unknown { return (axGlyph, axGlyph.rawValue, false, "ax") }
        var childrenValue: AnyObject?
        if AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childrenValue) == .success,
           let children = childrenValue as? [AXUIElement] {
            for child in children.prefix(4) {
                AXUIElementSetMessagingTimeout(child, elementTimeout)
                let childGlyph = FocusMenuBarGlyph.resolve(labels: glyphInfo(for: child).labels)
                if childGlyph != .unknown { return (childGlyph, childGlyph.rawValue, false, "ax") }
            }
        }
        let db = readDoNotDisturbGlyph()
        if let glyph = db.glyph {
            return (glyph, db.symbolName, false, db.status)
        }
        // macOS dims the inactive Focus crescent moon to ~0.45 alpha.
        if let alpha = info.foregroundAlpha, alpha <= 0.6 {
            return (.moon, FocusMenuBarGlyph.moon.rawValue, db.denied, db.status)
        }
        return (.unknown, nil, db.denied, db.status)
    }

    private static func glyphInfo(for element: AXUIElement) -> (labels: [String], foregroundAlpha: CGFloat?) {
        var values: CFArray?
        let attributes = [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute, kAXHelpAttribute,
                          "AXLabel", "AXAttributedDescription", "AXImageDescription"] as CFArray
        guard AXUIElementCopyMultipleAttributeValues(element, attributes, [], &values) == .success,
              let results = values as? [AnyObject] else { return ([], nil) }
        var labels: [String] = []
        var alpha: CGFloat?
        for value in results {
            if let text = value as? String {
                labels.append(text)
            } else if let attributed = value as? NSAttributedString {
                labels.append(attributed.string)
                if alpha == nil, attributed.length > 0,
                   let rawColor = attributed.attribute(NSAttributedString.Key("AXForegroundColor"), at: 0, effectiveRange: nil),
                   CFGetTypeID(rawColor as CFTypeRef) == CGColor.typeID {
                    // swiftlint:disable:next force_cast
                    alpha = (rawColor as! CGColor).alpha
                }
            }
        }
        return (labels, alpha)
    }

    private static func isPermissionError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain && nsError.code == NSFileReadNoPermissionError { return true }
        if nsError.domain == NSPOSIXErrorDomain && (nsError.code == Int(EPERM) || nsError.code == Int(EACCES)) { return true }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError { return isPermissionError(underlying) }
        return false
    }

    private static func readDoNotDisturbGlyph() -> (glyph: FocusMenuBarGlyph?, symbolName: String?, denied: Bool, status: String) {
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/DoNotDisturb/DB")
        let assertionsURL = dir.appendingPathComponent("Assertions.json")
        let configsURL = dir.appendingPathComponent("ModeConfigurations.json")
        let now = Date()
        guard let aAttrs = try? FileManager.default.attributesOfItem(atPath: assertionsURL.path),
              let aMTime = aAttrs[.modificationDate] as? Date else {
            return (nil, nil, false, "missing")
        }
        probeLock.lock()
        let needAssertions = cachedAssertionsMTime != aMTime || (!cachedAssertionsReadable && now >= cachedAssertionsRetryAfter)
        var activeModeID = cachedActiveModeID
        var assertionsReadable = cachedAssertionsReadable
        var status = cachedAssertionsStatus
        probeLock.unlock()
        if needAssertions {
            do {
                let data = try Data(contentsOf: assertionsURL)
                guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let entries = object["data"] as? [[String: Any]] else {
                    throw CocoaError(.propertyListReadCorrupt)
                }
                activeModeID = entries.compactMap { $0["storeAssertionRecords"] as? [[String: Any]] }
                    .flatMap { $0 }
                    .compactMap { ($0["assertionDetails"] as? [String: Any])?["assertionDetailsModeIdentifier"] as? String }
                    .last
                assertionsReadable = true; status = "ok:\(activeModeID ?? "none")"
                probeLock.lock()
                cachedAssertionsMTime = aMTime; cachedAssertionsReadable = true
                cachedActiveModeID = activeModeID; cachedAssertionsStatus = status; cachedAssertionsRetryAfter = .distantPast
                probeLock.unlock()
            } catch {
                let denied = isPermissionError(error)
                let nsError = error as NSError
                status = "\(denied ? "denied" : "err"):\(nsError.domain):\(nsError.code)"
                probeLock.lock()
                cachedAssertionsMTime = aMTime; cachedAssertionsReadable = false
                cachedActiveModeID = nil; cachedAssertionsStatus = status
                cachedAssertionsRetryAfter = now.addingTimeInterval(denied ? 3.0 : 1.0)
                probeLock.unlock()
                return (nil, nil, denied, status)
            }
        }
        guard assertionsReadable else { return (nil, nil, status.hasPrefix("denied"), status) }
        guard let activeModeID else { return (.moon, FocusMenuBarGlyph.moon.rawValue, false, status) }
        var modeMap: [String: (symbol: String, name: String)] = [:]
        if let cAttrs = try? FileManager.default.attributesOfItem(atPath: configsURL.path),
           let cMTime = cAttrs[.modificationDate] as? Date {
            probeLock.lock(); let needModes = cachedModesMTime != cMTime; modeMap = cachedModeMap; probeLock.unlock()
            if needModes {
                do {
                    let data = try Data(contentsOf: configsURL)
                    if let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                       let entries = object["data"] as? [[String: Any]] {
                        var parsed: [String: (symbol: String, name: String)] = [:]
                        for entry in entries {
                            guard let configs = entry["modeConfigurations"] as? [String: [String: Any]] else { continue }
                            for (id, raw) in configs {
                                guard let mode = raw["mode"] as? [String: Any],
                                      let symbol = mode["symbolImageName"] as? String else { continue }
                                parsed[id] = (symbol, (mode["name"] as? String) ?? "")
                            }
                        }
                        modeMap = parsed
                        probeLock.lock(); cachedModesMTime = cMTime; cachedModeMap = parsed; probeLock.unlock()
                    }
                } catch {
                    let denied = isPermissionError(error)
                    let nsError = error as NSError
                    return (nil, nil, denied, "cfg-\(denied ? "denied" : "err"):\(nsError.domain):\(nsError.code)")
                }
            }
        }
        guard let mode = modeMap[activeModeID] else { return (nil, nil, false, "unmapped:\(activeModeID)") }
        let matched = FocusMenuBarGlyph.resolve(labels: [mode.symbol, mode.name])
        return (matched, mode.symbol, false, "ok:\(mode.symbol)")
    }

    private static func cache(element: AXUIElement, hostPID: pid_t, identifier: String) {
        probeLock.lock()
        cachedElement = element; cachedHostPID = hostPID; cachedIdentifier = identifier
        probeLock.unlock()
    }

    private static func clearCache() {
        probeLock.lock()
        cachedElement = nil; cachedHostPID = 0; cachedIdentifier = ""
        probeLock.unlock()
    }

    private static func menuExtraItem(for pid: pid_t, identifier: String) -> (element: AXUIElement, rect: CGRect)? {
        let application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, elementTimeout)
        var extrasValue: AnyObject?
        guard AXUIElementCopyAttributeValue(application, kAXExtrasMenuBarAttribute as CFString, &extrasValue) == .success,
              let extrasBar = extrasValue, CFGetTypeID(extrasBar) == AXUIElementGetTypeID() else { return nil }
        var visitedNodes = 0
        // swiftlint:disable:next force_cast
        return findElement(in: extrasBar as! AXUIElement, identifier: identifier, depth: 0, visitedNodes: &visitedNodes)
    }

    private static func findElement(
        in element: AXUIElement,
        identifier targetIdentifier: String,
        depth: Int,
        visitedNodes: inout Int
    ) -> (element: AXUIElement, rect: CGRect)? {
        guard visitedNodes < maxVisitedNodes else { return nil }
        visitedNodes += 1
        AXUIElementSetMessagingTimeout(element, elementTimeout)
        if stringAttribute(element, kAXIdentifierAttribute as CFString) == targetIdentifier,
           let rect = rectAttribute(element),
           rect.width > 4, rect.width < 120, rect.height > 4, rect.height < 60 {
            return (element, rect)
        }
        guard depth < maxTraversalDepth else { return nil }
        var childrenValue: AnyObject?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childrenValue) == .success,
              let children = childrenValue as? [AXUIElement] else { return nil }
        for child in children {
            if let match = findElement(in: child, identifier: targetIdentifier, depth: depth + 1, visitedNodes: &visitedNodes) { return match }
        }
        return nil
    }

    private static func stringAttribute(_ element: AXUIElement, _ attribute: CFString) -> String? {
        var value: AnyObject?
        guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success else {
            return nil
        }
        return value as? String
    }

    private static func rectAttribute(_ element: AXUIElement) -> CGRect? {
        var positionValue: AnyObject?
        var sizeValue: AnyObject?
        guard AXUIElementCopyAttributeValue(
            element,
            kAXPositionAttribute as CFString,
            &positionValue
        ) == .success,
              AXUIElementCopyAttributeValue(
                  element,
                  kAXSizeAttribute as CFString,
                  &sizeValue
              ) == .success,
              let positionValue,
              let sizeValue,
              CFGetTypeID(positionValue) == AXValueGetTypeID(),
              CFGetTypeID(sizeValue) == AXValueGetTypeID() else {
            return nil
        }
        var point = CGPoint.zero
        var size = CGSize.zero
        // swiftlint:disable:next force_cast
        guard AXValueGetValue(positionValue as! AXValue, .cgPoint, &point),
              // swiftlint:disable:next force_cast
              AXValueGetValue(sizeValue as! AXValue, .cgSize, &size) else {
            return nil
        }
        return CGRect(origin: point, size: size)
    }
}
