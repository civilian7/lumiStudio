program CaptionIconApp;

{ A frameless window for run.py, which presses its caption bar's icon with window messages: one press shows the
  system menu, a second within the double click time closes the window, and the program ends.
  CaptionIconApp [refuse <log file>]: with "refuse" OnCloseQuery says no, and adds a line to the log each time it
  is asked. }

{$APPTYPE GUI}

uses
  SysUtils, Classes, Vcl.Base.Forms, Vcl.FormFile, Vcl.FormFile.Check, Vcl.Forms;

type
  TIconWindow = class(TFramelessForm)
  public
    procedure AskedToClose(Sender: TObject; var CanClose: Boolean);
  end;

var
  IconWindow: TIconWindow;

procedure TIconWindow.AskedToClose(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := False;
  if ParamCount < 2 then
    Exit;
  var Log := TStringList.Create;
  try
    if FileExists(ParamStr(2)) then
      Log.LoadFromFile(ParamStr(2));
    Log.Add('asked');
    Log.SaveToFile(ParamStr(2));
  finally
    Log.Free;
  end;
end;

begin
  RegisterForms([TIconWindow]);
  RegisterFormText(TIconWindow, 'format 1' + sLineBreak + 'form IconWindow: TIconWindow {' + sLineBreak +
    '  Caption = "caption icon"' + sLineBreak + '  Width = 480' + sLineBreak + '  Height = 240' + sLineBreak + '}',
    'IconWindow.form');
  { lumi build checks the registered forms through this }
  if HandleFormCheck then
    Exit;
  Application.Initialize;
  Application.CreateForm(TIconWindow, IconWindow);
  if (ParamCount > 0) and (ParamStr(1) = 'refuse') then
    IconWindow.OnCloseQuery := IconWindow.AskedToClose;
  Application.Run;
end.
