import Cocoa

let app = NSApplication.shared
func render(_ width: Int, _ height: Int, _ path: String, _ draw: () -> Void) {
  let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
    bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
  draw()
  NSGraphicsContext.restoreGraphicsState()
  try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}
func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ color: NSColor) {
  color.setFill()
  NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r).fill()
}
let ink = NSColor(red: 0.05, green: 0.29, blue: 0.26, alpha: 1)
func mark() {
  box(9, 9, 82, 82, 18, ink)
  for (y, w) in [(64, 48), (48, 32), (32, 44)] {
    box(26, CGFloat(y), CGFloat(w), 7, 3.5, y == 32 ? .systemMint : .white)
  }
  NSGraphicsContext.current!.cgContext.translateBy(x: 60, y: 46)
  NSGraphicsContext.current!.cgContext.rotate(by: 0.78)
  box(0, 0, 20, 7, 3.5, .white)

}
try FileManager.default.createDirectory(
  atPath: ".build/Margin.iconset", withIntermediateDirectories: true)
for n in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let d = n * scale
    render(d, d, ".build/Margin.iconset/icon_\(n)x\(n)\(scale==2 ? "@2x":"").png") {
      NSGraphicsContext.current!.cgContext.scaleBy(x: CGFloat(d) / 100, y: CGFloat(d) / 100)
      mark()
    }
  }
}
