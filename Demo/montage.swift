import AppKit
// usage: montage out.png cols img...
let a = CommandLine.arguments; let out = a[1]; let cols = Int(a[2])!; let files = Array(a[3...])
let imgs = files.map { NSImage(contentsOfFile: $0)! }
let w: CGFloat = 220, h: CGFloat = 262, lab: CGFloat = 22
let rows = (imgs.count + cols - 1) / cols
let size = NSSize(width: CGFloat(cols) * w, height: CGFloat(rows) * (h + lab))
let canvas = NSImage(size: size); canvas.lockFocus()
NSColor(white: 0.15, alpha: 1).setFill(); NSRect(origin: .zero, size: size).fill()
for (i, img) in imgs.enumerated() {
  let c = i % cols, r = i / cols
  let y = size.height - CGFloat(r + 1) * (h + lab)
  img.draw(in: NSRect(x: CGFloat(c) * w + 5, y: y + lab, width: w - 10, height: h - 10))
  let name = (files[i] as NSString).lastPathComponent.replacingOccurrences(of: ".png", with: "")
  NSAttributedString(string: name, attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.white]).draw(at: NSPoint(x: CGFloat(c) * w + 6, y: y + 4))
}
canvas.unlockFocus()
try! NSBitmapImageRep(data: canvas.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
