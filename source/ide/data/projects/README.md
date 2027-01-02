# Project templates

File > New > Project lists the IDE's project types (VCL application, console
application, package, test project), then the templates: each folder here with a
`template.json`, and the same in the settings folder's `projects\` (one of the
same id takes the place of this folder's). Project > Make Project Template
writes one there from the open project.

```json
{
  "title": { "ko": "주문 관리", "en": "Order management" },
  "description": { "ko": "...", "en": "..." },
  "icon": "project-app",
  "order": 1,
  "generator": "vclApp",
  "folders": ["docs", "res"],
  "files": { "README.md": "README.md", "src/$(Name)Data.pas": "Data.pas" }
}
```

- `generator`: the sources the IDE writes first (`vclApp`, `consoleApp`, `library`,
  `activeX`, `package`, `testProject`); none: the files only, `main` naming the program's file.
- `files`: target in the project's folder, source in the template's folder. Names
  and text take `$(Name)` `$(LowerName)` `$(Title)` `$(Description)` `$(Company)` `$(Version)`
  `$(Year)` `$(Date)`. In a text each is written as its place needs it: a quote in the title is doubled in a
  string of a `.pas` and escaped in a `.form` or `.json`. In a name, `:` and the like become `_`.
- `texts`: the template's own placeholders, each in the languages of the IDE:
  `"texts": { "exit": { "ko": "끝내기", "en": "Exit" } }` fills `$(exit)` in the files' text, as it is written here.
