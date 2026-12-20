//
//  HomeScreenUITest.swift
//  Shuffle100UITests
//
//  Created by 里 佳史 on 2018/09/16.
//  Copyright © 2018年 里 佳史. All rights reserved.
//

import XCTest

class HomeScreenUITest: XCTestCase {
    let app = XCUIApplication()
    lazy var homePage = HomePage(app: app)
    
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app.launchArguments.append("--uitesting")
        app.launchEnvironment = ["IS_TESTING" : "1"]
        app.launch()
    }
    
    override func tearDown() {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
        super.tearDown()
    }
    
    func test_defaultCellsAndButtonsExistOnLoad() {
        correctLabelAndCellsExist()
        navBarButtonsExists()
    }

    func test_homeToolbarSheetsReturnToHome() {
      let closeButton = app.buttons["閉じる"].firstMatch

      let settingsPage = homePage.gotoReciteSettingPage()
      XCTAssertTrue(settingsPage.pageTitle.waitForExistence(timeout: 5))
      closeButton.tap()
      XCTAssertTrue(settingsPage.pageTitle.waitForNonExistence(timeout: 5))
      XCTAssertTrue(homePage.gearButton.waitForExistence(timeout: 5))

      let helpPage = homePage.gotoHelpListPage()
      XCTAssertTrue(helpPage.pageTitle.waitForExistence(timeout: 5))
      closeButton.tap()
      XCTAssertTrue(helpPage.pageTitle.waitForNonExistence(timeout: 5))
      XCTAssertTrue(homePage.helpButton.waitForExistence(timeout: 5))
    }
    
    private func correctLabelAndCellsExist() {
        XCTAssert(homePage.exists)
        XCTAssert(homePage.poemsCell.exists)
        XCTAssert(homePage.reciteModeCell.exists)
        XCTAssert(homePage.fakeModeCell.exists)
        XCTAssert(homePage.singerCell.exists)
    }
    
    private func navBarButtonsExists() {
        XCTAssert(homePage.gearButton.exists)
        XCTAssert(homePage.helpButton.exists)
    }
}
