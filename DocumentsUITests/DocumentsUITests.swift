// SPDX-FileCopyrightText: 2026 Euro-Office contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Compression
import XCTest

/// Touches, typing and menus in the editor, on copies of document-templates' samples (the app
/// saves in place). The editor's controls have identifiers (`editor.*`); the canvas has its zoom
/// as value but no elements for its text: taps go to points of the canvas.
final class DocumentsUITests: XCTestCase {

    /// Opening a document in the simulator can take a minute
    private let openTimeout: TimeInterval = 120
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    func testViewerZooms() throws {
        try open("docx")
        let canvas = canvas
        XCTAssertTrue(wait { self.pageIsShown(canvas) }, "no page")
        XCTAssertTrue(marginIsShown(canvas))
        attach("page")

        XCTAssertEqual(zoom, 100)
        canvas.pinch(withScale: 2.5, velocity: 2)
        XCTAssertTrue(wait { !self.marginIsShown(canvas) }, "pinch didn't zoom")
        XCTAssertGreaterThan(zoom, 150)
        attach("pinched")

        canvas.doubleTap()
        XCTAssertTrue(wait { self.marginIsShown(canvas) }, "double tap didn't zoom out")
        XCTAssertEqual(zoom, 100)
        canvas.doubleTap()
        XCTAssertTrue(wait { !self.marginIsShown(canvas) }, "double tap didn't zoom in")
        attach("double tapped")
    }

    func testTypingIsSaved() throws {
        let url = try open("docx")
        app.buttons["editor.edit"].tap()
        textPoint().tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "no keyboard")
        app.typeText("quick Zebrafish")
        attach("typed")
        app.buttons["editor.done"].tap()
        XCTAssertTrue(wait { !self.app.keyboards.firstMatch.exists }, "keyboard stays")

        // Closing saves
        app.buttons["editor.back"].tap()
        XCTAssertTrue(wait(timeout: 30) { (try? self.zipEntry(url, "word/document.xml"))?.contains("quick Zebrafish") == true }, "not saved")
    }

    /// A shape selected without a cursor in its text takes no text: the keyboard goes until a tap
    /// into text (sdkjs would drop the first character and put the next ones beside the shape)
    func testShapeTakesNoText() throws {
        let url = try open("docx")
        app.buttons["editor.edit"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "no keyboard")
        // The "Your Logo" frame
        pagePoint(x: 69, y: 28).tap()
        XCTAssertTrue(wait { !self.app.keyboards.firstMatch.exists }, "keyboard stays")
        attach("shape selected")
        // The inspector opens on the shape's tab, the keyboard stays away after it
        app.buttons["editor.format"].tap()
        XCTAssertTrue(app.buttons["inspector.fill.none"].waitForExistence(timeout: 10), "no shape tab")
        attach("shape inspector")
        app.buttons["inspector.close"].tap()
        XCTAssertTrue(wait { !self.app.buttons["inspector.close"].exists && !self.app.keyboards.firstMatch.exists }, "keyboard back")
        textPoint().tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "no keyboard after a tap into text")
        app.typeText("Kiwi7 ")
        app.buttons["editor.done"].tap()
        app.buttons["editor.back"].tap()
        XCTAssertTrue(wait(timeout: 30) { (try? self.zipEntry(url, "word/document.xml"))?.contains("Kiwi7") == true }, "not saved")
    }

    /// The keyboard sees the paragraph: after "knowledge." it capitalizes the next sentence
    func testKeyboardCapitalizes() throws {
        let url = try open("docx")
        app.buttons["editor.edit"].tap()
        // After "knowledge.", the paragraph's end
        textPoint(dx: 150, dy: 14).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "no keyboard")
        // Key by key: typeText doesn't let the keyboard shift
        for key in ["space", "t", "e", "a", "space"] {
            let lower = app.keys[key]
            (lower.exists ? lower : app.keys[key.uppercased()]).tap()
        }
        attach("capitalized")
        app.buttons["editor.done"].tap()
        app.buttons["editor.back"].tap()
        let text = { (try? self.zipEntry(url, "word/document.xml"))?.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression) ?? "" }
        XCTAssertTrue(wait(timeout: 30) { text().contains("knowledge. Tea ") }, "not capitalized: \(text().components(separatedBy: "knowledge").dropFirst().first?.prefix(30) ?? "")")
    }

    /// The keyboard corrects at typing speed, every word: "teh teh" after "knowledge." becomes "The" and another word
    func testKeyboardCorrects() throws {
        let url = try open("docx")
        app.buttons["editor.edit"].tap()
        textPoint(dx: 150, dy: 14).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "no keyboard")
        for key in ["space", "t", "e", "h", "space", "t", "e", "h", "space"] {
            let lower = app.keys[key]
            (lower.exists ? lower : app.keys[key.uppercased()]).tap()
        }
        attach("corrected")
        app.buttons["editor.done"].tap()
        app.buttons["editor.back"].tap()
        let text = { (try? self.zipEntry(url, "word/document.xml"))?.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression) ?? "" }
        XCTAssertTrue(wait(timeout: 30) { text().contains("knowledge. The ") && !text().contains("teh") }, "not corrected: \(text().components(separatedBy: "knowledge").dropFirst().first?.prefix(30) ?? "")")
    }

    func testEditMenuCopyPasteUndo() throws {
        try open("docx")
        app.buttons["editor.edit"].tap()
        let undo = app.buttons["editor.undo"]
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

    /// A selection handle follows the finger: the double tapped "key" grows by the handle the edit
    /// menu leaves free (the end handle over "tools in", or the start handle over "are"), and the
    /// copy pasted after "knowledge." has more than "key"
    func testSelectionHandleExtends() throws {
        let url = try open("docx")
        app.buttons["editor.edit"].tap()
        textPoint().doubleTap()
        XCTAssertTrue(menuItem("Copy").waitForExistence(timeout: 30), "no edit menu")
        attach("word selected")
        // iPhones show the menu above the line, iPads (iOS 27) below it
        if menuItem("Copy").frame.minY < textPoint().screenPoint.y {
            textPoint(dx: 12, dy: 10).press(forDuration: 0.1, thenDragTo: textPoint(dx: 40, dy: 10), withVelocity: 100, thenHoldForDuration: 0.5)
        } else {
            textPoint(dx: 1, dy: -7).press(forDuration: 0.1, thenDragTo: textPoint(dx: -14, dy: -7), withVelocity: 100, thenHoldForDuration: 0.5)
        }
        attach("handle dragged")
        // The iPad (iOS 27) shows no menu after the drag
        if menuItem("Copy").waitForExistence(timeout: 5) { menuItem("Copy").tap() } else { app.typeKey("c", modifierFlags: .command) }

        // Just after "knowledge.", near enough to the cursor for the second tap's menu
        let end = textPoint(dx: 92, dy: 14)
        end.tap()
        end.tap()
        XCTAssertTrue(menuItem("Paste").waitForExistence(timeout: 30), "no Paste")
        menuItem("Paste").tap()
        attach("pasted")
        app.buttons["editor.done"].tap()
        app.buttons["editor.back"].tap()
        let text = { (try? self.zipEntry(url, "word/document.xml"))?.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression) ?? "" }
        // "key tools ..." or "...re key", not "key" alone (the text box after it starts with "Text")
        let grown = { text().contains("knowledge.key t") || text().range(of: #"knowledge\.\s?\w+ key"#, options: .regularExpression) != nil }
        XCTAssertTrue(wait(timeout: 30) { grown() }, "selection didn't grow: \(text().components(separatedBy: "knowledge.").dropFirst().first?.prefix(30) ?? "")")
    }

    func testInspectorMakesTextBold() throws {
        let url = try open("docx")
        let boldBefore = try boldRuns(url)
        app.buttons["editor.edit"].tap()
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
        app.buttons["editor.back"].tap()
        XCTAssertTrue(wait(timeout: 30) { ((try? self.boldRuns(url)) ?? 0) > boldBefore }, "bold not saved")
    }

    func testInsertTable() throws {
        try open("docx")
        app.buttons["editor.edit"].tap()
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

    /// A picture gets the Picture tab alone, without the text's tabs
    func testInspectorShowsPictureTab() throws {
        try open("docx")
        app.buttons["editor.edit"].tap()
        if app.buttons["Continue"].waitForExistence(timeout: 5) { app.buttons["Continue"].tap() }
        // The .jpg picture in the table at the page's bottom left
        pagePoint(x: 62, y: 352).tap()
        app.buttons["editor.format"].tap()
        let tabs = app.segmentedControls["inspector.tabs"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 10), "no inspector")
        XCTAssertTrue(wait { tabs.buttons["Picture"].exists }, "no picture tab: \(tabs.buttons.allElementsBoundByIndex.map(\.label))")
        XCTAssertEqual(1, tabs.buttons.count)
        attach("picture inspector")
    }

    func testCreateDocument() throws {
        showNew()
        app.buttons["Document"].tap()
        XCTAssertTrue(app.buttons["editor.done"].waitForExistence(timeout: openTimeout), "not in edit mode")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "no keyboard")
        attach("created")
    }

    func testCreateFromTemplate() throws {
        showNew()
        app.buttons["Choose Template…"].tap()
        XCTAssertTrue(wait(timeout: 30) { self.app.images.count > 1 }, "no thumbnails")
        attach("templates")
        app.buttons["Calendar"].tap()
        XCTAssertTrue(app.buttons["editor.done"].waitForExistence(timeout: openTimeout), "not in edit mode")
        attach("created")
        // "Calendar 2" when there is one; iPhones show the title only when not editing
        app.buttons["editor.done"].tap()
        XCTAssertTrue(app.navigationBars.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Calendar'")).firstMatch.waitForExistence(timeout: 10))
    }

    /// Back, undo, insert, format and Done stay in the bar of a new spreadsheet in edit mode, with
    /// no overflow menu, which made the system hide back and undo or Done on iPhone; redo and find
    /// are in the title's menu there, also while the title is hidden
    func testSpreadsheetFromTemplateKeepsBackAndUndo() throws {
        showNew()
        app.buttons["Choose Template…"].tap()
        app.buttons["Spreadsheets"].tap()
        XCTAssertTrue(app.buttons["Invoice"].waitForExistence(timeout: 30), "no Invoice")
        app.buttons["Invoice"].tap()
        XCTAssertTrue(app.staticTexts["cells.name"].waitForExistence(timeout: openTimeout), "no formula bar")
        attach("invoice")
        for item in ["editor.back", "editor.undo", "editor.insert", "editor.format", "editor.done"] {
            XCTAssertTrue(app.buttons[item].isHittable, item)
        }
        XCTAssertFalse(app.navigationBars.buttons["OverflowBarButtonItem"].exists, "overflow menu")
        if !app.buttons["editor.find"].exists {
            app.buttons["editor.titleMenu"].tap()
            for item in ["Redo", "Find", "Export"] { XCTAssertTrue(menuItem(item).waitForExistence(timeout: 10), item) }
            attach("title menu while editing")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).tap()
        }

        app.buttons["editor.done"].tap()
        XCTAssertTrue(app.buttons["editor.edit"].waitForExistence(timeout: 10), "still editing")
        XCTAssertTrue(app.buttons["editor.back"].isHittable, "no back")
        app.navigationBars.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Invoice'")).firstMatch.tap()
        XCTAssertTrue(menuItem("Rename").waitForExistence(timeout: 10), "no title menu")
        if !app.buttons["editor.find"].exists { XCTAssertTrue(menuItem("Find").exists, "no find") }
        attach("title menu")
    }

    /// A number and a formula typed into the formula bar, Return moving down, are saved
    func testSpreadsheetTypingIsSaved() throws {
        let url = try open("xlsx")
        app.buttons["editor.edit"].tap()
        let name = app.staticTexts["cells.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10), "no formula bar")
        let first = name.label
        app.textFields["cells.formula"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "no keyboard")
        app.typeText("4242\n")
        XCTAssertTrue(wait { name.label != first }, "Return didn't move")
        app.typeText("=\(first)*2\n")
        attach("typed")
        app.buttons["editor.done"].tap()

        app.buttons["editor.back"].tap()
        let sheet = { (try? self.zipEntry(url, "xl/worksheets/sheet1.xml")) ?? "" }
        XCTAssertTrue(wait(timeout: 30) { sheet().contains("<v>4242</v>") && sheet().contains("<f>\(first)*2</f>") }, "not saved")
        XCTAssertTrue(sheet().contains("<v>8484</v>"), "not calculated")
    }

    /// A tap selects a cell, a double tap edits it, a tap on a column header selects the column
    func testSpreadsheetSelection() throws {
        try open("xlsx")
        app.buttons["editor.edit"].tap()
        let name = app.staticTexts["cells.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10), "no formula bar")
        // Column A beside the row numbers: the sample's slicers and charts are right of it
        let rows = app.descendants(matching: .any)["cells.rowHeaders"]
        let cell = rows.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5)).withOffset(CGVector(dx: 6, dy: 0))
        cell.tap()
        XCTAssertTrue(wait { name.label.hasPrefix("A") && name.label != "A1" }, "tap didn't select: \(name.label)")
        let tapped = name.label
        attach("selected")
        cell.doubleTap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "double tap didn't edit")
        XCTAssertEqual(tapped, name.label)
        attach("editing")
        app.buttons["cells.cancel"].tap()
        XCTAssertTrue(wait { !self.app.keyboards.firstMatch.exists }, "keyboard stays")

        let headers = app.descendants(matching: .any)["cells.columnHeaders"]
        headers.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(wait { self.app.staticTexts["cells.name"].label.hasSuffix("1") }, "column not selected")
        attach("column")
        headers.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(menuItem("Add Column Before").waitForExistence(timeout: 10), "no column menu")
        attach("column menu")
    }

    func testSpreadsheetAddsSheet() throws {
        let url = try open("xlsx")
        app.buttons["editor.edit"].tap()
        let add = app.buttons["cells.addSheet"]
        XCTAssertTrue(add.waitForExistence(timeout: 10), "no sheet tabs")
        add.tap()
        let tab = app.buttons["cells.tab.1"]
        XCTAssertTrue(tab.waitForExistence(timeout: 30), "no new sheet")
        attach("added")
        // The active tab's menu renames it
        tab.tap()
        XCTAssertTrue(menuItem("Rename").waitForExistence(timeout: 10), "no sheet menu")
        attach("sheet menu")
        menuItem("Rename").tap()
        let field = app.textFields["cells.sheetName"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "no rename")
        field.buttons.firstMatch.tap()
        field.typeText("Budget")
        app.alerts.buttons["Rename"].tap()
        XCTAssertTrue(wait { tab.label == "Budget" }, "not renamed")
        app.buttons["editor.done"].tap()
        app.buttons["editor.back"].tap()
        XCTAssertTrue(wait(timeout: 30) { (try? self.zipEntry(url, "xl/workbook.xml"))?.contains("name=\"Budget\"") == true }, "not saved")
    }

    func testSpreadsheetInspectorFillsCell() throws {
        let url = try open("xlsx")
        let fills = { (try? self.zipEntry(url, "xl/styles.xml"))?.components(separatedBy: "<fill>").count ?? 0 }
        let fillsBefore = fills()
        app.buttons["editor.edit"].tap()
        XCTAssertTrue(app.staticTexts["cells.name"].waitForExistence(timeout: 10), "no formula bar")
        app.buttons["editor.format"].tap()
        let fill = app.buttons["inspector.cellFill.FF0000"]
        XCTAssertTrue(app.buttons["inspector.borders.all"].waitForExistence(timeout: 10), "no cell tab")
        attach("cell tab")
        if fill.exists { fill.tap() } else { app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'inspector.cellFill.' AND identifier != 'inspector.cellFill.none'")).element(boundBy: 3).tap() }
        app.buttons["inspector.borders.all"].tap()
        attach("filled")
        app.buttons["inspector.close"].tap()
        app.buttons["editor.done"].tap()
        app.buttons["editor.back"].tap()
        XCTAssertTrue(wait(timeout: 30) { fills() > fillsBefore }, "fill not saved")
    }

    /// Dragging along the row headers selects rows, it doesn't resize one (their edges are close)
    func testSpreadsheetDragSelectsRows() throws {
        try open("xlsx")
        app.buttons["editor.edit"].tap()
        let rows = app.descendants(matching: .any)["cells.rowHeaders"]
        XCTAssertTrue(rows.waitForExistence(timeout: 10), "no headers")
        let start = rows.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.2, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 80)), withVelocity: .slow, thenHoldForDuration: 0.3)
        attach("rows")
        // The last row is selected too: a tap on it shows the rows' menu
        start.withOffset(CGVector(dx: 0, dy: 80)).tap()
        XCTAssertTrue(menuItem("Add Row Above").waitForExistence(timeout: 10), "rows not selected: \(app.staticTexts["cells.name"].label)")
    }

    /// A formula sdkjs refuses shows why, readable
    func testSpreadsheetShowsWarning() throws {
        try open("xlsx")
        app.buttons["editor.edit"].tap()
        XCTAssertTrue(app.staticTexts["cells.name"].waitForExistence(timeout: 10), "no formula bar")
        app.textFields["cells.formula"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "no keyboard")
        app.typeText("=1+*2\n")
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 10), "no warning")
        attach("warning")
        XCTAssertEqual("The formula has an operator in the wrong place.", alert.label)
    }

    /// The active tab's Duplicate copies the sheet before it, the copy is saved
    func testSpreadsheetDuplicatesSheet() throws {
        let url = try open("xlsx")
        app.buttons["editor.edit"].tap()
        let tab = app.buttons["cells.tab.0"]
        XCTAssertTrue(tab.waitForExistence(timeout: 10), "no sheet tabs")
        let name = tab.label
        tab.tap()
        XCTAssertTrue(menuItem("Duplicate").waitForExistence(timeout: 10), "no sheet menu")
        menuItem("Duplicate").tap()
        XCTAssertTrue(app.buttons["cells.tab.1"].waitForExistence(timeout: 30), "not duplicated")
        XCTAssertEqual("\(name) (2)", tab.label)
        attach("duplicated")
        app.buttons["editor.done"].tap()
        app.buttons["editor.back"].tap()
        XCTAssertTrue(wait(timeout: 30) { (try? self.zipEntry(url, "xl/workbook.xml"))?.contains("name=\"\(name) (2)\"") == true }, "not saved")
    }

    /// Dragging a selected column header's edge widens the column, which is saved
    func testSpreadsheetResizesColumn() throws {
        let url = try open("xlsx")
        let widthOfB = { () -> Double in
            let sheet = (try? self.zipEntry(url, "xl/worksheets/sheet1.xml")) ?? ""
            guard let range = sheet.range(of: #"<col [^>]*min="2" max="2"[^>]*>"#, options: .regularExpression),
                  let width = sheet[range].range(of: #"width="[0-9.]+"#, options: .regularExpression) else { return 0 }
            return Double(sheet[width].dropFirst(7)) ?? 0
        }
        let before = widthOfB()
        app.buttons["editor.edit"].tap()
        let headers = app.descendants(matching: .any)["cells.columnHeaders"]
        XCTAssertTrue(headers.waitForExistence(timeout: 10), "no headers")
        // The header's separators: the second one ends column B
        let edges = separators(headers)
        XCTAssertGreaterThan(edges.count, 2, "no column edges")
        // Only a selected column's edge resizes it
        headers.coordinate(withNormalizedOffset: CGVector(dx: (edges[0] + edges[1]) / 2, dy: 0.5)).tap()
        XCTAssertTrue(wait { self.app.staticTexts["cells.name"].label == "B1" }, "column B not selected")
        let edge = headers.coordinate(withNormalizedOffset: CGVector(dx: edges[1], dy: 0.5))
        edge.press(forDuration: 0.2, thenDragTo: edge.withOffset(CGVector(dx: 80, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.3)
        attach("resized")
        app.buttons["editor.done"].tap()
        app.buttons["editor.back"].tap()
        XCTAssertTrue(wait(timeout: 30) { widthOfB() > before + 5 }, "not saved: \(widthOfB()) after \(before), edges \(edges)")
    }

    /// The sample's first two rows are frozen: they stay below the column headers when the sheet scrolls
    func testSpreadsheetFrozenRowsStay() throws {
        try open("xlsx")
        app.buttons["editor.edit"].tap()
        let headers = app.descendants(matching: .any)["cells.columnHeaders"]
        XCTAssertTrue(headers.waitForExistence(timeout: 10), "no headers")
        canvas.swipeUp()
        canvas.swipeUp()
        sleep(2)
        attach("scrolled")
        // Just below the column headers: a cell of the first row
        headers.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1)).withOffset(CGVector(dx: 0, dy: 6)).tap()
        let name = app.staticTexts["cells.name"]
        XCTAssertTrue(wait { name.label.range(of: #"^[A-Z]+1$"#, options: .regularExpression) != nil }, "not the first row: \(name.label)")
        attach("frozen row selected")
    }

    /// A tap into a shape's text on a sheet types into it with the keyboard
    func testSpreadsheetTypesIntoShape() throws {
        let url = try open("xlsx")
        app.buttons["editor.edit"].tap()
        let rows = app.descendants(matching: .any)["cells.rowHeaders"]
        XCTAssertTrue(rows.waitForExistence(timeout: 10), "no headers")
        // A cell of column A below the sample's slicers, where the text box goes
        rows.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.9)).withOffset(CGVector(dx: 6, dy: 0)).tap()
        app.buttons["editor.insert"].tap()
        let tabs = app.segmentedControls["inspector.insert.tabs"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 10), "no insert popover")
        tabs.buttons.element(boundBy: 1).tap()
        app.buttons["inspector.insert.textRect"].tap()
        XCTAssertTrue(wait { !tabs.exists }, "insert popover stays")
        attach("inserted")
        // Into the box's text
        // Where it is now: the keyboard shrinks the headers
        let frame = rows.frame
        let box = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.maxX + 30, dy: frame.minY + frame.height * 0.9 + 12))
        box.tap()
        sleep(1)
        box.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "no keyboard")
        // The keys: the sheet takes keys, it isn't a text field XCUITest can type into
        for key in ["O", "k", "a", "p", "i"] {
            let keys = app.keyboards.keys.matching(NSPredicate(format: "label ==[c] %@", key))
            XCTAssertTrue(keys.firstMatch.waitForExistence(timeout: 5), "no key \(key)")
            keys.firstMatch.tap()
        }
        attach("typed")
        app.buttons["editor.done"].tap()
        app.buttons["editor.back"].tap()
        let drawings = { (1...4).compactMap { try? self.zipEntry(url, "xl/drawings/drawing\($0).xml") }.joined() }
        XCTAssertTrue(wait(timeout: 30) { drawings().lowercased().contains("okapi") }, "not saved")
    }

    func testTitleMenuExports() throws {
        try open("docx")
        app.navigationBars.buttons.matching(NSPredicate(format: "label BEGINSWITH 'sample'")).firstMatch.tap()
        XCTAssertTrue(menuItem("Export").waitForExistence(timeout: 10), "no title menu")
        for item in ["Rename", "Duplicate", "Move", "Print"] { XCTAssertTrue(menuItem(item).exists, item) }
        attach("title menu")
        menuItem("Export").tap()
        XCTAssertTrue(menuItem("PDF, .pdf").waitForExistence(timeout: 10), "no formats")
        attach("formats")
        menuItem("PDF, .pdf").tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 60), "no share sheet")
        attach("shared")
    }

    func testTitleMenuDuplicatesAndPrints() throws {
        let url = try open("docx")
        let title = app.navigationBars.buttons.matching(NSPredicate(format: "label BEGINSWITH 'sample'")).firstMatch
        title.tap()
        XCTAssertTrue(menuItem("Duplicate").waitForExistence(timeout: 10), "no title menu")
        menuItem("Duplicate").tap()
        let copy = url.deletingLastPathComponent().appendingPathComponent("sample 2.docx")
        XCTAssertTrue(wait(timeout: 60) { FileManager.default.fileExists(atPath: copy.path) }, "not duplicated")

        title.tap()
        XCTAssertTrue(menuItem("Print").waitForExistence(timeout: 10), "no title menu")
        menuItem("Print").tap()
        XCTAssertTrue(app.navigationBars["Print Options"].waitForExistence(timeout: 60) || app.buttons["Print"].exists, "no print options")
        attach("print")
    }

    func testBackClosesDocument() throws {
        try open("docx")
        XCTAssertFalse(app.navigationBars.buttons["BackButton"].exists, "the system's back too")
        app.buttons["editor.back"].tap()
        // iOS 18 shows the launch view, iOS 17 the browser
        XCTAssertTrue(wait(timeout: 60) { self.app.buttons["New Document"].isHittable || self.app.buttons[Self.createButton].isHittable },
                      "no launch view")
        attach("closed")
    }

    // MARK: - Presentations

    /// "+" adds a slide with a layout after the current one; typing into its title is saved
    func testAddSlideAndTypeTitle() throws {
        let url = try open("pptx")
        let slideCount = try slideFiles(url).count
        XCTAssertTrue(app.descendants(matching: .any)["slides.thumbnail.0"].waitForExistence(timeout: 10), "no navigator")
        attach("slides")
        app.buttons["editor.edit"].tap()
        if app.buttons["Continue"].waitForExistence(timeout: 5) { app.buttons["Continue"].tap() }
        app.buttons["slides.add"].tap()
        let layout = app.buttons.matching(NSPredicate(format: "label == 'Title and Content'")).firstMatch
        XCTAssertTrue(layout.waitForExistence(timeout: 30), "no layouts")
        attach("layouts")
        layout.tap()
        let added = app.descendants(matching: .any)["slides.thumbnail.1"]
        XCTAssertTrue(wait(timeout: 30) { added.exists && added.isSelected }, "not on the new slide")
        attach("added")

        // The title's placeholder, at the slide's top
        slidePoint(x: 0.3, y: 0.15).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "no keyboard")
        app.typeText("Kiwi Slide")
        attach("typed")
        app.buttons["editor.done"].tap()
        app.buttons["editor.back"].tap()
        XCTAssertTrue(wait(timeout: 30) {
            let slides = (try? self.slideFiles(url)) ?? []
            return slides.count == slideCount + 1 && slides.contains { $0.contains("Kiwi Slide") }
        }, "not saved")
    }

    /// The navigator's menu duplicates and skips slides; the inspector shows the slide's tab while nothing is selected
    func testSlideMenuAndInspector() throws {
        let url = try open("pptx")
        let slideCount = try slideFiles(url).count
        app.buttons["editor.edit"].tap()
        let first = app.descendants(matching: .any)["slides.thumbnail.0"]
        XCTAssertTrue(first.waitForExistence(timeout: 10), "no navigator")
        first.press(forDuration: 1)
        XCTAssertTrue(menuItem("Duplicate").waitForExistence(timeout: 10), "no slide menu")
        attach("slide menu")
        menuItem("Duplicate").tap()
        let second = app.descendants(matching: .any)["slides.thumbnail.1"]
        XCTAssertTrue(wait(timeout: 30) { second.isSelected }, "not duplicated")
        second.press(forDuration: 1)
        XCTAssertTrue(menuItem("Skip Slide").waitForExistence(timeout: 10), "no slide menu")
        menuItem("Skip Slide").tap()
        XCTAssertTrue(wait(timeout: 30) { (second.value as? String) == "Skipped" }, "not skipped")
        attach("skipped")

        app.buttons["editor.format"].tap()
        XCTAssertTrue(app.buttons["inspector.slide.layout"].waitForExistence(timeout: 10), "no slide tab")
        XCTAssertTrue(app.switches["inspector.slide.skip"].waitForExistence(timeout: 10))
        attach("slide tab")
        app.buttons["inspector.close"].tap()
        app.buttons["editor.done"].tap()
        app.buttons["editor.back"].tap()
        XCTAssertTrue(wait(timeout: 30) {
            let slides = (try? self.slideFiles(url)) ?? []
            return slides.count == slideCount + 1 && slides.filter { $0.contains("show=\"0\"") }.count == 1
        }, "not saved")
    }

    /// "+" inserts a shape on the slide, selected, with the shape's tab in the inspector
    func testInsertShapeOnSlide() throws {
        let url = try open("pptx")
        let ellipses = { (try? self.slideFiles(url).first)?.components(separatedBy: "prst=\"ellipse\"").count ?? 0 }
        let before = ellipses()
        app.buttons["editor.edit"].tap()
        app.buttons["editor.insert"].tap()
        let tabs = app.segmentedControls["inspector.insert.tabs"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 10), "no insert popover")
        tabs.buttons.element(boundBy: 1).tap()
        app.buttons["inspector.insert.ellipse"].tap()
        app.buttons["editor.format"].tap()
        XCTAssertTrue(app.buttons["inspector.fill.none"].waitForExistence(timeout: 10), "no shape tab")
        attach("shape")
        app.buttons["inspector.close"].tap()
        app.buttons["editor.done"].tap()
        app.buttons["editor.back"].tap()
        XCTAssertTrue(wait(timeout: 30) { ellipses() > before }, "not saved")
    }

    /// A table on a slide gets the Table tab with its style, cell fill and borders
    func testTableOnSlideShowsTableTab() throws {
        try open("pptx")
        app.buttons["editor.edit"].tap()
        if app.buttons["Continue"].waitForExistence(timeout: 5) { app.buttons["Continue"].tap() }
        let navigator = app.descendants(matching: .any)["slides.navigator"].firstMatch
        XCTAssertTrue(navigator.waitForExistence(timeout: 10), "no navigator")
        let sixth = app.descendants(matching: .any)["slides.thumbnail.5"]
        for _ in 0..<5 where !sixth.isHittable { navigator.swipeUp(); navigator.swipeLeft() }
        sixth.tap()
        XCTAssertTrue(wait(timeout: 30) { sixth.isSelected }, "not on the table's slide")
        // A cell of the table in the slide's middle
        slidePoint(x: 0.4, y: 0.45).tap()
        app.buttons["editor.format"].tap()
        let tabs = app.segmentedControls["inspector.tabs"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 10), "no inspector")
        XCTAssertTrue(wait { tabs.buttons["Table"].exists && tabs.buttons["Table"].isSelected }, "no table tab: \(tabs.buttons.allElementsBoundByIndex.map(\.label))")
        XCTAssertFalse(tabs.buttons["Shape"].exists)
        let style = app.buttons["inspector.table.style"]
        XCTAssertTrue(style.waitForExistence(timeout: 10), "no table style")
        XCTAssertTrue(wait { !(style.label.hasSuffix("Table Style")) }, "no style name: \(style.label)")
        attach("table tab")
        style.tap()
        let styles = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'inspector.tableStyles.'"))
        XCTAssertTrue(wait(timeout: 60) { styles.count > 1 }, "no table styles")
        attach("table styles")
        app.navigationBars["Table Style"].buttons.firstMatch.tap()
        // Below the table's commands
        let fill = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'inspector.table.fill' OR label BEGINSWITH 'Fill'")).firstMatch
        for _ in 0..<4 where !fill.exists { app.collectionViews.firstMatch.swipeUp() }
        XCTAssertTrue(fill.exists, "no cell fill")
        attach("cells and borders")
    }

    /// The Slide tab shows the themes and the notes pane under the slide, whose text is saved
    func testThemesAndNotesPane() throws {
        let url = try open("pptx")
        app.buttons["editor.edit"].tap()
        if app.buttons["Continue"].waitForExistence(timeout: 5) { app.buttons["Continue"].tap() }
        app.buttons["editor.format"].tap()
        let theme = app.buttons["inspector.slide.theme"]
        XCTAssertTrue(theme.waitForExistence(timeout: 10), "no slide tab")
        theme.tap()
        let themes = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'inspector.themes.'"))
        XCTAssertTrue(wait(timeout: 120) { themes.count > 1 }, "no themes")
        attach("themes")
        app.navigationBars["Theme"].buttons.firstMatch.tap()
        let showNotes = app.switches["inspector.slide.showNotes"]
        for _ in 0..<6 where !showNotes.isHittable { app.collectionViews.firstMatch.swipeUp() }
        showNotes.switches.firstMatch.tap()
        app.buttons["inspector.close"].tap()
        let notes = app.textViews["slides.notes"]
        XCTAssertTrue(wait { notes.isHittable }, "no notes pane")
        notes.tap()
        app.typeText("Kiwi notes ")
        attach("notes pane")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        attach("landscape")
        XCUIDevice.shared.orientation = .portrait
        app.buttons["editor.done"].tap()
        app.buttons["editor.back"].tap()
        // The engine has the notes, but its setNotes doesn't mark the document modified
        XCTExpectFailure("editors-engine: setNotes leaves the state's modified false, notes alone aren't saved")
        XCTAssertTrue(wait(timeout: 30) {
            (1...20).contains { (try? self.zipEntry(url, "ppt/notesSlides/notesSlide\($0).xml"))?.contains("Kiwi notes") == true }
        }, "notes not saved")
    }

    /// Play shows the slideshow: a tap goes on, the presenter view shows the next slide and the notes, the close button ends it
    func testSlideshow() throws {
        try open("pptx")
        // In landscape the slide fits above the navigator
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        attach("landscape")
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        app.buttons["slides.play"].tap()
        let status = app.staticTexts["slides.show.status"]
        XCTAssertTrue(app.buttons["slides.show.close"].waitForExistence(timeout: 30), "no slideshow")
        attach("slideshow")
        app.descendants(matching: .any)["slides.show"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
        app.buttons["slides.show.presenter"].tap()
        XCTAssertTrue(wait { (status.label as String).hasPrefix("2 of") }, "didn't go on: \(status.label)")
        XCTAssertTrue(app.images["slides.show.next"].exists)
        sleep(8)
        attach("presenter")
        app.buttons["slides.show.close"].tap()
        XCTAssertTrue(wait { !self.app.buttons["slides.show.close"].exists && self.app.buttons["slides.play"].isHittable }, "slideshow stays")
        // Phones turned for the slideshow turn back
        let window = app.windows.firstMatch
        XCTAssertTrue(wait { window.frame.height > window.frame.width }, "stays in landscape: \(window.frame)")
        attach("ended")
    }

    // MARK: - Helpers

    private var canvas: XCUIElement { app.descendants(matching: .any)["editor.canvas"].firstMatch }

    /// The canvas' zoom in percent
    private var zoom: Int { Int((canvas.value as? String ?? "").dropLast()) ?? 0 }

    private func launch(_ arguments: [String]) {
        app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
    }

    private static let createButton = "FullDocumentManagerViewControllerNavigationBarCreateButtonIdentifier"

    /// The launch view's New Document (iOS 18), the browser's "+" (iOS 17)
    private func showNew() {
        launch([])
        let new = app.buttons["New Document"], add = app.buttons[Self.createButton]
        XCTAssertTrue(wait(timeout: 30) { new.isHittable || add.isHittable })
        (new.isHittable ? new : add).tap()
        XCTAssertTrue(app.buttons["Document"].waitForExistence(timeout: 30), "no choice")
        attach("new")
    }

    /// Opens a copy of document-templates' sample (EO_SAMPLES_DIR, or the one in MobileEditors'
    /// checkout) and waits for the editor.
    @discardableResult
    private func open(_ format: String, _ arguments: [String] = []) throws -> URL {
        let samples = ProcessInfo.processInfo.environment["EO_SAMPLES_DIR"].map { URL(fileURLWithPath: $0) }
            ?? URL(fileURLWithPath: #filePath).appendingPathComponent("../../../document-templates/sample").standardized
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("sample.\(format)")
        try FileManager.default.copyItem(at: samples.appendingPathComponent("sample.\(format)"), to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        launch(["-EOOpenFile", url.path] + arguments)
        XCTAssertTrue(wait(timeout: openTimeout) { ["editor.edit", "editor.done", "editor.readOnly"].contains { self.app.buttons[$0].exists } },
                      "didn't open")
        return url
    }

    /// A point in the body text of the sample's first page, at "are key" in "Text editors are key
    /// tools"; `dx` and `dy` as `pagePoint`'s
    private func textPoint(dx: CGFloat = 0, dy: CGFloat = 0) -> XCUICoordinate {
        pagePoint(x: 76 + dx, y: 117 + dy)
    }

    /// A point of the first page, unzoomed and not scrolled, in points of a page 361 points wide (an
    /// iPhone 15 Pro's): the canvas fits the page to its width, 16 points from its edges and below
    /// the bar. From the canvas' top left, as the keyboard shrinks it.
    private func pagePoint(x: CGFloat, y: CGFloat) -> XCUICoordinate {
        let gap: CGFloat = 16, scale = (canvas.frame.width - 2 * gap) / 361
        let top = app.navigationBars.firstMatch.frame.maxY - canvas.frame.minY + gap
        return canvas.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: gap + x * scale, dy: top + y * scale))
    }

    /// A point of the shown slide, relative to its size: the canvas fits the 16:9 slide to its
    /// width, 16 points from its edges, in the middle of the space between the bar and the navigator
    private func slidePoint(x: CGFloat, y: CGFloat) -> XCUICoordinate {
        let frame = canvas.frame, top = app.navigationBars.firstMatch.frame.maxY
        let width = frame.width - 32, height = width * 9 / 16
        let slideTop = (top + frame.maxY - height) / 2 - frame.minY
        return canvas.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 16 + x * width, dy: slideTop + y * height))
    }

    /// A command of the edit menu, not of the iPad keyboard's shortcuts bar (identifiers `assistant...`)
    private func menuItem(_ title: String) -> XCUIElement {
        app.menuItems[title].exists ? app.menuItems[title]
            : app.buttons.matching(NSPredicate(format: "label == %@ AND NOT (identifier BEGINSWITH 'assistant')", title)).firstMatch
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

    /// Where a header's separators are, relative to its width: thin lines darker than its background
    private func separators(_ header: XCUIElement) -> [CGFloat] {
        // A sample per pixel at 3x
        let steps = Int(header.frame.width) * 3
        let colors = pixels(header, at: (0..<steps).map { CGPoint(x: CGFloat($0) / CGFloat(steps), y: 0.8) })
        let brightness = colors.map { Int($0.r) + Int($0.g) + Int($0.b) }
        let background = brightness.sorted()[steps / 2]
        // Not a selected column's tint, which is lighter
        let dark = brightness.map { $0 < background - 100 }
        // Runs of dark pixels a few wide
        var edges: [CGFloat] = [], start: Int?
        for index in 0...steps {
            if index < steps, dark[index] { start = start ?? index; continue }
            if let first = start, index - first <= 3 { edges.append(CGFloat(first + index - 1) / 2 / CGFloat(steps)) }
            start = nil
        }
        return edges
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

    // MARK: - Zip

    /// The slides' XML of a pptx
    private func slideFiles(_ url: URL) throws -> [String] {
        (1...100).lazy.map { try? self.zipEntry(url, "ppt/slides/slide\($0).xml") }.prefix { $0 != nil }.compactMap { $0 }
    }

    /// Runs that set bold: `<w:b/>` or `<w:b w:val=...>`, not `<w:bCs>`
    private func boldRuns(_ url: URL) throws -> Int {
        let xml = try zipEntry(url, "word/document.xml")
        return xml.components(separatedBy: "<w:b/>").count + xml.components(separatedBy: "<w:b ").count - 2
    }

    /// A file of a docx, xlsx or pptx, through the zip's central directory (stored or deflated)
    private func zipEntry(_ url: URL, _ entryName: String) throws -> String {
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
            guard name == entryName else { continue }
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
