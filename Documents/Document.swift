// SPDX-FileCopyrightText: 2026 Euro-Office contributors
// SPDX-License-Identifier: AGPL-3.0-only

import UIKit

/// A document opened in place, for coordinated access, autosave and security-scoped files from
/// other apps. The editor reads the file itself and writes it through `write`.
final class Document: UIDocument {

    /// Writes the document to a URL (the editor's `save(to:)`).
    var write: ((URL) throws -> Void)?

    // ponytail: changes of the file by others (another device) aren't loaded while it is open
    override func read(from url: URL) throws {}

    override func contents(forType typeName: String) throws -> Any { Data() }

    override func writeContents(_ contents: Any, to url: URL, for saveOperation: UIDocument.SaveOperation,
                                originalContentsURL: URL?) throws {
        try write?(url)
    }
}
