# Changing the lumiStudio Start Page

One JSON file defines the start page.

## Which file is used

- `%LOCALAPPDATA%\Lumi\lumiStudio\welcome.json`, when it exists.
- Otherwise the default, `data\welcome.json` beside the IDE.

The command `welcome.customize` opens your own file in the editor. The first time, it copies the default there. The start page changes as soon as you save.

When another program or a plugin has changed the file, run `welcome.reload` (for example `lumi ide call welcome.reload`).

## Format

```json
{
  "title": "lumiStudio",
  "sections": [
    { "heading": "@SWelcomeNew", "items": [ { "command": "file.new.vclApp" } ] },
    { "heading": "@SWelcomeRecent", "recent": 10 },
    { "heading": "Our team", "items": [
        { "caption": "Developer documents", "url": "https://example.com/docs" },
        { "caption": "Shared library", "folder": "D:\\work\\lib" },
        { "caption": "Work notes", "file": "D:\\work\\notes.md" },
        { "caption": "Build everything", "command": "project.buildAll" }
    ] }
  ]
}
```

- `title`: the name at the top.
- `heading`: the title of a section.
  - `@Name` shows a text of the IDE in the current language (`@SWelcomeNew`, `@SWelcomeOpen`, `@SWelcomeRecent` and so on).
  - Anything else is shown as written.
- `recent`: shows this many recent projects in the section. The section is hidden when there are none.
- `items`: a list of links. Each has one of these.
  - `command`: the id of an IDE command. `lumi ide commands` lists them. Without a `caption` the command's title is shown.
  - `folder`: a folder to open as a project
  - `file`: a file to open in the editor
  - `url`: an address to open in the browser
