// SPDX-FileCopyrightText: 2026 Euro-Office contributors
// SPDX-License-Identifier: AGPL-3.0-only

import EditorsUI
import UIKit

/// The app's root: Recents and Browse of the Files app. Opens a document as a copy, read-only.
final class DocumentBrowserViewController: UIDocumentBrowserViewController, UIDocumentBrowserViewControllerDelegate {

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

    /// Copies the document with a coordinated read (a file provider may download it first) and shows the copy.
    func open(_ url: URL) {
        let accessing = url.startAccessingSecurityScopedResource()
        let intent = NSFileAccessIntent.readingIntent(with: url)
        NSFileCoordinator().coordinate(with: [intent], queue: OperationQueue()) { [weak self] error in
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            // ponytail: copies stay in tmp until iOS purges it; remove them on close when saving comes (M2)
            let copy = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString).appendingPathComponent(url.lastPathComponent)
            var failure = error
            if failure == nil {
                do {
                    try FileManager.default.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try FileManager.default.copyItem(at: intent.url, to: copy)
                } catch {
                    failure = error
                }
            }
            DispatchQueue.main.async { self?.show(copy, of: url, failure: failure) }
        }
    }

    private func show(_ copy: URL, of url: URL, failure: Error?) {
        let presented: UIViewController
        if let failure {
            let alert = UIAlertController(title: String(localized: "Can't open “\(url.lastPathComponent)”"),
                                          message: failure.localizedDescription, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: String(localized: "OK"), style: .default))
            presented = alert
        } else {
            let navigation = UINavigationController(rootViewController: EditorViewController(fileURL: copy))
            navigation.modalPresentationStyle = .fullScreen
            presented = navigation
        }
        // A document opened from another app replaces the one shown
        dismiss(animated: false)
        present(presented, animated: true)
    }
}
