//
//  BarkTests.swift
//  BarkTests
//
//  Created by huangfeng on 2021/6/24.
//  Copyright © 2021 Fin. All rights reserved.
//

@testable import Bark
import XCTest

class BarkTests: XCTestCase {
    func testNotificationWebLinksRequireOptIn() throws {
        for link in ["http://example.com", "https://example.com/path", "HTTPS://example.com"] {
            let url = try XCTUnwrap(URL(string: link))
            XCTAssertEqual(NotificationLinkRoute(url: url), .universalLink)
            XCTAssertEqual(NotificationLinkRoute(url: url, inApp: true), .inApp)
        }
    }

    func testNotificationLinksWithoutWebHostsStayExternal() throws {
        for link in ["bark://history", "mailto:hello@example.com", "relative/path"] {
            let url = try XCTUnwrap(URL(string: link))
            XCTAssertEqual(NotificationLinkRoute(url: url, inApp: true), .system)
        }
        let url = try XCTUnwrap(URL(string: "https:/missing-host"))
        XCTAssertEqual(NotificationLinkRoute(url: url, inApp: true), .universalLink)
    }

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    func testExample() throws {
        // This is an example of a functional test case.
        // Use XCTAssert and related functions to verify your tests produce the correct results.
    }

    func testPerformanceExample() throws {
        // This is an example of a performance test case.
        measure {
            // Put the code you want to measure the time of here.
        }
    }
}
