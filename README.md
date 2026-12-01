<div align="center">

# Prompt Forge

**An offline, local-first workspace for writing, scoring, organising and versioning AI prompts.**
Your prompts are plain Markdown files in a folder you choose. No account, no backend, no AI calls, no tracking.

[![License: Apache 2.0](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](LICENSE)
![Flutter](https://img.shields.io/badge/Flutter-3.50-02569B?logo=flutter&logoColor=white)
![Platforms](https://img.shields.io/badge/Android-iOS-3DDC84)
![Offline](https://img.shields.io/badge/100%25-offline-success)
![Network code](https://img.shields.io/badge/network_code-none-informational)

</div>

---

## Why Prompt Forge

Prompts are code you write in prose, and they deserve the same care: structure, reuse, history and review.
Prompt Forge gives you a fast editor that learns from your own writing, a library you can actually search,
and the tools to turn good prompts into reusable building blocks. Everything lives in an
[Obsidian-style](https://obsidian.md) folder of Markdown files, so your work is never locked in.

## Highlights

| | |
|---|---|
| **Smart editor** | Syntax highlighting, find, Zen mode, live token meter per model, quality score, readability, section chips (Role, Task, Constraints…). |
| **Editor brain** | A small statistical model built on your device from your own prompts, patterns and templates. Suggestions get better the more you write. Nothing leaves the phone. |
| **Shortcuts** | Save text you keep retyping as `/Role`, `/Format`, … and drop it in with the `/` command. Import and export as JSON. |
| **Model & token cost** | Switch between Claude, GPT, Gemini, Llama and your own models from the editor. Exact GPT-4-class token counts, context-window bar, cost per call and per month. |
| **History & Versions** | Snapshots with notes, score per version, compare any two versions, restore, keep-latest clean-up, export history as Markdown. |
| **Patterns** | 15 built-in prompt patterns plus your own (Role, Few-Shot, Chain-of-Thought, Structured Output …). |
| **Chains** | Plan multi-step workflows (outline → draft → critique): search, sort, duplicate, token estimates, run step by step with `{{previous_output}}` hand-over. |
| **Templates & Builder** | `{{variable}}` templates filled through a form, and a block-based prompt builder with editable structures. |
| **Library** | Categories, tags, groups, favourites, pinning, archive, saved searches, bulk actions, per-page control. |
| **Graph** | An Obsidian-style graph of your prompts and the `[[links]]` between them. |
| **Analytics & Compare** | Writing stats, score trends and side-by-side prompt comparison. |
| **Search by date** | Find everything created or changed on a day or range: presets, 30-day activity strip, created/changed basis, text filter, copy as Markdown. |
| **Prompt preview** | Tap a Library card to read the full prompt (variables highlighted, score, tokens, read time) before deciding to edit. |
| **Backup & import** | Backup-health reminder, JSON/MD/TXT/CSV/HTML export (or copy), **Smart import** that detects what you pasted, previews it and skips duplicates. |
| **Starter chains** | One-tap chains (article, research plan, feature build, prompt refinement) that create their prompts for you. |

## Add things three ways

Prompts, patterns, chains and shortcuts all share the same add flow: **Fill in manually**, **Paste JSON** or **Upload JSON file**.

<details>
<summary><b>JSON formats</b> (keys are case-insensitive)</summary>

**Prompts**
```json
[{ "Title": "Code review", "Category": "coding", "Tags": "python, review", "Prompt": "You are a senior reviewer. ..." }]
```

**Patterns**
```json
[{ "Name": "Critique then rewrite", "Category": "Reasoning", "Purpose": "...", "When": "...", "Template": "Critique this text, then rewrite it:\n{{text}}", "Example": "..." }]
```

**Shortcuts**: an array, or a plain trigger-to-text map. Existing triggers are skipped, never overwritten.
```json
[{ "Trigger": "/Role", "Text": "You are a senior {{role}} with deep expertise in {{domain}}." }]
```
```json
{ "/Role": "You are a senior {{role}}.", "/Task": "Your task: {{task}}" }
```

**Chains**: steps are prompt titles (or ids). A step that matches no saved prompt is created for you, so a chain never has a hole.
```json
[{
  "Name": "Blog post pipeline",
  "Description": "Outline, draft, then critique",
  "Steps": [
    "Outline a blog post",
    { "Prompt": "Draft the post", "Note": "Use the outline from step 1" },
    { "Prompt": "Critique the draft", "Text": "Review this draft and list 5 improvements: {{draft}}" }
  ]
}]
```
</details>

## Editor commands

| Type | Result |
|---|---|
| `/` | Insert a **shortcut** (matches by name, most used first) |
| `//` | Insert one of your **prompts** |
| `@` | Link to another prompt (`[[wiki link]]`) |
| `{{` | Insert or create a **variable** |

Android **Back** walks back through the screens you visited, closes panels first, and exits only after a second press on the Dashboard.

## Privacy

- Everything stays on your device, in the folder you pick. The app contains **no network code** (CI enforces this).
- No account, no analytics, no ads, no cloud sync. See [docs/PRIVACY_POLICY.md](docs/PRIVACY_POLICY.md).
- The token counter and the brain run locally.

## Get the app

### Android APK from GitHub Actions (no computer needed)

1. Put the project in a GitHub repository (keep the hidden `.github` folder).
2. **Actions → Build APK (test, then build) → Run workflow** (it also runs on every push to `main`).
3. When it finishes, open the run's **Summary**: it prints a permanent download link and QR code.
   The same build is always at `https://github.com/<owner>/<repo>/releases/tag/app-latest`.
4. Open the APK on your phone and allow *Install unknown apps* once.
5. In the app choose **Create a new vault** (or **Open an existing folder**, for example an Obsidian vault).

The workflow analyses the code and runs the tests first. `TESTS_BLOCK_BUILD` at the top of
[`.github/workflows/build-release.yml`](.github/workflows/build-release.yml) decides whether a failing test stops the build.
No secrets are required: the APK is signed with a cached test key, so new builds install over old ones.
To sign with your own key, add `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD`.

### iPhone

The **iOS build** workflow produces an unsigned `.app`. Apple only runs signed apps, so you need TestFlight
(see [docs/RELEASING.md](docs/RELEASING.md)) or a sideloading tool such as AltStore or Sideloadly.

## Vault format

```
MyVault/
  Prompts/<title>.md       frontmatter (JSON values) + prompt body; [[wiki links]] work
  Templates/  Patterns/  Snippets/  Chains/     (Snippets/ holds your Shortcuts)
  Exports/                 files produced by the export tools
  .promptforge/            settings, groups, saved searches, builder structures, version history
```

Files are written atomically (temp file, then rename). The app rescans on resume and on pull-to-refresh, and an open prompt
that changes on disk shows a conflict banner instead of being overwritten. You can edit the files in any editor.

## Develop

```bash
# 1. Install Flutter 3.50.0 (the version CI is pinned to)
tool/bootstrap.sh           # generates android/ and ios/, patches permissions, runs flutter pub get
flutter analyze
flutter test
flutter run
```

Generated files (never edit by hand; CI fails if they drift):
- `lib/core/constants_data.dart` from `reference/PromptForge.html`: `node tool/gen_constants.js reference/PromptForge.html > lib/core/constants_data.dart`
- `test/goldens/engines.json` from the original JavaScript engines: `node tool/golden/gen_goldens.js` (see [tool/golden/README.md](tool/golden/README.md))

### Project layout

| Path | What lives there |
|---|---|
| `lib/core` | constants, utilities, date parsing |
| `lib/domain` | models and pure, unit-tested engines (analyzer, brain, tokenizer, importer, search, diff …) |
| `lib/data/vault` | file-system vault: read, write, scan |
| `lib/state` | Riverpod notifiers and settings |
| `lib/ui` | screens and widgets |
| `lib/app` | router, shell, drawer, back-button handling |
| `docs/`, `tool/`, `fastlane/` | documentation, generators and release tooling |

More: [Editor brain & graph](docs/EDITOR_BRAIN.md) · [Engine API](docs/ENGINE_API.md) · [Releasing](docs/RELEASING.md) · [Store checklist](docs/STORE_CHECKLIST.md)

### CI

`.github/workflows`: `ci.yml` (analyze, test, generated files current, no-network guard), `build-release.yml` (test, then APK and
download page), `android-build.yml`, `ios-build.yml`, `release.yml`. Signing, Play and TestFlight steps only run when their secrets exist.

## Platform notes

- **Android:** a vault outside app storage needs *All files access*; the app asks. See [docs/STORE_CHECKLIST.md](docs/STORE_CHECKLIST.md) for Play Store justification.
- **iOS:** the picked folder may need re-picking after a reinstall; the default vault is in the app's Documents folder, visible in the Files app.

## Contributing

Issues and pull requests are welcome. Please run `flutter analyze` and `flutter test` before opening a PR, keep engines pure and
covered by tests, and do not add network code.

## License

Licensed under the **Apache License, Version 2.0**. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
Bundled fonts and data files keep their own licences: see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

```
Copyright 2026 Deb Barman

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
```
