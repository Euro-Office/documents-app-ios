// SPDX-FileCopyrightText: 2026 Euro-Office contributors
// SPDX-License-Identifier: AGPL-3.0-only

import EditorsUI
import SwiftUI
import UIKit

/// Recents and Browse of the Files app: the app's root on iOS 17, the launch view's browser of
/// `editor` from iOS 18. Opens documents in place and saves them back (autosave, and when the
/// editor closes), and creates documents from blank ones or templates.
final class DocumentBrowserViewController: UIDocumentBrowserViewController, UIDocumentBrowserViewControllerDelegate {

    /// The window's root from iOS 18, which shows each document and the launch view between them;
    /// on iOS 17 each document gets its own editor, presented over the browser.
    let editor: EditorViewController?
    /// The engine holds one document at a time: the shown one is saved and closed before the next opens
    private var current: (document: Document, editor: EditorViewController)?

    init() {
        if #available(iOS 18, *) { editor = EditorViewController() } else { editor = nil }
        super.init(forOpening: nil)
        delegate = self
        allowsDocumentCreation = true
        allowsPickingMultipleItems = false
        // New documents from the launch view go to the app's folder, as with Cmd-N: the browser's
        // creation (createDocumentAction) failed to import into Recents
        if #available(iOS 18, *), let editor {
            editor.launchOptions.browserViewController = self
            editor.launchOptions.primaryAction = UIAction(title: String(localized: "New Document")) { [weak self] _ in
                self?.createDocument()
            }
            editor.launchOptions.secondaryAction = UIAction(title: String(localized: "Choose a Template")) { [weak self] _ in
                self?.chooseNewDocument(showingTemplates: true) { self?.createInAppFolder($0) }
            }
        }
    }

    /// The window's root
    var root: UIViewController { editor.map { UINavigationController(rootViewController: $0) } ?? self }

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
        presentOnTop(host)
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
        (editor?.navigationController ?? self).dismiss(animated: false)
    }

    private func show(_ document: Document, opened: Bool, editing: Bool) {
        guard opened else { return showAlert(String(localized: "Can't open “\(document.fileURL.lastPathComponent)”")) }
        let editor = self.editor ?? EditorViewController(document: document)
        editor.startsEditing = editing
        editor.onChange = { document.updateChangeCount(.done) }
        editor.onClose = { [weak self] in self?.closeCurrent {} }
        document.write = { [weak editor] in try editor?.save(to: $0) }
        current = (document, editor)
        if self.editor != nil {
            editor.document = document
        } else {
            let navigation = UINavigationController(rootViewController: editor)
            navigation.modalPresentationStyle = .fullScreen
            present(navigation, animated: true)
        }
    }

    private func showAlert(_ title: String) {
        let alert = UIAlertController(title: title, message: nil, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: String(localized: "OK"), style: .default))
        presentOnTop(alert)
    }

    /// Over what is shown, after a transition (the launch view's browser expands for New Document)
    private func presentOnTop(_ controller: UIViewController) {
        var top: UIViewController = editor?.navigationController ?? self
        while let presented = top.presentedViewController, !presented.isBeingDismissed { top = presented }
        if let transition = top.transitionCoordinator {
            transition.animate(alongsideTransition: nil) { [weak self] _ in self?.presentOnTop(controller) }
        } else {
            top.present(controller, animated: true)
        }
    }

    /// Saves the shown document if it changed, then closes it in the engine.
    private func closeCurrent(then next: @escaping () -> Void) {
        guard let current else { return next() }
        self.current = nil
        current.document.close { _ in
            current.document.write = nil
            current.editor.close()
            if self.editor != nil { current.editor.document = nil }
            next()
        }
    }
}
