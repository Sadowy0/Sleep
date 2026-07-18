import Cocoa

/// Generates the menu bar icon for the Sleep app.
///
/// States:
///   - **Enabled**  (sleep ALLOWED)  → white `moon.stars.fill` at full opacity
///   - **Disabled** (sleep BLOCKED)  → white `moon.stars` at reduced opacity
enum SleepIconFactory {

    // MARK: - Geometry

    /// Total canvas delivered to the status-item button.
    private static let canvasSize = NSSize(width: 22, height: 22)

    /// Point size for the SF Symbol. Scaled perfectly to match the native Apple Focus moon.
    private static let symbolPointSize: CGFloat = 16.8

    /// Vertical offset (pt) to push the glyph up so its bottom aligns
    /// with Apple's native Focus moon in the menu bar.
    private static let yOffset: CGFloat = 2.3

    /// Icon opacity when sleep is ALLOWED (enabled state). To match Apple's slightly soft white.
    private static let enabledAlpha: CGFloat = 0.90

    /// Icon opacity when sleep is BLOCKED (disabled state).
    private static let disabledAlpha: CGFloat = 0.40

    // MARK: - Public

    static func image(isSleepBlocked: Bool) -> NSImage? {
        // Reversed mapping as requested by user:
        // isSleepBlocked = true (disablesleep=1, sleep OFF) -> disabledImage (empty dimmed)
        // isSleepBlocked = false (disablesleep=0, sleep ON) -> enabledImage (filled white)
        isSleepBlocked ? disabledImage() : enabledImage()
    }

    // MARK: - States

    /// Filled moon — sleep is allowed.
    private static func enabledImage() -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: symbolPointSize, weight: .medium)
        guard let raw = NSImage(systemSymbolName: "moon.stars.fill",
                                accessibilityDescription: "Sleep mode enabled")?
                .withSymbolConfiguration(config) else { return nil }
        return compose(glyph: tinted(raw, color: .white), alpha: enabledAlpha)
    }

    /// Outline moon — sleep is blocked.
    private static func disabledImage() -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: symbolPointSize, weight: .regular)
        guard let raw = NSImage(systemSymbolName: "moon.stars",
                                accessibilityDescription: "Sleep mode disabled")?
                .withSymbolConfiguration(config) else { return nil }
        return compose(glyph: tinted(raw, color: .white), alpha: disabledAlpha)
    }

    // MARK: - Compositor

    private static func compose(glyph: NSImage, alpha: CGFloat) -> NSImage {
        let canvas = NSImage(size: canvasSize, flipped: false) { _ in
            let gw = glyph.size.width
            let gh = glyph.size.height

            let drawRect = NSRect(
                x: (canvasSize.width  - gw) / 2,
                y: (canvasSize.height - gh) / 2 + yOffset,
                width:  gw,
                height: gh
            )
            glyph.draw(in: drawRect,
                       from: NSRect(origin: .zero, size: glyph.size),
                       operation: .sourceOver,
                       fraction: alpha)
            return true
        }
        canvas.isTemplate = false
        return canvas
    }

    // MARK: - Tint helper

    private static func tinted(_ source: NSImage, color: NSColor) -> NSImage {
        let canvas = NSImage(size: source.size, flipped: false) { dstRect in
            source.draw(in: dstRect)
            color.set()
            dstRect.fill(using: .sourceAtop)
            return true
        }
        canvas.isTemplate = false
        return canvas
    }
}
