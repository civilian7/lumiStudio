{ A form with a default and a cancel button, and keys posted to it: through the application's loop, the form and its
  dialog keys, to the control with the focus. Each test runs on a desktop of its own. }
unit KeyTestCase;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testutils,
  OwnDesktop,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Buttons,
  Vcl.Forms;
{$ENDREGION}

type
  TKeyTestCase = class(TTestCase)
  protected
    Form: TCustomForm;
    { made before the fields: they are asked for Enter and Esc first, as in many forms }
    Ok, Cancel: TButton;
    Oks, Cancels, Changes: Integer;
    { what OK found, when a test asks }
    WhenOk: TProc;
    procedure CountOk(Sender: TObject);
    procedure CountCancel(Sender: TObject);
    procedure CountChange(Sender: TObject);
    procedure Place(AControl: TCustomControl; ARow: Integer; AParent: TWinControl = nil);
    { a key pressed and let go; ARepeats: how often it repeats while it is held }
    procedure Press(AKey: Word; ARepeats: Integer = 0);
    { held down, not let go }
    procedure Hold(AKey: Word; ARepeats: Integer);
    procedure LetGo(AKey: Word);
    { characters, each with its key where it is a digit }
    procedure Say(const AText: string);
    procedure Pump;
    procedure SetUp; override;
    procedure TearDown; override;
    procedure RunBare; override;
  end;

implementation

const
  { lParam: once, and "it was down before" }
  FIRST_DOWN = 1;
  HELD_DOWN = 1 or (1 shl 30);
  KEY_UP = LPARAM(1) or (LPARAM(1) shl 30) or (LPARAM(1) shl 31);

procedure TKeyTestCase.RunBare;
begin
  var Names := '';
  var Methods := TStringList.Create;
  try
    GetMethodList(ClassType, Methods);
    for var I := 0 to Methods.Count - 1 do
      Names := Names + (if Names = '' then '' else ',') + Methods[I];
  finally
    Methods.Free;
  end;
  if not RanOnOwnDesktop(Self, Names) then
    inherited RunBare;
end;

procedure TKeyTestCase.SetUp;
begin
  Application.Unattended := True;
  Form := TForm.CreateNew(nil);
  Form.SetBounds(0, 0, 500, 400);
  Oks := 0;
  Cancels := 0;
  Changes := 0;
  WhenOk := nil;
  Ok := TButton.Create(Form);
  Ok.Default := True;
  Ok.OnClick := CountOk;
  Place(Ok, 9);
  Cancel := TButton.Create(Form);
  Cancel.Cancel := True;
  Cancel.OnClick := CountCancel;
  Place(Cancel, 10);
end;

procedure TKeyTestCase.TearDown;
begin
  FreeAndNil(Form);
end;

procedure TKeyTestCase.CountOk(Sender: TObject);
begin
  Inc(Oks);
  if Assigned(WhenOk) then
    WhenOk();
end;

procedure TKeyTestCase.CountCancel(Sender: TObject);
begin
  Inc(Cancels);
end;

procedure TKeyTestCase.CountChange(Sender: TObject);
begin
  Inc(Changes);
end;

procedure TKeyTestCase.Place(AControl: TCustomControl; ARow: Integer; AParent: TWinControl);
begin
  AControl.Parent := if Assigned(AParent) then AParent else Form;
  AControl.SetBounds(10, 10 + ARow * 32, 200, 28);
end;

procedure TKeyTestCase.Pump;
begin
  Application.ProcessMessages;
end;

procedure TKeyTestCase.Hold(AKey: Word; ARepeats: Integer);
begin
  PostMessage(Form.Handle, WM_KEYDOWN, AKey, FIRST_DOWN);
  Pump;
  for var I := 1 to ARepeats do
  begin
    PostMessage(Form.Handle, WM_KEYDOWN, AKey, HELD_DOWN);
    Pump;
  end;
end;

procedure TKeyTestCase.LetGo(AKey: Word);
begin
  PostMessage(Form.Handle, WM_KEYUP, AKey, KEY_UP);
  Pump;
end;

procedure TKeyTestCase.Press(AKey: Word; ARepeats: Integer);
begin
  Hold(AKey, ARepeats);
  LetGo(AKey);
end;

procedure TKeyTestCase.Say(const AText: string);
begin
  for var Letter in AText do
    if CharInSet(Letter, ['0'..'9']) then
      Press(Ord(Letter))
    else
    begin
      PostMessage(Form.Handle, WM_CHAR, Ord(Letter), FIRST_DOWN);
      Pump;
    end;
end;

end.
