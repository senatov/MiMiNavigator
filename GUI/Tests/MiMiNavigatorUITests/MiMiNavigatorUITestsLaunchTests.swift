//
//  MiMiNavigatorUITestsLaunchTests.swift
//  MiMiNavigatorUITests
//
//  Created by Iakov Senatov on 06.08.24.
//

import XCTest

final class MiMiNavigatorUITestsLaunchTests: XCTestCase {

    // MARK: -
    // NOTE: runsForEachTargetApplicationUIConfiguration must stay disabled (the default).
    // Enabling it makes XCTest cycle the macOS system appearance by writing
    // AppleInterfaceStyle into the global preferences domain — and an interrupted
    // run leaves the whole system in Dark mode.

    // MARK: -
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: --
    func testLaunch() throws {
        print("Executing testLaunch")  // Log for method tracking
        let app = XCUIApplication()
        app.launch()
        // Insert steps here->perform after app launch but before taking a screenshot,
        // such as logging into a test account or navigating somewhere in the app
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Launch Screen"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
