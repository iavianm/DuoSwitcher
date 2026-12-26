import AppKit

let silhouette = NSImage(contentsOf: URL(filePath: CommandLine.arguments[1]))!
let outputDirectory = URL(filePath: CommandLine.arguments[2])
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let canvas = CGRect(x: 0, y: 0, width: 1398.0 / 1.536, height: 1000)
let area = CGRect(x: -100, y: -100, width: 1200, height: 1200)

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

func bitmap(_ width: Int, _ height: Int) -> CGContext {
    CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

func gradient(_ ctx: CGContext, _ colors: [CGColor], from: CGPoint, to: CGPoint) {
    let g = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!
    ctx.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

func draw(_ ctx: CGContext, _ image: NSImage, in rect: CGRect) {
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
    image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    NSGraphicsContext.restoreGraphicsState()
}

func masked(_ ctx: CGContext, blur: Double, background: CGFloat = 0, shape: (CGContext) -> Void, _ paint: () -> Void) {
    let mask = CGContext(data: nil, width: 1200, height: 1200, bitsPerComponent: 8, bytesPerRow: 0,
                         space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    mask.setFillColor(gray: background, alpha: 1)
    mask.fill(CGRect(x: 0, y: 0, width: 1200, height: 1200))
    mask.translateBy(x: 100, y: 100)
    mask.setFillColor(gray: 1 - background, alpha: 1)
    mask.setStrokeColor(gray: 1 - background, alpha: 1)
    shape(mask)
    let source = CIImage(cgImage: mask.makeImage()!)
    let image = CIContext(options: [.workingColorSpace: NSNull()])
        .createCGImage(source.clampedToExtent().applyingGaussianBlur(sigma: blur), from: source.extent,
                       format: .L8, colorSpace: CGColorSpaceCreateDeviceGray())!
    ctx.saveGState()
    ctx.clip(to: area, mask: image)
    paint()
    ctx.restoreGState()
}

func curve(_ from: CGPoint, _ control: CGPoint, _ to: CGPoint) -> CGPath {
    let path = CGMutablePath()
    path.move(to: from)
    path.addQuadCurve(to: to, control: control)
    return path
}

func wash(_ color: CGColor) {
    context.setFillColor(color)
    context.fill(area)
}

func stroke(_ path: CGPath, width: CGFloat, blur: Double, color: CGColor) {
    masked(context, blur: blur, shape: { mask in
        mask.setLineWidth(width)
        mask.setLineCap(.round)
        mask.addPath(path)
        mask.strokePath()
    }, { wash(color) })
}

func wedge(_ from: CGPoint, _ control: CGPoint, _ to: CGPoint, width: CGFloat, color: CGColor) {
    masked(context, blur: 7, shape: { mask in
        let path = CGMutablePath()
        path.move(to: p(from.x - width / 2, from.y))
        path.addQuadCurve(to: to, control: p(control.x - width / 2, control.y))
        path.addQuadCurve(to: p(from.x + width / 2, from.y), control: p(control.x + width / 2, control.y))
        path.closeSubpath()
        mask.addPath(path)
        mask.fillPath()
    }, { wash(color) })
}

func circle(_ c: CGPoint, _ r: CGFloat, _ color: CGColor) {
    context.setFillColor(color)
    context.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
}

let context = bitmap(1024, 1024)
context.translateBy(x: 0, y: 1024)
context.scaleBy(x: 1, y: -1)

let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 185, cornerHeight: 185, transform: nil)
context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: rgb(0x000000, 0.35))
context.addPath(tile)
context.setFillColor(rgb(0x262A40))
context.fillPath()
context.restoreGState()
context.saveGState()
context.addPath(tile)
context.clip()
gradient(context, [rgb(0x4A5270), rgb(0x272C44), rgb(0x141622)], from: p(512, 100), to: p(512, 924))
context.restoreGState()

context.saveGState()
context.translateBy(x: 512, y: 512)
context.scaleBy(x: 0.72, y: 0.72)
context.translateBy(x: -458, y: -495)
context.setShadow(offset: CGSize(width: 0, height: -12), blur: 26, color: rgb(0x000000, 0.55))
context.beginTransparencyLayer(auxiliaryInfo: nil)
draw(context, silhouette, in: canvas)
context.setBlendMode(.sourceIn)
context.beginTransparencyLayer(auxiliaryInfo: nil)
context.setBlendMode(.normal)

gradient(context, [rgb(0x1FA89A), rgb(0x3DBE5B), rgb(0x9BD93C), rgb(0xD3EC5A)], from: p(690, 120), to: p(330, 480))
masked(context, blur: 45, shape: { $0.fill(CGRect(x: 520, y: 720, width: 500, height: 400)) }) {
    gradient(context, [rgb(0x35B863), rgb(0x18968F)], from: p(560, 700), to: p(880, 980))
}
masked(context, blur: 40, shape: { $0.fill(CGRect(x: -100, y: -100, width: 390, height: 420)) }) {
    gradient(context, [rgb(0x2FB574), rgb(0x8FD640), rgb(0xCDEB57)], from: p(220, 0), to: p(130, 270))
}

let dark = rgb(0x0B6F68, 0.62)
wedge(p(430, 20), p(400, 180), p(330, 330), width: 62, color: dark)
wedge(p(545, 40), p(520, 230), p(425, 400), width: 74, color: dark)
wedge(p(665, 110), p(640, 300), p(530, 465), width: 80, color: dark)
wedge(p(775, 250), p(740, 400), p(640, 520), width: 78, color: dark)
for (a, b, c) in [(p(905, 470), p(840, 480), p(770, 560)), (p(930, 600), p(870, 590), p(815, 640)),
                  (p(935, 720), p(880, 705), p(825, 730)), (p(920, 840), p(870, 800), p(815, 815)),
                  (p(860, 960), p(830, 890), p(770, 890)), (p(700, 1010), p(705, 960), p(690, 925)),
                  (p(560, 930), p(600, 905), p(640, 895)), (p(545, 800), p(590, 810), p(632, 830)),
                  (p(650, 730), p(660, 765), p(668, 800)), (p(780, 790), p(750, 805), p(728, 820))] {
    stroke(curve(a, b, c), width: 26, blur: 6, color: rgb(0x0B6F68, 0.55))
}

stroke(curve(p(365, 205), p(590, 225), p(765, 480)), width: 30, blur: 13, color: rgb(0xE6F7A0, 0.6))
for (a, b, c) in [(p(215, 345), p(175, 375), p(150, 392)), (p(345, 425), p(315, 445), p(285, 458)),
                  (p(590, 560), p(575, 610), p(530, 620)), (p(730, 610), p(745, 660), p(715, 690))] {
    stroke(curve(a, b, c), width: 15, blur: 9, color: rgb(0xEAF7A0, 0.5))
}

var seed: UInt64 = 7
func random() -> CGFloat {
    seed = seed &* 6364136223846793005 &+ 1442695040888963407
    return CGFloat((seed >> 33) % 1000) / 1000
}
for row in 0..<62 {
    for column in 0..<58 {
        let x = CGFloat(column) * 17 + (row % 2 == 0 ? 0 : 8.5) + random() * 5 - 2
        let y = CGFloat(row) * 16.5 + random() * 5 - 2
        let r = 3.4 + random() * 2.8
        circle(p(x + 1, y + 1.6), r + 0.8, rgb(0x05463F, 0.16))
        circle(p(x, y), r, rgb(0xF4FFC8, 0.10 + random() * 0.13))
    }
}

masked(context, blur: 17, background: 1, shape: { mask in
    mask.translateBy(x: 0, y: 1000)
    mask.scaleBy(x: 1, y: -1)
    var rect = canvas
    let shape = silhouette.cgImage(forProposedRect: &rect, context: nil, hints: [.ctm: AffineTransform(scale: 2)])!
    mask.draw(shape, in: canvas)
}, { wash(rgb(0x033B3C, 0.62)) })

context.endTransparencyLayer()
context.endTransparencyLayer()
context.setShadow(offset: .zero, blur: 0, color: nil)

stroke(curve(p(18, 152), p(150, 262), p(258, 162)), width: 9, blur: 1.2, color: rgb(0x06403D, 0.9))
stroke(curve(p(246, 150), p(262, 154), p(268, 170)), width: 8, blur: 1.2, color: rgb(0x06403D, 0.9))

let eye = p(178, 102)
circle(eye, 62, rgb(0x20243A))
circle(eye, 47, rgb(0xFFFFFF))
circle(p(eye.x - 12, eye.y + 3), 25, rgb(0x14161F))
circle(p(eye.x - 5, eye.y - 8), 8, rgb(0xFFFFFF))
context.restoreGState()

let icon = context.makeImage()!
func save(_ image: CGImage, _ name: String) {
    try! NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
        .write(to: outputDirectory.appending(path: name))
}
save(icon, "icon.png")

let sheet = bitmap(1100, 720)
sheet.setFillColor(rgb(0xD9D9D9))
sheet.fill(CGRect(x: 0, y: 0, width: 1100, height: 720))
sheet.interpolationQuality = .high
sheet.draw(icon, in: CGRect(x: 0, y: 0, width: 720, height: 720))
for (size, y) in [(256, 440), (128, 280), (64, 190), (32, 130)] as [(CGFloat, CGFloat)] {
    sheet.draw(icon, in: CGRect(x: 900 - size / 2, y: y, width: size, height: size))
}
save(sheet.makeImage()!, "preview.png")
