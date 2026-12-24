import Foundation
import Testing
@testable import Fast

struct ChromiumAudioLaunchTests {
    @Test func ordinaryLaunchKeepsAudioInTheContainingApp() {
        let root = URL(fileURLWithPath: "/tmp/Yab Audio/Chromium")
        let arguments = ChromiumProcess.launchArguments(socket: "/tmp/core.sock", dataRoot: root)
        #expect(arguments.contains("--socket=/tmp/core.sock"))
        #expect(arguments.contains("--data-root=" + root.path))
        #expect(!arguments.contains("--disable-auto-reload"))
        let disabled = arguments.filter { $0.hasPrefix("--disable-features=") }
        // One switch: Chromium keeps the last of a repeated one.
        #expect(disabled == ["--disable-features=AudioServiceOutOfProcess,HttpsFirstBalancedMode,Glic,SpareRendererForSitePerProcess"])
    }

    @Test func pagesAreCleanedUpEachTimeTheyDouble() {
        let arguments = ChromiumProcess.launchArguments(socket: "/tmp/core.sock", dataRoot: URL(fileURLWithPath: "/tmp/Chromium"))
        #expect(arguments.filter { $0.hasPrefix("--js-flags=") } == ["--js-flags=--heap-growing-percent=100"])
    }
}
