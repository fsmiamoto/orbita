import Synchronization
import Testing

@testable import orbita

private let row =
  #"{"window-id":42,"app-pid":15,"app-name":"Editor","workspace":"Dev A","window-title":"Draft"}"#
private let fixture = "[\(row)]"
private let target = SpaceWindow(id: 42, pid: 15, app: "Editor", workspace: "Dev A", title: "Old")
private let query = [
  "list-windows", "--workspace", "Dev A", "--json", "--format",
  "%{window-id} %{app-pid} %{app-name} %{workspace} %{window-title}",
]

private final class WindowCLI: Sendable {
  let calls = Mutex<[[String]]>([])
  func client(_ result: String?, focus: String? = nil) -> WindowClient {
    WindowClient { args in
      self.calls.withLock { $0.append(args) }
      return args == query ? result : focus
    }
  }
  var history: [[String]] { calls.withLock { $0 } }
}

@Suite struct WindowTests {
  @Test func listOnlyReadsMetadata() async {
    let cli = WindowCLI()
    let client = cli.client(
      #"[{"window-id":42,"app-pid":15,"workspace":"Dev A","window-title":null}]"#)
    let windows = await client.list("Dev A")
    #expect(windows?.first?.label == tr("App unavailable", "App indisponível"))
    #expect(windows?.first?.caption == tr("Window #42", "Janela nº 42"))
    #expect(cli.history == [query])
  }

  @Test func emptyIsNotUnavailable() async {
    let cli = WindowCLI()
    #expect(await cli.client("[]").list("Dev A") == [])
    #expect(await cli.client(nil).list("Dev A") == nil)
    #expect(await cli.client("bad").list("Dev A") == nil)
    #expect(await cli.client(fixture).list("--all") == nil)
    #expect(cli.history.count == 3)
  }

  @Test func focusRevalidatesAndUsesOnlyID() async {
    for success in [true, false] {
      let cli = WindowCLI()
      let client = cli.client(fixture, focus: success ? "" : nil)
      let result = await client.focus(target, in: "Dev A")
      #expect(result == success)
      #expect(cli.history == [query, ["focus", "--window-id", "42"]])
    }
  }

  @Test func rejectStaleAndAmbiguousTargets() async {
    let responses: [String?] = [
      nil, "[]", "[\(row),\(row)]", fixture.replacingOccurrences(of: "42", with: "43"),
      fixture.replacingOccurrences(of: "15", with: "16"),
      fixture.replacingOccurrences(of: "Editor", with: "Mail"),
      fixture.replacingOccurrences(of: "Dev A", with: "Other"),
    ]
    for response in responses {
      let cli = WindowCLI()
      let client = cli.client(response, focus: "")
      #expect(await client.focus(target, in: "Other") == false)
      #expect(await client.focus(target, in: "Dev A") == false)
      #expect(cli.history == [query])
    }
  }

  @Test func cancelledDuringRevalidation() async {
    let client = WindowClient { args in
      #expect(args == query)
      withUnsafeCurrentTask { $0?.cancel() }
      return fixture
    }
    let action = Task { await client.focus(target, in: "Dev A") }
    #expect(await action.value == false)
  }
}

@Test func previewDoesNotAskForTitles() async {
  let cli = WindowCLI()
  _ = await cli.client(nil).list("Dev A", titles: false)
  #expect(cli.history.first?.last == "%{window-id} %{app-pid} %{app-name} %{workspace}")
}
