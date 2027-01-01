# Experts

Every folder here is one expert of the IDE: a design-time package that adds commands, menu items and windows, and that the
user can turn off in Component > Install Packages. `build-studio.ps1` builds each folder it finds and puts it into
`bin\experts\<name>\`; the IDE loads what is there when it starts. Nothing is to be registered elsewhere: add a folder, build.

    source\Experts\<Name>\
      <Name>.lumiproj      "main": "<Name>.fpk", "paths": ["."]
      <Name>.fpk           package <Name>; {$DESIGNONLY}, requires designide
      <Name>Expert.pas     the Register procedure
      lang\<code>.lang     the texts in other languages (en, es, ja, ...), copied beside the package

The unit registers an expert from its `Register` procedure:

    type
      THelloExpert = class(TIdeExpert)
      public
        constructor Create; override;
        function CanClose: Boolean; override;
      end;

    constructor THelloExpert.Create;
    begin
      inherited;
      AddCommand('tools.hello.show', 'Hello', '안녕', 'info', procedure(ACall: TCommandCall) begin ... end);
      Services.Menus.AddItem('tools', 'tools.hello.show');
    end;

    procedure Register;
    begin
      RegisterIdeExpert(THelloExpert.Create);
    end;

- A command's title in a language other than English and Korean is `command.<id>` in that language's file.
- The commands and menu items go when the package is unloaded. Windows, option pages and dock panels are the expert's own
  to free, in its destructor.
- `CanClose` is asked before the IDE closes and before the package is unloaded: ask there about what is not saved.
- Units go into the package's `contains`; `exports` in a package's unit does nothing.

`APIClient` is a complete example.
