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
- `lumi package` puts the `.fpl` beside the program, and the platform packages they use, into the distribution. Every package in `requires` goes in, with what it requires in turn. If one is not found, `lumi package` stops with the error `LUMI0040`. It stops the same way when a native DLL uses the Visual C++ runtime (`vcruntime140.dll` and the like) and that is not in the distribution; a DLL that only some Windows have, imported as the program starts, gives the warning `LUMI0044`.

## Loading while the program runs

```pascal
var Module := LoadPackage('ReportsPkg.fpl');
var FormClass := GetClass('TReportForm');
```

The app must be built with `"runtimePackages": true`. In an app with the run-time library inside its executable, `LoadPackage` raises an `EPackageError`. When a file the package needs, or a name in it, is missing, the message says which.

A package's forms are registered by name when it is loaded, so `GetClass` finds them. Those of a linked package are registered when the program starts. Free every form and object of the package before `UnloadPackage`.

## Resources

The form files and the project file's `resources` are in the package's `.fpl`. In a package's code `HInstance` is the package's, as in Delphi, so it reads its own resources with it. The app's are read with `MainInstance`, another package's from the module of one of its classes (`FindClassHInstance(TReportForm)`).

```pascal
var Stream := TResourceStream.Create(HInstance, 'LAYOUT', RT_RCDATA);
```

### Files a form reads

The pictures and texts a form file names with `file("...")` do not go into the `.fpl`. The build copies them to the output folder, and at run time they are looked for in this order:

1. the folder of the package (`.fpl`) that holds the class the form file belongs to
2. the folder of the program

When the base form is in another package, the base form's files are looked for beside the base form's package. A frame's are looked for beside the frame's package. If a file is in neither place, the error `LUMI1013` names every path that was tried. When you put a package in another folder than the program, put its pictures there too. The distribution folder of `lumi package` already holds them that way.

When the program and its packages are built into one folder, only one of two files with the same name is left. If packages have different pictures, give them different folders or names, such as `images/sales/logo.png`.

## Errors

| Case | Diagnostic |
|---|---|
| A unit is in two packages, or in the program and in a package | `LUMI0021` |
| A unit of a package that `requires` does not name is used; a unit that is in no `contains`; the program uses a unit of a package it only loads | `LUMI0087` |
| The list is wrong: no package project in the folder, a name twice, packages that require each other, a required package that is not there; the program does not run on the platform's packages | `LUMI0088` |

## The IDE

Build and Run in the IDE build the packages too. There is no dialog for the list: write it in the project file. For the editor to follow the application's code into a package's units, name the folders of the linked packages in the application's `paths` as well; the compiler still uses the package's units. Do not name the folders of `loadedPackages` there: their forms would be compiled into the program (`LUMI0021`).
