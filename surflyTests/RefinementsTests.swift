import XCTest
import MapKit
import UIKit
@testable import surfly

@MainActor
final class RefinementsTests: XCTestCase {
    func testScoreBandsAtEveryBoundary() {
        for value in 0...100 {
            let expected: SurfingLevel = value >= 75 ? .beginner : value >= 60 ? .intermediary : value >= 30 ? .pro : .notRecommended
            XCTAssertEqual(SurfingLevel.classify(value), expected)
        }
    }
    func testCityIsNotABeachResult() {
        let city = MKMapItem(placemark: MKPlacemark(coordinate: .init(latitude: 40.15, longitude: -8.85)))
        city.name = "Figueira da Foz"
        XCTAssertNil(BeachDiscoveryService.beach(city))
        XCTAssertEqual(BeachDiscoveryService.normalized(" FIGUEIRA DA FOZ "), "figueira da foz")
        XCTAssertEqual(BeachDiscoveryService.normalized("Nazaré"), "nazare")
    }
    func testRepairUsesBeachTimezoneWithoutMovingSavedInstant() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let lesson = SurfLesson(ownerID: "test", beach: SurfBeach.catalogue[0], start: start, end: start.addingTimeInterval(3600))
        lesson.timeZoneIdentifier = "America/Los_Angeles"
        lesson.timeZoneVerifiedAt = nil
        lesson.applyVerifiedTimeZone(TimeZone(identifier: "Europe/Lisbon")!)
        XCTAssertEqual(lesson.timeZoneIdentifier, "Europe/Lisbon")
        XCTAssertEqual(lesson.start, start)
        XCTAssertEqual(lesson.end, start.addingTimeInterval(3600))
        XCTAssertNotNil(lesson.timeZoneNotice)
        XCTAssertNotNil(lesson.timeZoneVerifiedAt)
    }
    func testUnknownBeachDoesNotInheritDeviceTimezone() {
        let beach = SurfBeach(id: "point", name: "Point", region: "", latitude: 40, longitude: -9, seawardBearing: nil)
        XCTAssertNil(beach.knownTimeZone)
        XCTAssertEqual(beach.timeZone.secondsFromGMT(), 0)
    }
    func testAccountTypesUseStableDatabaseValues() {
        XCTAssertEqual(Set(AccountType.allCases.map(\.rawValue)), ["surfer", "school"])
        XCTAssertNil(AccountType(rawValue: "admin"))
    }
    func testAvatarRejectsInvalidDataAndLimitsDimensions() throws {
        XCTAssertThrowsError(try AccountProfileService.avatar(from: Data("not an image".utf8)))
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1024, height: 768))
        let original = renderer.jpegData(withCompressionQuality: 0.9) { context in
            UIColor.blue.setFill(); context.fill(CGRect(x: 0, y: 0, width: 1024, height: 768))
        }
        let data = try AccountProfileService.avatar(from: original)
        let image = try XCTUnwrap(UIImage(data: data))
        XCTAssertLessThanOrEqual(max(image.size.width, image.size.height), 512)
        XCTAssertLessThanOrEqual(data.count, 180_000)
    }
    func testAIErrorClassificationKeepsFailuresDistinct() {
        XCTAssertTrue(SurfAdvisorService.failureMessage(NSError(domain: "test", code: 429,
            userInfo: [NSLocalizedDescriptionKey: "429 quota exceeded"])).contains("limit"))
        XCTAssertTrue(SurfAdvisorService.failureMessage(SurfAdvisorError.appVerification).contains("verify"))
        XCTAssertTrue(SurfAdvisorService.failureMessage(URLError(.notConnectedToInternet)).contains("connect"))
    }
}
