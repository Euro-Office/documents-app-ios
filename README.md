# documents-app-ios

The Euro-Office iOS app (in progress): the app shell around the native editors of [editors-ios](https://github.com/Euro-Office/editors-ios), the counterpart of [documents-app-android](https://github.com/Euro-Office/documents-app-android). Both are submodules of [MobileEditors](https://github.com/Euro-Office/MobileEditors).

The document browser (Recents and Browse of the Files app) opens docx, xlsx, pptx, pdf, odt, ods, odp, doc, xls, ppt, rtf, txt and csv in place (`Document`, a `UIDocument`). Text in documents and presentations can be edited in the formats the engine writes; changes are saved by autosave and when the editor closes. Spreadsheets, PDFs and the old formats are read-only.

## Building

The project takes editors-ios' `Engine` package by relative path, `../editors-ios/Engine`, as in MobileEditors' checkout. Its frameworks must be built first (`Engine/build.sh` in editors-ios, with the iOS slices).

A build phase copies the engine's runtime into the app's `Runtime/` folder:

- `EO_RUNTIME_DIR`: `DoctRenderer.config`, `sdkjs` and `empty`
- `EO_FONTS_DIR`: the fonts (core-fonts; the app makes their index on the first launch)

```sh
xcodebuild -project Documents.xcodeproj -scheme Documents -destination 'platform=iOS Simulator,name=iPhone 15 Pro' \
    EO_RUNTIME_DIR=<runtime> EO_FONTS_DIR=<fonts> build
```

Debug builds open a file directly with the launch argument `-EOOpenFile <path>` (the simulator reads the Mac's files):

```sh
xcrun simctl launch booted eu.eurooffice.documents -EOOpenFile "$PWD/../document-templates/sample/sample.docx"
```

`-EOTypeText <text>` then types at the start of the document as the keyboard does, and `-EOSelectTyped YES` selects it and shows the edit menu. The document is saved in place: use a copy.
