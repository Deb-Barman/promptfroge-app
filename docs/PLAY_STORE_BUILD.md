# Google Play edition (no "All files access")

Android 11+ makes Google Play review the `MANAGE_EXTERNAL_STORAGE` ("All files access") permission very strictly. Prompt Forge
uses it so you can open any folder as a vault (for example an Obsidian vault). For the Play Store there is a second edition
that does **not** ask for it.

| | Normal edition | Play edition |
|---|---|---|
| Open an existing folder anywhere | yes (needs "All files access") | no |
| Create a vault | in the app's own storage | in the app's own storage |
| Protects against uninstall | backups, Trash, auto-backup, move vault | backups, Trash |
| Permissions | all-files access | none for storage |

## Build it

```bash
# 1. create the platform folders and remove the storage permissions from the manifest
PF_PLAY_STORE=1 tool/bootstrap.sh          # or: python3 tool/patch_platforms.py --play

# 2. build with the matching Dart flag
flutter build appbundle --dart-define=PF_PLAY_STORE=true
```

`PF_PLAY_STORE=1` (or `--play`) makes `tool/patch_platforms.py` leave out `READ_EXTERNAL_STORAGE`, `WRITE_EXTERNAL_STORAGE`,
`MANAGE_EXTERNAL_STORAGE` and `requestLegacyExternalStorage`. `--dart-define=PF_PLAY_STORE=true` makes the app explain this
in words instead of showing a permission screen that can never succeed.

Use the same two switches in a release workflow if you want CI to produce the Play bundle. The normal build is unchanged.
