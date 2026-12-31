# Review Changes

After the AI Assistant or another program changed the project's files, compare them with a baseline and revert only what you want. Open it with **View > Tool Windows > Review Changes**.

## The baseline

It is taken when you start the `AI Assistant` and when you press **New Baseline**. Opening the tab without a baseline takes one, so open it once before you give work to an agent started elsewhere.

- In a git repository the whole repository is compared. Files in `.gitignore` are left out, and your index and working tree are not touched.
- Without git only the files open at that time are compared. New files are not listed.
- The baseline is gone when you close the IDE or open another folder.

## Compare and revert

Pick a file on the left to see the baseline (left) beside the file as it is now (right). Your own edits, saved or not, are listed too.

- **One change**: click the arrow between the two sides, or pick **Revert** from the right-click menu.
- **The whole file**: press **Revert File**. A file added since the baseline goes to the Recycle Bin.

A revert goes into the file's editor, so Ctrl+Z there undoes it (then save). It is saved at once when the editor had no unsaved changes, else not. A file whose editor has unsaved changes while the file also changed outside is not reverted.

A `.form` file is reverted in its text view; Alt+F12 goes back to the designer. Ctrl+Z does not undo bringing back a deleted file.
