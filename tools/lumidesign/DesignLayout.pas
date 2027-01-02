unit DesignLayout;

(* lumidesign formlayout (lumi form layout): what is wrong on a form's screen, without the program and without anybody
  looking at it.

  The form is shown as DesignShot shows one - a hidden window, 96 DPI, the light scheme - and every page of a page
  control in turn. Reported, for the components of the form file:

    LUMI1101  a text does not fit: a button's, a check box's, a label's (measured as it is drawn)
    LUMI1102  a component goes beyond its parent
    LUMI1103  two components of one parent cover each other
    LUMI1104  two components of one parent are a few units off one line (left or right edges)
    LUMI1105  a component is shown larger than the file says (a button grows with its caption)
    LUMI1106  a label's Alignment = taCenter does nothing: AutoSize makes the label as wide as its text, from the left

  The program's style sheets are found in its sources ($embedstr with RegisterAppStyle or RegisterFormStyle), applied,
  and checked as the build checks them (LUMI2001..2008; an unknown control type is a warning here, the program's own
  classes are not in this process). .css files given to the command are application sheets too.

  1101 and 1102 are errors (1102 a warning when only the left or top edge is out), the others warnings. A form in code (TLayoutForm) has no file and is not looked at. *)

interface

{$REGION 'uses'}
uses
  System.Json;
{$ENDREGION}

(* {"file", "width", "height", "usedWidth", "usedHeight", "errors", "findings": [{"code", "severity", "component",
  "line", "page", "message", "needed", "available"}]}; the caller frees it. The design packages are installed *)
function CheckFormLayout(const AFileName, AText: string; const ABaseTexts, ABaseFiles, ASheets: array of string): TJsonObject;
type
  { lumi form shot: the pictures the check takes on its way }
  TShotOptions = record
    { '' no pictures }
    Folder: string;
    { 0: the form's own }
    Width, Height: Integer;
  end;

var
  ShotOptions: TShotOptions;

{ the same report for style sheets alone (no form) }
function CheckStyleSheets(const ASheets: array of string): TJsonObject;
{ a finding as a compiler writes one: file(line): severity code: message }
function LayoutFindingText(const AFileName: string; AFinding: TJsonObject): string;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Types, System.TypInfo, System.Math, System.IOUtils, System.FormText,
  System.Generics.Collections,
  Winapi.Windows, Win32.Foundation, Win32.Graphics.Dwm,
  Vcl.Base.Controls, Vcl.Base.Forms, Vcl.WinControls, Vcl.WinForms, Vcl.Forms, Vcl.FormFile, Vcl.FormFile.Design,
  Vcl.Base.StdCtrls, Vcl.Labels, Vcl.Styles, Vcl.FormFile.Check, Vcl.PageControl, Vcl.ScrollBox, Vcl.Shape, Vcl.Bevel, Vcl.PaintBox, Vcl.Direct2D,
  DesignShot;
{$ENDREGION}

const
  TextCode = 'LUMI1101';
  OutsideCode = 'LUMI1102';
  OverlapCode = 'LUMI1103';
  AlignCode = 'LUMI1104';
  SizeCode = 'LUMI1105';
  AlignmentCode = 'LUMI1106';
  { edges this close and not equal were meant to be equal }
  NearEdge = 4;

type
  TSurfaceAccess = class(Vcl.Base.Forms.TForm);
  TLabelAccess = class(TCustomLabel);

var
  Root: Vcl.Base.Forms.TForm;
  Findings: TJsonArray;
  Lines: TDictionary<string, Integer>;
  { the file's own text, for the Bounds it says }
  Source: TStringList;
  Seen: TStringList;
  CurrentPage: string;
  { the form's name, and the pictures taken of it: the report's "pictures" }
  ShotName: string;
  Pictures: TJsonArray;
  { a sheet's finding once, however many forms use the sheet }
  SheetSeen: TStringList;

{ ---- the program's style sheets ---- }

{ the folders a form's program has its sources in: the form's and those above it, up to the project file's }
function SourceFolders(const AFormFile: string): TArray<string>;
begin
  Result := nil;
  var Folder := ExtractFileDir(ExpandFileName(AFormFile));
  for var Level := 1 to 4 do
  begin
    Result := Result + [Folder];
    if Length(TDirectory.GetFiles(Folder, '*.lumiproj')) > 0 then
      Break;
    var Above := ExtractFileDir(Folder);
    if (Above = '') or (Above = Folder) then
      Break;
    Folder := Above;
  end;
end;

{ the identifier or quoted text at AText[AFrom], blanks before it passed over; AFrom goes behind it }
function WordAt(const AText: string; var AFrom: Integer): string;
begin
  while (AFrom <= Length(AText)) and (AText[AFrom] <= ' ') do
    Inc(AFrom);
  var Start := AFrom;
  if (AFrom <= Length(AText)) and (AText[AFrom] = '''') then
  begin
    Inc(AFrom);
    while (AFrom <= Length(AText)) and (AText[AFrom] <> '''') do
      Inc(AFrom);
    Inc(AFrom);
    Exit(Copy(AText, Start + 1, AFrom - Start - 2));
  end;
  while (AFrom <= Length(AText)) and CharInSet(AText[AFrom], ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) do
    Inc(AFrom);
  Result := Copy(AText, Start, AFrom - Start);
end;

procedure FindSheets(const AFormFile, AFormClassName: string; AApp, AForm: TStringList);
begin
  var Files := autofree TStringList.Create;
  var Sources := autofree TStringList.Create;
  for var Folder in SourceFolders(AFormFile) do
    for var Name in TDirectory.GetFiles(Folder) do
      if SameText(ExtractFileExt(Name), '.pas') or SameText(ExtractFileExt(Name), '.fpr') or
        SameText(ExtractFileExt(Name), '.dpr') then
      begin
        var Text := TFile.ReadAllText(Name, TEncoding.UTF8);
        Sources.Add(Text);
        var At: Integer := Pos('{$embedstr ', Text);
        while At > 0 do
        begin
          Inc(At, 11);
          var Constant := WordAt(Text, At);
          var Path := WordAt(Text, At);
          if SameText(ExtractFileExt(Path), '.css') then
            Files.Values[Constant] := ExpandFileName(TPath.Combine(Folder, Path));
          At := Pos('{$embedstr ', Text, At);
        end;
      end;
  for var Text in Sources do
    for var Call in ['RegisterAppStyle(', 'RegisterFormStyle('] do
    begin
      var At: Integer := Pos(Call, Text);
      while At > 0 do
      begin
        Inc(At, Length(Call));
        var Target := AApp;
        if Call = 'RegisterFormStyle(' then
        begin
          Target := if SameText(WordAt(Text, At), AFormClassName) then AForm else nil;
          if (At <= Length(Text)) and (Text[At] = ',') then
            Inc(At);
        end;
        var Path := Files.Values[WordAt(Text, At)];
        if Assigned(Target) and (Path <> '') and FileExists(Path) and (Target.IndexOf(Path) < 0) then
          Target.Add(Path);
        At := Pos(Call, Text, At);
      end;
    end;
end;

{ a sheet's bytes as $embedstr gives them: one character a byte }
function Embedded(const AFileName: string): string;
begin
  var Bytes := TFile.ReadAllBytes(AFileName);
  SetLength(Result, Length(Bytes));
  for var I := 0 to High(Bytes) do
    Result[I + 1] := Char(Bytes[I]);
end;

function ComponentNames(AFormClass: TClass): TStringArray;
begin
  Result := nil;
  if Assigned(Lines) then
    for var Name in Lines.Keys do
      Result := Result + [Name];
end;

{ the sheets in the place of those of the form before, and what is wrong in them }
procedure UseSheets(AApp, AForm: TStringList; AFormClass: TClass; const AFormClassName: string);
begin
  SetAppStyleText('', 'app.css');
  for var Path in AApp do
    RegisterAppStyle(Embedded(Path), Path);
  if Assigned(AForm) then
    for var Path in AForm do
      RegisterFormStyle(AFormClass, Embedded(Path), Path);
  for var Diagnostic in CheckStyles(StyleTypeKnown, ComponentNames) do
  begin
    { the program's form as a type selector }
    if (Diagnostic.Code = 'LUMI2004') and (AFormClassName <> '') and
      (Pos('no control type ' + Copy(AFormClassName, 2, MaxInt) + ' ', Diagnostic.Message) = 1) then
      Continue;
    var Key := Format('%s|%d|%d|%s', [Diagnostic.FileName, Diagnostic.Line, Diagnostic.Col, Diagnostic.Code]);
    if SheetSeen.IndexOf(Key) >= 0 then
      Continue;
    SheetSeen.Add(Key);
    var Finding := Findings.AddObject;
    Finding.S['code'] := Diagnostic.Code;
    Finding.S['severity'] := if Diagnostic.Code = 'LUMI2004' then 'warning' else 'error';
    Finding.S['file'] := Diagnostic.FileName;
    Finding.I['line'] := Diagnostic.Line;
    Finding.I['column'] := Diagnostic.Col;
    { the surface stands in for the program's form class }
    Finding.S['message'] := if (Diagnostic.Code = 'LUMI2005') and (AFormClassName <> '') then
      Copy(Diagnostic.Message, 1, Pos(' in ', Diagnostic.Message) + 3) + AFormClassName
      else Diagnostic.Message;
  end;
end;

procedure CountErrors(AReport: TJsonObject);
begin
  var Errors := 0;
  for var I := 0 to AReport.A['findings'].Count - 1 do
    if AReport.A['findings'].O[I].S['severity'] = 'error' then
      Inc(Errors);
  AReport.I['errors'] := Errors;
end;

function CheckStyleSheets(const ASheets: array of string): TJsonObject;
begin
  Result := TJsonObject.Create;
  Result.S['file'] := ASheets[0];
  Findings := Result.A['findings'];
  Lines := nil;
  var App := autofree TStringList.Create;
  for var Path in ASheets do
    App.Add(ExpandFileName(Path));
  UseSheets(App, nil, nil, '');
  CountErrors(Result);
end;

function LineOf(const AName: string): Integer;
begin
  if not Lines.TryGetValue(LowerCase(AName), Result) then
    Result := 1;
end;

procedure Report(const ACode, AComponent, AMessage: string; ANeeded: Integer = 0; AAvailable: Integer = 0;
  AOnPurpose: Boolean = False);
begin
  { one and the same on every page, or on every paint }
  var Key := ACode + '|' + AComponent;
  { one component can cover several }
  if ACode = OverlapCode then
    Key := Key + '|' + AMessage;
  if Seen.IndexOf(Key) >= 0 then
    Exit;
  Seen.Add(Key);
  var Finding := Findings.AddObject;
  Finding.S['code'] := ACode;
  Finding.S['severity'] := if (ACode = TextCode) or (ACode = OutsideCode) and not AOnPurpose then 'error' else 'warning';
  Finding.S['component'] := AComponent;
  Finding.I['line'] := LineOf(AComponent);
  if CurrentPage <> '' then
    Finding.S['page'] := CurrentPage;
  Finding.S['message'] := AMessage;
  if ANeeded > 0 then
  begin
    Finding.I['needed'] := ANeeded;
    Finding.I['available'] := AAvailable;
  end;
end;

{ one of the form file's }
function IsDesigned(AControl: TControl): Boolean;
begin
  Result := (AControl.Name <> '') and Lines.ContainsKey(LowerCase(AControl.Name));
end;

{ the deepest control of the file at this point of the form's client area }
function ControlAt(AParent: TControl; X, Y: Integer): TControl;
begin
  Result := nil;
  for var I := AParent.ControlCount - 1 downto 0 do
  begin
    var Child := AParent.Controls[I];
    var Bounds := Child.BoundsRect;
    if Child.Visible and Bounds.Contains(Point(X, Y)) then
    begin
      Result := ControlAt(Child, X - Bounds.Left, Y - Bounds.Top);
      if (Result = nil) and IsDesigned(Child) then
        Result := Child;
      Exit;
    end;
  end;
end;

procedure TextDoesNotFit(const AText: string; const ARect: TRect; ANeeded, AAvailable: Integer; AVertical: Boolean);
begin
  var Control := ControlAt(Root, ARect.CenterPoint.X, ARect.CenterPoint.Y);
  { a list's or a grid's cells are cut by design: only a control with one text of its own }
  if (Control = nil) or (GetPropInfo(Control.ClassType, 'Caption') = nil) then
    Exit;
  Report(TextCode, Control.Name, Format('"%s" does not fit: it needs a %s of %d, there is %d',
    [AText, if AVertical then 'height' else 'width', ANeeded, AAvailable]), ANeeded, AAvailable);
end;

{ a label draws with GDI: measured the way it draws }
procedure LookAtLabel(ALabel: TCustomLabel);
begin
  var Caption := TLabelAccess(ALabel).Caption;
  if (Caption = '') or TLabelAccess(ALabel).AutoSize then
    Exit;
  var Wraps := TLabelAccess(ALabel).WordWrap;
  var Box := ALabel.ClientRect;
  TLabelAccess(ALabel).DoDrawText(Box, DT_CALCRECT or DT_EXPANDTABS or (if Wraps then DT_WORDBREAK else 0));
  if Wraps and (Box.Height > ALabel.ClientHeight) then
    Report(TextCode, ALabel.Name, Format('"%s" does not fit: it needs a height of %d, there is %d',
      [Caption, Box.Height, ALabel.ClientHeight]), Box.Height, ALabel.ClientHeight)
  else if not Wraps and (Box.Width > ALabel.ClientWidth) then
    Report(TextCode, ALabel.Name, Format('"%s" does not fit: it needs a width of %d, there is %d',
      [Caption, Box.Width, ALabel.ClientWidth]), Box.Width, ALabel.ClientWidth);
end;

function Scrolls(AControl: TControl): Boolean;
begin
  var Info := GetPropInfo(AControl.ClassType, 'AutoScroll');
  Result := (AControl is TScrollBox) or (Assigned(Info) and (GetOrdProp(AControl, Info) <> 0));
end;

{ the width and height the form file gives a component: its Bounds, before its first child }
function WrittenSize(const AName: string; out AWidth, AHeight: Integer): Boolean;
begin
  Result := False;
  var First := LineOf(AName);
  { a base form's component has no line of this file }
  if (First > Source.Count) or (Pos(AName + ':', Trim(Source[First - 1])) <> 1) then
    Exit;
  for var I := First to Source.Count - 1 do
  begin
    var Line := Trim(Source[I]);
    if Line.EndsWith('{') or (Line = '}') then
      Exit;
    if Line.StartsWith('Bounds = (') then
    begin
      var Parts := Copy(Line, 11, Pos(')', Line) - 11).Split([',']);
      if Length(Parts) <> 4 then
        Exit;
      AWidth := StrToIntDef(Trim(Parts[2]), 0);
      AHeight := StrToIntDef(Trim(Parts[3]), 0);
      Exit((AWidth > 0) and (AHeight > 0));
    end;
  end;
end;

procedure LookAtAlignment(ALabel: TCustomLabel);
begin
  var Label_ := TLabelAccess(ALabel);
  var Width, Height: Integer;
  if Label_.AutoSize and not Label_.WordWrap and (Label_.Alignment = taCenter) and (Label_.Align = alNone) and
    WrittenSize(ALabel.Name, Width, Height) and (Width > ALabel.Width) then
    Report(AlignmentCode, ALabel.Name, Format('Alignment = taCenter does nothing: AutoSize makes it as wide as its text, %d, not the %d of ' +
      'the file', [ALabel.Width, Width]));
end;

procedure LookAtSize(AControl: TControl);
begin
  var Width, Height: Integer;
  { a label takes its text's size }
  if (AControl is TCustomLabel) or (AControl.Align <> alNone) or not WrittenSize(AControl.Name, Width, Height) then
    Exit;
  var Bounds := AControl.BoundsRect;
  if (Bounds.Width > Width) or (Bounds.Height > Height) then
    Report(SizeCode, AControl.Name, Format('it is shown %d x %d, the file says %d x %d',
      [Bounds.Width, Bounds.Height, Width, Height]));
end;

{ drawn behind or around others on purpose }
function IsDecoration(AControl: TControl): Boolean;
begin
  Result := (AControl is TShape) or (AControl is TBevel) or (AControl is TImage) or (AControl is TPaintBox);
end;

procedure LookAtChildren(AParent: TControl);
begin
  var Children: TArray<TControl> := nil;
  for var I := 0 to AParent.ControlCount - 1 do
    if AParent.Controls[I].Visible and IsDesigned(AParent.Controls[I]) then
      Children := Children + [AParent.Controls[I]];

  for var I := 0 to High(Children) do
  begin
    var A := Children[I];
    var BoundsA := A.BoundsRect;
    if not Scrolls(AParent) and ((BoundsA.Left < 0) or (BoundsA.Top < 0) or
      (BoundsA.Right > AParent.ClientWidth) or (BoundsA.Bottom > AParent.ClientHeight)) then
      { left of or above its parent alone is written on purpose (tab headers put out of sight): a warning }
      Report(OutsideCode, A.Name, Format('it goes beyond its parent: (%d, %d, %d, %d) in %d x %d',
        [BoundsA.Left, BoundsA.Top, BoundsA.Width, BoundsA.Height, AParent.ClientWidth, AParent.ClientHeight]), 0, 0,
        (BoundsA.Right <= AParent.ClientWidth) and (BoundsA.Bottom <= AParent.ClientHeight));
    for var J := I + 1 to High(Children) do
    begin
      var B := Children[J];
      var BoundsB := B.BoundsRect;
      var Common: TRect;
      if (A.Align = alNone) and (B.Align = alNone) and not IsDecoration(A) and not IsDecoration(B) and
        IntersectRect(Common, BoundsA, BoundsB) then
        Report(OverlapCode, B.Name, Format('it covers %s by %d x %d', [A.Name, Common.Width, Common.Height]));
      if (A.Align = alNone) and (B.Align = alNone) then
      begin
        var Left := Abs(BoundsA.Left - BoundsB.Left);
        var Right := Abs(BoundsA.Right - BoundsB.Right);
        { equal on one side: the other side is another width, not a mistake }
        if (Left > 0) and (Left <= NearEdge) and (Right <> 0) then
          Report(AlignCode, B.Name, Format('its left edge is %d off that of %s', [Left, A.Name]))
        else if (Right > 0) and (Right <= NearEdge) and (Left > NearEdge) and not (A is TCustomLabel) and
          not (B is TCustomLabel) then
          Report(AlignCode, B.Name, Format('its right edge is %d off that of %s', [Right, A.Name]));
      end;
    end;
  end;

  for var Child in Children do
  begin
    LookAtSize(Child);
    if Child is TCustomLabel then
    begin
      LookAtLabel(TCustomLabel(Child));
      LookAtAlignment(TCustomLabel(Child));
    end;
    if not (Child is TPageControl) then
      LookAtChildren(Child);
  end;
end;

procedure Paint;
begin
  Root.Invalidate;
  Vcl.Base.Forms.Application.ProcessMessages;
  var Picture := TPath.Combine(TPath.GetTempPath, 'lumi-layout-' + IntToStr(GetCurrentProcessId) + '.bmp');
  { drawing is what calls the probe }
  Root.SaveScreenshot(Picture);
  if TFile.Exists(Picture) then
    TFile.Delete(Picture);
end;

procedure LookAtPage;
begin
  Paint;
  LookAtChildren(Root);
  if ShotOptions.Folder <> '' then
  begin
    { one picture a page: <form>.png, <form>-<page>.png }
    var Picture := TPath.Combine(ShotOptions.Folder, ShotName + (if CurrentPage <> '' then '-' + CurrentPage else '') + '.png');
    { a form without controls has one colour }
    SavePicture(Root, Picture, Root.ControlCount = 0);
    Pictures.Add(Picture);
  end;
end;

{ every page of every page control, one after another }
procedure LookAtPages(AParent: TControl);
begin
  for var I := 0 to AParent.ControlCount - 1 do
  begin
    var Child := AParent.Controls[I];
    if Child is TPageControl then
    begin
      var Pages := TPageControl(Child);
      var Outer := CurrentPage;
      for var J := 0 to Pages.PageCount - 1 do
      begin
        Pages.ActivePage := Pages.Pages[J];
        CurrentPage := Pages.Pages[J].Name;
        LookAtPage;
        LookAtPages(Pages.Pages[J]);
      end;
      CurrentPage := Outer;
    end
    else
      LookAtPages(Child);
  end;
end;

procedure ReadLines(ANode: TFormObjNode);
begin
  Lines.AddOrSetValue(LowerCase(ANode.Name), ANode.Line);
  for var I := 0 to ANode.Children.Count - 1 do
    ReadLines(TFormObjNode(ANode.Children[I]));
end;

function CheckFormLayout(const AFileName, AText: string; const ABaseTexts, ABaseFiles, ASheets: array of string): TJsonObject;
begin
  Result := TJsonObject.Create;
  Result.S['file'] := AFileName;
  Findings := Result.A['findings'];
  Lines := autofree TDictionary<string, Integer>.Create;
  Seen := autofree TStringList.Create;
  Source := autofree TStringList.Create;
  Source.Text := AText;
  CurrentPage := '';

  var ClassName_, BaseName: string;
  ParseFormHeader(AText, AFileName, ClassName_, BaseName);
  { the base forms' components are the form's too }
  for var BaseText in ABaseTexts do
  begin
    var Parser := autofree TFormTextParser.Create;
    var Node := autofree Parser.Parse(BaseText);
    if Assigned(Node) then
      ReadLines(Node);
  end;
  var Parser := autofree TFormTextParser.Create;
  var Node := autofree Parser.Parse(AText);
  if Assigned(Node) then
  begin
    ReadLines(Node);
    { the form itself is not one of its components }
    Lines.Remove(LowerCase(Node.Name));
  end;

  var App := autofree TStringList.Create;
  var Own := autofree TStringList.Create;
  FindSheets(AFileName, ClassName_, App, Own);
  for var Path in ASheets do
    if App.IndexOf(ExpandFileName(Path)) < 0 then
      App.Add(ExpandFileName(Path));
  var SurfaceClass := SurfaceClassOf(BaseName);
  UseSheets(App, Own, SurfaceClass, ClassName_);
  var Used_ := Result.A['css'];
  for var Path in App do
    Used_.Add(Path);
  for var Path in Own do
    Used_.Add(Path);

  var Surface := autofree SurfaceClass.Create(nil);
  var WidthBefore := Surface.Width;
  var HeightBefore := Surface.Height;
  var Designed := autofree TDesignedForm.Create(Surface, AText, AFileName, ABaseTexts, ABaseFiles);
  { what could not be made is not in the check nor on the picture: said, not passed over }
  for var Diagnostic in Designed.Diagnostics do
  begin
    var Finding := Findings.AddObject;
    Finding.S['code'] := Diagnostic.Code;
    Finding.S['severity'] := if Diagnostic.Warning then 'warning' else 'error';
    Finding.I['line'] := Diagnostic.Line;
    Finding.S['message'] := Diagnostic.Message;
  end;
  TSurfaceAccess(Surface).FormFileApplied((Surface.Width <> WidthBefore) or (Surface.Height <> HeightBefore));
  if Surface is TCustomWinForm then
    TCustomWinForm(Surface).Position := poDesigned;
  Surface.HandleNeeded;
  var Cloaked: BOOL := True;
  if DwmSetWindowAttribute(Surface.Handle, Cardinal(DWMWA_CLOAK), @Cloaked, SizeOf(Cloaked)) <> S_OK then
    raise Exception.Create('its window cannot be hidden');
  Root := Surface;
  GTextFitProbe := @TextDoesNotFit;
  try
    Surface.Show;
    if ShotOptions.Width > 0 then
    begin
      Surface.ClientWidth := ShotOptions.Width;
      Surface.ClientHeight := ShotOptions.Height;
    end;
    Vcl.Base.Forms.Application.ProcessMessages;
    ShotName := ChangeFileExt(ExtractFileName(AFileName), '');
    Pictures := Result.A['pictures'];
    { with page controls, the pages are the pictures }
    var HasPages := False;
    for var Name in Lines.Keys do
    begin
      var Component := Surface.FindComponent(Name);
      HasPages := HasPages or (Component is TPageControl);
    end;
    var Folder := ShotOptions.Folder;
    if HasPages then
      ShotOptions.Folder := '';
    LookAtPage;
    ShotOptions.Folder := Folder;
    LookAtPages(Surface);
  finally
    GTextFitProbe := nil;
    Root := nil;
    UnregisterFormStyles(SurfaceClass);
  end;

  Result.I['width'] := Surface.ClientWidth;
  Result.I['height'] := Surface.ClientHeight;
  var Used := Point(0, 0);
  for var I := 0 to Surface.ControlCount - 1 do
  begin
    var Child := Surface.Controls[I];
    if Child.Visible and (Child.Align = alNone) then
    begin
      Used.X := Max(Used.X, Child.BoundsRect.Right);
      Used.Y := Max(Used.Y, Child.BoundsRect.Bottom);
    end;
  end;
  Result.I['usedWidth'] := Used.X;
  Result.I['usedHeight'] := Used.Y;

  CountErrors(Result);
end;

function LayoutFindingText(const AFileName: string; AFinding: TJsonObject): string;
begin
  var Where := if AFinding.S['file'] <> '' then AFinding.S['file'] else AFileName;
  var What := if AFinding.S['component'] <> '' then AFinding.S['component'] + ': ' else '';
  Result := Format('%s(%d): %s %s: %s%s', [Where, AFinding.I['line'], AFinding.S['severity'], AFinding.S['code'], What,
    AFinding.S['message']]);
end;

initialization
  SheetSeen := TStringList.Create;

finalization
  SheetSeen.Free;

end.
