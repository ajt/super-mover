// Draws the menu bar icon: a shield with "SM" cut out of it, as a template image.
//
//   swift scripts/make-menubar-icon.swift App/Assets.xcassets/MenuBarIcon.imageset
//
// Template images are drawn in black and tinted by the system, so the icon follows
// light and dark menu bars. Sizes are in points; the menu bar is 22 points tall.
import AppKit

let pointSize = CGSize(width: 22, height: 18)
let outDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)

func render(scale: Double) -> Data {
  let width = Int(pointSize.width * scale)
  let height = Int(pointSize.height * scale)
  let context = CGContext(
    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  context.scaleBy(x: scale, y: scale)

  // The shield: a flat top, short shoulders, and two long sides meeting at a point.
  let shield = CGMutablePath()
  shield.move(to: CGPoint(x: 4.2, y: 17))
  shield.addLine(to: CGPoint(x: 17.8, y: 17))
  shield.addLine(to: CGPoint(x: 21.2, y: 12.4))
  shield.addLine(to: CGPoint(x: 11, y: 0.8))
  shield.addLine(to: CGPoint(x: 0.8, y: 12.4))
  shield.closeSubpath()
  context.setLineJoin(.round)
  context.setLineWidth(1)
  context.setFillColor(.black)
  context.setStrokeColor(.black)
  context.addPath(shield)
  context.drawPath(using: .fillStroke)

  // The letters are cut out of the shield rather than drawn on it.
  let font = NSFont.systemFont(ofSize: 7.6, weight: .black)
  let text = NSAttributedString(string: "SM", attributes: [.font: font, .foregroundColor: NSColor.black, .kern: 0.2])
  let line = CTLineCreateWithAttributedString(text)
  let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
  context.setBlendMode(.destinationOut)
  context.textPosition = CGPoint(x: 11 - bounds.midX, y: 11.7 - bounds.midY)
  CTLineDraw(line, context)

  return NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
}

for (scale, suffix) in [(1.0, ""), (2.0, "@2x")] {
  try render(scale: scale).write(to: outDir.appending(path: "menubar\(suffix).png"))
}
if CommandLine.arguments.count > 2 {
  // An enlarged copy for checking the drawing by eye.
  try render(scale: 16).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
}
