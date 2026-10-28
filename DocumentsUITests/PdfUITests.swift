// SPDX-FileCopyrightText: 2026 Euro-Office contributors
// SPDX-License-Identifier: AGPL-3.0-only

import PDFKit
import XCTest

/// PDFs in the editor, on a generated form (the app saves in place): marking up text and filling
/// fields, drawing and erasing with the pen, shapes, the thumbnails' page menu. The saved file is read back with PDFKit.
final class PdfUITests: XCTestCase {

    private let openTimeout: TimeInterval = 120
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    func testHighlightAndFormAreSaved() throws {
        let url = try openForm()
        app.buttons["editor.edit"].tap()
        // The text field "name"
        formPoint(x: 170, y: 702).tap()
        attach("tapped the field")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 20), "no keyboard in the field")
        app.typeText("Ada Lovelace")
        XCTAssertTrue(app.buttons["pdf.nextField"].exists, "no Next above the keyboard")
        attach("typed")
        app.buttons["pdf.nextField"].tap()
        // The check box "agree"
        formPoint(x: 159, y: 661).tap()
        // The combo box "color": its options in a popover
        formPoint(x: 290, y: 580).tap()
        let options = app.tables["pdf.fieldOptions"]
        XCTAssertTrue(options.waitForExistence(timeout: 20), "no options of the combo box")
        attach("combo box")
        options.cells.staticTexts["Blue"].tap()
        XCTAssertTrue(wait(timeout: 10) { !options.exists }, "the options stay")
        // A word of "Highlight this line of text", highlighted from the edit menu
        formPoint(x: 120, y: 765).doubleTap()
        // Narrow edit menus show it on their next page
        if !menuItem("Highlight").waitForExistence(timeout: 5), app.buttons["Forward"].exists { app.buttons["Forward"].tap() }
        let highlight = menuItem("Highlight")
        XCTAssertTrue(highlight.waitForExistence(timeout: 20), "no Highlight in the edit menu")
        attach("edit menu")
        highlight.tap()
        XCTAssertTrue(wait(timeout: 20) { self.app.buttons["editor.undo"].isEnabled })
        attach("highlighted")

        app.buttons["editor.done"].tap()
        app.buttons["editor.back"].tap()
        XCTAssertTrue(wait(timeout: 60) {
            guard let annotations = PDFDocument(url: url)?.page(at: 0)?.annotations else { return false }
            return annotations.contains { $0.type == "Highlight" }
                && annotations.first { $0.fieldName == "name" }?.widgetStringValue == "Ada Lovelace"
                && annotations.first { $0.fieldName == "agree" }?.buttonWidgetState == .onState
                && annotations.first { $0.fieldName == "color" }?.widgetStringValue == "Blue"
        }, "not saved: \(PDFDocument(url: url)?.page(at: 0)?.annotations.map { "\($0.type ?? "") \($0.fieldName ?? "") \($0.widgetStringValue ?? "")" } ?? [])")
    }

    func testInkIsDrawnAndErased() throws {
        let url = try openForm()
        app.buttons["editor.edit"].tap()
        let ink = app.buttons["pdf.ink"]
        XCTAssertTrue(ink.waitForExistence(timeout: 10), "no pen")
        ink.tap()
        attach("pen on")
        formPoint(x: 100, y: 400).press(forDuration: 0.1, thenDragTo: formPoint(x: 400, y: 300))
        formPoint(x: 100, y: 200).press(forDuration: 0.1, thenDragTo: formPoint(x: 400, y: 200))
        XCTAssertTrue(wait(timeout: 20) { self.app.buttons["editor.undo"].isEnabled }, "nothing drawn")
        attach("drawn")
        // The tool picker's eraser, across the second stroke
        let eraser = app.buttons["Eraser"].firstMatch
        XCTAssertTrue(eraser.waitForExistence(timeout: 10), "no eraser")
        eraser.tap()
        formPoint(x: 250, y: 260).press(forDuration: 0.1, thenDragTo: formPoint(x: 250, y: 140))
        sleep(2)
        attach("erased")
        ink.tap()
        app.buttons["editor.done"].tap()
        app.buttons["editor.back"].tap()
        XCTAssertTrue(wait(timeout: 60) {
            PDFDocument(url: url)?.page(at: 0)?.annotations.filter { $0.type == "Ink" }.count == 1
        }, "inks saved: \(PDFDocument(url: url)?.page(at: 0)?.annotations.filter { $0.type == "Ink" }.count ?? -1)")
    }

    func testShapeIsSaved() throws {
        let url = try openForm()
        app.buttons["editor.edit"].tap()
        let markup = app.buttons["pdf.markup"]
        XCTAssertTrue(markup.waitForExistence(timeout: 10), "no markup menu")
        markup.tap()
        menuItem("Shape").tap()
        XCTAssertTrue(menuItem("Oval").waitForExistence(timeout: 10), "no shapes")
        menuItem("Oval").tap()
        XCTAssertTrue(wait(timeout: 20) { self.app.buttons["editor.undo"].isEnabled }, "no shape added")
        attach("shape")
        app.buttons["editor.done"].tap()
        let before = try Data(contentsOf: url)
        app.buttons["editor.back"].tap()
        XCTAssertTrue(wait(timeout: 60) { (try? Data(contentsOf: url)).map { $0.count > before.count } == true }, "shape not saved")
    }

    func testThumbnailsInsertAndRotateAPage() throws {
        let url = try openForm()
        app.buttons["editor.edit"].tap()
        // In the bar on iPad, in its overflow menu on iPhone
        let pages = app.buttons["pdf.thumbnails"]
        if pages.waitForExistence(timeout: 5) {
            pages.tap()
        } else {
            app.navigationBars.buttons["More"].tap()
            menuItem("Pages").tap()
        }
        let first = app.cells["pdf.page.0"]
        XCTAssertTrue(first.waitForExistence(timeout: 20), "no thumbnails")
        first.press(forDuration: 1)
        XCTAssertTrue(menuItem("Insert Blank Page").waitForExistence(timeout: 10), "no page menu")
        menuItem("Insert Blank Page").tap()
        let second = app.cells["pdf.page.1"]
        XCTAssertTrue(second.waitForExistence(timeout: 30), "no page inserted")
        attach("inserted")
        let portrait = second.frame.size
        second.press(forDuration: 1)
        XCTAssertTrue(menuItem("Rotate Right").waitForExistence(timeout: 10), "no Rotate Right")
        menuItem("Rotate Right").tap()
        XCTAssertTrue(wait(timeout: 30) { second.frame.width > second.frame.height && portrait.height > portrait.width }, "thumbnail not turned")
        attach("rotated")
        if app.buttons["pdf.thumbnails.done"].exists { app.buttons["pdf.thumbnails.done"].tap() }
        app.buttons["editor.done"].tap()
        app.buttons["editor.back"].tap()
        XCTAssertTrue(wait(timeout: 60) { PDFDocument(url: url).map { $0.pageCount == 2 && $0.page(at: 1)?.rotation == 90 } == true },
                      "pages not saved: \(PDFDocument(url: url).map { "\($0.pageCount) \($0.page(at: 1)?.rotation ?? -1)" } ?? "")")
    }

    // MARK: - Helpers

    /// Writes the form into a new folder and opens it
    private func openForm() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("form.pdf")
        try formPdf().write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        app = XCUIApplication()
        app.launchArguments = ["-EOOpenFile", url.path]
        app.launch()
        XCTAssertTrue(wait(timeout: openTimeout) { self.app.buttons["editor.edit"].exists }, "didn't open")
        return url
    }

    /// A point of the form's page in PDF points (from its bottom left), unzoomed and not scrolled:
    /// the canvas fits the page to its width, 16 points from its edges and below the bar
    private func formPoint(x: CGFloat, y: CGFloat) -> XCUICoordinate {
        let canvas = app.descendants(matching: .any)["editor.canvas"].firstMatch
        let gap: CGFloat = 16, scale = (canvas.frame.width - 2 * gap) / 595
        let top = app.navigationBars.firstMatch.frame.maxY - canvas.frame.minY + gap
        return canvas.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: gap + x * scale, dy: top + (842 - y) * scale))
    }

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
}

/// A one-page A4 PDF with a line of text and a form: a text field "name", a check box "agree",
/// radio buttons "size" (S, L), a combo box "color" and a list box "fruit"
private func formPdf() -> Data {
    func field(_ rect: String, _ rest: String) -> String { "<< /Type /Annot /Subtype /Widget /P 3 0 R /Rect [\(rect)] /F 4 /MK << /BC [0 0 0] /BG [0.9 0.95 1] >> \(rest) >>" }
    func stream(_ content: String) -> String { "<< /Length \(content.utf8.count) >>\nstream\n\(content)\nendstream" }
    func appearance(_ content: String) -> String { "<< /Type /XObject /Subtype /Form /BBox [0 0 18 18] /Length \(content.utf8.count) >>\nstream\n\(content)\nendstream" }
    let checkOn = "<< /N << /Yes 12 0 R /Off 13 0 R >> >>"
    let text = "BT /F1 18 Tf 72 760 Td (Highlight this line of text) Tj ET BT /F1 12 Tf 72 700 Td (Name) Tj 0 -40 Td (Agree) Tj 0 -40 Td (Size) Tj 0 -40 Td (Color) Tj 0 -40 Td (Fruit) Tj ET"
    let objects = [
        "<< /Type /Catalog /Pages 2 0 R /AcroForm << /Fields [5 0 R 6 0 R 7 0 R 10 0 R 11 0 R] /DA (/Helv 12 Tf 0 g) /DR << /Font << /Helv 14 0 R >> >> /NeedAppearances true >> >>",
        "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 14 0 R >> >> /Contents 4 0 R /Annots [5 0 R 6 0 R 8 0 R 9 0 R 10 0 R 11 0 R] >>",
        stream(text),
        field("150 690 400 714", "/FT /Tx /T (name) /DA (/Helv 12 Tf 0 g)"),
        field("150 652 168 670", "/FT /Btn /T (agree) /V /Off /AS /Off /AP \(checkOn)"),
        "<< /FT /Btn /Ff 49152 /T (size) /V /Off /Kids [8 0 R 9 0 R] >>",
        field("150 612 168 630", "/Parent 7 0 R /AS /Off /AP << /N << /S 12 0 R /Off 13 0 R >> >>"),
        field("200 612 218 630", "/Parent 7 0 R /AS /Off /AP << /N << /L 12 0 R /Off 13 0 R >> >>"),
        field("150 570 300 590", "/FT /Ch /Ff 131072 /T (color) /Opt [(Red) (Green) (Blue)] /V (Red) /DA (/Helv 12 Tf 0 g)"),
        field("150 490 300 550", "/FT /Ch /T (fruit) /Opt [(Apple) (Banana) (Cherry)] /DA (/Helv 12 Tf 0 g)"),
        appearance("0 g 4 4 10 10 re f"),
        appearance(""),
        "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>"
    ]
    var pdf = "%PDF-1.7\n", offsets: [Int] = []
    for (index, object) in objects.enumerated() {
        offsets.append(pdf.utf8.count)
        pdf += "\(index + 1) 0 obj\n\(object)\nendobj\n"
    }
    let xref = pdf.utf8.count
    pdf += "xref\n0 \(objects.count + 1)\n0000000000 65535 f \n" + offsets.map { String(format: "%010d 00000 n \n", $0) }.joined()
    pdf += "trailer\n<< /Size \(objects.count + 1) /Root 1 0 R >>\nstartxref\n\(xref)\n%%EOF\n"
    return Data(pdf.utf8)
}
