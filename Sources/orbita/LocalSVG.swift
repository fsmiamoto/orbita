import AppKit
import Darwin

@MainActor enum LocalSVG {
  static func load(_ json: String?) -> [String: NSImage] {
    guard let json, json.utf8.count <= 32_768,
      let entries = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
      entries.count <= 64
    else { return [:] }
    var images: [String: NSImage] = [:]
    for (name, value) in entries where !name.isEmpty {
      guard let path = value as? String, let data = localFile(path),
        let drawing = Drawing.parse(data), let bitmap = drawing.bitmap()
      else { continue }
      let rep = NSBitmapImageRep(cgImage: bitmap)
      rep.size = NSSize(width: 18, height: 18)
      let image = NSImage(size: rep.size)
      image.addRepresentation(rep)
      image.isTemplate = true
      images[name] = image
    }
    return images
  }

  private static func localFile(_ path: String) -> Data? {
    let limit = 65_536
    var info = stat()
    var volume = statfs()
    guard path.hasPrefix("/"), !path.hasPrefix("//"), !path.utf8.contains(0),
      lstat(path, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
      info.st_size > 0, info.st_size <= limit, statfs(path, &volume) == 0,
      volume.f_flags & UInt32(MNT_LOCAL) != 0
    else { return nil }
    let fd = open(path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK | O_NOCTTY)
    guard fd >= 0 else { return nil }
    defer { close(fd) }
    // Recheck identity after opening, and bound the read even if the file grows.
    var opened = stat()
    guard fstat(fd, &opened) == 0, opened.st_dev == info.st_dev, opened.st_ino == info.st_ino,
      opened.st_mode & S_IFMT == S_IFREG, opened.st_size == info.st_size,
      fstatfs(fd, &volume) == 0, volume.f_flags & UInt32(MNT_LOCAL) != 0
    else { return nil }
    var bytes = [UInt8](repeating: 0, count: Int(info.st_size) + 1)
    guard read(fd, &bytes, bytes.count) == info.st_size else { return nil }
    return Data(bytes.dropLast())
  }
}

// Never pass SVG bytes to an image decoder. XML supplies only a viewBox and flat paths.
private final class Drawing: NSObject, XMLParserDelegate {
  private var box: CGRect?
  private var defaults = Paint()
  private var inPath = false
  private var finished = false
  private var remaining = 4096
  private var paths: [(CGPath, Paint)] = []

  static func parse(_ data: Data) -> Drawing? {
    // Single-byte input only: reject declarations, DTDs, PIs and all entity references
    // before XMLParser can interpret them (including alternate encoding tricks).
    guard data.allSatisfy({ (32...126).contains($0) || [9, 10, 13].contains($0) }),
      !data.contains(38), !data.contains(33), !data.contains(63)
    else { return nil }
    let drawing = Drawing()
    let parser = XMLParser(data: data)
    parser.shouldResolveExternalEntities = false
    parser.externalEntityResolvingPolicy = .never
    parser.delegate = drawing
    guard parser.parse(), parser.parserError == nil, drawing.finished else { return nil }
    return drawing
  }

  func parser(
    _ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
    qualifiedName: String?, attributes: [String: String]
  ) {
    var attrs = attributes
    do {
      if box == nil {
        guard elementName == "svg", let text = attrs.removeValue(forKey: "viewBox") else {
          throw Invalid.svg
        }
        if let namespace = attrs.removeValue(forKey: "xmlns"), namespace != "http://www.w3.org/2000/svg" {
          throw Invalid.svg
        }
        for key in ["width", "height"] {
          if let size = attrs.removeValue(forKey: key) { _ = try Numbers.positive(size) }
        }
        var input = Numbers(text)
        let x = try input.number(), y = try input.number(separated: true)
        let w = try input.number(separated: true), h = try input.number(separated: true)
        guard input.rest.isEmpty, w >= 0.01, h >= 0.01 else { throw Invalid.svg }
        box = CGRect(x: x, y: y, width: w, height: h)
        try defaults.apply(attrs)
      } else {
        guard elementName == "path", !inPath, !finished, paths.count < 128,
          let d = attrs.removeValue(forKey: "d") else { throw Invalid.svg }
        var paint = defaults
        try paint.apply(attrs)
        var input = Numbers(d)
        let path = try input.path(remaining: &remaining)
        paths.append((path, paint))
        inPath = true
      }
    } catch { parser.abortParsing() }
  }

  func parser(
    _ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName: String?
  ) {
    if elementName == "path" { inPath = false } else { finished = true }
  }

  func parser(_ parser: XMLParser, foundCharacters string: String) {
    if !string.allSatisfy(\.isWhitespace) { parser.abortParsing() }
  }

  func bitmap() -> CGImage? {
    guard let box, !paths.isEmpty,
      let context = CGContext(
        data: nil, width: 36, height: 36, bitsPerComponent: 8, bytesPerRow: 144,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    context.clear(CGRect(x: 0, y: 0, width: 36, height: 36))
    let extent = max(box.width, box.height)
    let scale = 36 / extent
    let bounds = box.insetBy(dx: -8 * extent, dy: -8 * extent)
    context.translateBy(x: 18, y: 18)
    context.scaleBy(x: scale, y: -scale)
    context.translateBy(x: -box.midX, y: -box.midY)
    context.clip(to: box)
    for (path, paint) in paths {
      // Limit device-space control points and stroke expansion even for tiny viewBoxes.
      let rect = path.boundingBox
      guard rect.minX >= bounds.minX, rect.maxX <= bounds.maxX,
        rect.minY >= bounds.minY, rect.maxY <= bounds.maxY,
        !paint.stroke || paint.width <= 2 * extent
      else { return nil }
      if paint.fill {
        context.addPath(path)
        context.fillPath(using: paint.rule)
      }
      if paint.stroke {
        context.setLineWidth(paint.width)
        context.setLineCap(paint.cap)
        context.setLineJoin(paint.join)
        context.setMiterLimit(4)
        context.addPath(path)
        context.strokePath()
      }
    }
    // A blank template would hide the workspace's fallback mark.
    guard let pixels = context.data,
      UnsafeRawBufferPointer(start: pixels, count: 36 * 144).contains(where: { $0 != 0 })
    else { return nil }
    return context.makeImage()
  }
}

private enum Invalid: Error { case svg }

private struct Paint {
  var fill = true
  var stroke = false
  var width: CGFloat = 1
  var rule = CGPathFillRule.winding
  var cap = CGLineCap.butt
  var join = CGLineJoin.miter

  mutating func apply(_ attributes: [String: String]) throws {
    for (name, value) in attributes {
      switch (name, value) {
      case ("fill", _), ("stroke", _):
        let hex = value.first == "#" && [4, 7].contains(value.count)
          && value.dropFirst().allSatisfy(\.isHexDigit)
        guard hex || ["currentColor", "black", "white", "none"].contains(value) else {
          throw Invalid.svg
        }
        if name == "fill" { fill = value != "none" } else { stroke = value != "none" }
      case ("stroke-width", _): width = try Numbers.positive(value)
      case ("fill-rule", "evenodd"): rule = .evenOdd
      case ("fill-rule", "nonzero"): rule = .winding
      case ("stroke-linecap", "round"): cap = .round
      case ("stroke-linecap", "square"): cap = .square
      case ("stroke-linecap", "butt"): cap = .butt
      case ("stroke-linejoin", "round"): join = .round
      case ("stroke-linejoin", "bevel"): join = .bevel
      case ("stroke-linejoin", "miter"): join = .miter
      default: throw Invalid.svg
      }
    }
  }
}

private struct Numbers {
  var rest: Substring
  private var afterNumber = false
  private var spaced = false

  init(_ text: String) {
    rest = text[...]
    spaces()
  }

  static func positive(_ text: String) throws -> CGFloat {
    var input = Numbers(text)
    let n = try input.number()
    guard n > 0, input.rest.isEmpty else { throw Invalid.svg }
    return n
  }

  private mutating func spaces() {
    while rest.first?.isWhitespace == true { rest.removeFirst() }
  }

  private mutating func digits() -> Bool {
    let start = rest.startIndex
    while rest.first?.isNumber == true { rest.removeFirst() }
    return start != rest.startIndex
  }

  mutating func number(separated: Bool = false) throws -> CGFloat {
    if afterNumber, rest.first == "," {
      rest.removeFirst()
      spaces()
    } else if separated && !spaced { throw Invalid.svg }
    let original = rest
    if rest.first == "-" || rest.first == "+" { rest.removeFirst() }
    let integer = digits()
    if rest.first == "." {
      rest.removeFirst()
      guard digits() || integer else { throw Invalid.svg }
    } else if !integer { throw Invalid.svg }
    if rest.first == "e" || rest.first == "E" {
      rest.removeFirst()
      if rest.first == "-" || rest.first == "+" { rest.removeFirst() }
      guard digits() else { throw Invalid.svg }
    }
    let token = original[..<rest.startIndex]
    guard token.utf8.count <= 32, let n = Double(token), abs(n) <= 100_000 else { throw Invalid.svg }
    spaced = rest.first?.isWhitespace == true
    spaces()
    afterNumber = true
    return CGFloat(n)
  }

  mutating func path(remaining: inout Int) throws -> CGPath {
    let result = CGMutablePath()
    var command: Character = " "
    var current = CGPoint.zero, start = CGPoint.zero
    var cubic: CGPoint?, quadratic: CGPoint?
    guard rest.first == "M" || rest.first == "m" else { throw Invalid.svg }
    while let first = rest.first {
      guard remaining > 0 else { throw Invalid.svg }
      remaining -= 1
      if first.isLetter {
        command = rest.removeFirst()
        afterNumber = false
        spaces()
      }
      let offset = command.isLowercase ? current : .zero
      var nextCubic: CGPoint?, nextQuadratic: CGPoint?
      switch command {
      case "M", "m":
        current = try point(offset)
        start = current
        result.move(to: current)
        command = command == "m" ? "l" : "L"
      case "L", "l", "H", "h", "V", "v":
        if command == "H" || command == "h" { current.x = try offset.x + number() }
        else if command == "V" || command == "v" { current.y = try offset.y + number() }
        else { current = try point(offset) }
        result.addLine(to: current)
      case "C", "c", "S", "s":
        let a = command == "C" || command == "c" ? try point(offset) : reflected(cubic, at: current)
        let b = try point(offset)
        current = try point(offset)
        result.addCurve(to: current, control1: a, control2: b)
        nextCubic = b
      case "Q", "q", "T", "t":
        let a = command == "Q" || command == "q" ? try point(offset) : reflected(quadratic, at: current)
        current = try point(offset)
        result.addQuadCurve(to: current, control: a)
        nextQuadratic = a
      case "Z", "z":
        result.closeSubpath()
        current = start
        command = " "
      default: throw Invalid.svg
      }
      guard abs(current.x) <= 100_000, abs(current.y) <= 100_000 else { throw Invalid.svg }
      cubic = nextCubic
      quadratic = nextQuadratic
    }
    return result
  }

  private mutating func point(_ offset: CGPoint) throws -> CGPoint {
    try CGPoint(x: offset.x + number(), y: offset.y + number())
  }

  private func reflected(_ control: CGPoint?, at p: CGPoint) -> CGPoint {
    guard let control else { return p }
    return CGPoint(x: 2 * p.x - control.x, y: 2 * p.y - control.y)
  }
}
