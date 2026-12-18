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
    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    func testMessageCopyPreservedInHistoryModel() throws {
        let link = "https://example.com/verify?token=abc"
        let message = Message(dict: [
            "id": "test-copy",
            "title": "Oracle registration link",
            "body": "Long-press the notification to copy the link",
            "copy": link,
            "createDate": Date().timeIntervalSince1970
        ])
        XCTAssertEqual(message.copy, link)
        XCTAssertEqual(MessageItemModel(message: message).copy, link)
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
