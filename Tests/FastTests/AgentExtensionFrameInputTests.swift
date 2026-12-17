import AppKit
import Testing
import WebKit
@testable import Fast

/// With an extension's frame on a page (a password manager's menu under a
/// field), an agent still reads the page and works by ref, and its scripts
/// and keys wait: a script can post messages to that frame, and a key may
/// land in it. Driven through `agentCommand`, as an agent's calls are.
@MainActor @Suite(.serialized)
struct AgentExtensionFrameInputTests {
    private static let secret = "SYNTHETIC_VAULT_WORDS"

    /// Answers chrome-extension:// as an extension would, so the frame on
    /// the page is committed at a real extension address.
    private final class Vault: NSObject, WKURLSchemeHandler {
        func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
            let html = Data("<p>\(AgentExtensionFrameInputTests.secret)</p><input>".utf8)
            task.didReceive(URLResponse(url: task.request.url!, mimeType: "text/html", expectedContentLength: html.count, textEncodingName: "utf-8"))
            task.didReceive(html)
            task.didFinish()
        }
        func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
    }

    @MainActor private final class World {
        let browser = Browser(windowID: UUID())
        let tab: Tab
        let bench = Bench()

        init() {
            let configuration = WKWebViewConfiguration()
            configuration.websiteDataStore = .nonPersistent()
            configuration.setURLSchemeHandler(Vault(), forURLScheme: "chrome-extension")
            tab = Tab(shy: true, bench: true, configuration: configuration, engine: .webKit)
            browser.lay([])
            browser.activeID = nil
            tab.agent = Agents.script
            browser.lay([tab])
        }

        func close() {
            if let window = tab.builtPage?.window, window.identifier == Bench.roomID { window.close() }
            tab.close()
            browser.lay([])
            if let id = browser.windowID {
                try? FileManager.default.removeItem(at: Store.file("session-window-\(id.uuidString).json"))
            }
        }

        func ask(_ verb: String, _ more: [String: Any] = [:]) async throws -> [String: Any] {
            var got: [String: Any]?
            bench.agentCommand(verb, ["id": tab.id.uuidString, "session": Agents.script].merging(more) { $1 }, browser: browser) { got = $0 }
            try #require(try await Loaded.until(20) { got != nil }, "\(verb) must answer")
            return try #require(got)
        }

        func page(_ script: String) async throws -> Any? { try await tab.page.call(script, in: .page, gesture: false) }

        func load() async throws {
            let page = tab.page
            page.navigate(html: """
            <title>Sign in</title><input id=name aria-label="Name">
            <script>window.keys = []; addEventListener('keydown', e => keys.push(e.key), true);
            window.openVault = () => new Promise(done => { const f = document.createElement('iframe'); f.id = 'vault';
              f.onload = () => done(true); f.src = 'chrome-extension://vault/menu.html'; document.body.append(f); });</script>
            """, base: URL(string: "http://sign-in.invalid/"))
            try #require(try await Loaded.until(20) {
                guard !tab.loading else { return false }
                return (try? await page.run("document.title", in: .agentEval)) as? String == "Sign in"
            }, "the page must load")
        }

        func openVault() async throws {
            _ = try await page("return await openVault()")
            try #require(await AgentSecrets.check(tab.page), "the page itself stays the agent's")
            try #require(AgentSecrets.hasExtensionFrame(tab.page), "the fixture's frame must be at an extension's address")
        }
        func closeVault() async throws { _ = try await page("document.getElementById('vault').remove(); return true") }
        func keys() async throws -> [String] { try await page("return window.keys") as? [String] ?? [] }
    }

    @Test func aScriptWaitsWhileAnExtensionsFrameIsOpen() async throws {
        let world = World(); defer { world.close() }
        try await world.load()
        try await world.openVault()
        let refused = try await world.ask("agent-eval", ["js": "document.body.dataset.ran = 'yes'; 7"])
        #expect((refused["error"] as? String)?.contains("extension's frame is open") == true, "\(refused)")
        #expect((refused["error"] as? String)?.contains("by ref") == true, "it says what still works")
        #expect(refused["value"] == nil)
        #expect(try await world.page("return document.body.dataset.ran || ''") as? String == "", "the script must not have run")

        try await world.closeVault()
        let ran = try await world.ask("agent-eval", ["js": "document.body.dataset.ran = 'yes'; 7"])
        #expect(ran["value"] as? Int == 7, "\(ran)")
    }

    @Test func whatAScriptGaveBackIsLeftOutWhenTheFrameOpenedMeanwhile() async throws {
        let world = World(); defer { world.close() }
        try await world.load()
        let out = try await world.ask("agent-eval", ["js": """
        await new Promise(done => { const f = document.createElement('iframe'); f.id = 'vault'; f.onload = done;
          f.src = 'chrome-extension://vault/menu.html'; document.body.append(f); });
        return 'HEARD_FROM_THE_FRAME';
        """])
        #expect((out["error"] as? String)?.contains("the script ran") == true, "\(out)")
        #expect(!"\(out)".contains("HEARD_FROM_THE_FRAME"))
    }

    @Test func keysWaitWhileAnExtensionsFrameIsOpen() async throws {
        let world = World(); defer { world.close() }
        try await world.load()
        _ = try await world.page("document.getElementById('name').focus(); return true")
        try await world.openVault()
        let refused = try await world.ask("press", ["keys": "Tab"])
        #expect((refused["error"] as? String)?.contains("extension's frame is open") == true, "\(refused)")
        #expect(try await world.keys() == [])

        try await world.closeVault()
        let pressed = try await world.ask("press", ["keys": "ArrowDown ArrowUp"])
        #expect(pressed["error"] == nil, "\(pressed)")
        #expect(try await Loaded.until(5) { try await world.keys().count == 2 }, "both keys arrive, in order")
        #expect(try await world.keys() == ["ArrowDown", "ArrowUp"])
    }

    @Test func typingByRefWorksAndItsEnterWaits() async throws {
        let world = World(); defer { world.close() }
        try await world.load()
        try await world.openVault()
        let seen = "\(try await world.ask("snapshot"))"
        #expect(!seen.contains(Self.secret), "the frame's words never reach an agent")
        let range = try #require(seen.range(of: #"\be\d+\b"#, options: .regularExpression), "the field has a ref: \(seen)")
        let ref = String(seen[range])

        let typed = try await world.ask("act", ["action": "type", "ref": ref, "text": "Ada"])
        #expect(typed["error"] == nil, "\(typed)")
        let held = try await world.ask("act", ["action": "type", "ref": ref, "text": "Ada L", "submit": true])
        #expect((held["error"] as? String)?.contains("Enter wasn't pressed") == true, "\(held)")
        #expect(try await world.page("return document.getElementById('name').value") as? String == "Ada L")
        #expect(try await world.keys().contains("Enter") == false)
    }
}
