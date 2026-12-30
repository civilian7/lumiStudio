program RenamedApp;

{$APPTYPE GUI}

uses
  Vcl.Forms, RenamedForm;

begin
  Application.Initialize;
  Application.CreateForm(TNewName, RenamedFormInstance);
  Application.Run;
end.
