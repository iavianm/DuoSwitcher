import AppKit

enum FlagKind: Hashable {
    case country(String)
    case unitedStatesAndKingdom

    static let languageCountries: [String: String] = [
        "ru": "ru", "uk": "ua", "be": "by", "kk": "kz", "bg": "bg", "sr": "rs", "mk": "mk",
        "de": "de", "fr": "fr", "es": "es", "it": "it", "pt": "pt", "pl": "pl", "cs": "cz", "sk": "sk",
        "hu": "hu", "ro": "ro", "hr": "hr", "sl": "si", "lt": "lt", "lv": "lv", "et": "ee", "fi": "fi",
        "sv": "se", "da": "dk", "nb": "no", "nn": "no", "no": "no", "is": "is", "ga": "ie", "nl": "nl",
        "tr": "tr", "el": "gr", "he": "il", "ar": "arab", "fa": "ir", "hi": "in", "pa": "in", "te": "in",
        "ko": "kr", "ja": "jp", "zh": "cn", "vi": "vn", "th": "th", "id": "id", "ms": "my", "ka": "ge",
        "hy": "am", "az": "az", "uz": "uz", "ky": "kg", "tg": "tj", "mn": "mn", "sq": "al", "bs": "ba",
    ]

    @MainActor
    init?(language: String) {
        let base = language.components(separatedBy: CharacterSet(charactersIn: "-_")).first ?? language
        if base == "en" { self = .unitedStatesAndKingdom; return }
        guard let country = Self.languageCountries[base], FlagRenderer.svg(country) != nil else { return nil }
        self = .country(country)
    }
}

@MainActor
enum FlagRenderer {
    static func wavingFlag(_ kind: FlagKind, size: NSSize = NSSize(width: 26, height: 20)) -> NSImage {
        let image = NSImage(size: size, flipped: true) { bounds in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            drawWaving(kind, in: bounds, context: context)
            return true
        }
        image.isTemplate = false
        return image
    }

    static func textIcon(_ code: String, size: NSSize = NSSize(width: 29, height: 20.5)) -> NSImage {
        let image = NSImage(size: size, flipped: false) { bounds in
            let unit = bounds.height / 16
            let frame = bounds.insetBy(dx: unit, dy: 1.5 * unit)
            let border = NSBezierPath(roundedRect: frame, xRadius: 3.5 * unit, yRadius: 3.5 * unit)
            border.lineWidth = 1.3 * unit
            NSColor.black.setStroke()
            border.stroke()

            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 9.5 * unit, weight: .bold),
                .foregroundColor: NSColor.black,
            ]
            let text = NSAttributedString(string: code.uppercased(), attributes: attributes)
            let textSize = text.size()
            text.draw(at: NSPoint(x: frame.midX - textSize.width / 2, y: frame.midY - textSize.height / 2))
            return true
        }
        image.isTemplate = true
        return image
    }

    private static let waveTurns: CGFloat = 1.1
    private static let wavePhase: CGFloat = 0.5

    private static func wave(at progress: CGFloat) -> (offset: CGFloat, slope: CGFloat) {
        let phase = progress * 2 * .pi * waveTurns + wavePhase
        let strength = 0.35 + 0.65 * progress
        return (sin(phase) * strength, cos(phase) * strength)
    }

    private static func drawWaving(_ kind: FlagKind, in bounds: CGRect, context: CGContext) {
        let amplitude = bounds.height * 0.065
        let flag = bounds.insetBy(dx: bounds.width * 0.03, dy: amplitude + bounds.height * 0.02)
        guard let image = flatFlagImage(kind, size: flag.size) else { return }

        let slices = 64
        let sliceWidth = flag.width / CGFloat(slices)
        for index in 0..<slices {
            let x = flag.minX + CGFloat(index) * sliceWidth
            let offset = amplitude * wave(at: (CGFloat(index) + 0.5) / CGFloat(slices)).offset

            context.saveGState()
            context.clip(to: CGRect(x: x, y: bounds.minY, width: sliceWidth + 0.35, height: bounds.height))
            context.translateBy(x: 0, y: offset + flag.minY + flag.maxY)
            context.scaleBy(x: 1, y: -1)
            context.draw(image, in: flag)
            context.restoreGState()
        }
    }

    private static func flatFlagImage(_ kind: FlagKind, size: CGSize) -> CGImage? {
        let scale: CGFloat = 8
        guard let context = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
                                      bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.translateBy(x: 0, y: size.height * scale)
        context.scaleBy(x: scale, y: -scale)

        let rect = CGRect(origin: .zero, size: size)
        let corner = size.height * 0.14
        let outline = CGPath(roundedRect: rect.insetBy(dx: 0.25, dy: 0.25),
                             cornerWidth: corner, cornerHeight: corner, transform: nil)

        context.saveGState()
        context.addPath(outline)
        context.clip()
        draw(kind, in: rect, context: context)
        drawShading(in: rect, context: context)
        drawGloss(in: rect, context: context)
        context.restoreGState()

        context.addPath(outline)
        context.setStrokeColor(NSColor.black.withAlphaComponent(0.35).cgColor)
        context.setLineWidth(0.5)
        context.strokePath()
        return context.makeImage()
    }

    private static func drawShading(in rect: CGRect, context: CGContext) {
        let steps = 48
        var colors: [CGColor] = []
        var locations: [CGFloat] = []
        for step in 0...steps {
            let progress = CGFloat(step) / CGFloat(steps)
            let slope = wave(at: progress).slope
            let color = slope > 0
                ? NSColor.white.withAlphaComponent(0.32 * slope)
                : NSColor.black.withAlphaComponent(0.26 * -slope)
            colors.append(color.cgColor)
            locations.append(progress)
        }
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                        colors: colors as CFArray, locations: locations) else { return }
        context.drawLinearGradient(gradient, start: CGPoint(x: rect.minX, y: rect.midY),
                                   end: CGPoint(x: rect.maxX, y: rect.midY), options: [])
    }

    private static func drawGloss(in rect: CGRect, context: CGContext) {
        let colors = [NSColor.white.withAlphaComponent(0.22).cgColor, NSColor.white.withAlphaComponent(0).cgColor]
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray,
                                        locations: [0, 1]) else { return }
        context.drawLinearGradient(gradient, start: CGPoint(x: rect.midX, y: rect.minY),
                                   end: CGPoint(x: rect.midX, y: rect.midY), options: [])
    }

    static var flagsDirectory: URL? = Bundle.main.resourceURL?.appending(path: "Flags")
    private static var svgCache: [String: NSImage] = [:]

    static func svg(_ country: String) -> NSImage? {
        if let cached = svgCache[country] { return cached }
        guard let url = flagsDirectory?.appending(path: "\(country).svg"),
              let image = NSImage(contentsOf: url)
        else { return nil }
        svgCache[country] = image
        return image
    }

    static func draw(_ kind: FlagKind, in rect: CGRect, context: CGContext) {
        switch kind {
        case .country(let code):
            drawSVG(code, in: rect, context: context)
        case .unitedStatesAndKingdom:
            drawSVG("gb", in: rect, context: context)
            let triangle = CGMutablePath()
            triangle.move(to: CGPoint(x: rect.minX, y: rect.minY))
            triangle.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            triangle.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            triangle.closeSubpath()
            context.saveGState()
            context.addPath(triangle)
            context.clip()
            drawSVG("us", in: rect, context: context)
            context.restoreGState()
            context.move(to: CGPoint(x: rect.maxX, y: rect.minY))
            context.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            context.setStrokeColor(NSColor.white.cgColor)
            context.setLineWidth(rect.height * 0.09)
            context.strokePath()
        }
    }

    private static func drawSVG(_ code: String, in rect: CGRect, context: CGContext) {
        guard let image = svg(code) else {
            context.setFillColor(NSColor.gray.cgColor)
            context.fill(rect)
            return
        }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        NSGraphicsContext.restoreGraphicsState()
    }
}
