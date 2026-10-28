// SPDX-FileCopyrightText: 2026 Euro-Office contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Compression
import XCTest

/// Touches, typing and menus in the editor, on copies of document-templates' samples (the app
/// saves in place). The editor's canvas has no accessibility elements for its pages or text yet:
/// taps go to points of the canvas, and zoom is read from its screenshot.
final class DocumentsUITests: XCTestCase {

    /// Opening a document in the simulator can take a minute
    private let openTimeout: TimeInterval = 120
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    func testViewerZooms() throws {
        try open("docx")
        let canvas = app.textViews.firstMatch
        XCTAssertTrue(wait { self.pageIsShown(canvas) }, "no page")
        XCTAssertTrue(marginIsShown(canvas))
        attach("page")

        canvas.pinch(withScale: 2.5, velocity: 2)
        XCTAssertTrue(wait { !self.marginIsShown(canvas) }, "pinch didn't zoom")
        attach("pinched")

        canvas.doubleTap()
        XCTAssertTrue(wait { self.marginIsShown(canvas) }, "double tap didn't zoom out")
        canvas.doubleTap()
        XCTAssertTrue(wait { !self.marginIsShown(canvas) }, "double tap didn't zoom in")
        attach("double tapped")
    }

    func testTypingIsSaved() throws {
        let url = try open("docx")
        app.buttons["Edit"].tap()
        textPoint().tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "no keyboard")
        app.typeText("quick Zebrafish")
        attach("typed")
        app.buttons["Done"].tap()
        XCTAssertTrue(wait { !self.app.keyboards.firstMatch.exists }, "keyboard stays")

        // Closing saves
        app.buttons["Documents"].tap()
        XCTAssertTrue(wait(timeout: 30) { (try? self.documentXML(url))?.contains("quick Zebrafish") == true }, "not saved")
    }

    func testEditMenuCopyPasteUndo() throws {
        try open("docx")
        app.buttons["Edit"].tap()
        let undo = app.buttons["Undo"]
        XCTAssertFalse(undo.isEnabled)

        textPoint().doubleTap()
        XCTAssertTrue(menuItem("Copy").waitForExistence(timeout: 10), "no edit menu")
        XCTAssertTrue(menuItem("Cut").exists)
        attach("edit menu")
        menuItem("Copy").tap()

        // A tap on the cursor shows the menu with Paste: in "Quick and accurate"
        let elsewhere = textPoint(dx: 80, dy: 54)
        elsewhere.tap()
        elsewhere.tap()
        XCTAssertTrue(menuItem("Paste").waitForExistence(timeout: 10), "no Paste")
        menuItem("Paste").tap()
        XCTAssertTrue(wait { undo.isEnabled }, "paste didn't edit")
        attach("pasted")

        undo.tap()
        XCTAssertTrue(wait { !undo.isEnabled }, "undo didn't restore")
        attach("undone")
    }

    func testInspectorMakesTextBold() throws {
        let url = try open("docx")
        let boldBefore = try boldRuns(url)
        app.buttons["Edit"].tap()
        // A new simulator's keyboard introduces itself
        if app.buttons["Continue"].waitForExistence(timeout: 5) { app.buttons["Continue"].tap() }
        textPoint().doubleTap()
        XCTAssertTrue(menuItem("Copy").waitForExistence(timeout: 10), "no word selected")

        app.buttons["editor.format"].tap()
        let bold = app.buttons["inspector.bold"]
        XCTAssertTrue(bold.waitForExistence(timeout: 10), "no inspector")
        // The word may be bold already (where the tap lands differs between iPhones): then it is made regular
        let wasBold = bold.isSelected
        attach("inspector")
        bold.tap()
        XCTAssertTrue(wait { bold.isSelected != wasBold }, "bold didn't change")
        attach("bold")
        app.buttons["inspector.close"].tap()

        // Bold and not bold are both written as runs' properties
        app.buttons["Documents"].tap()
        XCTAssertTrue(wait(timeout: 30) { ((try? self.boldRuns(url)) ?? 0) > boldBefore }, "bold not saved")
    }

    func testInsertTable() throws {
        try open("docx")
        app.buttons["Edit"].tap()
        if app.buttons["Continue"].waitForExistence(timeout: 5) { app.buttons["Continue"].tap() }
        textPoint().tap()

        app.buttons["editor.insert"].tap()
        let insert = app.buttons["inspector.insert.table"]
        XCTAssertTrue(insert.waitForExistence(timeout: 10), "no insert popover")
        attach("insert")
        insert.tap()
        XCTAssertTrue(wait { !insert.exists }, "popover stays")

        // In the table: the inspector starts with the table's tab
        app.buttons["editor.format"].tap()
        XCTAssertTrue(app.buttons["inspector.table.rowBelow"].waitForExistence(timeout: 10), "no table tab")
        attach("table")
    }

    func testCreateDocument() throws {
        showNew()
        app.buttons["Document"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: openTimeout), "not in edit mode")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "no keyboard")
        attach("created")
    }

    func testCreateFromTemplate() throws {
        showNew()
        app.buttons["Choose Template…"].tap()
        XCTAssertTrue(wait(timeout: 30) { self.app.images.count > 1 }, "no thumbnails")
        attach("templates")
        app.buttons["Calendar"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: openTimeout), "not in edit mode")
        // "Calendar 2" when there is one
        XCTAssertTrue(app.navigationBars.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Calendar'")).firstMatch.exists)
        attach("created")
    }

    func testSpreadsheetIsReadOnly() throws {
        try open("xlsx")
        XCTAssertFalse(app.buttons["Edit"].exists)
        XCTAssertFalse(app.buttons["Read-Only"].isEnabled)
        attach("read-only")
    }

    // MARK: - Helpers

    private func launch(_ arguments: [String]) {
        app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
    }

    /// The browser's "+"
    private func showNew() {
        launch([])
        let add = app.buttons["FullDocumentManagerViewControllerNavigationBarCreateButtonIdentifier"]
        XCTAssertTrue(add.waitForExistence(timeout: 30))
        add.tap()
        XCTAssertTrue(app.buttons["Document"].waitForExistence(timeout: 10), "no choice")
        attach("new")
    }

    /// Opens a copy of document-templates' sample (EO_SAMPLES_DIR, or the one in MobileEditors'
    /// checkout) and waits for the editor.
    @discardableResult
    private func open(_ format: String) throws -> URL {
        let samples = ProcessInfo.processInfo.environment["EO_SAMPLES_DIR"].map { URL(fileURLWithPath: $0) }
            ?? URL(fileURLWithPath: #filePath).appendingPathComponent("../../../document-templates/sample").standardized
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("sample.\(format)")
        try FileManager.default.copyItem(at: samples.appendingPathComponent("sample.\(format)"), to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        launch(["-EOOpenFile", url.path])
        XCTAssertTrue(wait(timeout: openTimeout) { self.app.buttons["Edit"].exists || self.app.buttons["Read-Only"].exists },
                      "didn't open")
        return url
    }

    /// A point in the body text of the sample's first page, at "are key" in "Text editors are key
    /// tools" (on an iPhone in portrait); points from the canvas' top left, as the keyboard shrinks it
    private func textPoint(dx: CGFloat = 0, dy: CGFloat = 0) -> XCUICoordinate {
        app.textViews.firstMatch.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 92 + dx, dy: 231 + dy))
    }

    /// A command of the edit menu
    private func menuItem(_ title: String) -> XCUIElement {
        app.menuItems[title].exists ? app.menuItems[title] : app.buttons[title]
    }

    private func wait(timeout: TimeInterval = 10, _ condition: @escaping () -> Bool) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // MARK: - Screenshots

    /// A page, not the gray around the pages, in the canvas' middle
    private func pageIsShown(_ canvas: XCUIElement) -> Bool {
        pixels(canvas, at: [CGPoint(x: 0.5, y: 0.5)]).contains { !isBackground($0) }
    }

    /// The gray around the pages at the canvas' left edge: at zoom 1 only, the pages fit the width
    private func marginIsShown(_ canvas: XCUIElement) -> Bool {
        let colors = pixels(canvas, at: [CGPoint(x: 0.01, y: 0.4), CGPoint(x: 0.01, y: 0.6)])
        return !colors.isEmpty && colors.allSatisfy(isBackground)
    }

    /// systemGray6, light
    private func isBackground(_ color: (r: UInt8, g: UInt8, b: UInt8)) -> Bool {
        abs(Int(color.r) - 242) < 4 && abs(Int(color.g) - 242) < 4 && abs(Int(color.b) - 247) < 4
    }

    /// Colors of the element's screenshot at points relative to its size
    private func pixels(_ element: XCUIElement, at points: [CGPoint]) -> [(r: UInt8, g: UInt8, b: UInt8)] {
        guard let image = element.screenshot().image.cgImage else { return [] }
        let width = image.width, height = image.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(data: &data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return points.map { point in
            let offset = (Int(point.y * CGFloat(height - 1)) * width + Int(point.x * CGFloat(width - 1))) * 4
            return (data[offset], data[offset + 1], data[offset + 2])
        }
    }

    // MARK: - docx

    /// Runs that set bold: `<w:b/>` or `<w:b w:val=...>`, not `<w:bCs>`
    private func boldRuns(_ url: URL) throws -> Int {
        let xml = try documentXML(url)
        return xml.components(separatedBy: "<w:b/>").count + xml.components(separatedBy: "<w:b ").count - 2
    }

    /// word/document.xml of a docx, through the zip's central directory (stored or deflated)
    private func documentXML(_ url: URL) throws -> String {
        let zip = [UInt8](try Data(contentsOf: url))
        func uint(_ at: Int, _ size: Int) -> Int { (0..<size).reduce(0) { $0 | Int(zip[at + $1]) << (8 * $1) } }
        guard let end = stride(from: zip.count - 22, through: 0, by: -1).first(where: { uint($0, 4) == 0x06054b50 })
        else { throw CocoaError(.fileReadCorruptFile) }
        var entry = uint(end + 16, 4)
        for _ in 0..<uint(end + 10, 2) {
            let method = uint(entry + 10, 2), compressed = uint(entry + 20, 4), size = uint(entry + 24, 4)
            let nameLength = uint(entry + 28, 2), local = uint(entry + 42, 4)
            let name = String(decoding: zip[(entry + 46)..<(entry + 46 + nameLength)], as: UTF8.self)
            entry += 46 + nameLength + uint(entry + 30, 2) + uint(entry + 32, 2)
            guard name == "word/document.xml" else { continue }
            let start = local + 30 + uint(local + 26, 2) + uint(local + 28, 2)
            let content = Array(zip[start..<(start + compressed)])
            guard method == 8 else { return String(decoding: content, as: UTF8.self) }
            var output = [UInt8](repeating: 0, count: size)
            let written = compression_decode_buffer(&output, size, content, compressed, nil, COMPRESSION_ZLIB)
            return String(decoding: output[..<written], as: UTF8.self)
        }
        throw CocoaError(.fileNoSuchFile)
    }
}
