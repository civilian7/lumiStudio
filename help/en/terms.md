# Correct Terms

Makes the Korean of your screens follow the glossary (`terms.ko.json`). A project without a glossary uses lumi's. What is checked: the strings of Pascal sources, the properties a form shows (`Caption`, `Hint`, `Title`, `Items` and so on) and Korean `.lang` files.

## In the editor

A word the glossary says not to write has a wavy underline. Press Alt+Enter on it and choose:

- **Replace with "..."**: this place only. The particle after the word is changed with it.
- **Replace All in This File**: the same word to the same word. Strings used as values, as in a comparison or SQL, are left out.
- **Do Not Check**: in this project, in any project, or on this line.

## In the form designer

A control with a word to replace has a small orange mark at its top right corner, and so has the property in the Object Inspector. Right-click and choose a replacement, or what not to check, in **Correct Terms**. The mark is never shown in a running form.

View > Term Marks turns the marks off.

## Many at once

Tools > Correct Terms has **This File**, **Project** and **Project Group**. The list appears in Refactorings, grouped by the word and its replacement; a group's box turns all of it on or off. Nothing changes until you click **Apply**.

Only the certain ones are checked at first. The others show the reason, for you to decide.

| Reason | Meaning |
|---|---|
| Check the meaning | The word may be used in another sense: there is no English text, or the English does not have the term |
| More than one candidate | There are several replacements. Check one of them |
| String in the source | The string is not a `resourcestring`, and may be used as a value elsewhere |
| Used as a value | The string is compared, used in `case`, SQL, `Pos` or a file name, or stored in the data |
| Both terms are in the text | The replacement is already in the same text. The two may mean different things |
| Check the particle | The right particle after the word is not known |
| Found again after the change | The changed text would be found by the check again |

Right-click an item to stop checking its word. One undo restores an open file or form; closed files are saved at once. A line that has changed since the list was made is skipped, and Output says so.

## Command line

```
lumi terms check [folder|file] [--changed]
lumi terms fix [folder|file] [--changed] [--dry-run]
lumi terms ignore [word] [--in=phrase] [--remove]
```

`lumi terms fix` changes only the certain ones and lists the others with the reason. `--dry-run` changes no file.
