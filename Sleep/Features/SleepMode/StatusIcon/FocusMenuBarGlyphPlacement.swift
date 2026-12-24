import AppKit
import Foundation

/// Default Focus modes have localized names. Unrecognized modes use the
/// conservative placement outside the glyph.
enum FocusMenuBarGlyph: String, CaseIterable, Sendable {
    case moon = "moon.fill"
    case bed = "bed.double.fill"
    case work = "briefcase.fill"
    case personal = "person.fill"
    case driving = "car.fill"
    case fitness = "figure.run"
    case reading = "book.fill"
    case gaming = "gamecontroller.fill"
    case mindfulness = "mind.and.body"
    case appleMindfulness = "apple.mindfulness"
    case figureMindAndBody = "figure.mind.and.body"
    case rocket = "rocket.fill"
    case personLanyardCard = "person.lanyardcard.fill"
    case lanyardCard = "lanyardcard.fill"
    case outlineMoon = "moon"
    case outlineBed = "bed.double"
    case outlineBook = "book.closed"
    case closedBook = "book.closed.fill"
    case macro = "camera.macro"
    case bubbles = "bubbles.and.sparkles.fill"
    case personCard = "person.text.rectangle.fill"
    case bicycle = "bicycle"
    case theater = "theatermasks.fill"
    case tortoise = "tortoise.fill"
    case laptop = "laptopcomputer"
    case graduation = "graduationcap.fill"
    case television = "tv.fill"
    case unknown = ""

    static func resolve(labels: [String]) -> Self {
        for label in labels {
            let original = label.trimmingCharacters(in: .whitespacesAndNewlines)
            if original == "Moon" || original == "Księżyc" { return .moon }
            let trimmed = original.lowercased()
            if let symbol = allCases.first(where: { $0 != .unknown && $0.rawValue == trimmed }) {
                return symbol
            }
        }
        let names = labels.joined(separator: " ").folding(
            options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX")
        )
        let modes: [(Self, [String])] = [
            (.moon, ["do not disturb", "nie przeszkadzac", "reduce interruptions", "ogranicz zaklocenia", "crescent moon", "ksiezyc"]),
            (.bed, ["sleep", "sen"]),
            (.personLanyardCard, ["work", "praca"]),
            (.personal, ["personal", "osobiste"]),
            (.driving, ["driving", "prowadzenie"]),
            (.fitness, ["fitness", "trening"]),
            (.closedBook, ["reading", "czytanie"]),
            (.rocket, ["gaming", "gry"]),
            (.appleMindfulness, ["mindfulness", "uwaznosc"])
        ]
        return modes.first { _, aliases in
            aliases.contains {
                names.range(of: "\\b" + NSRegularExpression.escapedPattern(for: $0) + "\\b",
                            options: .regularExpression) != nil
            }
        }?.0 ?? .unknown
    }
}

enum FocusMenuBarGlyphPreference {
    static let key = "focusMenuBarFallbackGlyph"

    static func resolve(_ detected: FocusMenuBarGlyph, fallback: String?) -> FocusMenuBarGlyph {
        guard detected == .unknown, let fallback, let glyph = FocusMenuBarGlyph(rawValue: fallback) else {
            return detected
        }
        return glyph
    }
}

/// Finds the nearest clear position using the symbol and both badge animations.
/// Coordinates are relative to the center of the Focus slot in AppKit points.
@MainActor
enum FocusMenuBarGlyphPlacement {
    private struct Pixel: Hashable { let x: Int; let y: Int }

    private static let scale = 4
    private static let canvas = CGSize(width: 48, height: 32)
    private static var offsets: [String: CGPoint] = [:]
    private static let badgePixels: [Pixel] = {
        let frames = FocusMenuBarBadgeArtwork.boltFrames + FocusMenuBarBadgeArtwork.clockFrames
        return pixels(images: frames, canvas: FocusMenuBarDockLayout.badgePanelSize,
                      imageRect: CGRect(origin: .zero, size: FocusMenuBarDockLayout.badgePanelSize))
    }()

    static func offset(for glyph: FocusMenuBarGlyph) -> CGPoint {
        guard glyph != .unknown else { return FocusMenuBarDockLayout.badgeOffsetFromFocusCenter }
        return offset(forSymbol: glyph.rawValue)
    }

    static func offset(for symbolName: String?, fallbackGlyph: FocusMenuBarGlyph) -> CGPoint {
        if let symbolName, !symbolName.isEmpty { return offset(forSymbol: symbolName) }
        return offset(for: fallbackGlyph)
    }

    static func menuImage(for glyph: FocusMenuBarGlyph) -> NSImage? {
        guard glyph != .unknown else { return nil }
        if glyph == .appleMindfulness { return mindfulnessSymbolImage(diameter: 14.0) }
        return NSImage(systemSymbolName: symbolAlias(for: glyph.rawValue), accessibilityDescription: nil)
    }

    static func offset(forSymbol name: String) -> CGPoint {
        if let cached = offsets[name] { return cached }
        guard let symbol = symbolImageForMeasurement(name) else {
            return FocusMenuBarDockLayout.badgeOffsetFromFocusCenter
        }
        let rect = CGRect(x: (canvas.width - symbol.size.width) / 2,
                          y: (canvas.height - symbol.size.height) / 2,
                          width: symbol.size.width, height: symbol.size.height)
        let ink = pixels(images: [symbol], canvas: canvas, imageRect: rect)
        guard !ink.isEmpty, !badgePixels.isEmpty else { return FocusMenuBarDockLayout.badgeOffsetFromFocusCenter }

        // Reserve 1.5 points around the symbol, including antialiased edges.
        var blocked = Set<Pixel>()
        let gap = 6
        for pixel in ink {
            for dx in -gap...gap {
                for dy in -gap...gap where dx * dx + dy * dy <= gap * gap {
                    blocked.insert(Pixel(x: pixel.x + dx, y: pixel.y + dy))
                }
            }
        }
        let centerX = Int(canvas.width) * scale / 2
        let centerY = Int(canvas.height) * scale / 2
        let badgeHalf = Int(FocusMenuBarDockLayout.badgePanelSize.width) * scale / 2
        func isClear(x: CGFloat, y: CGFloat) -> Bool {
            let originX = centerX + Int(x * CGFloat(scale)) - badgeHalf
            let originY = centerY - Int(y * CGFloat(scale)) - badgeHalf
            return !badgePixels.contains { blocked.contains(Pixel(x: originX + $0.x, y: originY + $0.y)) }
        }
        var best: CGPoint?
        var bestScore = CGFloat.infinity
        let isMoon = name == FocusMenuBarGlyph.moon.rawValue || name == FocusMenuBarGlyph.outlineMoon.rawValue
        let target: CGPoint = switch name {
        case "moon", "moon.fill": CGPoint(x: 6.0, y: 2.0)
        case "bed.double", "bed.double.fill": CGPoint(x: 10.0, y: 4.5)
        case "book.closed", "book.closed.fill": CGPoint(x: 9.5, y: 5.0)
        case "book.fill": CGPoint(x: 10.0, y: 5.0)
        case "figure.run": CGPoint(x: 9.0, y: 5.0)
        case "apple.mindfulness": CGPoint(x: 10.0, y: 6.0)
        case "camera.macro", "mind.and.body", "figure.mind.and.body": CGPoint(x: 9.5, y: 4.5)
        case "lanyardcard.fill", "person.lanyardcard.fill": CGPoint(x: 9.5, y: 5.0)
        case "briefcase.fill": CGPoint(x: 10.0, y: 5.0)
        case "person.fill": CGPoint(x: 8.5, y: 4.5)
        case "car.fill": CGPoint(x: 10.0, y: 4.5)
        case "gamecontroller.fill", "rocket.fill": CGPoint(x: 10.5, y: 5.0)
        default: CGPoint(x: 9.0, y: 4.5)
        }
        for x in stride(from: 3.0, through: 17.0, by: 0.5) {
            for y in stride(from: 0.0, through: 8.5, by: 0.5) {
                guard isClear(x: x, y: y) else { continue }
                let score = pow(x - target.x, 2) + pow(y - target.y, 2)
                if score < bestScore {
                    bestScore = score
                    best = CGPoint(x: x, y: y)
                }
            }
        }
        var result = best ?? FocusMenuBarDockLayout.badgeOffsetFromFocusCenter
        if isMoon, best != nil {
            for _ in 0..<5 {
                let raisedY = result.y + 0.5
                guard isClear(x: result.x, y: raisedY) else { break }
                result.y = raisedY
            }
        }
        offsets[name] = result
        return result
    }

    private static func symbolAlias(for name: String) -> String {
        switch name {
        case "person.lanyardcard.fill": "lanyardcard.fill"
        case "mind.and.body": "figure.mind.and.body"
        default: name
        }
    }

    private static func symbolImageForMeasurement(_ name: String) -> NSImage? {
        if name == "apple.mindfulness" { return mindfulnessSymbolImage(diameter: 15.4) }
        if name == "rocket.fill" { return rocketFallbackMaskImage() }
        let config = NSImage.SymbolConfiguration(pointSize: 15.12, weight: .medium)
        return NSImage(systemSymbolName: symbolAlias(for: name), accessibilityDescription: nil)?
            .withSymbolConfiguration(config)
    }

    /// Six interlocking rings matching macOS 27's private `apple.mindfulness` Focus glyph.
    static func mindfulnessSymbolImage(diameter: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: 20, height: 20), flipped: false) { rect in
            let cx = rect.midX, cy = rect.midY
            let ringRadius = diameter * 0.27
            let orbit = diameter * 0.23
            NSColor.black.setStroke()
            for index in 0..<6 {
                let angle = CGFloat(index) * .pi / 3.0
                let ox = cx + cos(angle) * orbit
                let oy = cy + sin(angle) * orbit
                let ring = NSBezierPath(ovalIn: NSRect(
                    x: ox - ringRadius, y: oy - ringRadius,
                    width: ringRadius * 2, height: ringRadius * 2
                ))
                ring.lineWidth = 1.2
                ring.stroke()
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    /// Conservative silhouette for macOS 27's private `rocket.fill` Focus glyph.
    private static func rocketFallbackMaskImage() -> NSImage {
        NSImage(size: NSSize(width: 20, height: 20), flipped: false) { rect in
            NSGraphicsContext.current?.saveGraphicsState()
            let transform = NSAffineTransform()
            transform.translateX(by: rect.midX, yBy: rect.midY)
            transform.rotate(byDegrees: -45)
            transform.concat()
            NSColor.black.setFill()
            NSBezierPath(roundedRect: NSRect(x: -4.2, y: -8.6, width: 8.4, height: 17.2), xRadius: 4.2, yRadius: 4.2).fill()
            NSBezierPath(roundedRect: NSRect(x: -7.8, y: -6.5, width: 15.6, height: 5.5), xRadius: 1.5, yRadius: 1.5).fill()
            NSGraphicsContext.current?.restoreGraphicsState()
            return true
        }
    }

    // Bitmap rows run from the top of the canvas. All images share the same scale.
    private static func pixels(images: [NSImage], canvas: CGSize, imageRect: CGRect) -> [Pixel] {
        let width = Int(canvas.width) * scale
        let height = Int(canvas.height) * scale
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = rgba.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(
                data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ) else { return false }
            context.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            for image in images { image.draw(in: imageRect, from: .zero, operation: .sourceOver, fraction: 1) }
            NSGraphicsContext.restoreGraphicsState()
            context.flush()
            return true
        }
        guard drawn else { return [] }
        var result: [Pixel] = []
        for y in 0..<height {
            for x in 0..<width where rgba[(y * width + x) * 4 + 3] > 25 {
                result.append(Pixel(x: x, y: y))
            }
        }
        return result
    }
}
