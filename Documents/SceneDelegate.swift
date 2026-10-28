// SPDX-FileCopyrightText: 2026 Euro-Office contributors
// SPDX-License-Identifier: AGPL-3.0-only

import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?
    let browser = DocumentBrowserViewController()

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        window = UIWindow(windowScene: scene)
        window?.rootViewController = browser.root
        window?.makeKeyAndVisible()
        openURLs(connectionOptions.urlContexts)
        if let shortcutItem = connectionOptions.shortcutItem { performQuickAction(shortcutItem) }
        #if DEBUG
        // -EOOpenFile <path> opens a file without the browser, for checks; a relative path is in the app's container
        if let path = UserDefaults.standard.string(forKey: "EOOpenFile") {
            browser.open(URL(fileURLWithPath: path, relativeTo: URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)))
        }
        // -EOCreate <docx|xlsx|pptx|template file name> creates that in the app's folder and opens it,
        // -EOShowNew YES the choice of what to create, -EOShowTemplates YES the template gallery (the "+"
        // can't be tapped by scripts)
        if let name = UserDefaults.standard.string(forKey: "EOCreate") {
            if let kind = DocumentKind(rawValue: name) {
                browser.createDocument(kind)
            } else if let template = DocumentKind.allCases.flatMap(\.templates).first(where: { $0.url.lastPathComponent == name }) {
                browser.createInAppFolder(try? template.temporaryCopy())
            }
        }
        if UserDefaults.standard.bool(forKey: "EOShowNew") || UserDefaults.standard.bool(forKey: "EOShowTemplates") {
            let templates = UserDefaults.standard.bool(forKey: "EOShowTemplates")
            DispatchQueue.main.async { [browser] in browser.chooseNewDocument(showingTemplates: templates) { _ in } }
        }
        #endif
    }

    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        completionHandler(performQuickAction(shortcutItem))
    }

    /// New Document, New Spreadsheet and New Presentation on the Home Screen (`eu.eurooffice.documents.new.<ext>`)
    @discardableResult
    private func performQuickAction(_ item: UIApplicationShortcutItem) -> Bool {
        guard let kind = item.type.components(separatedBy: ".").last.flatMap(DocumentKind.init(rawValue:)) else { return false }
        browser.createDocument(kind)
        return true
    }

    func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) {
        openURLs(contexts)
    }

    /// Documents opened from the Files app or shared from another app
    private func openURLs(_ contexts: Set<UIOpenURLContext>) {
        guard let url = contexts.first?.url, url.isFileURL else { return }
        browser.revealDocument(at: url, importIfNeeded: true) { [browser] revealed, _ in
            if let revealed { browser.open(revealed) }
        }
    }
}
