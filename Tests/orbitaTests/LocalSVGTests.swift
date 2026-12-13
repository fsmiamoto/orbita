import AppKit
import Testing

@testable import orbita

@MainActor private struct SVGFixture {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  var file: URL { directory.appendingPathComponent("my icon.svg") }

  init() throws {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
  }

  func remove() { try? FileManager.default.removeItem(at: directory) }

  func load(_ svg: String) throws -> NSImage? {
    try Data(svg.utf8).write(to: file)
    let data = try JSONEncoder().encode(["Work": file.path])
    return LocalSVG.load(String(decoding: data, as: UTF8.self))["Work"]
  }
}

private let rectangle = "<svg viewBox='10 20 20 10'><path d='M10 20h20v10H10z'/></svg>"

@MainActor @Test func localSVGExactKeysAndRegularFiles() throws {
  let fixture = try SVGFixture()
  defer { fixture.remove() }
  try Data(rectangle.utf8).write(to: fixture.file)
  let link = fixture.directory.appendingPathComponent("link.svg")
  try FileManager.default.createSymbolicLink(at: link, withDestinationURL: fixture.file)
  let entries: [String: Any] = [
    "👩‍💻 Work": fixture.file.path, "Term": fixture.file.path, "": fixture.file.path,
    "directory": fixture.directory.path, "symlink": link.path, "url": fixture.file.absoluteString,
    "relative": "my icon.svg", "remote": "https://example.invalid/icon.svg", "type": 42,
    "nul": fixture.file.path + "\0.svg", "missing": fixture.file.path + ".missing",
  ]
  let json = try JSONSerialization.data(withJSONObject: entries)
  let images = LocalSVG.load(String(decoding: json, as: UTF8.self))
  #expect(images.keys.sorted() == ["Term", "👩‍💻 Work"])
  #expect(images["term"] == nil)
  #expect(LocalSVG.load(nil).isEmpty)
  #expect(LocalSVG.load("not json").isEmpty)
  #expect(LocalSVG.load("[]").isEmpty)
  let many = Dictionary(uniqueKeysWithValues: (0...64).map { (String($0), fixture.file.path) })
  let oversized = try JSONEncoder().encode(many)
  #expect(LocalSVG.load(String(decoding: oversized, as: UTF8.self)).isEmpty)
}

@MainActor @Test func localSVGCenteredTemplate() throws {
  let fixture = try SVGFixture()
  defer { fixture.remove() }
  let image = try #require(try fixture.load(rectangle))
  #expect(image.isTemplate)
  #expect(image.size == NSSize(width: 18, height: 18))
  let bitmap = try #require(image.representations.first as? NSBitmapImageRep)
  #expect(bitmap.pixelsWide == 36 && bitmap.pixelsHigh == 36)
  for y in 0..<36 {
    for x in [1, 18, 34] {
      let color = try #require(bitmap.colorAt(x: x, y: y))
      #expect(color.alphaComponent == ((9..<27).contains(y) ? 1 : 0))
    }
  }
}

@MainActor @Test func localSVGCurvesAndStroke() throws {
  let fixture = try SVGFixture()
  defer { fixture.remove() }
  func raster(_ d: String) throws -> Data? {
    let image = try fixture.load(
      """
      <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0,0,24,24"
           fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round">
        <path d="\(d)" stroke-linejoin="round"></path>
        <path d="M2 18 4 18 4 20z" fill="#abc" stroke="none"/>
      </svg>
      """)
    guard let rep = image?.representations.first as? NSBitmapImageRep, let pixels = rep.bitmapData
    else { return nil }
    return Data(bytes: pixels, count: rep.bytesPerRow * rep.pixelsHigh)
  }
  let relative = try #require(try raster("m2 10c1-4 3-4 4 0s3 4 4 0q2-6 4 0t4 0l2.5-.5"))
  let absolute = try raster(
    "M2 10 C3 6 5 6 6 10 C7 14 9 14 10 10 Q12 4 14 10 Q16 16 18 10 L20.5 9.5")
  #expect(relative == absolute)
}

@MainActor @Test func localSVGRejectsWholeUnsafeOrUnsupportedDocument() throws {
  let fixture = try SVGFixture()
  defer { fixture.remove() }
  let path = "<path d='M0 0H10V10Z'/>"
  for extra in [
    "<script>alert(1)</script>", "<use href='#a'/>", "<image href='file:///tmp/icon'/>",
    "<style>path{fill:red}</style>", "<g>\(path)</g>", "<circle r='4'/>", "text", "&icon;",
    "<path d='M0 0' fill='url(#a)'/>", "<path d='M0 0' onload='run()'/>",
    "<path d='M0 0' transform='scale(2)'/>", "<path d='M0 0' style='fill:black'/>",
    "<path d='M0 0 A1 1 0 0 0 1 1'/>", "<path d='M0 0c1 2'/>", "<path d='L1 2'/>",
    "<path d='M0,,1'/>", "<path d='M0 1e999'/>", "<path d='M0 0z 1 1'/>",
    "<path d='M0 0\(String(repeating: "h1", count: 4096))'/>",
  ] {
    let image = try fixture.load("<svg viewBox='0 0 10 10'>\(path)\(extra)</svg>")
    #expect(image == nil, "Rejected: \(extra.prefix(60))")
  }
  for document in [
    "<!DOCTYPE svg [<!ENTITY icon SYSTEM 'file:///tmp/icon'>]>" + rectangle,
    "<?xml-stylesheet href='file:///tmp/style'?>" + rectangle,
    "<svg>\(path)</svg>", "<svg viewBox='0 0 -1 10'>\(path)</svg>",
    "<svg viewBox='0 0 10 10' onload='run()'>\(path)</svg>",
    "<svg viewBox='0 0 10 10'><path d='M1 1'/></svg>", rectangle + "<svg/>",
    rectangle + String(repeating: " ", count: 65_536),
  ] {
    let image = try fixture.load(document)
    #expect(image == nil)
  }
}
