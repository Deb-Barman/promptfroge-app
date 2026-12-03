# How Prompt Forge protects your prompts

Your vault is a folder of plain Markdown files. These features exist so a mistake or an uninstall cannot cost you work.

## Trash
Deleting a prompt, template, pattern, shortcut or chain **moves** it to `.promptforge/trash`. A prompt keeps its version
history there. Open it from Library → ⋯ → Trash, or Dashboard → Jump to → Trash. Items older than 30 days are removed
automatically when the vault opens. A backup restore with "replace" also sends the old items to the Trash.

## Safe writes
Every file is written to a temporary file and renamed into place, so a crash or low battery cannot leave half a file.
Changes to the same prompt are applied one after another, so an autosave, a favourite toggle and a bulk edit can no longer
overwrite each other. Leftover temporary files are cleaned up in the background.

## Vault safety sheet (Dashboard → shield icon)
* Shows whether the vault is inside the app's storage (on Android, uninstalling the app erases it) or in a folder you control.
* **Back up and share** – one JSON file you can keep anywhere.
* **Auto-backup outside the app** – keeps the 5 newest copies in `Documents/PromptForge Backups` (needs "All files access").
  It runs when the app goes to the background, at most every 6 hours, and can be switched off.
* **Move vault to another folder** – copies everything to a folder you pick and switches to it. Nothing is overwritten and
  the old folder stays as a copy.

## Speed
A rescan reads only the files that changed since the last scan, files are read in parallel, and version history is cached
until a version folder changes.
