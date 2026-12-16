import AppKit

@MainActor
enum CalendarIconRenderer {
    private static let background: NSImage? = {
        #if SWIFT_PACKAGE
        guard let root = Bundle.module.resourceURL else { return nil }
        return NSImage(contentsOf: root.appendingPathComponent("Assets.xcassets/CalendarBackground.imageset/calendar.png"))
        #else
        return NSImage(named: "CalendarBackground")
        #endif
    }()

    static func dock(day: Int) -> NSImage {
        render(day: day, size: 512, compact: false)
    }

    static func menuBar(day: Int) -> NSImage {
        render(day: day, size: 22, compact: true)
    }

    private static func render(day: Int, size: CGFloat, compact: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size))
        for scale in [1, 2] {
            let pixels = Int(size) * scale
            guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
                let context = NSGraphicsContext(bitmapImageRep: bitmap) else { continue }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            context.imageInterpolation = .high
            draw(day: day, side: CGFloat(pixels), compact: compact)
            NSGraphicsContext.restoreGraphicsState()
            bitmap.size = image.size
            image.addRepresentation(bitmap)
        }
        image.isTemplate = false
        return image
    }

    private static func draw(day: Int, side: CGFloat, compact: Bool) {
        let bounds = NSRect(x: 0, y: 0, width: side, height: side)
        // 菜单栏减少外围留白，给两位数字留出足够的像素。
        let inset = compact ? -side * 0.065 : 0
        let paper = bounds.insetBy(dx: inset, dy: inset)
        background?.draw(in: paper)
        let text = String(day) as NSString
        let font = NSFont.systemFont(ofSize: paper.width * (compact ? 0.54 : 0.49), weight: .bold)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor(srgbRed: 0.20, green: 0.19, blue: 0.18, alpha: 1)
        ]
        let width = text.size(withAttributes: attributes).width
        // 以数字大写高度对齐纸面中心，略微避开右下角的卷页。
        let baseline = paper.minY + paper.height * 0.45 - font.capHeight / 2
        text.draw(at: NSPoint(x: paper.midX - paper.width * 0.012 - width / 2,
                              y: baseline + font.descender), withAttributes: attributes)
    }
}
