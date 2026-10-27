// SPDX-FileCopyrightText: 2026 Euro-Office contributors
// SPDX-License-Identifier: AGPL-3.0-only

import SwiftUI

/// What to create, as in Pages: a blank document, spreadsheet or presentation, or a template from
/// the gallery. `onChoose` gets the choice, or nil when cancelled.
struct NewDocumentView: View {

    @State var showsTemplates = false
    var onChoose: (Template?) -> Void = { _ in }

    var body: some View {
        NavigationStack {
            List {
                ForEach(DocumentKind.allCases) { kind in
                    Button { onChoose(kind.blank) } label: { Label(kind.name, systemImage: kind.symbol) }
                }
                Button { showsTemplates = true } label: {
                    Label(String(localized: "Choose Template…"), systemImage: "square.grid.2x2")
                }
            }
            .navigationTitle(String(localized: "New"))
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $showsTemplates) { TemplateGallery(onChoose: onChoose) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel")) { onChoose(nil) }
                }
            }
        }
        // Swiped down
        .onDisappear { onChoose(nil) }
    }
}

/// The templates of each kind in a grid, "Blank" first
struct TemplateGallery: View {

    let onChoose: (Template?) -> Void
    @State private var kind = DocumentKind.document

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140, maximum: 220), spacing: 16)], spacing: 24) {
                TemplateCell(template: kind.blank, title: String(localized: "Blank"), kind: kind, onChoose: onChoose)
                ForEach(kind.templates) { template in
                    TemplateCell(template: template, title: template.name, kind: kind, onChoose: onChoose)
                }
            }
            .padding()
        }
        .safeAreaInset(edge: .top) {
            Picker(String(localized: "Kind"), selection: $kind) {
                ForEach(DocumentKind.allCases) { Text($0.pluralName).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding([.horizontal, .bottom])
            .background(.bar)
        }
        .navigationTitle(String(localized: "Choose a Template"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// A template's first page on paper, and its name
private struct TemplateCell: View {

    let template: Template
    let title: String
    let kind: DocumentKind
    let onChoose: (Template?) -> Void

    var body: some View {
        Button { onChoose(template) } label: {
            VStack(spacing: 8) {
                Color.clear
                    .aspectRatio(kind == .presentation ? 16 / 9 : 0.72, contentMode: .fit)
                    .background(.white)
                    .overlay {
                        AsyncImage(url: template.thumbnail) { image in
                            image.resizable().scaledToFit()
                        } placeholder: {
                            Color.clear
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(.separator) }
                    .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
                Text(title)
                    .font(.footnote)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
        }
        .buttonStyle(.plain)
    }
}
