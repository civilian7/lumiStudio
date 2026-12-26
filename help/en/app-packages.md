# An application in packages

One application can be built as several packages (`.fpl`). Keep the common code in one package and each part of the business in its own: after a change, only that package and what is built on it are made again. A part that is seldom used can be loaded when it is needed.

## Folders and project files

Each package has a folder and a project file (`.lumiproj`) of its own.

```text
app\Shop.lumiproj          Shop.fpr
packages\core\CorePkg.lumiproj      CorePkg.fpk
packages\sales\SalesPkg.lumiproj    SalesPkg.fpk
packages\reports\ReportsPkg.lumiproj  ReportsPkg.fpk
```

The application's project file names the folders of its packages.

```json
{
  "main": "Shop.fpr",
  "runtimePackages": true,
  "packages": ["../packages/core", "../packages/sales"],
  "loadedPackages": ["../packages/reports"]
}
```

| Key | Meaning |
|---|---|
| `packages` | Linked to the application, which can use their units. |
| `loadedPackages` | Only built with it. The application loads them while it runs (`LoadPackage`). |

The paths are relative to the project file, as those of `paths` are; `$(LUMI)` is the platform's folder. The platform's packages (`rtl`, `vcl`, ...) are not named. The application must run on the platform's packages (`"runtimePackages": true`); when that differs by configuration, it must be on in the one being built.

A package's project file has the same keys, so that the package can be built alone.

```json
{ "main": "SalesPkg.fpk", "packages": ["../core"] }
```

The application need not name again what its packages name. What a linked package requires is linked too.

## The package source

```pascal
package SalesPkg;

requires
  rtl,
  vcl,
  vclctrls,
  CorePkg;

contains
  SalesForm;

end.
```

- Name a package in `requires` when you use one of its units.
- Name every unit of the package in `contains`.
- Keep a unit in one package only. In two places it has two sets of classes and global variables.
- A package cannot have the name of one of the platform's.

## Building

`lumi build`, `run`, `test`, `tests` and `package` build the packages before the application, in the order `requires` gives, and skip the ones that have not changed. A change in a package builds that package again, the packages that require it, and the application.

- The `.fpl` go to the application's output folder, beside the program. The units and the `.fcp` go below it, to `dcu\packages\<package>\` (with debug information `dcu-debug\packages\<package>\`). Nothing is written to a package's source folder or to the platform.
- The platform's own `.fpl` are used from `bin`, not copied.
- Compiler options, `paths`, `resources` and build events are those of the package's own project file. Only its output folder (`outputDir`) is the application's.
- A package is built in the application's configuration when it has one of that name, else in its own default.
- The `.fpl` of a package taken off the list is deleted by the next build.
- `lumi package` puts the `.fpl` beside the program, and the platform packages they use, into the distribution.

## Loading while the program runs

```pascal
var Module := LoadPackage('ReportsPkg.fpl');
var FormClass := GetClass('TReportForm');
```

A package's forms are registered by name when it is loaded, so `GetClass` finds them. Those of a linked package are registered when the program starts. Free every form and object of the package before `UnloadPackage`.

## Resources

The form files and the project file's `resources` are in the package's `.fpl`. `HInstance` is the program's even in a package's code: read a package's resource from the module of one of its classes.

```pascal
var Stream := TResourceStream.Create(FindClassHInstance(TReportForm), 'LAYOUT', RT_RCDATA);
```

## Errors

| Case | Diagnostic |
|---|---|
| A unit is in two packages, or in the program and in a package | `LUMI0021` |
| A unit of a package that `requires` does not name is used; a unit that is in no `contains`; the program uses a unit of a package it only loads | `LUMI0087` |
| The list is wrong: no package project in the folder, a name twice, packages that require each other, a required package that is not there; the program does not run on the platform's packages | `LUMI0088` |

## The IDE

Build and Run in the IDE build the packages too. There is no dialog for the list: write it in the project file. For the editor to follow the application's code into a package's units, name the folders of the linked packages in the application's `paths` as well; the compiler still uses the package's units. Do not name the folders of `loadedPackages` there: their forms would be compiled into the program (`LUMI0021`).
