import Foundation
import Testing

@testable import orbita

private let botID = "0123456789abcdef0123456789abcdef"

private func bots(_ ids: [String], name: String = "Review bot", preview: String = "Ready") throws
  -> Data
{
  try JSONSerialization.data(withJSONObject: [
    "bots": ids.map { ["id": $0, "name": name, "preview": preview] }
  ])
}

@Test @MainActor func devinClearsUnreadDataWhenDisconnected() throws {
  let devin = Devin()
  #expect(devin.snapshot == nil)
  devin.receive(try bots([botID]))
  #expect(devin.snapshot?.bots.first?.name == "Review bot")
  devin.receive(try bots([]))
  #expect(devin.snapshot?.bots.isEmpty == true)
  devin.receive(try bots([botID]))
  devin.receive(nil)
  #expect(devin.snapshot == nil)
  devin.receive(try bots([botID]))
  devin.receive(Data("{}".utf8))
  #expect(devin.snapshot == nil)
}

@Test func devinOpensOnlyCurrentUnreadBots() throws {
  let snapshot = try #require(DevinSnapshot.decode(try bots([botID])))
  let data = try #require(snapshot.command(for: botID))
  #expect(try JSONDecoder().decode([String: String].self, from: data) == ["open": botID])
  #expect(snapshot.command(for: String(repeating: "b", count: 32)) == nil)
  #expect(snapshot.command(for: "../sessions") == nil)
}

@Test func devinKeepsTheSamePreviewAcrossReorderingAndFallsBackWhenRead() throws {
  let selected = String(repeating: "a", count: 32)
  let initial = try #require(DevinSnapshot.decode(try bots([botID, selected])))
  #expect(initial.previewIndex(for: nil) == 0)
  #expect(initial.previewIndex(for: selected) == 1)
  let reordered = try #require(DevinSnapshot.decode(try bots([selected, botID])))
  #expect(reordered.previewIndex(for: selected) == 0)
  let remaining = try #require(DevinSnapshot.decode(try bots([botID])))
  #expect(remaining.previewIndex(for: selected) == 0)
  #expect(DevinSnapshot(bots: []).previewIndex(for: selected) == nil)
}

@Test func devinRejectsInvalidCardsAndLimitsPreviewSize() throws {
  for id in ["", "123", String(repeating: "g", count: 32), botID + "/"] {
    #expect(DevinSnapshot.decode(try bots([id])) == nil)
  }
  #expect(DevinSnapshot.decode(try bots([botID, botID])) == nil)
  #expect(DevinSnapshot.decode(try bots([botID], name: "  ")) == nil)
  #expect(
    DevinSnapshot.decode(try bots([botID], preview: String(repeating: "🌙", count: 201))) == nil)
  let ids = (0...32).map { String(format: "%032x", $0) }
  #expect(DevinSnapshot.decode(try bots(ids)) == nil)
}
