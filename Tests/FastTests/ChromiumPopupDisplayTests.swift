import Foundation
import Testing
@testable import Fast

/// An extension popup's hidden window stays on the display its page is on.
/// On another one, of another scale, its size was misread and it jumped
/// between 600 x 450 and 800 x 600 (1Password, a plain display above a
/// Retina one).
struct ChromiumPopupDisplayTests {
    private let plain = CGRect(x: -1473, y: 982, width: 1920, height: 1080)
    private let retina = CGRect(x: 0, y: 0, width: 1512, height: 982)
    private func share(_ rect: CGRect, _ screen: CGRect) -> CGFloat {
        let on = rect.intersection(screen)
        return on.isNull ? 0 : on.width * on.height / (rect.width * rect.height)
    }
    /// Where Chromium hangs a popup of `size` from a page at `origin`.
    private func hung(_ size: CGSize, from origin: CGPoint, page: CGSize) -> CGRect {
        CGRect(x: origin.x + page.width - size.width, y: origin.y - size.height, width: size.width, height: size.height)
    }

    @Test(arguments: [CGRect(x: -1100, y: 1080, width: 1284, height: 790), CGRect(x: -1473, y: 982, width: 1920, height: 1040),
                      CGRect(x: -1473, y: 990, width: 300, height: 700)],
          [CGSize(width: 25, height: 25), CGSize(width: 600, height: 450), CGSize(width: 800, height: 600)])
    func thePopupAndThePageAreMostlyOnThePagesDisplay(page: CGRect, size: CGSize) {
        let origin = ChromiumPage.producerOrigin(page: page, screen: plain)
        let popup = hung(size, from: origin, page: page.size)
        #expect(share(popup, plain) > share(popup, retina))
        #expect(share(popup, plain) > 0.25)
        #expect(share(CGRect(origin: origin, size: page.size), plain) > 0.5)
    }

    @Test func whereThePageStoodItWasOnTheOtherDisplay() {
        let page = CGRect(x: -1100, y: 1080, width: 1284, height: 790)
        let popup = hung(CGSize(width: 600, height: 450), from: page.origin, page: page.size)
        #expect(popup.midY < plain.minY)
    }

    @Test func aPageWithRoomBelowStaysWhereItShows() {
        let page = CGRect(x: -1000, y: 1400, width: 900, height: 600)
        #expect(ChromiumPage.producerOrigin(page: page, screen: plain) == page.origin)
    }

    @Test func aPopupUnderALowButtonIsKeptOnItsDisplay() {
        let size = CGSize(width: 600, height: 450), top = retina.maxY
        func popup(_ button: CGRect) -> CGRect {
            let anchor = ChromiumExtensionPopup.producerAnchor(under: button, popup: size, screen: plain, top: top)
            return CGRect(x: anchor.minX, y: top - anchor.maxY - size.height, width: size.width, height: size.height)
        }
        #expect(plain.contains(popup(CGRect(x: 400, y: 1010, width: 32, height: 32))))
        // With room, right under the button as before.
        #expect(popup(CGRect(x: -900, y: 1926, width: 32, height: 32)).maxY == 1926)
    }
}
