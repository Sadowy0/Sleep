import Cocoa

enum SleepModeIconFactory {
    private static let canvasSize = NSSize(width: 22, height: 22)
    private static let moonPointSize: CGFloat = 16.8
    private static let moonVerticalOffset: CGFloat = 2.3
    private static let enabledAlpha: CGFloat = 0.90
    private static let disabledOutlineAlpha: CGFloat = 0.40
    private static let fullGlyph = symbolGlyph(
        named: "moon.stars.fill",
        pointSize: moonPointSize,
        weight: .medium
    )
    private static let glyphs: SleepModeIconGlyphSet? = {
        guard let fullGlyph else {
            return nil
        }
        return SleepModeIconGlyphExtractor.glyphs(from: fullGlyph)
    }()

    static func image(for policy: SleepPolicy) -> NSImage? {
        switch policy {
        case .allowSystemSleep:
            enabledImage()
        case .preventSystemSleep:
            disabledImage()
        }
    }

    static func pendingImage() -> NSImage? {
        disabledImage()
    }

    static func transitionFrames(
        from previousPolicy: SleepPolicy,
        to policy: SleepPolicy
    ) -> [NSImage] {
        let appearances = SleepModeIconTimeline.appearances(
            from: previousPolicy,
            to: policy
        )
        let frames = appearances.compactMap { transitionImage(for: $0) }
        return frames.count == appearances.count ? frames : []
    }

    private static func enabledImage() -> NSImage? {
        guard let fullGlyph else {
            return nil
        }

        return compose {
            drawCentered(
                glyph: fullGlyph,
                verticalOffset: moonVerticalOffset,
                alpha: enabledAlpha
            )
        }
    }

    private static func disabledImage() -> NSImage? {
        if let glyphs {
            return compose {
                drawCentered(
                    glyph: glyphs.outlinedMoon,
                    verticalOffset: moonVerticalOffset,
                    alpha: disabledOutlineAlpha
                )
            }
        }

        guard
            let fallbackGlyph = symbolGlyph(
                named: "moon",
                pointSize: moonPointSize,
                weight: .regular
            )
        else {
            return nil
        }

        return compose {
            drawCentered(
                glyph: fallbackGlyph,
                verticalOffset: moonVerticalOffset,
                alpha: disabledOutlineAlpha
            )
        }
    }

    private static func transitionImage(
        for appearance: SleepModeIconAppearance
    ) -> NSImage? {
        if appearance == SleepModeIconTimeline.enabled {
            return enabledImage()
        }
        if appearance == SleepModeIconTimeline.disabled {
            return disabledImage()
        }

        return intermediateImage(for: appearance)
    }

    private static func intermediateImage(
        for appearance: SleepModeIconAppearance
    ) -> NSImage? {
        guard let glyphs else {
            return nil
        }

        let moonFillProgress = clamped(appearance.moonFillProgress)
        let firstStarProgress = clamped(appearance.firstStarProgress)
        let secondStarProgress = clamped(appearance.secondStarProgress)

        return compose {
            drawMoon(
                outline: glyphs.outlinedMoon,
                fill: glyphs.filledMoon,
                fillProgress: moonFillProgress
            )
            drawStar(
                glyphs.firstStar,
                progress: firstStarProgress
            )
            drawStar(
                glyphs.secondStar,
                progress: secondStarProgress
            )
        }
    }

    private static func drawMoon(
        outline: NSImage,
        fill: NSImage,
        fillProgress: CGFloat
    ) {
        let easedProgress = eased(fillProgress)
        drawCentered(
            glyph: outline,
            verticalOffset: moonVerticalOffset,
            alpha: disabledOutlineAlpha * (1 - easedProgress)
        )
        drawCentered(
            glyph: fill,
            verticalOffset: moonVerticalOffset,
            alpha: enabledAlpha * easedProgress
        )
    }

    private static func drawStar(
        _ component: SleepModeIconGlyphComponent,
        progress: CGFloat
    ) {
        guard progress > 0 else {
            return
        }

        let easedProgress = eased(progress)
        let scale = 0.86 + 0.14 * easedProgress
        let glyph = component.image
        let size = NSSize(
            width: glyph.size.width * scale,
            height: glyph.size.height * scale
        )
        let baseRect = centeredRect(
            for: glyph.size,
            verticalOffset: moonVerticalOffset
        )
        let rect = NSRect(
            x: baseRect.minX + component.center.x * (1 - scale),
            y: baseRect.minY + component.center.y * (1 - scale),
            width: size.width,
            height: size.height
        )

        glyph.draw(
            in: rect,
            from: NSRect(origin: .zero, size: glyph.size),
            operation: .sourceOver,
            fraction: enabledAlpha * easedProgress
        )
    }

    private static func compose(_ drawContents: @escaping () -> Void) -> NSImage {
        let canvas = NSImage(size: canvasSize, flipped: false) { _ in
            drawContents()
            return true
        }
        canvas.isTemplate = false
        return canvas
    }

    private static func drawCentered(
        glyph: NSImage,
        verticalOffset: CGFloat,
        alpha: CGFloat
    ) {
        guard alpha > 0 else {
            return
        }

        let rect = centeredRect(for: glyph.size, verticalOffset: verticalOffset)
        glyph.draw(
            in: rect,
            from: NSRect(origin: .zero, size: glyph.size),
            operation: .sourceOver,
            fraction: alpha
        )
    }

    private static func centeredRect(
        for size: NSSize,
        verticalOffset: CGFloat
    ) -> NSRect {
        NSRect(
            x: (canvasSize.width - size.width) / 2,
            y: (canvasSize.height - size.height) / 2 + verticalOffset,
            width: size.width,
            height: size.height
        )
    }

    private static func symbolGlyph(
        named symbolName: String,
        pointSize: CGFloat,
        weight: NSFont.Weight
    ) -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(
            pointSize: pointSize,
            weight: weight
        )
        guard
            let glyph = NSImage(
                systemSymbolName: symbolName,
                accessibilityDescription: nil
            )?.withSymbolConfiguration(configuration)
        else {
            return nil
        }
        return tinted(glyph, color: .white)
    }

    private static func tinted(_ source: NSImage, color: NSColor) -> NSImage {
        let canvas = NSImage(size: source.size, flipped: false) { destinationRect in
            source.draw(in: destinationRect)
            color.set()
            destinationRect.fill(using: .sourceAtop)
            return true
        }
        canvas.isTemplate = false
        return canvas
    }

    private static func clamped(_ progress: CGFloat) -> CGFloat {
        min(max(progress, 0), 1)
    }

    private static func eased(_ progress: CGFloat) -> CGFloat {
        let clampedProgress = clamped(progress)
        return clampedProgress * clampedProgress * (3 - 2 * clampedProgress)
    }
}
