import Cocoa

struct SleepModeIconGlyphComponent {
    let image: NSImage
    let center: NSPoint
}

struct SleepModeIconGlyphSet {
    let filledMoon: NSImage
    let outlinedMoon: NSImage
    let firstStar: SleepModeIconGlyphComponent
    let secondStar: SleepModeIconGlyphComponent
}

enum SleepModeIconGlyphExtractor {
    private struct RasterComponent {
        let pixels: [Int]
        let center: NSPoint
    }

    private static let rasterScale = 8
    private static let alphaThreshold: CGFloat = 0.01
    private static let outlineThickness = 5

    static func glyphs(from fullGlyph: NSImage) -> SleepModeIconGlyphSet? {
        guard
            let bitmap = bitmap(of: fullGlyph),
            let components = components(in: bitmap),
            components.count == 3,
            let filledMoon = image(
                from: bitmap,
                sourceSize: fullGlyph.size,
                component: components[0]
            ),
            let outlinedMoon = outlineImage(
                from: bitmap,
                sourceSize: fullGlyph.size,
                component: components[0]
            ),
            let firstStar = glyphComponent(
                from: bitmap,
                sourceSize: fullGlyph.size,
                rasterComponent: components[1]
            ),
            let secondStar = glyphComponent(
                from: bitmap,
                sourceSize: fullGlyph.size,
                rasterComponent: components[2]
            )
        else {
            return nil
        }

        return SleepModeIconGlyphSet(
            filledMoon: filledMoon,
            outlinedMoon: outlinedMoon,
            firstStar: firstStar,
            secondStar: secondStar
        )
    }

    private static func bitmap(of image: NSImage) -> NSBitmapImageRep? {
        let width = Int(
            (image.size.width * CGFloat(rasterScale)).rounded(.up)
        )
        let height = Int(
            (image.size.height * CGFloat(rasterScale)).rounded(.up)
        )
        guard width > 0, height > 0 else {
            return nil
        }

        guard
            let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: width,
                pixelsHigh: height,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
            ),
            let context = NSGraphicsContext(bitmapImageRep: bitmap)
        else {
            return nil
        }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        image.draw(
            in: NSRect(x: 0, y: 0, width: width, height: height),
            from: NSRect(origin: .zero, size: image.size),
            operation: .sourceOver,
            fraction: 1
        )
        NSGraphicsContext.restoreGraphicsState()
        return bitmap
    }

    private static func components(
        in bitmap: NSBitmapImageRep
    ) -> [RasterComponent]? {
        let width = bitmap.pixelsWide
        let height = bitmap.pixelsHigh
        let pixelCount = width * height
        guard pixelCount > 0 else {
            return nil
        }

        let opaquePixels = (0..<pixelCount).map { pixel in
            let x = pixel % width
            let y = pixel / width
            return (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > alphaThreshold
        }

        var visited = [Bool](repeating: false, count: pixelCount)
        var result: [RasterComponent] = []

        for seed in opaquePixels.indices where opaquePixels[seed] && !visited[seed] {
            var queue = [seed]
            var queueIndex = 0
            var pixels: [Int] = []
            var minimumX = width
            var maximumX = 0
            var minimumY = height
            var maximumY = 0
            visited[seed] = true

            while queueIndex < queue.count {
                let pixel = queue[queueIndex]
                queueIndex += 1
                pixels.append(pixel)

                let x = pixel % width
                let y = pixel / width
                minimumX = min(minimumX, x)
                maximumX = max(maximumX, x)
                minimumY = min(minimumY, y)
                maximumY = max(maximumY, y)

                for verticalOffset in -1...1 {
                    for horizontalOffset in -1...1
                    where horizontalOffset != 0 || verticalOffset != 0 {
                        let nextX = x + horizontalOffset
                        let nextY = y + verticalOffset
                        guard
                            nextX >= 0,
                            nextX < width,
                            nextY >= 0,
                            nextY < height
                        else {
                            continue
                        }

                        let next = nextY * width + nextX
                        guard opaquePixels[next], !visited[next] else {
                            continue
                        }
                        visited[next] = true
                        queue.append(next)
                    }
                }
            }

            let center = NSPoint(
                x: CGFloat(minimumX + maximumX + 1) / 2 / CGFloat(rasterScale),
                y: CGFloat(minimumY + maximumY + 1) / 2 / CGFloat(rasterScale)
            )
            result.append(RasterComponent(pixels: pixels, center: center))
        }

        return result.sorted { $0.pixels.count > $1.pixels.count }
    }

    private static func glyphComponent(
        from bitmap: NSBitmapImageRep,
        sourceSize: NSSize,
        rasterComponent: RasterComponent
    ) -> SleepModeIconGlyphComponent? {
        guard
            let image = image(
                from: bitmap,
                sourceSize: sourceSize,
                component: rasterComponent
            )
        else {
            return nil
        }

        return SleepModeIconGlyphComponent(
            image: image,
            center: rasterComponent.center
        )
    }

    private static func image(
        from bitmap: NSBitmapImageRep,
        sourceSize: NSSize,
        component: RasterComponent
    ) -> NSImage? {
        guard let destination = blankBitmap(matching: bitmap) else {
            return nil
        }

        for pixel in component.pixels {
            let x = pixel % bitmap.pixelsWide
            let y = pixel / bitmap.pixelsWide
            guard let color = bitmap.colorAt(x: x, y: y) else {
                continue
            }
            destination.setColor(color, atX: x, y: y)
        }

        return image(from: destination, size: sourceSize)
    }

    private static func outlineImage(
        from bitmap: NSBitmapImageRep,
        sourceSize: NSSize,
        component: RasterComponent
    ) -> NSImage? {
        let width = bitmap.pixelsWide
        let height = bitmap.pixelsHigh
        var moonMask = [Bool](repeating: false, count: width * height)
        for pixel in component.pixels {
            moonMask[pixel] = true
        }

        guard let destination = blankBitmap(matching: bitmap) else {
            return nil
        }

        for pixel in component.pixels {
            let x = pixel % width
            let y = pixel / width
            guard
                touchesOutsideMoon(
                    x: x,
                    y: y,
                    moonMask: moonMask,
                    width: width,
                    height: height
                ),
                let color = bitmap.colorAt(x: x, y: y)
            else {
                continue
            }
            destination.setColor(color, atX: x, y: y)
        }

        return image(from: destination, size: sourceSize)
    }

    private static func touchesOutsideMoon(
        x: Int,
        y: Int,
        moonMask: [Bool],
        width: Int,
        height: Int
    ) -> Bool {
        for verticalOffset in -outlineThickness...outlineThickness {
            for horizontalOffset in -outlineThickness...outlineThickness {
                let nextX = x + horizontalOffset
                let nextY = y + verticalOffset
                guard
                    nextX >= 0,
                    nextX < width,
                    nextY >= 0,
                    nextY < height
                else {
                    return true
                }
                if !moonMask[nextY * width + nextX] {
                    return true
                }
            }
        }
        return false
    }

    private static func blankBitmap(
        matching source: NSBitmapImageRep
    ) -> NSBitmapImageRep? {
        NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: source.pixelsWide,
            pixelsHigh: source.pixelsHigh,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )
    }

    private static func image(
        from bitmap: NSBitmapImageRep,
        size: NSSize
    ) -> NSImage {
        let image = NSImage(size: size)
        image.addRepresentation(bitmap)
        image.isTemplate = false
        return image
    }
}
