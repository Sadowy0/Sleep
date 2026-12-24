import AppKit

/// Vector template artwork for the `10×10` lightning bolt (manual) and clock
/// (Daily Schedule) badges docked inside the top-right hollow of the system Focus moon.
@MainActor
enum FocusMenuBarBadgeArtwork {
    static let animationFrameCount = 45

    static let boltFrames: [NSImage] = (0..<animationFrameCount).map { index in
        makeBoltBadgeFrame(progress: CGFloat(index) / CGFloat(animationFrameCount - 1))
    }

    // Lazily generated so users without Daily Schedule pay zero startup memory or CPU.
    static let clockFrames: [NSImage] = (0..<animationFrameCount).map { index in
        makeClockBadgeFrame(progress: CGFloat(index) / CGFloat(animationFrameCount - 1))
    }

    static func frames(for style: FocusMenuBarBadgeStyle) -> [NSImage] {
        switch style {
        case .bolt: boltFrames
        case .clock: clockFrames
        }
    }

    private static let boltPolygon: [NSPoint] = [
        NSPoint(x: 5.95, y: 1.15), // top peak
        NSPoint(x: 2.35, y: 5.42), // left outer corner
        NSPoint(x: 4.82, y: 5.42), // left inner notch
        NSPoint(x: 4.05, y: 8.85), // bottom strike tip
        NSPoint(x: 7.65, y: 4.58), // right outer corner
        NSPoint(x: 5.18, y: 4.58), // right inner notch
    ]
    // Top-to-bottom ionized sky-to-ground spine following the bolt silhouette.
    private static let skyEntryStem: [NSPoint] = [
        NSPoint(x: 6.20, y: 0.10),
        NSPoint(x: 5.95, y: 1.15),
    ]
    private static let leaderSpine: [NSPoint] = [
        NSPoint(x: 5.95, y: 1.15),
        NSPoint(x: 4.82, y: 3.10),
        NSPoint(x: 4.22, y: 4.86),
        NSPoint(x: 5.56, y: 5.02),
        NSPoint(x: 4.62, y: 6.72),
        NSPoint(x: 4.05, y: 8.85),
    ]
    // Jagged, tapering side tendrils kept inside x ∈ [1.85, 8.45] to clear neighboring Focus glyphs.
    private static let leaderBranches: [(start: CGFloat, end: CGFloat, points: [NSPoint])] = [
        (0.14, 0.30, [NSPoint(x: 4.82, y: 3.10), NSPoint(x: 3.65, y: 3.85), NSPoint(x: 3.18, y: 4.68), NSPoint(x: 2.08, y: 5.10)]),
        (0.22, 0.35, [NSPoint(x: 5.56, y: 5.02), NSPoint(x: 6.70, y: 5.52), NSPoint(x: 7.08, y: 6.36), NSPoint(x: 8.05, y: 6.82)]),
        (0.27, 0.37, [NSPoint(x: 4.62, y: 6.72), NSPoint(x: 3.68, y: 7.22), NSPoint(x: 3.22, y: 8.02)]),
    ]

    /// Five-stage sky-to-ground lightning strike inside the `10×10` template canvas:
    /// (1) stepped leader descends continuously from the sky edge along the bolt spine
    /// sprouting jagged tapering forks, (2) contact triggers a uniform top-to-bottom
    /// solid core cascade with a matched downward corona wave, (3) ground sparks fire
    /// outward while forks and sky stem dissolve, (4) a gentle uniform restrike pulses
    /// cleanly, and (5) afterglow wipes downward onto the crisp resting `boltPolygon`.
    static func makeBoltBadgeFrame(progress: CGFloat) -> NSImage {
        let size = FocusMenuBarDockLayout.badgePanelSize
        let image = NSImage(size: size, flipped: true) { rect in
            guard progress > 0.005, let ctx = NSGraphicsContext.current?.cgContext else { return true }
            ctx.saveGState()
            ctx.translateBy(x: rect.minX, y: rect.minY)
            ctx.scaleBy(x: rect.width / 10.0, y: rect.height / 10.0)

            let bolt = makeBoltPath()
            let leaderP = steppedLeaderProgress(progress)
            let fillP = smoothPhase(progress, from: 0.32, to: 0.50)
            let yWave = 0.85 + 8.65 * easeOutCubic(fillP)
            let returnFlash = bellPhase(progress, from: 0.33, via: 0.45, to: 0.58)
            let restrikeFlash = bellPhase(progress, from: 0.58, via: 0.66, to: 0.78)
            let glowStrength = min(1.0, returnFlash * 0.95 + restrikeFlash * 0.55)
            let coreAlpha = boltCoreAlpha(progress: progress, fillP: fillP)

            // Subtle charge kick on primary strike and softer echo on restrike.
            let spring: CGFloat = 1.0 + returnFlash * 0.042 + restrikeFlash * 0.022
            ctx.translateBy(x: 5, y: 5)
            ctx.scaleBy(x: spring, y: spring)
            ctx.translateBy(x: -5, y: -5)

            // 1. Soft atmospheric corona blooming as the wavefront fills downward, then wiping off the tip.
            if glowStrength > 0.01 && fillP > 0.01 {
                let wipeTop = 9.4 * smoothPhase(progress, from: 0.68, to: 0.96)
                let haloAlphaScale = smoothPhase(fillP, from: 0.15, to: 0.92)
                if 11.5 > wipeTop && haloAlphaScale > 0.01 {
                    ctx.saveGState()
                    ctx.clip(to: CGRect(x: -1, y: wipeTop, width: 12, height: 11.5 - wipeTop))
                    if fillP < 0.999 {
                        makeWaveClip(yWave: yWave + 0.9).addClip()
                    }
                    strokeHalo(bolt, width: 1.55, alpha: 0.14 * glowStrength * haloAlphaScale)
                    strokeHalo(bolt, width: 0.82, alpha: 0.25 * glowStrength * haloAlphaScale)
                    ctx.restoreGState()
                }
            }

            // 2. Thin sky-origin stem entering from above the peak and draining downward into it.
            let stemIn = smoothPhase(progress, from: 0.0, to: 0.09)
            let stemFade = 1.0 - smoothPhase(progress, from: 0.34, to: 0.52)
            if stemIn > 0.01 && stemFade > 0.01 {
                let stemStart = smoothPhase(progress, from: 0.34, to: 0.50)
                let stem = NSBezierPath()
                stem.move(to: pointAlong(skyEntryStem, fraction: stemStart))
                stem.line(to: pointAlong(skyEntryStem, fraction: stemIn))
                stem.lineWidth = 0.32 + 0.16 * returnFlash
                stem.lineCapStyle = .round
                NSColor.black.withAlphaComponent((0.56 + 0.34 * returnFlash) * stemFade).setStroke()
                stem.stroke()
            }

            // 3. Jagged side-branch forks that sprout during descent, briefly glint, and fade cleanly.
            drawLeaderBranches(progress: progress, returnFlash: returnFlash)

            // 4. Descending stepped-leader filament clipped below the incoming solid wavefront.
            let leaderFade = 1.0 - smoothPhase(progress, from: 0.38, to: 0.50)
            if leaderP > 0.01 && leaderFade > 0.01 {
                let clipTop = fillP > 0.01 ? max(0.0, yWave - 0.65) : 0.0
                ctx.saveGState()
                ctx.clip(to: CGRect(x: -1, y: clipTop, width: 12, height: 12 - clipTop))
                let spine = tracePolyline(leaderSpine, fraction: leaderP)
                spine.lineCapStyle = .round
                spine.lineJoinStyle = .round
                spine.lineWidth = 1.15
                NSColor.black.withAlphaComponent(0.16 * leaderFade).setStroke()
                spine.stroke()

                spine.lineWidth = 0.42 + 0.24 * returnFlash
                NSColor.black.withAlphaComponent((0.72 + 0.28 * returnFlash) * leaderFade).setStroke()
                spine.stroke()
                ctx.restoreGState()

                if progress < 0.38 {
                    let headFade = 1.0 - smoothPhase(progress, from: 0.33, to: 0.38)
                    let tip = pointAlong(leaderSpine, fraction: leaderP)
                    let beadR: CGFloat = 0.42 + 0.18 * returnFlash
                    NSColor.black.withAlphaComponent(min(1.0, 0.94 * headFade)).setFill()
                    NSBezierPath(ovalIn: NSRect(
                        x: tip.x - beadR, y: tip.y - beadR,
                        width: beadR * 2, height: beadR * 2
                    )).fill()
                }
            }

            // 5. Uniform solid core + outline in a single transparency layer (zero border seam).
            if fillP > 0.01 && coreAlpha > 0.01 {
                ctx.saveGState()
                ctx.setAlpha(coreAlpha)
                ctx.beginTransparencyLayer(auxiliaryInfo: nil)
                if fillP < 0.999 { makeWaveClip(yWave: yWave).addClip() }
                NSColor.black.setFill()
                bolt.fill()
                let outline = makeBoltPath()
                outline.lineWidth = 0.36 + 0.12 * glowStrength
                NSColor.black.setStroke()
                outline.stroke()
                ctx.endTransparencyLayer()
                ctx.restoreGState()
            }

            // 6. Ground-impact sparks firing outward from the strike tip at contact.
            let sparkPhase = smoothPhase(progress, from: 0.36, to: 0.78)
            let sparkFade = progress > 0.36 && progress < 0.78
                ? pow(1.0 - sparkPhase, 1.35) * smoothPhase(progress, from: 0.36, to: 0.43) : 0
            if sparkFade > 0.02 {
                let dist = 0.32 + 1.02 * easeOutCubic(sparkPhase)
                NSColor.black.withAlphaComponent(min(1.0, 0.92 * sparkFade)).setStroke()
                let origin = boltPolygon[3]
                let specs: [(NSPoint, CGFloat, CGFloat)] = [
                    (origin, .pi * 0.78, 1.0),
                    (origin, .pi * 0.22, 0.90),
                    (origin, .pi * 0.52, 0.70),
                    (boltPolygon[4], -0.25, 0.55),
                    (boltPolygon[1], .pi + 0.25, 0.50),
                ]
                for (pt, angle, scale) in specs {
                    let spark = NSBezierPath()
                    spark.lineWidth = (0.32 * sparkFade) * scale
                    spark.lineCapStyle = .round
                    spark.move(to: NSPoint(x: pt.x + cos(angle) * dist * 0.26 * scale, y: pt.y + sin(angle) * dist * 0.26 * scale))
                    spark.line(to: NSPoint(x: pt.x + cos(angle) * dist * scale, y: pt.y + sin(angle) * dist * scale))
                    spark.stroke()
                }
            }

            ctx.restoreGState()
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func makeBoltPath() -> NSBezierPath {
        let bolt = NSBezierPath()
        bolt.move(to: boltPolygon[0])
        for point in boltPolygon.dropFirst() { bolt.line(to: point) }
        bolt.close()
        bolt.lineJoinStyle = .round
        return bolt
    }

    private static func strokeHalo(_ path: NSBezierPath, width: CGFloat, alpha: CGFloat) {
        let halo = path.copy() as? NSBezierPath ?? path
        halo.lineWidth = width
        halo.lineJoinStyle = .round
        NSColor.black.withAlphaComponent(alpha).setStroke()
        halo.stroke()
    }

    private static func makeWaveClip(yWave: CGFloat) -> NSBezierPath {
        let wave = NSBezierPath()
        wave.move(to: NSPoint(x: -1, y: -1))
        wave.line(to: NSPoint(x: 11, y: -1))
        wave.line(to: NSPoint(x: 11, y: yWave - 0.55))
        wave.line(to: NSPoint(x: -1, y: yWave + 0.55))
        wave.close()
        return wave
    }

    /// Brisk, stepped downward pace across `0.00...0.34` so the leader visibly travels
    /// from sky to tip with subtle micro-hesitations instead of stalling at the peak.
    private static func steppedLeaderProgress(_ progress: CGFloat) -> CGFloat {
        let t = min(max(progress / 0.34, 0), 1)
        let accelerated = 0.58 * t + 0.42 * t * t
        let microStep = sin(t * .pi * 8.0) * 0.020 * (1.0 - abs(t * 2.0 - 1.0))
        return min(max(accelerated + microStep, 0), 1)
    }

    private static func boltCoreAlpha(progress: CGFloat, fillP: CGFloat) -> CGFloat {
        let ramp = 0.72 + 0.28 * fillP
        // Uniform authentic double-strike shimmer before locking at crisp 1.0 rest state.
        let dip = bellPhase(progress, from: 0.52, via: 0.585, to: 0.65)
        return min(1.0, max(0.0, ramp * (1.0 - 0.24 * dip)))
    }

    private static func drawLeaderBranches(progress: CGFloat, returnFlash: CGFloat) {
        let branchFade = 1.0 - smoothPhase(progress, from: 0.42, to: 0.58)
        guard branchFade > 0.01 else { return }
        for branch in leaderBranches {
            let grow = smoothPhase(progress, from: branch.start, to: branch.end)
            guard grow > 0.02 else { continue }
            let count = branch.points.count - 1
            var remaining = segmentTotal(branch.points) * grow
            for i in 0..<count where remaining > 0.001 {
                let a = branch.points[i], b = branch.points[i + 1]
                let len = hypot(b.x - a.x, b.y - a.y)
                let f = len > 0 ? min(remaining / len, 1) : 0
                remaining -= len
                let seg = NSBezierPath()
                seg.move(to: a)
                seg.line(to: NSPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f))
                let taper = 1.0 - CGFloat(i) / CGFloat(count) * 0.52
                seg.lineWidth = (0.28 + 0.08 * returnFlash) * taper
                seg.lineCapStyle = .round
                NSColor.black.withAlphaComponent((0.40 + 0.26 * returnFlash) * taper * branchFade).setStroke()
                seg.stroke()
            }
        }
    }

    private static func bellPhase(_ progress: CGFloat, from start: CGFloat, via peak: CGFloat, to end: CGFloat) -> CGFloat {
        guard progress > start, progress < end else { return 0 }
        if progress <= peak {
            return smoothPhase(progress, from: start, to: peak)
        }
        return 1.0 - smoothPhase(progress, from: peak, to: end)
    }

    static func makeClockBadgeFrame(progress: CGFloat) -> NSImage {
        let size = FocusMenuBarDockLayout.badgePanelSize
        let image = NSImage(size: size, flipped: true) { rect in
            let center = NSPoint(x: rect.midX, y: rect.midY)
            // 25% smaller than the initial 0.42 scale (0.315 * 10pt = 3.15pt radius).
            let scale: CGFloat = 0.75
            let radius = min(rect.width, rect.height) * 0.42 * scale
            let dialProgress = smoothPhase(progress, from: 0.0, to: 0.56)
            guard dialProgress > 0.01 else { return true }

            NSColor.black.setFill()
            if dialProgress >= 0.999 {
                NSBezierPath(ovalIn: NSRect(
                    x: center.x - radius, y: center.y - radius,
                    width: radius * 2, height: radius * 2
                )).fill()
            } else {
                // Solid dial sweeps clockwise from 12 o'clock (flipped coords: -90° is top).
                let wedge = NSBezierPath()
                wedge.move(to: center)
                wedge.appendArc(
                    withCenter: center,
                    radius: radius,
                    startAngle: -90,
                    endAngle: -90 + 360 * dialProgress,
                    clockwise: false
                )
                wedge.close()
                wedge.fill()
            }

            let minuteProgress = smoothPhase(progress, from: 0.48, to: 0.78)
            let hourProgress = smoothPhase(progress, from: 0.66, to: 1.0)
            guard minuteProgress > 0.01 || hourProgress > 0.01 else { return true }

            NSGraphicsContext.current?.saveGraphicsState()
            NSGraphicsContext.current?.cgContext.setBlendMode(.clear)
            if minuteProgress > 0.01 {
                let minuteHand = NSBezierPath()
                minuteHand.lineWidth = 1.05 * scale
                minuteHand.lineCapStyle = .round
                minuteHand.move(to: center)
                minuteHand.line(to: NSPoint(x: center.x, y: center.y - radius * 0.62 * minuteProgress))
                minuteHand.stroke()
            }
            if hourProgress > 0.01 {
                let hourHand = NSBezierPath()
                hourHand.lineWidth = 1.05 * scale
                hourHand.lineCapStyle = .round
                let hourAngle = CGFloat.pi / 6.0 // 4 o'clock for crisp 120° separation.
                hourHand.move(to: center)
                hourHand.line(to: NSPoint(
                    x: center.x + cos(hourAngle) * radius * 0.48 * hourProgress,
                    y: center.y + sin(hourAngle) * radius * 0.48 * hourProgress
                ))
                hourHand.stroke()
            }
            NSGraphicsContext.current?.restoreGraphicsState()
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func smoothPhase(_ progress: CGFloat, from start: CGFloat, to end: CGFloat) -> CGFloat {
        guard progress > start else { return 0 }
        guard progress < end else { return 1 }
        let t = (progress - start) / (end - start)
        return t * t * (3 - 2 * t)
    }

    private static func easeOutCubic(_ value: CGFloat) -> CGFloat {
        let inv = 1.0 - min(max(value, 0), 1)
        return 1.0 - inv * inv * inv
    }

    private static func tracePolyline(_ points: [NSPoint], fraction: CGFloat) -> NSBezierPath {
        var remaining = segmentTotal(points) * min(max(fraction, 0), 1)
        let path = NSBezierPath()
        path.move(to: points[0])
        for index in 0..<(points.count - 1) {
            guard remaining > 0.0001 else { break }
            let a = points[index], b = points[index + 1]
            let length = hypot(b.x - a.x, b.y - a.y)
            if remaining >= length {
                path.line(to: b)
                remaining -= length
            } else {
                let t = length > 0 ? remaining / length : 0
                path.line(to: NSPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
                break
            }
        }
        return path
    }

    private static func pointAlong(_ points: [NSPoint], fraction: CGFloat) -> NSPoint {
        var remaining = segmentTotal(points) * min(max(fraction, 0), 1)
        for index in 0..<(points.count - 1) {
            let a = points[index], b = points[index + 1]
            let length = hypot(b.x - a.x, b.y - a.y)
            if remaining <= length {
                let t = length > 0 ? remaining / length : 0
                return NSPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
            }
            remaining -= length
        }
        return points.last ?? .zero
    }

    private static func segmentTotal(_ points: [NSPoint]) -> CGFloat {
        zip(points, points.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
    }
}
