import Foundation
import Testing
import YabCoreClient
@testable import Fast

/// An extension worker's tabs.query goes through Yab, and YabCore takes the
/// answer only for an extension in the profile's list. A space with no WebKit
/// tab had never read the list: the answer was dropped, the query failed after
/// 12 seconds and 1Password's popup spun for ever.
@MainActor
struct ChromiumExtensionAnswerTests {
    private let refused = YabCoreError.remote(ChromiumDRMExtensionSession.unlisted)

    @Test func aRefusedAnswerGoesAgainOnceTheListIsRead() async {
        var listed = false, steps: [String] = []
        await ChromiumDRMExtensionSession.deliver({
            steps.append("answer")
            if !listed { throw refused }
        }, listing: { steps.append("list"); listed = true })
        #expect(steps == ["answer", "list", "answer"])
    }

    @Test func anAnswerTakenAtOnceReadsNoList() async {
        var steps: [String] = []
        await ChromiumDRMExtensionSession.deliver({ steps.append("answer") }, listing: { steps.append("list") })
        #expect(steps == ["answer"])
    }

    @Test func anExtensionStillNotListedIsTriedOnlyOnceMore() async {
        var steps: [String] = []
        await ChromiumDRMExtensionSession.deliver({ steps.append("answer"); throw refused }, listing: { steps.append("list") })
        #expect(steps == ["answer", "list", "answer"])
    }

    @Test func otherFailuresAndAFailedListSendNothingMore() async {
        var steps: [String] = []
        await ChromiumDRMExtensionSession.deliver({ steps.append("answer"); throw YabCoreError.remote("Worker session expired") },
                                                  listing: { steps.append("list") })
        #expect(steps == ["answer"])
        steps = []
        await ChromiumDRMExtensionSession.deliver({ steps.append("answer"); throw refused },
                                                  listing: { steps.append("list"); throw YabCoreError.disconnected })
        #expect(steps == ["answer", "list"])
    }

    /// The refusal is matched by YabCore's own words.
    @Test func yabCoreStillSaysItThatWay() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(contentsOf: root.appendingPathComponent("YabCore/src/ext_bridge.inc"), encoding: .utf8)
        #expect(source.contains("@\"\(ChromiumDRMExtensionSession.unlisted)\""))
    }
}
