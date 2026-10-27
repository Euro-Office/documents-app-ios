// SPDX-FileCopyrightText: 2026 Euro-Office contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Foundation

/// What can be created. The blank documents (`Blank/<language>/new.*`, from document-templates)
/// and the templates (`Templates/<name>.<ext>` with a `.jpg` thumbnail) are copied into the
/// bundle by a build phase.
enum DocumentKind: String, CaseIterable, Identifiable {
    case document = "docx", spreadsheet = "xlsx", presentation = "pptx"

    var id: Self { self }

    /// The name of a new file, and of the choice
    var name: String {
        switch self {
        case .document: String(localized: "Document")
        case .spreadsheet: String(localized: "Spreadsheet")
        case .presentation: String(localized: "Presentation")
        }
    }

    var pluralName: String {
        switch self {
        case .document: String(localized: "Documents")
        case .spreadsheet: String(localized: "Spreadsheets")
        case .presentation: String(localized: "Presentations")
        }
    }

    var symbol: String {
        switch self {
        case .document: "doc.text"
        case .spreadsheet: "tablecells"
        case .presentation: "play.rectangle"
        }
    }

    /// The blank document in the user's preferred language that we have
    var blank: Template {
        let folder = Bundle.main.resourceURL!.appendingPathComponent("Blank")
        let languages = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        let language = Bundle.preferredLocalizations(from: languages, forPreferences: Locale.preferredLanguages).first ?? "default"
        return Template(url: folder.appendingPathComponent("\(language)/new.\(rawValue)"), name: name)
    }

    var templates: [Template] {
        let folder = Bundle.main.resourceURL!.appendingPathComponent("Templates")
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == rawValue }
            .map { Template(url: $0, name: $0.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "-", with: " ").capitalized) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

/// A file a new document starts from, and the new document's name
struct Template: Hashable, Identifiable {
    let url: URL
    // ponytail: template names come from the file names, not localized
    let name: String

    var id: URL { url }
    var thumbnail: URL { url.appendingPathExtension("jpg") }

    /// A copy named after the template in a new temporary folder, for the browser to move to its place
    func temporaryCopy() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let copy = folder.appendingPathComponent(name).appendingPathExtension(url.pathExtension)
        try FileManager.default.copyItem(at: url, to: copy)
        return copy
    }
}
