# Making a DLL and an ActiveX control

Choose `DLL` or `ActiveX Control` in File > New. Both are built for 64 bits, so a 32-bit program (VB6, 32-bit Office) cannot load them.

## A DLL

Write the functions in a unit and name them in the `exports` of the project's source.

```pascal
library Shapes;

uses
  ShapeApi;

exports
  AddNumbers, ScaleShape;

begin
end.
```

A function that other languages call takes and returns text as `PChar`. Other languages cannot use a `string`, a dynamic array or a class.

Build the file you give to others with the Release configuration. A DLL has the platform's units in itself and needs no other file: the project option for run-time packages is not used for a library.

## The declarations for its callers

Project > Library Interface asks for the languages and writes the files into `out\sdk` of the project. Making them again writes over them: keep your own changes in another file.

| Language | File |
|---|---|
| Pascal | `ShapesImport.pas` |
| C, C++ | `Shapes.h`, `Shapes.def` |
| C# | `Shapes.cs` |

From the command line:

```text
lumi header <project> --lang=pascal,c,csharp [--out=folder]
```

Without `--lang` it makes all three. A function another language cannot call is named, with the reason, in the warning `LUMI0045`.

A C program needs an import library, made from the `.def`: `lib /def:Shapes.def /machine:x64` with Visual C++, `dlltool -d Shapes.def -l libShapes.a` with MinGW.

## An ActiveX control

An ActiveX control is a form. A new project opens it in the designer. Mark the methods and properties a container may use with `OleMember`, and the events with `OleEvent`, each with a number.

```pascal
type
  TOrderForm = class(TForm)
  public
    [OleMember(1)] function Add(ACount: Integer; APrice: Double): Double;
    [OleMember(2)] property Customer: string read GetCustomer write SetCustomer;
    [OleEvent(1)] procedure Added(ACount: Integer);
  end;

procedure TOrderForm.Added(ACount: Integer);
begin
  FireOleEvent(Self, 1, [ACount]);
end;

initialization
  RegisterActiveForm(TOrderForm, '{...}', 'Order');
```

- Do not change the numbers and the GUID once the control is out: the programs that use it find it by them.
- Parameters and results are integers, floating-point numbers, `Currency`, `TDateTime`, `Boolean`, `string` and `Variant`. `var` and `out` parameters are not possible.
- The properties marked with `OleMember` that can be read and written are saved with the container's document.
- An exception in a method reaches the container with its message.

### Registration

```text
regsvr32 Orders.ocx                  for all users (needs administrator rights)
regsvr32 /n /i:user Orders.ocx       for the current user
regsvr32 /u /n /i:user Orders.ocx    takes the current user's registration out
```

Registering writes the type library (`.tlb`) beside the `.ocx`, so the folder must be writable.

Properties, methods, events and saving were checked in this platform's `TOleControl`. Other programs, such as Excel, are not checked yet.
