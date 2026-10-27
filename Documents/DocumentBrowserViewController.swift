// SPDX-FileCopyrightText: 2026 Euro-Office contributors
// SPDX-License-Identifier: AGPL-3.0-only

import EditorsUI
import UIKit

/// The app's root: Recents and Browse of the Files app. Opens documents in place and saves them
/// back (autosave, and when the editor closes).
final class DocumentBrowserViewController: UIDocumentBrowserViewController, UIDocumentBrowserViewControllerDelegate {

    /// The engine holds one document at a time: the shown one is saved and closed before the next opens
    private var current: (document: Document, editor: EditorViewController)?

    init() {
        super.init(forOpening: nil)
        delegate = self
        allowsDocumentCreation = false
        allowsPickingMultipleItems = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func documentBrowser(_ controller: UIDocumentBrowserViewController, didPickDocumentsAt documentURLs: [URL]) {
        if let url = documentURLs.first { open(url) }
    }

    func open(_ url: URL) {
        closeCurrent { [weak self] in
            let document = Document(fileURL: url)
            document.open { success in self?.show(document, opened: success) }
        }
        // A document opened from another app replaces the one shown
        dismiss(animated: false)
    }

    private func show(_ document: Document, opened: Bool) {
        guard opened else {
            let alert = UIAlertController(title: String(localized: "Can't open “\(document.fileURL.lastPathComponent)”"),
                                          message: nil, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: String(localized: "OK"), style: .default))
            present(alert, animated: true)
            return
        }
        let editor = EditorViewController(fileURL: document.fileURL)
        editor.onChange = { document.updateChangeCount(.done) }
        editor.onClose = { [weak self] in self?.closeCurrent {} }
        document.write = { try editor.save(to: $0) }
        current = (document, editor)
        let navigation = UINavigationController(rootViewController: editor)
        navigation.modalPresentationStyle = .fullScreen
        present(navigation, animated: true)
    }

    /// Saves the shown document if it changed, then closes it in the engine.
    private func closeCurrent(then next: @escaping () -> Void) {
        guard let current else { return next() }
        self.current = nil
        current.document.close { _ in
            current.document.write = nil
            current.editor.close()
            next()
        }
    }
}
