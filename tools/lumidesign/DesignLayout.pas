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

  1101 and 1102 are errors, the others warnings. A form in code (TLayoutForm) has no file and is not looked at. *)

interface

{$REGION 'uses'}
uses
  System.Json;
{$ENDREGION}

(* {"file", "width", "height", "usedWidth", "usedHeight", "errors", "findings": [{"code", "severity", "component",
  "line", "page", "message", "needed", "available"}]}; the caller frees it. The design packages are installed *)
function CheckFormLayout(const AFileName, AText: string; const ABaseTexts, ABaseFiles: array of string): TJsonObject;
{ a finding as a compiler writes one: file(line): severity code: message }
function LayoutFindingText(const AFileName: string; AFinding: TJsonObject): string;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Types, System.TypInfo, System.Math, System.IOUtils, System.FormText,
  System.Generics.Collections,
  Winapi.Windows, Win32.Foundation, Win32.Graphics.Dwm,
  Vcl.Base.Controls, Vcl.Base.Forms, Vcl.WinControls, Vcl.WinForms, Vcl.Forms, Vcl.FormFile, Vcl.FormFile.Design,
  Vcl.Base.StdCtrls, Vcl.Labels, Vcl.PageControl, Vcl.ScrollBox, Vcl.Shape, Vcl.Bevel, Vcl.PaintBox, Vcl.Direct2D,
  DesignShot;
{$ENDREGION}

const
  TextCode = 'LUMI1101';
  OutsideCode = 'LUMI1102';
  OverlapCode = 'LUMI1103';
  AlignCode = 'LUMI1104';
  SizeCode = 'LUMI1105';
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

function LineOf(const AName: string): Integer;
begin
  if not Lines.TryGetValue(LowerCase(AName), Result) then
    Result := 1;
end;

procedure Report(const ACode, AComponent, AMessage: string; ANeeded: Integer = 0; AAvailable: Integer = 0);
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
  Finding.S['severity'] := if (ACode = TextCode) or (ACode = OutsideCode) then 'error' else 'warning';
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
      Report(OutsideCode, A.Name, Format('it goes beyond its parent: (%d, %d, %d, %d) in %d x %d',
        [BoundsA.Left, BoundsA.Top, BoundsA.Width, BoundsA.Height, AParent.ClientWidth, AParent.ClientHeight]));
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
      LookAtLabel(TCustomLabel(Child));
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

function CheckFormLayout(const AFileName, AText: string; const ABaseTexts, ABaseFiles: array of string): TJsonObject;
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

  var Surface := autofree SurfaceClassOf(BaseName).Create(nil);
  var WidthBefore := Surface.Width;
  var HeightBefore := Surface.Height;
  var Designed := autofree TDesignedForm.Create(Surface, AText, AFileName, ABaseTexts, ABaseFiles);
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
    Vcl.Base.Forms.Application.ProcessMessages;
    LookAtPage;
    LookAtPages(Surface);
  finally
    GTextFitProbe := nil;
    Root := nil;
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

  var Errors := 0;
  for var I := 0 to Findings.Count - 1 do
    if Findings.O[I].S['severity'] = 'error' then
      Inc(Errors);
  Result.I['errors'] := Errors;
end;

function LayoutFindingText(const AFileName: string; AFinding: TJsonObject): string;
begin
  Result := Format('%s(%d): %s %s: %s: %s', [AFileName, AFinding.I['line'], AFinding.S['severity'], AFinding.S['code'],
    AFinding.S['component'], AFinding.S['message']]);
end;

end.
