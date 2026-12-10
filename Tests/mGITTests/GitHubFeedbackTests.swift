import XCTest
@testable import mGITCore

final class GitHubFeedbackTests: XCTestCase {
    func testDefaultsAndWaiting() {
        var item = FeedbackItem(id: "1", kind: .issue, repo: "r", number: 1, title: "App crash on launch", author: "user",
                                body: "", url: "", created: "", updated: "", closed: false, labels: [], comments: [])
        XCTAssertEqual(item.defaultStatus, .new)
        XCTAssertEqual(item.defaultType, .bug)
        XCTAssertTrue(item.isWaiting(me: "me"))
        item.comments = [FeedbackMessage(author: "me", date: "", body: "ok")]
        XCTAssertEqual(item.defaultStatus, .confirmed)
        XCTAssertFalse(item.isWaiting(me: "me"))
        item.closed = true
        XCTAssertEqual(item.defaultStatus, .fixed)
    }
}
