import XCTest

@testable import VoiceInk

final class TranscriptionDeliveryTests: XCTestCase {
    func testBlankTranscriptPastesNothing() {
        for blank in ["", " ", "\n\t "] {
            XCTAssertNil(TranscriptionDelivery.pastedText(for: blank, appendTrailingSpace: true))
            XCTAssertNil(TranscriptionDelivery.pastedText(for: blank, appendTrailingSpace: false))
        }
    }

    func testTranscriptFollowsTheTrailingSpaceSetting() {
        XCTAssertEqual(TranscriptionDelivery.pastedText(for: "오늘 저녁에 시간 돼?", appendTrailingSpace: true), "오늘 저녁에 시간 돼? ")
        XCTAssertEqual(TranscriptionDelivery.pastedText(for: "오늘 저녁에 시간 돼?", appendTrailingSpace: false), "오늘 저녁에 시간 돼?")
    }
}
