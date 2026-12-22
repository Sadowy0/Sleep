import AppKit
import ApplicationServices
import Foundation

struct FocusMenuBarAnchorSnapshot: Equatable, Sendable {
    let hostRunning: Bool
    let accessibilityTrusted: Bool
    let focusSlotAXRects: [CGRect]
}

/// Read-only Accessibility probe for macOS system Focus icon bounds.
/// Prefers `com.apple.MenuBarAgent` (macOS 27+) and falls back to
/// `com.apple.controlcenter`. Uses per-element timeouts so system UI
/// can never stall Sleep.
enum FocusMenuBarAnchorTracker {
    private static let hostBundleIdentifiers = [
        "com.apple.MenuBarAgent",
        "com.apple.controlcenter"
    ]
    private static let focusIdentifier = "com.apple.menuextra.focusmode"
    private static let elementTimeout: Float = 0.15
    private static let maxTraversalDepth = 3

    static func probe() -> FocusMenuBarAnchorSnapshot {
        let hostApps = hostBundleIdentifiers.flatMap { identifier in
            NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
                .filter { !$0.isTerminated }
        }
        guard !hostApps.isEmpty else {
            return FocusMenuBarAnchorSnapshot(
                hostRunning: false,
                accessibilityTrusted: AXIsProcessTrusted(),
                focusSlotAXRects: []
            )
        }
        guard AXIsProcessTrusted() else {
            return FocusMenuBarAnchorSnapshot(
                hostRunning: true,
                accessibilityTrusted: false,
                focusSlotAXRects: []
            )
        }

        var rects: [CGRect] = []
        for app in hostApps {
            let found = focusItemRects(for: app.processIdentifier)
            if !found.isEmpty {
                rects.append(contentsOf: found)
                break
            }
        }
        return FocusMenuBarAnchorSnapshot(
            hostRunning: true,
            accessibilityTrusted: true,
            focusSlotAXRects: rects
        )
    }

    private static func focusItemRects(for pid: pid_t) -> [CGRect] {
        let application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, elementTimeout)
        var extrasValue: AnyObject?
        guard AXUIElementCopyAttributeValue(
            application,
            kAXExtrasMenuBarAttribute as CFString,
            &extrasValue
        ) == .success,
              let extrasBar = extrasValue,
              CFGetTypeID(extrasBar) == AXUIElementGetTypeID() else {
            return []
        }
        var results: [CGRect] = []
        // swiftlint:disable:next force_cast
        collectFocusRects(in: extrasBar as! AXUIElement, depth: 0, into: &results)
        return results
    }

    private static func collectFocusRects(
        in element: AXUIElement,
        depth: Int,
        into results: inout [CGRect]
    ) {
        AXUIElementSetMessagingTimeout(element, elementTimeout)
        if let identifier = stringAttribute(element, kAXIdentifierAttribute as CFString),
           identifier == focusIdentifier,
           let rect = rectAttribute(element),
           rect.width > 4, rect.width < 120, rect.height > 4, rect.height < 60 {
            results.append(rect)
            return
        }
        guard depth < maxTraversalDepth else { return }
        var childrenValue: AnyObject?
        guard AXUIElementCopyAttributeValue(
            element,
            kAXChildrenAttribute as CFString,
            &childrenValue
        ) == .success,
              let children = childrenValue as? [AXUIElement] else {
            return
        }
        for child in children {
            collectFocusRects(in: child, depth: depth + 1, into: &results)
        }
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
