// SPDX-FileCopyrightText: 2026 Euro-Office contributors
// SPDX-License-Identifier: AGPL-3.0-only

import EditorsUI
import SwiftUI
import UIKit

/// The app's root: Recents and Browse of the Files app. Opens documents in place and saves them
/// back (autosave, and when the editor closes), and creates documents from blank ones or templates.
final class DocumentBrowserViewController: UIDocumentBrowserViewController, UIDocumentBrowserViewControllerDelegate {

    /// The engine holds one document at a time: the shown one is saved and closed before the next opens
    private var current: (document: Document, editor: EditorViewController)?

    init() {
        super.init(forOpening: nil)
        delegate = self
        allowsDocumentCreation = true
        allowsPickingMultipleItems = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func documentBrowser(_ controller: UIDocumentBrowserViewController, didPickDocumentsAt documentURLs: [URL]) {
        if let url = documentURLs.first { open(url) }
    }

    /// The "+": the new document goes to the folder shown
    func documentBrowser(_ controller: UIDocumentBrowserViewController,
                         didRequestDocumentCreationWithHandler importHandler: @escaping (URL?, ImportMode) -> Void) {
        chooseNewDocument { importHandler($0, $0 == nil ? .none : .move) }
    }

    func documentBrowser(_ controller: UIDocumentBrowserViewController, didImportDocumentAt sourceURL: URL,
                         toDestinationURL destinationURL: URL) {
        open(destinationURL, editing: true)
    }

    func documentBrowser(_ controller: UIDocumentBrowserViewController, failedToImportDocumentAt documentURL: URL,
                         error: Error?) {
        showAlert(String(localized: "Can't create “\(documentURL.deletingPathExtension().lastPathComponent)”"))
    }

    /// Cmd-N and the quick actions, which can't use the browser's "+": a new document of `kind`, or of
    /// the user's choice, goes to the app's folder (On My iPhone) and opens.
    func createDocument(_ kind: DocumentKind? = nil) {
        if let kind { return createInAppFolder(try? kind.blank.temporaryCopy()) }
        chooseNewDocument { [weak self] in self?.createInAppFolder($0) }
    }

    /// Asks what to create and gives a copy of it, to move in place, or nil
    func chooseNewDocument(showingTemplates: Bool = false, then create: @escaping (URL?) -> Void) {
        var chosen = false
        let host = UIHostingController(rootView: NewDocumentView(showsTemplates: showingTemplates))
        host.rootView.onChoose = { [weak host] template in
            guard !chosen else { return }
            chosen = true
            // ponytail: a missing blank document or template (a broken build) cancels without a message
            let copy = try? template?.temporaryCopy()
            if let host, host.presentingViewController != nil {
                host.dismiss(animated: true) { create(copy) }
            } else {
                create(copy)
            }
        }
        host.sheetPresentationController?.detents = showingTemplates ? [.large()] : [.medium(), .large()]
        host.sheetPresentationController?.prefersGrabberVisible = true
        var presenter: UIViewController = self
        while let presented = presenter.presentedViewController { presenter = presented }
        presenter.present(host, animated: true)
    }

    func createInAppFolder(_ url: URL?) {
        guard let url else { return }
        let name = url.deletingPathExtension().lastPathComponent
        var destination = URL.documentsDirectory.appendingPathComponent(url.lastPathComponent)
        var number = 2
        while FileManager.default.fileExists(atPath: destination.path) {
            destination = URL.documentsDirectory.appendingPathComponent("\(name) \(number)").appendingPathExtension(url.pathExtension)
            number += 1
        }
        do {
            try FileManager.default.moveItem(at: url, to: destination)
            open(destination, editing: true)
        } catch {
            showAlert(String(localized: "Can't create “\(name)”"))
        }
    }

    /// Opens a document; `editing` opens it in edit mode, for new documents.
    func open(_ url: URL, editing: Bool = false) {
        closeCurrent { [weak self] in
            let document = Document(fileURL: url)
            document.open { success in self?.show(document, opened: success, editing: editing) }
        }
        // A document opened from another app replaces the one shown
        dismiss(animated: false)
    }

    private func show(_ document: Document, opened: Bool, editing: Bool) {
        guard opened else { return showAlert(String(localized: "Can't open “\(document.fileURL.lastPathComponent)”")) }
        let editor = EditorViewController(fileURL: document.fileURL)
        editor.startsEditing = editing
        editor.onChange = { document.updateChangeCount(.done) }
        editor.onClose = { [weak self] in self?.closeCurrent {} }
        document.write = { try editor.save(to: $0) }
        current = (document, editor)
        let navigation = UINavigationController(rootViewController: editor)
        navigation.modalPresentationStyle = .fullScreen
        present(navigation, animated: true)
    }

    private func showAlert(_ title: String) {
        let alert = UIAlertController(title: title, message: nil, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: String(localized: "OK"), style: .default))
        present(alert, animated: true)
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
