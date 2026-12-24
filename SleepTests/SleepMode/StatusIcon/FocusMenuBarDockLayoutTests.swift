import AppKit
import CoreGraphics
import XCTest
@testable import Sleep

final class FocusMenuBarDockLayoutTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 1800, height: 1169)
    private let auxLeft = CGRect(x: 0, y: 1131, width: 790, height: 38)
    private let auxRight = CGRect(x: 1010, y: 1131, width: 790, height: 38)

    func testBadgeVisibleOnlyWhenSystemSleepIsDisabled() {
        XCTAssertFalse(FocusMenuBarDockLayout.shouldShowBadge(for: nil))
        XCTAssertFalse(FocusMenuBarDockLayout.shouldShowBadge(for: .allowSystemSleep))
        XCTAssertTrue(FocusMenuBarDockLayout.shouldShowBadge(for: .preventSystemSleep))
    }

    func testAppKitRectConversionAndBadgePlacementInTopRightCorner() {
        let axRect = CGRect(x: 1386, y: 8.5, width: 22, height: 22)
        let focusSlot = FocusMenuBarDockLayout.appKitRect(
            fromAXRect: axRect,
            primaryScreenHeight: screen.height
        )
        XCTAssertEqual(focusSlot, CGRect(x: 1386, y: 1138.5, width: 22, height: 22))

        let badge = FocusMenuBarDockLayout.badgePanelFrame(for: focusSlot)
        XCTAssertEqual(badge.size, CGSize(width: 10, height: 10))
        XCTAssertGreaterThan(badge.midX, focusSlot.midX)
        XCTAssertGreaterThan(badge.midY, focusSlot.midY)
        XCTAssertLessThanOrEqual(badge.maxX, focusSlot.maxX + 9)
        XCTAssertLessThanOrEqual(badge.maxY, focusSlot.maxY + 4)

        let scrollZone = FocusMenuBarDockLayout.scrollHitRect(for: focusSlot)
        XCTAssertTrue(scrollZone.contains(CGPoint(x: focusSlot.midX, y: focusSlot.midY)))
        XCTAssertTrue(scrollZone.contains(CGPoint(x: badge.midX, y: badge.midY)))
        XCTAssertLessThan(scrollZone.maxX, focusSlot.maxX + 12)
    }

    @MainActor
    func testBadgesNeverOverlapFocusModeSymbols() throws {
        let focusSlot = CGRect(x: 1380, y: 1138.5, width: 22, height: 22)
        let symbols = [
            "moon.fill", "moon", "bed.double.fill", "bed.double", "book.fill", "book.closed.fill", "book.closed", "mind.and.body",
            "apple.mindfulness", "figure.mind.and.body", "rocket.fill", "person.lanyardcard.fill", "lanyardcard.fill",
            "figure.run", "camera.macro", "bubbles.and.sparkles.fill", "person.fill",
            "person.text.rectangle.fill", "car.fill", "gamecontroller.fill",
            "bicycle", "theatermasks.fill", "tortoise.fill", "laptopcomputer",
            "graduationcap.fill", "tv.fill"
        ]
        let cfg = NSImage.SymbolConfiguration(pointSize: 15.12, weight: .medium)
        let canvas = CGRect(x: 1372, y: 1132, width: 48, height: 34)
        let scale = 2
        let w = Int(canvas.width) * scale
        let h = Int(canvas.height) * scale

        func alphaMask(_ draw: () -> Void) throws -> [UInt8] {
            let rep = try XCTUnwrap(NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
            ))
            rep.size = canvas.size
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            draw()
            NSGraphicsContext.restoreGraphicsState()
            var mask = [UInt8](repeating: 0, count: w * h)
            for y in 0..<h {
                for x in 0..<w where (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.1 {
                    mask[y * w + x] = 1
                }
            }
            return mask
        }

        let styles: [(String, NSImage)] = [
            ("bolt", try XCTUnwrap(FocusMenuBarBadgeArtwork.frames(for: .bolt).last)),
            ("clock", try XCTUnwrap(FocusMenuBarBadgeArtwork.frames(for: .clock).last))
        ]
        var combined = [UInt8](repeating: 0, count: w * h)
        var moonMask: [UInt8] = []
        for name in symbols {
            let drawSymbol: NSImage? = (name == "apple.mindfulness")
                ? FocusMenuBarGlyphPlacement.mindfulnessSymbolImage(diameter: 15.4)
                : NSImage(systemSymbolName: name == "person.lanyardcard.fill" ? "lanyardcard.fill" : (name == "mind.and.body" ? "figure.mind.and.body" : name), accessibilityDescription: nil)?
                    .withSymbolConfiguration(cfg)
            guard let symbol = drawSymbol else { continue }
            let sz = symbol.size
            let drawRect = CGRect(
                x: focusSlot.midX - sz.width / 2 - canvas.minX,
                y: focusSlot.midY - sz.height / 2 - canvas.minY,
                width: sz.width,
                height: sz.height
            )
            let symMask = try alphaMask { symbol.draw(in: drawRect) }
            if name == "moon.fill" { moonMask = symMask }
            for index in combined.indices { combined[index] |= symMask[index] }
            let offset = FocusMenuBarGlyphPlacement.offset(forSymbol: name)
            let badgeFrame = FocusMenuBarDockLayout.badgePanelFrame(for: focusSlot, offset: offset)
            let localBadge = badgeFrame.offsetBy(dx: -canvas.minX, dy: -canvas.minY)
            let badgeMasks = try styles.map { style, image in
                (style, try alphaMask { image.draw(in: localBadge) })
            }
            for (styleName, badgeMask) in badgeMasks {
                let overlap = zip(symMask, badgeMask).reduce(0) { $0 + Int($1.0 & $1.1) }
                XCTAssertEqual(overlap, 0, "\(styleName) badge overlaps \(name) by \(overlap) px")
            }
            let fallbackFrame = FocusMenuBarDockLayout.badgePanelFrame(
                for: focusSlot, offset: FocusMenuBarGlyphPlacement.offset(for: .unknown)
            ).offsetBy(dx: -canvas.minX, dy: -canvas.minY)
            for (styleName, image) in styles {
                let fallbackMask = try alphaMask { image.draw(in: fallbackFrame) }
                let overlap = zip(symMask, fallbackMask).reduce(0) { $0 + Int($1.0 & $1.1) }
                XCTAssertEqual(overlap, 0, "Fallback \(styleName) overlaps \(name) by \(overlap) px")
            }
        }
        let fallbackFrame = FocusMenuBarDockLayout.badgePanelFrame(for: focusSlot)
            .offsetBy(dx: -canvas.minX, dy: -canvas.minY)
        let moonFrame = FocusMenuBarDockLayout.badgePanelFrame(
            for: focusSlot, offset: FocusMenuBarGlyphPlacement.offset(for: .moon)
        ).offsetBy(dx: -canvas.minX, dy: -canvas.minY)
        for style in [FocusMenuBarBadgeStyle.bolt, .clock] {
            for (index, image) in FocusMenuBarBadgeArtwork.frames(for: style).enumerated() {
                let mask = try alphaMask { image.draw(in: fallbackFrame) }
                XCTAssertFalse(zip(combined, mask).contains(where: { $0.0 != 0 && $0.1 != 0 }),
                               "Fallback \(style) overlaps a Focus symbol at frame \(index)")
                let raised = try alphaMask { image.draw(in: moonFrame) }
                XCTAssertFalse(zip(moonMask, raised).contains(where: { $0.0 != 0 && $0.1 != 0 }),
                               "Moon \(style) overlaps at frame \(index)")
            }
        }
    }

    @MainActor
    func testMoonUsesItsIndentationAndUnknownModesStayOutside() {
        let moon = FocusMenuBarGlyphPlacement.offset(for: .moon)
        let fallback = FocusMenuBarGlyphPlacement.offset(for: .unknown)
        XCTAssertLessThan(moon.x, fallback.x)
        XCTAssertLessThanOrEqual(moon.x, 8, "Moon badge should sit in the upper-right hollow: \(moon)")
        XCTAssertLessThanOrEqual(moon.y, 6.5, "Moon badge should sit near the center: \(moon)")
        XCTAssertGreaterThan(moon.y, 0)
        XCTAssertEqual(fallback, FocusMenuBarDockLayout.badgeOffsetFromFocusCenter)
        let slot = CGRect(x: 1380, y: 1138.5, width: 22, height: 22)
        let badge = FocusMenuBarDockLayout.badgePanelFrame(for: slot, offset: moon)
        XCTAssertTrue(FocusMenuBarDockLayout.scrollHitRect(for: slot, offset: moon).contains(badge))

        // Every primary macOS 27 Focus mode has an individual, clear superscript offset inside the gap.
        let primaryModes: [FocusMenuBarGlyph] = [.moon, .bed, .closedBook, .fitness, .appleMindfulness, .personLanyardCard, .rocket, .personal, .driving]
        for glyph in primaryModes {
            let off = FocusMenuBarGlyphPlacement.offset(for: glyph)
            XCTAssertGreaterThanOrEqual(off.x, 5.0, "\(glyph) too far left: \(off)")
            XCTAssertLessThanOrEqual(off.x, 14.5, "\(glyph) too close to next icon: \(off)")
            XCTAssertGreaterThanOrEqual(off.y, 2.0, "\(glyph) too low: \(off)")
            XCTAssertLessThanOrEqual(off.y, 8.5, "\(glyph) too high: \(off)")
            print("FOCUS_OFFSET \(glyph.rawValue) = (\(off.x), \(off.y))")
        }
        XCTAssertLessThan(moon.x, FocusMenuBarGlyphPlacement.offset(for: .bed).x)
    }

    func testFocusGlyphRecognitionHandlesLocalizedAndCustomNames() {
        XCTAssertEqual(FocusMenuBarGlyph.resolve(labels: ["Focus", "Nie przeszkadzać, włączone"]), .moon)
        XCTAssertEqual(FocusMenuBarGlyph.resolve(labels: ["Sleep"]), .bed)
        XCTAssertEqual(FocusMenuBarGlyph.resolve(labels: ["Praca"]), .personLanyardCard)
        XCTAssertEqual(FocusMenuBarGlyph.resolve(labels: ["Czytanie"]), .closedBook)
        XCTAssertEqual(FocusMenuBarGlyph.resolve(labels: ["Uważność"]), .appleMindfulness)
        XCTAssertEqual(FocusMenuBarGlyph.resolve(labels: ["Gry"]), .rocket)
        XCTAssertEqual(FocusMenuBarGlyph.resolve(labels: ["Praca", "moon"]), .outlineMoon)
        XCTAssertEqual(FocusMenuBarGlyph.resolve(labels: ["Moon"]), .moon)
        XCTAssertEqual(FocusMenuBarGlyph.resolve(labels: ["Księżyc"]), .moon)
        XCTAssertEqual(FocusMenuBarGlyph.resolve(labels: ["Focus", "Custom mode"]), .unknown)
        XCTAssertEqual(FocusMenuBarGlyph.resolve(labels: []), .unknown)
    }

    func testMenuBarVisibilityDetectsMissionControlAndAutoHide() {
        let topBarAX = [CGRect(x: 0, y: 0, width: 1800, height: 39)]
        XCTAssertTrue(FocusMenuBarDockLayout.isMenuBarVisible(
            on: screen, menuBarAXRects: topBarAX, primaryScreenHeight: screen.height
        ))
        XCTAssertFalse(FocusMenuBarDockLayout.isMenuBarVisible(
            on: screen, menuBarAXRects: [], primaryScreenHeight: screen.height
        ))
        XCTAssertFalse(FocusMenuBarDockLayout.isMenuBarVisible(
            on: screen, menuBarAXRects: [CGRect(x: 0, y: -39, width: 1800, height: 39)], primaryScreenHeight: screen.height
        ))
        XCTAssertTrue(FocusMenuBarDockLayout.isMenuBarVisible(
            on: screen, menuBarAXRects: nil, primaryScreenHeight: screen.height
        ))
    }

    @MainActor
    func testDockPanelHidesInMissionControlUsingTransientBehavior() {
        let view = FocusMenuBarBadgeView(frame: NSRect(origin: .zero, size: FocusMenuBarDockLayout.badgePanelSize))
        let panel = FocusMenuBarDockPanel.make(contentView: view)
        XCTAssertTrue(panel.collectionBehavior.contains(.transient))
        XCTAssertFalse(panel.collectionBehavior.contains(.stationary))
        XCTAssertTrue(panel.collectionBehavior.contains(.canJoinAllSpaces))
        panel.close()
    }

    func testFocusGlyphOverrideOnlyAppliesWhenMacOSCannotIdentifyTheIcon() {
        XCTAssertEqual(FocusMenuBarGlyphPreference.resolve(.unknown, fallback: "moon.fill"), .moon)
        XCTAssertEqual(FocusMenuBarGlyphPreference.resolve(.bed, fallback: "moon.fill"), .bed)
        XCTAssertEqual(FocusMenuBarGlyphPreference.resolve(.unknown, fallback: "invalid"), .unknown)
        XCTAssertEqual(FocusMenuBarGlyphPreference.resolve(.unknown, fallback: nil), .unknown)
    }

    func testSlotVisibilityRejectsOffscreenNotchAndBelowMenuBar() {
        let cases: [(CGRect, Bool)] = [
            (CGRect(x: 1386, y: 8.5, width: 22, height: 22), true),
            (CGRect(x: 890, y: 8.5, width: 22, height: 22), false),
            (CGRect(x: 1386, y: -12, width: 22, height: 22), false),
            (CGRect(x: 1386, y: 120, width: 22, height: 22), false)
        ]
        for (ax, expected) in cases {
            let slot = FocusMenuBarDockLayout.appKitRect(fromAXRect: ax, primaryScreenHeight: screen.height)
            XCTAssertEqual(FocusMenuBarDockLayout.isSlotVisible(focusSlotRect: slot, axSlotRect: ax, screenFrame: screen, auxiliaryTopLeftArea: auxLeft, auxiliaryTopRightArea: auxRight), expected)
        }
    }

    func testMissingAnchorNeverRestoresGhostStandaloneAfterDocking() {
        XCTAssertEqual(
            FocusMenuBarDockLayout.missingAnchorAction(
                hostRunning: true,
                accessibilityTrusted: true,
                hasEverDocked: true,
                missingAnchorTicks: 999,
                restoreAfterMissingTicks: 55
            ),
            .hideOverlay
        )
        XCTAssertEqual(
            FocusMenuBarDockLayout.missingAnchorAction(
                hostRunning: true,
                accessibilityTrusted: false,
                hasEverDocked: true,
                missingAnchorTicks: 1,
                restoreAfterMissingTicks: 55
            ),
            .restoreStandalone
        )
        XCTAssertEqual(
            FocusMenuBarDockLayout.missingAnchorAction(
                hostRunning: false,
                accessibilityTrusted: true,
                hasEverDocked: true,
                missingAnchorTicks: 1,
                restoreAfterMissingTicks: 55
            ),
            .restoreStandalone
        )
        XCTAssertEqual(
            FocusMenuBarDockLayout.missingAnchorAction(
                hostRunning: true,
                accessibilityTrusted: true,
                hasEverDocked: false,
                missingAnchorTicks: 55,
                restoreAfterMissingTicks: 55
            ),
            .restoreStandalone
        )
    }

    @MainActor
    func testAnimatedBoltBadgeFramesEndpointDimensionsAndTemplate() throws {
        let frames = FocusMenuBarBadgeView.badgeAnimationFrames
        XCTAssertEqual(frames.count, FocusMenuBarBadgeView.animationFrameCount)
        XCTAssertGreaterThanOrEqual(frames.count, 16)
        XCTAssertEqual(frames.first?.size, FocusMenuBarDockLayout.badgePanelSize)
        XCTAssertEqual(frames.last?.size, FocusMenuBarDockLayout.badgePanelSize)
        XCTAssertTrue(frames.first?.isTemplate == true)
        XCTAssertTrue(frames.last?.isTemplate == true)

        func inkRowRange(_ image: NSImage) throws -> (top: Int, bottom: Int)? {
            let size = 20
            let rep = try XCTUnwrap(NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
            ))
            rep.size = FocusMenuBarDockLayout.badgePanelSize
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            image.draw(in: NSRect(origin: .zero, size: rep.size))
            NSGraphicsContext.restoreGraphicsState()
            var top = size, bottom = -1
            for y in 0..<size {
                for x in 0..<size where (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.1 {
                    top = min(top, y); bottom = max(bottom, y)
                }
            }
            return bottom >= top ? (top, bottom) : nil
        }

        // Frame 0 is blank, early leader stays in the upper half, final frame reaches the tip.
        XCTAssertNil(try inkRowRange(XCTUnwrap(frames.first)))
        let early = try XCTUnwrap(inkRowRange(frames[4]))
        let final = try XCTUnwrap(inkRowRange(XCTUnwrap(frames.last)))
        XCTAssertLessThan(early.bottom, 10)
        XCTAssertGreaterThan(final.bottom, early.bottom + 5)
    }

    func testBadgeStyleShowsClockWhenScheduleEnabledAndBoltWhenManual() {
        XCTAssertNil(FocusMenuBarDockLayout.badgeStyle(for: nil, scheduleEnabled: false))
        XCTAssertEqual(FocusMenuBarDockLayout.badgeStyle(for: nil, scheduleEnabled: true), .clock)
        XCTAssertNil(FocusMenuBarDockLayout.badgeStyle(for: .allowSystemSleep, scheduleEnabled: false))
        XCTAssertEqual(FocusMenuBarDockLayout.badgeStyle(for: .allowSystemSleep, scheduleEnabled: true), .clock)
        XCTAssertEqual(FocusMenuBarDockLayout.badgeStyle(for: .preventSystemSleep, scheduleEnabled: false), .bolt)
        XCTAssertEqual(FocusMenuBarDockLayout.badgeStyle(for: .preventSystemSleep, scheduleEnabled: true), .clock)
    }

    @MainActor
    func testAnimatedClockBadgeFramesAndStyleSwitching() {
        let clockFrames = FocusMenuBarBadgeArtwork.frames(for: .clock)
        XCTAssertEqual(clockFrames.count, FocusMenuBarBadgeArtwork.animationFrameCount)
        XCTAssertEqual(clockFrames.first?.size, FocusMenuBarDockLayout.badgePanelSize)
        XCTAssertEqual(clockFrames.last?.size, FocusMenuBarDockLayout.badgePanelSize)
        XCTAssertTrue(clockFrames.first?.isTemplate == true)
        XCTAssertTrue(clockFrames.last?.isTemplate == true)

        let view = FocusMenuBarBadgeView(frame: NSRect(origin: .zero, size: FocusMenuBarDockLayout.badgePanelSize))
        view.setStyle(.clock, policy: .allowSystemSleep, animated: false)
        XCTAssertEqual(view.badgeStyle, .clock)
    }

    @MainActor
    func testBatteryPlacementGeometryStyleScrollAndPulse() {
        XCTAssertNil(FocusMenuBarDockLayout.badgeStyle(for: .allowSystemSleep, scheduleEnabled: false, placement: .battery))
        XCTAssertNil(FocusMenuBarDockLayout.badgeStyle(for: .allowSystemSleep, scheduleEnabled: true, placement: .battery))
        XCTAssertEqual(FocusMenuBarDockLayout.badgeStyle(for: .preventSystemSleep, scheduleEnabled: false, placement: .battery), .bolt)
        XCTAssertEqual(FocusMenuBarDockLayout.badgeStyle(for: .preventSystemSleep, scheduleEnabled: true, placement: .battery), .bolt)
        let compact = FocusMenuBarDockLayout.appKitRect(fromAXRect: CGRect(x: 1562, y: 8.5, width: 26, height: 22), primaryScreenHeight: screen.height)
        let wide = FocusMenuBarDockLayout.appKitRect(fromAXRect: CGRect(x: 1532, y: 8.5, width: 56, height: 22), primaryScreenHeight: screen.height)
        let charging = FocusMenuBarDockLayout.batteryBoltPlacement(for: compact, isPluggedIn: true)
        let unplugged = FocusMenuBarDockLayout.batteryBoltPlacement(for: compact, isPluggedIn: false)
        XCTAssertEqual(charging.panelFrame, FocusMenuBarDockLayout.batteryBoltPlacement(for: wide, isPluggedIn: true).panelFrame)
        XCTAssertEqual(charging.panelFrame.minX, floor(charging.panelFrame.minX))
        XCTAssertEqual(charging.panelFrame.minX + charging.localCenter.x, compact.midX + 5.30, accuracy: 0.01)
        XCTAssertEqual(charging.panelFrame.minY + charging.localCenter.y, compact.midY - 0.15, accuracy: 0.01)
        XCTAssertEqual(unplugged.panelFrame.minX + unplugged.localCenter.x, compact.midX + 7.40, accuracy: 0.01)
        XCTAssertFalse(charging.usesLargeShape)
        let bigCharging = FocusMenuBarDockLayout.batteryBoltPlacement(for: compact, isPluggedIn: true, showsPercentage: false)
        let bigUnplugged = FocusMenuBarDockLayout.batteryBoltPlacement(for: compact, isPluggedIn: false, showsPercentage: false)
        XCTAssertTrue(bigCharging.usesLargeShape && bigUnplugged.usesLargeShape)
        XCTAssertEqual(bigCharging.panelFrame.size, FocusMenuBarDockLayout.batteryBigBadgePanelSize)
        XCTAssertEqual(bigCharging.panelFrame.minX + bigCharging.localCenter.x, compact.midX - 1.15, accuracy: 0.01)
        XCTAssertEqual(bigCharging.panelFrame.minY + bigCharging.localCenter.y, compact.midY + 0.05, accuracy: 0.01)
        XCTAssertEqual(bigUnplugged.panelFrame.minX + bigUnplugged.localCenter.x, compact.midX - 1.25, accuracy: 0.01)
        let halfW = (bigCharging.boltSize.width + bigCharging.strokeWidth + bigCharging.outlineExtraWidth) / 2
        let halfH = (bigCharging.boltSize.height + bigCharging.strokeWidth + bigCharging.outlineExtraWidth) / 2
        XCTAssertGreaterThanOrEqual(bigCharging.localCenter.x - halfW, 0)
        XCTAssertLessThanOrEqual(bigCharging.localCenter.x + halfW, bigCharging.panelFrame.width)
        XCTAssertGreaterThanOrEqual(bigCharging.localCenter.y - halfH, 0)
        XCTAssertLessThanOrEqual(bigCharging.localCenter.y + halfH, bigCharging.panelFrame.height)
        let hit = FocusMenuBarDockLayout.batteryScrollHitRect(for: compact)
        XCTAssertTrue(hit.contains(CGPoint(x: compact.minX + 2, y: compact.midY)) && hit.contains(CGPoint(x: charging.panelFrame.midX, y: charging.panelFrame.midY)))
        let img = FocusMenuBarBadgeView.makeBatteryBoltImage()
        XCTAssertFalse(img.isTemplate); XCTAssertEqual(img.size, FocusMenuBarDockLayout.batteryBadgePanelSize)
        let view = FocusMenuBarBadgeView(frame: NSRect(origin: .zero, size: FocusMenuBarDockLayout.batteryBigBadgePanelSize))
        view.setPlacement(.battery)
        view.configureBatteryBolt(localCenter: bigCharging.localCenter, size: bigCharging.boltSize, strokeWidth: bigCharging.strokeWidth, outlineExtraWidth: bigCharging.outlineExtraWidth, usesLargeShape: bigCharging.usesLargeShape)
        view.startBatteryPulse()
        XCTAssertFalse(view.hasActiveBatteryPulse())
        XCTAssertTrue(view.acceptsFirstMouse(for: nil))
    }

    func testBatteryPercentageWatcherDetectsToggleImmediatelyAndDeduplicates() {
        final class Box: @unchecked Sendable {
            let lock = NSLock(); var value = true; var events: [Bool] = []
        }
        let box = Box(); let exp = expectation(description: "toggle")
        let watcher = BatteryPercentageWatcher(pollInterval: 0.01) { box.lock.lock(); defer { box.lock.unlock() }; return box.value }
        watcher.start { next in
            box.lock.lock(); box.events.append(next); let count = box.events.count; box.lock.unlock()
            if count == 2 { exp.fulfill() }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.025) { box.lock.lock(); box.value = false; box.lock.unlock() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.065) { box.lock.lock(); box.value = true; box.lock.unlock() }
        wait(for: [exp], timeout: 1.0); watcher.stop()
        box.lock.lock(); let recorded = box.events; box.lock.unlock()
        XCTAssertEqual(recorded, [false, true])
    }

    @MainActor
    func testIndicatorToggleAndColorSwatches() {
        XCTAssertNil(FocusMenuBarDockLayout.badgeStyle(for: .preventSystemSleep, scheduleEnabled: true, placement: .focus, indicatorEnabled: false))
        XCTAssertNil(FocusMenuBarDockLayout.badgeStyle(for: .preventSystemSleep, scheduleEnabled: false, placement: .battery, indicatorEnabled: false))
        XCTAssertEqual(SleepMenuBarBadgeColor.allCases.count, 5)
        XCTAssertEqual(SleepMenuBarBadgeColor.blue.focusTint(isDarkAppearance: true, active: false), SleepMenuBarBadgeColor.blue.color)
        var enabled = false; var picked: SleepMenuBarBadgeColor?
        let section = SleepIndicatorPlacementSection(currentEnabled: { enabled }, currentPlacement: { .battery }, currentColor: { .red }, onEnabledChange: { enabled = $0 }, onColorChange: { picked = $0 })
        XCTAssertTrue(section.optionsRow.isHidden); enabled = true; section.reload()
        XCTAssertFalse(section.optionsRow.isHidden); XCTAssertEqual(section.segmentedControl.selectedSegment, 1)
        let view = FocusMenuBarBadgeView(frame: NSRect(origin: .zero, size: FocusMenuBarDockLayout.batteryBadgePanelSize))
        view.setPlacement(.battery); view.setIndicatorColor(.red)
        XCTAssertEqual(view.indicatorColor, .red); XCTAssertNil(picked)
        view.setHitTargetOnly(true)
        XCTAssertTrue(view.isHitTargetOnly); XCTAssertGreaterThan(view.layer?.backgroundColor?.alpha ?? 0, 0)
        view.setHitTargetOnly(false); XCTAssertFalse(view.isHitTargetOnly)
    }
}
