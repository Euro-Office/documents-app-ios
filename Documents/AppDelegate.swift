// SPDX-FileCopyrightText: 2026 Euro-Office contributors
// SPDX-License-Identifier: AGPL-3.0-only

import EditorsUI
import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let role = connectingSceneSession.role
        guard role == .windowExternalDisplayNonInteractive else { return UISceneConfiguration(name: "Default", sessionRole: role) }
        // An external display shows the slideshow's slides, the device the presenter view
        let configuration = UISceneConfiguration(name: nil, sessionRole: role)
        configuration.delegateClass = SlideshowSceneDelegate.self
        return configuration
    }

    /// File > New… with Cmd-N
    override func buildMenu(with builder: UIMenuBuilder) {
        super.buildMenu(with: builder)
        guard builder.system == .main else { return }
        let new = UIKeyCommand(title: String(localized: "New…"), image: UIImage(systemName: "plus"),
                               action: #selector(newDocument), input: "n", modifierFlags: .command)
        builder.insertChild(UIMenu(options: .displayInline, children: [new]), atStartOfMenu: .file)
    }

    /// The app delegate ends every responder chain, so Cmd-N works wherever the focus is
    @objc private func newDocument(_ sender: Any?) {
        let scene = UIApplication.shared.connectedScenes.first { $0.activationState == .foregroundActive }
        (scene?.delegate as? SceneDelegate)?.browser.createDocument()
    }
}
