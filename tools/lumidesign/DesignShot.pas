unit DesignShot;

(* lumidesign shot: the pictures of a program's forms for its manual (lumi manual, LumiManualShot), without the program.

  The request, JSON: {"title": the program's, "forms": [{"class", "surface", "text", "file", "css": [files], "out"}]}. text is a form file's, made
  by lumi manual of what is on the screen only: no event, no data. It names one property or component on a line, so that
  a line says what was left out. surface is the platform's form class the form descends from.

  The answer, result.json beside the request, written again after each form - what was drawn stays known when this
  process has to be ended: {"forms": [{"class", "ok", "message", "notes": [{"line", "code"}]}]}.

  The form is a running program's, not a designer's: no component is in design mode, no designer is set. Its window is
  outside the screens, cloaked and never active. *)

interface

{$REGION 'uses'}
uses
  Vcl.Base.Forms;
{$ENDREGION}

{ before a window is made: the same picture on every machine - 96 DPI, the light scheme, no transitions }
procedure PrepareForPictures;

type
  TSurfaceClass = class of Vcl.Base.Forms.TForm;

{ the client area of a shown form as a PNG file. Raises when nothing is on it, unless AAllowEmpty }
procedure SavePicture(ASurface: Vcl.Base.Forms.TForm; const AOutFile: string; AAllowEmpty: Boolean = False);
{ the classes a form file's form may be: lumi form schema describes them too }
function FormRootClasses: TArray<TClass>;
{ the class a form of this base class (TForm, TDialog, ...) is shown with }
function SurfaceClassOf(const AName: string): TSurfaceClass;
{ the forms of ARequest from the one numbered AFirst (0 the first); the design packages are installed. True: all drawn }
function DrawFormPictures(const ARequest: string; AFirst: Integer): Boolean;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.TypInfo, System.IOUtils, System.AtomicFile, System.Json, System.FormText,
  Winapi.Windows, Win32.Foundation, Win32.UI.HiDpi, Win32.Graphics.Dwm,
  Vcl.Styles, Vcl.Base.Controls, Vcl.WinForms, Vcl.Forms, Vcl.Frame, Vcl.Graphics, Vcl.Wic, Vcl.ActionList,
  Vcl.ImgList, Vcl.FormFile, Vcl.FormFile.Design;
{$ENDREGION}

type
  EPictureError = class(Exception);

  { what is not in the picture: the line of the form's text, and a form check's code, or: }
  TPictureNote = record
    Line: Integer;
    Code: string;
  end;
  TPictureNotes = TArray<TPictureNote>;

  TSurfaceAccess = class(Vcl.Base.Forms.TForm);

const
  UnknownClassCode = 'LUMI1001';
  { a control that starts another program (a browser, a shell) }
  RunsProgramCode = 'program';
  ProgramUnits: array[0..3] of string = ('Vcl.Edge', 'Vcl.MarkdownViewer', 'Vcl.MarkdownEditor', 'Vcl.Terminal');
  { a date control without a date shows today: another picture each day }
  DateProperties: array[0..4] of string = ('DateTime', 'Date', 'StartDate', 'EndDate', 'ViewDate');

  BitmapHeaderSize = SizeOf(BITMAPFILEHEADER) + SizeOf(BITMAPINFOHEADER);

procedure PrepareForPictures;
begin
  SetThreadDpiAwarenessContext(DPI_AWARENESS_CONTEXT_UNAWARE);
  Vcl.Base.Forms.Application.Unattended := True;
  Vcl.Base.Forms.Application.ColorScheme := csLight;
  { a caption bar shows the running program's: this one's }
  Vcl.Base.Forms.Application.Icon.Handle := 0;
  RegisterFormClasses([Vcl.Frame.TFrame]);
end;


function RunsProgram(AClass: TClass): Boolean;
begin
  Result := False;
  var Current := AClass;
  while Assigned(Current) do
  begin
    for var UnitName_ in ProgramUnits do
      if SameText(string(Current.UnitName), UnitName_) then
        Exit(True);
    Current := Current.ClassParent;
  end;
end;

function IsOnScreen(AClass: TClass): Boolean;
begin
  Result := AClass.InheritsFrom(Vcl.Base.Controls.TControl) or AClass.InheritsFrom(TBasicAction) or
    AClass.InheritsFrom(TCustomActionList) or AClass.InheritsFrom(TImageList);
end;

{ AText with empty lines for what cannot be drawn - a class nobody knows, a control that starts a program, a component
  that is not on the screen - and for the properties that name one of them }
function TextToDraw(const AText, AFileName: string; var ANotes: TPictureNotes): string;
var
  TextLines, Gone: TStringList;
  Notes: TPictureNotes;

  procedure Blank(AFirst, ALast: Integer);
  begin
    for var I := AFirst to ALast do
      TextLines[I - 1] := '';
  end;

  procedure LookAtComponents(ANode: TFormObjNode);
  begin
    for var I := 0 to ANode.Children.Count - 1 do
    begin
      var Child := TFormObjNode(ANode.Children[I]);
      var Found: TClass := GetClass(Child.TypeName);
      var Code := if Found = nil then UnknownClassCode else if RunsProgram(Found) then RunsProgramCode else '';
      if (Code = '') and IsOnScreen(Found) then
      begin
        LookAtComponents(Child);
        Continue;
      end;
      if Code <> '' then
      begin
        var Note: TPictureNote;
        Note.Line := Child.Line;
        Note.Code := Code;
        Notes := Notes + [Note];
      end;
      Gone.Add(Child.Name);
      Blank(Child.Line, Child.EndLine);
    end;
  end;

  procedure LookAtValues(AProps: TList);
  begin
    for var I := 0 to AProps.Count - 1 do
    begin
      var Prop := TFormPropNode(AProps[I]);
      if (Prop.Kind = vkIdent) and (Gone.IndexOf(Prop.Value) >= 0) then
        Blank(Prop.Line, Prop.EndLine)
      else if Prop.Kind = vkObject then
        LookAtValues(Prop.Props)
      else if Prop.Kind = vkCollection then
        for var J := 0 to Prop.Items.Count - 1 do
          LookAtValues(TFormPropNode(Prop.Items[J]).Props);
    end;
  end;

  procedure LookAtReferences(ANode: TFormObjNode);
  begin
    LookAtValues(ANode.Props);
    for var I := 0 to ANode.Children.Count - 1 do
      if Gone.IndexOf(TFormObjNode(ANode.Children[I]).Name) < 0 then
        LookAtReferences(TFormObjNode(ANode.Children[I]));
  end;

begin
  Notes := nil;
  var Parser := autofree TFormTextParser.Create;
  Parser.FileName := AFileName;
  var Root := autofree Parser.Parse(AText);
  if (Root = nil) or (Length(Parser.Diags) > 0) then
    raise EPictureError.Create('its text cannot be read');
  TextLines := autofree TStringList.Create;
  TextLines.Text := AText;
  Gone := autofree TStringList.Create;
  Gone.CaseSensitive := False;
  LookAtComponents(Root);
  LookAtReferences(Root);
  ANotes := ANotes + Notes;
  Result := TextLines.Text;
end;

function FormRootClasses: TArray<TClass>;
begin
  Result := [Vcl.Forms.TForm, Vcl.Forms.TDialog, Vcl.Forms.TFramelessForm, Vcl.Frame.TFrame];
end;

function SurfaceClassOf(const AName: string): TSurfaceClass;
begin
  Result := Vcl.Forms.TForm;
  if SameText(AName, 'Vcl.Base.Forms.TForm') then
    Result := Vcl.Base.Forms.TForm
  else if SameText(AName, 'TFramelessForm') then
    Result := Vcl.Forms.TFramelessForm
  else if SameText(AName, 'TDialog') then
    Result := Vcl.Forms.TDialog
  else if SameText(AName, 'TCustomForm') then
    Result := Vcl.Forms.TCustomForm
  else if SameText(AName, 'TWinForm') or SameText(AName, 'TCustomWinForm') then
    Result := Vcl.WinForms.TWinForm;
end;

procedure SetFixedDates(ASurface: TComponent);
begin
  for var I := 0 to ASurface.ComponentCount - 1 do
    for var Name in DateProperties do
    begin
      var Info := GetPropInfo(ASurface.Components[I].ClassType, Name);
      if Assigned(Info) and (Info^.PropType^.Kind = tkFloat) and Assigned(Info^.SetProc) then
        SetFloatProp(ASurface.Components[I], Info, EncodeDate(2026, 1, 1));
    end;
end;

function IsOneColour(const ABitmap: TBytes): Boolean;
begin
  Result := True;
  var I := BitmapHeaderSize + SizeOf(Cardinal);
  while Result and (I + SizeOf(Cardinal) <= Length(ABitmap)) do
  begin
    Result := PCardinal(@ABitmap[I])^ = PCardinal(@ABitmap[BitmapHeaderSize])^;
    Inc(I, SizeOf(Cardinal));
  end;
end;

{ the window's client area, taken until nothing on it moves any more: controls draw a little later than they are shown }
function TakePicture(ASurface: Vcl.Base.Forms.TForm; const AFileName: string): TBytes;
begin
  Result := nil;
  for var I := 1 to 20 do
  begin
    ASurface.SaveScreenshot(AFileName);
    var Taken := TFile.ReadAllBytes(AFileName);
    var IsSame := (Length(Taken) > 0) and (Length(Taken) = Length(Result)) and CompareMem(@Taken[0], @Result[0], Length(Taken));
    Result := Taken;
    { SaveScreenshot has waited for something to come on it }
    if IsSame or IsOneColour(Taken) then
      Break;
    Vcl.Base.Forms.Application.ProcessMessages;
    Sleep(50);
  end;
end;

procedure DrawForm(AForm: TJsonObject; var ANotes: TPictureNotes);
begin
  { the program's sheet and the form's: in the place of the ones of the form before }
  var Sheets := '';
  for var I := 0 to AForm.A['css'].Count - 1 do
    Sheets := Sheets + TFile.ReadAllText(AForm.A['css'].S[I], TEncoding.UTF8) + #10;
  SetAppStyleText(Sheets, 'app.css');

  var FileName := AForm.S['file'];
  var Text := TextToDraw(AForm.S['text'], FileName, ANotes);
  var Surface := autofree SurfaceClassOf(AForm.S['surface']).Create(nil);
  var WidthBefore := Surface.Width;
  var HeightBefore := Surface.Height;
  var Designed := autofree TDesignedForm.Create(Surface, Text, FileName, []);
  for var Diagnostic in Designed.Diagnostics do
  begin
    var Note: TPictureNote;
    Note.Line := Diagnostic.Line;
    Note.Code := Diagnostic.Code;
    ANotes := ANotes + [Note];
  end;
  { as a program's form after its form file }
  TSurfaceAccess(Surface).FormFileApplied((Surface.Width <> WidthBefore) or (Surface.Height <> HeightBefore));
  SetFixedDates(Surface);
  { else it centres itself on the user's screen }
  if Surface is TCustomWinForm then
    TCustomWinForm(Surface).Position := poDesigned;

  { the focus is on something nobody sees: no caret that blinks, and no control takes it from Windows, which could
    bring this window to the front }
  var Holder := Vcl.Base.Controls.TControl.Create(Surface);
  Holder.Parent := Surface;
  Holder.SetBounds(0, 0, 0, 0);
  Holder.SetFocus;

  { a cloaked window is composed as any other and never seen, wherever something puts it }
  Surface.HandleNeeded;
  var Cloaked: BOOL := True;
  if DwmSetWindowAttribute(Surface.Handle, Cardinal(DWMWA_CLOAK), @Cloaked, SizeOf(Cloaked)) <> S_OK then
    raise EPictureError.Create('its window cannot be hidden');
  Surface.Show;
  { the program's icon on a title bar - a dialog gets its bar with its window - is this one's too }
  if Assigned(Surface.TitleBar) then
  begin
    Surface.TitleBar.ShowIcon := False;
    Surface.Invalidate;
  end;
  Vcl.Base.Forms.Application.ProcessMessages;

  SavePicture(Surface, AForm.S['out']);
end;

procedure SavePicture(ASurface: Vcl.Base.Forms.TForm; const AOutFile: string; AAllowEmpty: Boolean);
begin
  var BitmapFile := ChangeFileExt(AOutFile, '.bmp');
  try
    var Picture := TakePicture(ASurface, BitmapFile);
    if IsOneColour(Picture) and not AAllowEmpty then
      raise EPictureError.Create('nothing is on it (an empty form, a locked session or a display that is off)');
    { what GDI drew has no opacity }
    var I := BitmapHeaderSize + 3;
    while I < Length(Picture) do
    begin
      Picture[I] := 255;
      Inc(I, SizeOf(Cardinal));
    end;
    TFile.WriteAllBytes(BitmapFile, Picture);
    var Bitmap := autofree Vcl.Graphics.TBitmap.Create;
    Bitmap.LoadFromFile(BitmapFile);
    if not TWic.SaveToFile(Bitmap, AOutFile, wfPng) then
      raise EPictureError.Create('it cannot be written');
  finally
    System.SysUtils.DeleteFile(BitmapFile);
  end;
end;

function DrawFormPictures(const ARequest: string; AFirst: Integer): Boolean;
begin
  Result := True;
  var RequestFile := ExpandFileName(ARequest);
  var ResultFile := ExtractFilePath(RequestFile) + 'result.json';
  var Request := autofree ParseJsonObject(TFile.ReadAllText(RequestFile, TEncoding.UTF8));
  var Forms := Request.A['forms'];
  { a status bar shows it }
  Vcl.Base.Forms.Application.Title := Request.S['title'];
  var Answer := autofree TJsonObject.Create;
  var Answers := Answer.A['forms'];
  { ready: what fails from here on is a form's }
  TAtomicFile.WriteAllText(ResultFile, Answer.ToJSON(True));
  for var I := AFirst to Forms.Count - 1 do
  begin
    var Notes: TPictureNotes := nil;
    var Failure := '';
    try
      DrawForm(Forms.O[I], Notes);
    except
      on E: Exception do
        Failure := if E is EPictureError then E.Message else E.ClassName + ': ' + E.Message;
    end;
    var NoteItems := TJsonArray.Create;
    for var Note in Notes do
      NoteItems.Add(JsonObjectOf(['line', Note.Line, 'code', Note.Code]));
    Answers.Add(JsonObjectOf(['class', Forms.O[I].S['class'], 'ok', Failure = '', 'message', Failure, 'notes', NoteItems]));
    TAtomicFile.WriteAllText(ResultFile, Answer.ToJSON(True));
    Result := Result and (Failure = '');
  end;
end;

end.
