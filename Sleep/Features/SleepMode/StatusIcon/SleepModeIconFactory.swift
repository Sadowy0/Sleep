import Cocoa

enum SleepModeIconFactory {
    private static let canvasSize = NSSize(width: 22, height: 22)
    private static let moonPointSize: CGFloat = 15.12
    private static let moonVerticalOffset: CGFloat = 0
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
        systemStatusImage(named: "moon", weight: .regular)
    }

    static func transitionFrames(
        from previousPolicy: SleepPolicy,
        to policy: SleepPolicy
    ) -> [NSImage] {
        let appearances = SleepModeIconTimeline.appearances(
            from: previousPolicy,
            to: policy
        )
        let frames = appearances.compactMap(transitionImage(for:))
        return frames.count == appearances.count ? frames : []
    }

    private static func enabledImage() -> NSImage? {
        intermediateImage(for: SleepModeIconTimeline.enabled)
    }

    private static func disabledImage() -> NSImage? {
        intermediateImage(for: SleepModeIconTimeline.disabled)
    }

    private static func transitionImage(
        for appearance: SleepModeIconAppearance
    ) -> NSImage? {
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
                fillProgress: moonFillProgress,
                opacity: appearance.moonOpacity,
                scale: appearance.moonScale,
                verticalOffset: moonVerticalOffset + appearance.moonVerticalOffset
            )
            drawStar(
                glyphs.firstStar,
                progress: firstStarProgress,
                verticalOffset: moonVerticalOffset + appearance.moonVerticalOffset
            )
            drawStar(
                glyphs.secondStar,
                progress: secondStarProgress,
                verticalOffset: moonVerticalOffset + appearance.moonVerticalOffset
            )
            drawSun(
                discProgress: appearance.sunDiscProgress,
                rayProgresses: appearance.sunRayProgresses,
                verticalOffset: appearance.sunVerticalOffset
            )
        }
    }

    private static func drawMoon(
        outline: NSImage,
        fill: NSImage,
        fillProgress: CGFloat,
        opacity: CGFloat,
        scale: CGFloat,
        verticalOffset: CGFloat
    ) {
        let easedProgress = eased(fillProgress)
        let easedOpacity = eased(opacity)
        drawCentered(
            glyph: outline,
            verticalOffset: verticalOffset,
            scale: scale,
            alpha: disabledOutlineAlpha * (1 - easedProgress) * easedOpacity
        )
        drawCentered(
            glyph: fill,
            verticalOffset: verticalOffset,
            scale: scale,
            alpha: enabledAlpha * easedProgress * easedOpacity
        )
    }

    private static func drawStar(
        _ component: SleepModeIconGlyphComponent,
        progress: CGFloat,
        verticalOffset: CGFloat
    ) {
        guard progress > 0 else {
            return
        }

        let easedProgress = eased(progress)
        let scale = easedProgress
        let glyph = component.image
        let size = NSSize(
            width: glyph.size.width * scale,
            height: glyph.size.height * scale
        )
        let baseRect = centeredRect(for: glyph.size, verticalOffset: verticalOffset)
        let originalCenter = NSPoint(
            x: baseRect.minX + component.center.x,
            y: baseRect.minY + component.center.y
        )
        let sharedCenter = NSPoint(
            x: canvasSize.width / 2,
            y: canvasSize.height / 2 + verticalOffset
        )
        let animatedCenter = NSPoint(
            x: sharedCenter.x + (originalCenter.x - sharedCenter.x) * scale,
            y: sharedCenter.y + (originalCenter.y - sharedCenter.y) * scale
        )
        let rect = NSRect(
            x: animatedCenter.x - component.center.x * scale,
            y: animatedCenter.y - component.center.y * scale,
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

    private static func drawSun(
        discProgress: CGFloat,
        rayProgresses: [CGFloat],
        verticalOffset: CGFloat
    ) {
        let disc = eased(discProgress)
        guard disc > 0 || rayProgresses.contains(where: { $0 > 0 }) else { return }

        let center = NSPoint(x: canvasSize.width / 2, y: canvasSize.height / 2 + verticalOffset)
        if disc > 0 {
            let radius = 4.41 * disc
            NSColor.white.withAlphaComponent(enabledAlpha * disc).setFill()
            NSBezierPath(ovalIn: NSRect(
                x: center.x - radius,
                y: center.y - radius,
                width: radius * 2,
                height: radius * 2
            )).fill()
        }

        for (index, rawProgress) in rayProgresses.enumerated() {
            let progress = eased(rawProgress)
            guard progress > 0 else { continue }
            // Start at 12 o'clock, then build clockwise around the sun.
            let angle = CGFloat(index) * (.pi * 2 / CGFloat(SleepModeIconTimeline.sunRayCount)) - .pi / 2
            let direction = NSPoint(x: cos(angle), y: sin(angle))
            let innerRadius: CGFloat = 6.03 * progress
            let outerRadius = innerRadius + 2.7 * progress
            let path = NSBezierPath()
            path.lineWidth = 1.125 * progress
            path.lineCapStyle = .round
            path.move(to: NSPoint(
                x: center.x + direction.x * innerRadius,
                y: center.y + direction.y * innerRadius
            ))
            path.line(to: NSPoint(
                x: center.x + direction.x * outerRadius,
                y: center.y + direction.y * outerRadius
            ))
            NSColor.white.withAlphaComponent(enabledAlpha * progress).setStroke()
            path.stroke()
        }
    }

    private static func compose(_ drawContents: @escaping () -> Void) -> NSImage {
        let canvas = NSImage(size: canvasSize, flipped: false) { _ in
            drawContents()
            return true
        }
        canvas.isTemplate = true
        return canvas
    }

    private static func drawCentered(
        glyph: NSImage,
        verticalOffset: CGFloat,
        scale: CGFloat = 1,
        alpha: CGFloat
    ) {
        guard alpha > 0 else {
            return
        }

        let clampedScale = clamped(scale)
        let size = NSSize(
            width: glyph.size.width * clampedScale,
            height: glyph.size.height * clampedScale
        )
        let rect = centeredRect(for: size, verticalOffset: verticalOffset)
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

    private static func systemStatusImage(
        named symbolName: String,
        weight: NSFont.Weight
    ) -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(pointSize: 16, weight: weight)
        guard let image = NSImage(
            systemSymbolName: symbolName,
            accessibilityDescription: "Sleep"
        )?.withSymbolConfiguration(configuration) else {
            return nil
        }
        image.isTemplate = true
        return image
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
