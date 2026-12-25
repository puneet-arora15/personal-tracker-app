import XCTest
@testable import TrackerCore

final class PlanPhotoTests: XCTestCase {
    func testLargePhotosAreShrunkAndSmallOnesKept() {
        XCTAssertTrue(PlanPhoto.size(width: 3024, height: 4032) == (1500, 2000))
        XCTAssertTrue(PlanPhoto.size(width: 8000, height: 1000) == (2000, 250))
        XCTAssertTrue(PlanPhoto.size(width: 800, height: 600) == (800, 600))
    }

    func testAPhotoCanBeSentWithoutTyping() {
        XCTAssertEqual(PlanPhoto.message(typed: " \n", hasPhoto: true), PlanPhoto.defaultMessage)
        XCTAssertEqual(PlanPhoto.message(typed: " use Friday ", hasPhoto: true), "use Friday")
        XCTAssertNil(PlanPhoto.message(typed: " ", hasPhoto: false))
    }

    func testThePhotoIsSentAsBase64AndLeftOutWithoutOne() throws {
        var request = PlanChatRequest(message: "x", date: "d", today: "d", timezone: "UTC")
        func body() throws -> [String: Any] {
            try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as? [String: Any])
        }
        XCTAssertNil(try body()["photo"])
        request.photo = Data([0xFF, 0xD8, 0xFF, 0xE0])
        XCTAssertEqual(try body()["photo"] as? String, "/9j/4A==")
    }
}
