/// <summary>What a form file is opened on in the designer and in the form check has all a form publishes, and gives it back.</summary>
unit FormSurfaceTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  System.TypInfo,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.WinForms,
  Vcl.Forms,
  Vcl.Buttons,
  Vcl.FormFile,
  Vcl.FormFile.Surface,
  Vcl.FormFile.Design;
{$ENDREGION}

type
  TFormSurfaceTests = class(TTestCase)
  private
    { AText opened in the designer, AChange done to it, saved }
    function Edited(const AText: string; const AChange: TProc<TFormSurface> = nil): string;
  published
    procedure HasAllAFormPublishes;
    procedure ScrollBars_OpenChangeSave;
    procedure ScrollBars_Unset_AreNotWritten;
    procedure ScrollBars_FromTheBaseForm;
    procedure AutoScroll_MovesNothing;
    procedure Rest_ComesBack;
    procedure EnterMovesFocus_IsWrittenAsKeyEntry;
  end;

implementation

function FormText(const ALines: array of string): string;
begin
  Result := 'format 1' + #10#10 + 'form Host: THostForm {' + #10;
  for var Line in ALines do
    Result := Result + '  ' + Line + #10;
  Result := Result + '}' + #10;
end;

function TFormSurfaceTests.Edited(const AText: string; const AChange: TProc<TFormSurface>): string;
begin
  var Surface := TFormSurface.Create(nil);
  try
    var Designed := TDesignedForm.Create(Surface, AText, 'host.form', []);
    try
      for var Diag in Designed.Diagnostics do
        Fail(Diag.ToText);
      if Assigned(AChange) then
        AChange(Surface);
      Result := Designed.Save;
    finally
      Designed.Free;
    end;
  finally
    Surface.Free;
  end;
end;

{ an event's parameters as its type declares them ('' for any other type): what a handler has to have }
function ParamsOf(AType: PTypeInfo): string;
begin
  Result := '';
  if AType^.Kind <> tkMethod then
    Exit;
  var Data := GetTypeData(AType);
  var At := PByte(@Data^.ParamList[0]);
  for var I := 1 to Data^.ParamCount do
  begin
    Result := Result + (if pfVar in TParamFlags(Pointer(At)^) then ' var ' else ' ');
    Inc(At, SizeOf(TParamFlags));
    { its name and its type's }
    for var J := 1 to 2 do
    begin
      Result := Result + string(PShortString(At)^) + ':';
      Inc(At, Length(PShortString(At)^) + 1);
    end;
  end;
end;

{ a property the application's form has and the designer's has not is LUMI1002 there though the application builds; an
  event with other parameters gets a handler that does not build }
procedure TFormSurfaceTests.HasAllAFormPublishes;
begin
  var List: PPropList := nil;
  var Count := GetPropList(TypeInfo(TCustomForm), tkAny, nil, False);
  Chk.IsTrue(Count > 50, 'the properties are read');
  GetMem(List, Count * SizeOf(PPropInfo));
  try
    GetPropList(TypeInfo(TCustomForm), tkAny, List, False);
    var Wrong := '';
    for var I := 0 to Count - 1 do
    begin
      var Name := string(List^[I]^.Name);
      { asked by its name: a property published again is in the list twice }
      var Wanted := GetPropInfo(TCustomForm, Name);
      var Given := GetPropInfo(TFormSurface, Name);
      if Given = nil then
        Wrong := Wrong + ' ' + Name + ' (missing)'
      else if IsPlaceProperty(Name) then
        { Single on the platform's form, whole numbers on Vcl.Forms': a file's whole number is read by both }
        Continue
      else if (Given^.PropType <> Wanted^.PropType) and
        ((ParamsOf(Wanted^.PropType) = '') or (ParamsOf(Given^.PropType) <> ParamsOf(Wanted^.PropType))) then
        Wrong := Wrong + ' ' + Name + ' (' + string(Given^.PropType^.Name) + ParamsOf(Given^.PropType) + ', not ' +
          string(Wanted^.PropType^.Name) + ParamsOf(Wanted^.PropType) + ')'
      else if Given^.Default <> Wanted^.Default then
        Wrong := Wrong + ' ' + Name + ' (another default)';
    end;
    Chk.IsTrue(Wrong = '', 'the surface:' + Wrong);
  finally
    FreeMem(List);
  end;
end;

procedure TFormSurfaceTests.ScrollBars_OpenChangeSave;
begin
  var Text := FormText(['AutoScroll = true', 'HorzScrollBar.Visible = false', 'VertScrollBar = {', '  Range = 700', '  Margin = 8', '}']);
  var Saved := Edited(Text);
  Chk.IsTrue(Saved.Contains('AutoScroll = true') and Saved.Contains('Visible = false') and Saved.Contains('Range = 700') and
    Saved.Contains('Margin = 8'), 'as it was: ' + Saved);
  Saved := Edited(Saved,
    procedure(ASurface: TFormSurface)
    begin
      ASurface.VertScrollBar.Range := 900;
      ASurface.HorzScrollBar.Visible := True;
      ASurface.HorzScrollBar.Increment := 20;
    end);
  Chk.IsTrue(Saved.Contains('AutoScroll = true') and Saved.Contains('Range = 900') and Saved.Contains('Margin = 8') and
    Saved.Contains('Increment = 20') and not Saved.Contains('Visible'), 'changed: ' + Saved);
  Chk.AreEqual(Saved, Edited(Saved), 'and again');
end;

procedure TFormSurfaceTests.ScrollBars_Unset_AreNotWritten;
begin
  Chk.IsFalse(Edited(FormText(['Width = 300'])).Contains('Scroll'));
end;

procedure TFormSurfaceTests.ScrollBars_FromTheBaseForm;
begin
  var Surface := TFormSurface.Create(nil);
  try
    var Designed := TDesignedForm.Create(Surface, 'format 1' + #10 + 'form Child: TChildForm extends THostForm {' + #10 + '}',
      'child.form', [FormText(['AutoScroll = true', 'VertScrollBar.Range = 700'])]);
    try
      Chk.AreEqual(0, Length(Designed.Diagnostics));
      Chk.IsTrue(Surface.AutoScroll);
      Chk.IsFalse(Designed.Save.Contains('Scroll'), 'the base form''s are not written again');
      Surface.AutoScroll := False;
      Chk.IsTrue(Designed.Save.Contains('AutoScroll = false'));
    finally
      Designed.Free;
    end;
  finally
    Surface.Free;
  end;
end;

{ the places in the file are those of the form that is not scrolled }
procedure TFormSurfaceTests.AutoScroll_MovesNothing;
begin
  var Text := FormText(['Width = 300', 'Height = 200', 'AutoScroll = true', 'VertScrollBar.Range = 900', 'Far: TButton {',
    '  Bounds = (20, 800, 90, 30)', '}']);
  var Saved := Edited(Text,
    procedure(ASurface: TFormSurface)
    begin
      ASurface.VertScrollBar.Position := 400;
      { its children are laid out again } ASurface.Height := 150;
    end);
  Chk.IsTrue(Saved.Contains('Bounds = (20, 800, 90, 30)'), Saved);
end;

procedure TFormSurfaceTests.Rest_ComesBack;
const
  Lines: array of string = ['WindowMenuName = "WindowItem"', 'MDIOptions = [mdoKeepMaximized]', 'MDIAutoShow = false',
    'AutomationId = "host"', 'TransparentColor = true', 'TransparentColorValue = 255', 'WindowState = wsMaximized',
    'CaptionSettingsSections = [cssThemes]', 'Density = cdCompact', 'KeyEntry = keOn', 'PrintScale = poPrintToFit',
    'AllowsUnreadInput = true', 'GroupName = "orders"', 'StyleSheet = "Button { color: red }"', 'OnValidate = CheckAll',
    'OnClose = HostClose', 'OnMouseDown = HostMouseDown', 'OnMouseMove = HostMouseMove', 'OnMouseUp = HostMouseUp'];
begin
  var Saved := Edited(FormText(Lines));
  for var Line in Lines do
    Chk.AreEqual(1, Length(Saved.Split([Line + #10])) - 1, Line + ' once in ' + Saved);
end;

procedure TFormSurfaceTests.EnterMovesFocus_IsWrittenAsKeyEntry;
begin
  var Saved := Edited(FormText(['EnterMovesFocus = true']));
  Chk.IsTrue(Saved.Contains('KeyEntry = keOn') and not Saved.Contains('EnterMovesFocus'), Saved);
end;

initialization
  RegisterTest(TFormSurfaceTests);

end.
