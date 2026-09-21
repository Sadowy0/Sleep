import Cocoa

@MainActor
enum HourTimelineGeometry {
    static let hPadding: CGFloat = 3.0
    static let legendWidth: CGFloat = 18.0
    static let legendSpacing: CGFloat = 4.0
    static let labelHeight: CGFloat = 11.0
    static let labelSpacing: CGFloat = 6.0

    struct MilestoneLabel {
        let hour: Int
        let string: NSString
        let width: CGFloat
    }

    static let milestones: [Int] = [0, 6, 12, 18, 23]

    static let milestoneFormatter: NumberFormatter = {
        let nf = NumberFormatter()
        nf.minimumIntegerDigits = 2
        nf.maximumIntegerDigits = 2
        nf.locale = .autoupdatingCurrent
        return nf
    }()

    static let textAttrs: [NSAttributedString.Key: Any] = {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let textColor = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? .white : .labelColor
        }
        return [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 9.0, weight: .semibold),
            .foregroundColor: textColor,
            .paragraphStyle: style
        ]
    }()

    static let milestoneLabels: [MilestoneLabel] = {
        milestones.map { hour in
            let formatted = milestoneFormatter.string(from: NSNumber(value: hour)) ?? String(format: "%02d", hour)
            let str = formatted as NSString
            let strSize = str.size(withAttributes: textAttrs)
            let width = ceil(strSize.width) + 2.0
            return MilestoneLabel(hour: hour, string: str, width: width)
        }
    }()

    static func leftBarsOffset(bounds: NSRect) -> CGFloat {
        bounds.minX + hPadding + legendWidth + legendSpacing
    }

    static func availableBarsWidth(bounds: NSRect) -> CGFloat {
        bounds.width - (2.0 * hPadding) - legendWidth - legendSpacing
    }

    static func slotXForHour(_ hour: Int, bounds: NSRect, isRTL: Bool) -> CGFloat {
        let totalHours = 24
        let availableWidth = availableBarsWidth(bounds: bounds)
        guard availableWidth > 0 else { return 0 }
        let slotWidth = availableWidth / CGFloat(totalHours)
        let leftOffset = leftBarsOffset(bounds: bounds)
        let barsRight = bounds.maxX - hPadding
        if isRTL {
            return barsRight - CGFloat(hour + 1) * slotWidth
        } else {
            return leftOffset + CGFloat(hour) * slotWidth
        }
    }

    static func hourIndex(at point: NSPoint, bounds: NSRect, isRTL: Bool) -> Int? {
        guard bounds.contains(point) else { return nil }
        let availableWidth = availableBarsWidth(bounds: bounds)
        guard availableWidth > 0 else { return nil }

        let barBottom = bounds.minY + labelHeight + labelSpacing
        let barAreaHeight = max(bounds.height - labelHeight - labelSpacing, 10.0)

        guard point.y >= (barBottom - 2.0) && point.y <= (barBottom + barAreaHeight + 2.0) else {
            return nil
        }

        let leftOffset = leftBarsOffset(bounds: bounds)
        let barsRight = bounds.maxX - hPadding
        guard point.x >= leftOffset && point.x <= barsRight else {
            return nil
        }

        let relX: CGFloat = isRTL ? (barsRight - point.x) : (point.x - leftOffset)
        guard relX >= 0 else { return nil }
        let slotWidth = availableWidth / 24.0
        let index = Int(relX / slotWidth)
        guard index >= 0, index < 24 else { return nil }
        return index
    }

    static func pillRect(
        for hour: Int,
        bounds: NSRect,
        isRTL: Bool,
        isActive: Bool,
        isHovered: Bool
    ) -> NSRect {
        let availableWidth = availableBarsWidth(bounds: bounds)
        guard availableWidth > 0, hour >= 0, hour < 24 else { return .zero }
        let slotWidth = availableWidth / 24.0
        let slotX = slotXForHour(hour, bounds: bounds, isRTL: isRTL)
        let barWidth = max(slotWidth - 2.5, 3.5)
        let barX = slotX + (slotWidth - barWidth) / 2.0

        let barAreaHeight = max(bounds.height - labelHeight - labelSpacing, 10.0)
        let barBottom = bounds.minY + labelHeight + labelSpacing

        let barHeight: CGFloat
        if isActive {
            barHeight = barAreaHeight
        } else {
            barHeight = isHovered ? max(barAreaHeight * 0.65, 14.0) : max(barAreaHeight * 0.35, 7.0)
        }

        return NSRect(x: barX, y: barBottom, width: barWidth, height: barHeight)
    }

    static func rectForHour(_ hour: Int, bounds: NSRect, isRTL: Bool) -> NSRect {
        let availableWidth = availableBarsWidth(bounds: bounds)
        guard availableWidth > 0, hour >= 0, hour < 24 else { return .zero }
        let slotWidth = availableWidth / 24.0
        let slotX = slotXForHour(hour, bounds: bounds, isRTL: isRTL)
        return NSRect(x: slotX, y: bounds.minY, width: slotWidth, height: bounds.height)
    }

    // MARK: - Drawing Helpers

    static func drawMicroLegend(bounds: NSRect, barBottom: CGFloat, barAreaHeight: CGFloat) {
        let legendX = bounds.minX + hPadding
        let iconSize: CGFloat = 12.0
        let iconX = legendX + (legendWidth - iconSize) / 2.0
        let sunRect = NSRect(
            x: iconX,
            y: barBottom + barAreaHeight - iconSize - 1.0,
            width: iconSize,
            height: iconSize
        )
        let moonRect = NSRect(
            x: iconX,
            y: barBottom + 0.5,
            width: iconSize,
            height: iconSize
        )
        drawLegendIcon(named: "sun.max.fill", in: sunRect)
        drawLegendIcon(named: "moon.stars.fill", in: moonRect)
    }

    private static func drawLegendIcon(named symbolName: String, in rect: NSRect) {
        let configuration = NSImage.SymbolConfiguration(pointSize: rect.height, weight: .medium)
        guard let source = NSImage(
            systemSymbolName: symbolName,
            accessibilityDescription: nil
        )?.withSymbolConfiguration(configuration) else {
            return
        }

        let tinted = NSImage(size: source.size, flipped: false) { destinationRect in
            source.draw(in: destinationRect)
            NSColor.white.set()
            destinationRect.fill(using: .sourceAtop)
            return true
        }
        tinted.draw(
            in: rect,
            from: NSRect(origin: .zero, size: tinted.size),
            operation: .sourceOver,
            fraction: 1.0,
            respectFlipped: true,
            hints: nil
        )
    }

    static func drawMilestones(bounds: NSRect, slotWidth: CGFloat, isRTL: Bool, activeBadgeRect: NSRect?) {
        let minAllowedX = leftBarsOffset(bounds: bounds)
        let maxAllowedX = bounds.maxX - hPadding
        for label in milestoneLabels {
            let slotX = slotXForHour(label.hour, bounds: bounds, isRTL: isRTL)
            let barCenterX = slotX + (slotWidth / 2.0)
            let idealLabelX = barCenterX - (label.width / 2.0)
            let labelX = max(minAllowedX, min(idealLabelX, maxAllowedX - label.width))
            let labelRect = NSRect(x: labelX, y: bounds.minY, width: label.width, height: labelHeight)

            if let activeBadgeRect, labelRect.intersects(activeBadgeRect.insetBy(dx: -5.0, dy: -2.0)) {
                continue
            }

            label.string.draw(in: labelRect, withAttributes: textAttrs)
        }
    }

    static func drawHoverBadge(hovered: Int, badgeRect: NSRect, isActive: Bool, activeColor: NSColor) {
        let hourFormatted = milestoneFormatter.string(from: NSNumber(value: hovered)) ?? String(format: "%02d", hovered)
        let timeStr = "\(hourFormatted):00" as NSString
        let badgePath = NSBezierPath(roundedRect: badgeRect, xRadius: 3.5, yRadius: 3.5)
        let badgeFillColor = isActive
            ? activeColor
            : NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    ? NSColor(white: 0.35, alpha: 1.0)
                    : NSColor(white: 0.65, alpha: 1.0)
            }
        badgeFillColor.setFill()
        badgePath.fill()

        let badgeAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 9.0, weight: .bold),
            .foregroundColor: NSColor.white,
            .paragraphStyle: textAttrs[.paragraphStyle] ?? NSMutableParagraphStyle()
        ]
        let textSize = timeStr.size(withAttributes: badgeAttrs)
        let textY = badgeRect.minY + ((badgeRect.height - textSize.height) / 2.0)
        let textRect = NSRect(x: badgeRect.minX, y: textY, width: badgeRect.width, height: textSize.height)
        timeStr.draw(in: textRect, withAttributes: badgeAttrs)
    }
}
