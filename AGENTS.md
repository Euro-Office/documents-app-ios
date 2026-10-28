## What this repo is

documents-app-ios is the Euro-Office iOS app's shell: the Xcode project, the document browser, opening documents, and later accounts and the Nextcloud login. The editors are [editors-ios](https://github.com/Euro-Office/editors-ios), a Swift package the project takes by relative path (`../editors-ios/Engine`). Both are submodules of [MobileEditors](https://github.com/Euro-Office/MobileEditors). See README.md for building.

## What belongs here

Only the shell. The editors' UI and the engine's binding belong to editors-ios; the engine itself to editors-engine.

The contract with the editors is editors-ios' public API (`EditorViewController(document:)`, a `UIDocumentViewController`, with `onChange`, `save(to:)`, `onClose`, `close()`): change both repos together.

The Xcode project is written by hand: its sources are a synchronized folder (`Documents/`), so adding a file needs no change to `project.pbxproj`.

## Commits

- Commit messages must follow the Conventional Commits v1.0.0 specification, e.g. feat(app): open documents from the Files app.
- Every commit containing AI-assisted content must include an `Assisted-by: AGENT_NAME:MODEL_VERSION` trailer.
- Agents must not push, open pull requests or add `Signed-off-by`. See the [AI Contribution Policy](https://github.com/Euro-Office/.github/blob/main/AI_POLICY.md).
