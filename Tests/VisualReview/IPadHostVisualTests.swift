import UIKit
import XCTest

final class IPadHostVisualTests: XCTestCase {
    @MainActor
    func testHostGameplayInBothOrientations() {
        continueAfterFailure = false
        let app = XCUIApplication()
        defer {
            app.terminate()
            XCUIDevice.shared.orientation = .portrait
        }

        let hasBaseline = FileManager.default.fileExists(
            atPath: appBundleBaselineMarkerPath
        )
        for baseline in hasBaseline ? [true, false] : [false] {
            for landscape in [false, true] {
                XCUIDevice.shared.orientation = landscape ? .landscapeRight : .portrait
                for seats in 4...6 {
                    let suffix = "\(seats)-\(landscape ? "landscape" : "portrait")"
                    let prefix = baseline ? "ipad-host-before" : "ipad-host"
                    app.launchArguments = ["--visual-host", "--players", String(seats), "--long-names"]
                    if baseline { app.launchArguments.append("--visual-host-baseline") }
                    app.launch()
                    let browser = app.webViews.firstMatch
                    // Wait for the native web view before querying its potentially
                    // expensive WebKit accessibility subtree.
                    XCTAssertTrue(browser.waitForExistence(timeout: 30),
                                  "The embedded controller must appear")
                    let hand = browser.staticTexts.matching(identifier: "Your hand").firstMatch
                    let authenticated = hand.waitForExistence(timeout: 70)
                    XCTAssertTrue(authenticated, "The embedded seat must authenticate before capture")
                    for _ in 0..<24 {
                        let frame = browser.frame
                        if !frame.isEmpty, (frame.width > frame.height) == landscape { break }
                        Thread.sleep(forTimeInterval: 0.25)
                    }

                    if !baseline {
                        let playerName = "Eric With A Very Long Player Name"
                        let nameElements = browser.staticTexts.matching(identifier: playerName)
                        let activeBadge = nameElements.element(boundBy: 1)
                        let appeared = activeBadge.waitForExistence(timeout: 10)
                        XCTAssertTrue(appeared && !activeBadge.frame.isEmpty && browser.frame.contains(activeBadge.frame),
                                      "The active seat badge must fit inside the iPad viewport")
                    }
                    // Allow WebKit to composite the game after its accessibility tree is ready.
                    Thread.sleep(forTimeInterval: 1)

                    let screenshot = XCUIScreen.main.screenshot()
                    let attachment = XCTAttachment(screenshot: screenshot)
                    attachment.name = "\(prefix)-\(suffix)"
                    attachment.lifetime = .keepAlways
                    add(attachment)
                    XCTAssertTrue(app.buttons["Invite"].isEnabled, "The room must keep its guest join link")
                    let frame = browser.frame
                    XCTAssertTrue(!frame.isEmpty && (frame.width > frame.height) == landscape,
                                  "The browser viewport must match the requested orientation")
                    XCTAssertEqual(screenshot.image.size.width > screenshot.image.size.height, landscape)
                    app.terminate()
                }
            }
        }
    }

    private var appBundleBaselineMarkerPath: String {
        Bundle(for: Self.self).bundleURL.appendingPathComponent("baseline-enabled").path
    }
}
