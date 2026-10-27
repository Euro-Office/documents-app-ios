// SPDX-FileCopyrightText: 2026 Euro-Office contributors
// SPDX-License-Identifier: AGPL-3.0-only

import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?
    private let browser = DocumentBrowserViewController()

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        window = UIWindow(windowScene: scene)
        window?.rootViewController = browser
        window?.makeKeyAndVisible()
        openURLs(connectionOptions.urlContexts)
        #if DEBUG
        // -EOOpenFile <path> opens a file without the browser, for checks; a relative path is in the app's container
        if let path = UserDefaults.standard.string(forKey: "EOOpenFile") {
            browser.open(URL(fileURLWithPath: path, relativeTo: URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)))
        }
        #endif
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
