# Third-party notices

Prompt Forge itself is licensed under the Apache License 2.0 (see `LICENSE` and `NOTICE`). The components below are third-party and keep their own licences.

Bundled fonts (all under the SIL Open Font License 1.1; full licence texts are next to the font files in `assets/fonts/`):

| Font | Copyright | Licence file |
|---|---|---|
| Inter | The Inter Project Authors (https://github.com/rsms/inter) | `assets/fonts/Inter-LICENSE.txt` |
| JetBrains Mono | The JetBrains Mono Project Authors (https://github.com/JetBrains/JetBrainsMono) | `assets/fonts/JetBrainsMono-OFL.txt` |
| Fira Code | The Fira Code Project Authors (https://github.com/tonsky/FiraCode) | `assets/fonts/FiraCode-LICENSE.txt` |
| IBM Plex Mono | IBM Corp. (https://github.com/IBM/plex) | `assets/fonts/IBMPlexMono-LICENSE.txt` |

`assets/data/cl100k.gz` is the cl100k_base byte-pair-encoding vocabulary (the token table used by GPT-4-class models, from OpenAI's
open-source `tiktoken`, MIT licence). It is used only to count tokens locally; no text is ever sent anywhere.

Dart/Flutter packages are listed in `pubspec.yaml`; their licences are shown in the app's licence page (Flutter collects them automatically).
