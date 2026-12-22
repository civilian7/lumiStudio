unit LumiManualShot;

(* The pictures of the forms for the manual (LumiManual, docs\design\manual-generator.md, 7): lumidesign draws them, from
  a request made here. No program is built or run.

  What lumidesign is given is not the form file but a text made of its facts tree, its base forms and frames put in,
  and only of what is named here: the texts a screen has by itself (captions, titles, place holders), sizes, colours,
  enumeration values. No event, no data component, no control's Text, Lines, Rows or Value, so none of them can be in a
  picture. Each property and each component starts a line of its own: a line lumidesign could not use says where in
  which form file it is from.

  A form that cannot be drawn is a warning (LUMI0066), its page is made without a picture. *)

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  LumiManual;
{$ENDREGION}

const
  { the request and what is made on the way, below the project's build folder; never deployed (LumiDeploy) }
  ManualShotFolder = 'shot\';

type
  TManualShots = record
    Pictures: TArray<TManualPicture>;
    Diagnostics: TManualDiagnostics;
  end;

{ the forms that have a page (AOnlyForms: these of them) and no picture of the author's, drawn by ADesigner
  (lumidesign.exe) into AWorkDir. ATitle: the program's (Application.Title). ClearManualShots when the pictures are
  copied }
function DrawManualForms(const AFacts: TManualFacts; const AOnlyForms: TArray<string>; const ATitle, ADesigner,
  AWorkDir: string): TManualShots;
{ the pictures and the answer go; the request stays: lumidesign shot takes it again }
procedure ClearManualShots(const AWorkDir: string);

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections,
  System.IOUtils,
  System.AtomicFile,
  System.Json,
  System.FormText,
  Winapi.Windows,
  LumiRun;
{$ENDREGION}

const
  { lumidesign loads every design package first; then a form is drawn in a second or two }
  StartLimit = 60000;
  FormLimit = 20000;

  { texts that belong to the screen itself; every other text stays here }
  ShownTexts: array[0..24] of string = ('Caption', 'Title', 'Name', 'Placeholder', 'TextHint', 'IconName', 'StyleClass',
    'Style', 'DataField', 'FieldLabels', 'DisplayLabel', 'HeaderCaption', 'HeaderGroup', 'FooterCaption', 'ButtonCaption',
    'EmptyText', 'TextOn', 'TextOff', 'Shortcut', 'HostSlots', 'FontName', 'ActionCaption', 'BackCaption', 'KeyField',
    'StyleSheet');
  { collections that are the screen's; the Items of a list are data }
  ShownCollections: array[0..11] of string = ('Columns', 'Panels', 'Tabs', 'Groups', 'Buttons', 'SubItems', 'ToolbarItems',
    'HostButtons', 'CaptionButtons', 'ColumnCollection', 'RowCollection', 'ControlCollection');
  { a value somebody typed or chose, and what a picture has no use for }
  HiddenValues: array[0..13] of string = ('Value', 'Date', 'DateTime', 'Time', 'StartDate', 'EndDate', 'ViewDate', 'Tag',
    'DesignPosition', 'ActiveControl', 'PopupMenu', 'DataSource', 'TabOrder', 'HelpContext');
  { a form's own: where and how its window shows. The picture is of the form as designed, outside the screens }
  HiddenFormValues: array[0..15] of string = ('Left', 'Top', 'Visible', 'Position', 'StartPosition', 'DesignedLeft',
    'DesignedTop', 'WindowState', 'FormStyle', 'RememberState', 'Icon', 'AlphaBlend', 'AlphaBlendValue',
    'TransparentColor', 'TransparentColorValue', 'PopupMode');
  ActionValues: array[0..7] of string = ('Caption', 'ShortCut', 'ImageIndex', 'ImageName', 'IconName', 'Checked', 'Enabled',
    'Visible');
  PictureFiles: array[0..7] of string = ('.png', '.jpg', '.jpeg', '.gif', '.bmp', '.svg', '.webp', '.ico');

type
  { a line of the text lumidesign gets: the component or the property it is, and its place in the form file }
  TShotLine = record
    What, ComponentClass, FileName: string;
    Line: Integer;
  end;

  TShotWriter = class
  strict private
    FForm: TManualForm;
    { each component's name in the text: two frames' components may have the same }
    FNames: TDictionary<TFormTreeNode, string>;
    FUsed: TStringList;
    FText: TStringBuilder;
    procedure AddLine(ADepth: Integer; const AText, AWhat, AClass: string; ASource: TFormSource; ALine: Integer);
    procedure NameComponents(ANode: TFormTreeNode);
    function IsDrawn(ANode: TFormTreeNode): Boolean;
    { an identifier as the text has it: a component's name there, '' one that is not drawn; else the value itself }
    function IdentText(ANode: TFormTreeNode; const AValue: string): string;
    { a value on one line; '' it is left out }
    function ValueText(ANode: TFormTreeNode; const AName: string; AValue: TFormPropNode; ASource: TFormSource): string;
    procedure WriteProp(ANode: TFormTreeNode; AValue: TFormPropNode; ASource: TFormSource; const AWhat: string; ADepth: Integer);
    procedure WriteProps(ANode: TFormTreeNode; const AProps: TArray<TFormTreeProp>; ADepth: Integer);
    procedure WriteComponent(ANode: TFormTreeNode; ADepth: Integer);
  public
    Lines: TArray<TShotLine>;
    constructor Create(AForm: TManualForm);
    destructor Destroy; override;
    function FormText: string;
  end;

  TShot = record
    Form: TManualForm;
    Text: string;
    Lines: TArray<TShotLine>;
    PictureFile: string;
    IsAnswered, IsDrawn: Boolean;
  end;

function IsOneOf(const AName: string; const ANames: array of string): Boolean;
begin
  Result := False;
  for var Name in ANames do
    if SameText(Name, AName) then
      Exit(True);
end;

{ Margins.Left: Left }
function LastPart(const AName: string): string;
begin
  Result := Copy(AName, AName.LastIndexOf('.') + 2, MaxInt);
end;

{ a text as a form file has it, on one line }
function QuotedText(const AText: string): string;
begin
  Result := '"';
  for var Character in AText do
    case Character of
      '"', '\': Result := Result + '\' + Character;
      #10: Result := Result + '\n';
      #9: Result := Result + '\t';
      #13: ;
    else
      Result := Result + (if Character < ' ' then '\u{' + IntToHex(Ord(Character), 2) + '}' else string(Character));
    end;
  Result := Result + '"';
end;

{$REGION 'the text of a form'}

constructor TShotWriter.Create(AForm: TManualForm);
begin
  inherited Create;
  FForm := AForm;
  FNames := TDictionary<TFormTreeNode, string>.Create;
  FUsed := TStringList.Create;
  FUsed.CaseSensitive := False;
  FText := TStringBuilder.Create;
end;

destructor TShotWriter.Destroy;
begin
  FText.Free;
  FUsed.Free;
  FNames.Free;
  inherited Destroy;
end;

procedure TShotWriter.AddLine(ADepth: Integer; const AText, AWhat, AClass: string; ASource: TFormSource; ALine: Integer);
begin
  FText.Append(StringOfChar(' ', ADepth * 2)).Append(AText).Append(#10);
  var Added := Default(TShotLine);
  Added.What := AWhat;
  Added.ComponentClass := AClass;
  if Assigned(ASource) then
    Added.FileName := ASource.FileName;
  Added.Line := ALine;
  Lines := Lines + [Added];
end;

procedure TShotWriter.NameComponents(ANode: TFormTreeNode);
begin
  for var Child in ANode.Children do
  begin
    { the form's own components keep their names: a style sheet may name them }
    var Name := Child.Name;
    if Assigned(Child.Frame) and Assigned(FForm.Source.Tree.Find(Name, nil)) then
      Name := Child.Frame.Name + '_' + Name;
    while FUsed.IndexOf(Name) >= 0 do
      Name := Name + '_';
    FUsed.Add(Name);
    FNames.Add(Child, Name);
    NameComponents(Child);
  end;
end;

function TShotWriter.IsDrawn(ANode: TFormTreeNode): Boolean;
begin
  Result := ((ANode.Kind <> ckNonVisual) and (ANode.Kind <> mkPopup)) or SameText(ANode.TypeName, 'TImageList');
end;

function TShotWriter.IdentText(ANode: TFormTreeNode; const AValue: string): string;
begin
  { another module's component }
  if Pos('.', AValue) > 0 then
    Exit('');
  var Target := FForm.Source.Tree.Find(AValue, ANode.Frame);
  Result := if Target = nil then AValue else if IsDrawn(Target) then FNames[Target] else '';
end;

function TShotWriter.ValueText(ANode: TFormTreeNode; const AName: string; AValue: TFormPropNode; ASource: TFormSource): string;
begin
  Result := '';
  case AValue.Kind of
    vkNumber:
      Result := AValue.Value;
    vkIdent:
      if SameText(AValue.Value, 'true') or SameText(AValue.Value, 'false') then
        Result := AValue.Value
      { an event's handler is the program's }
      else if not (AName.StartsWith('On') and (Length(AName) > 2) and CharInSet(AName[3], ['A'..'Z'])) then
        Result := IdentText(ANode, AValue.Value);
    vkString:
      { the choices of a list to choose from are in the manual too }
      if IsOneOf(AName, ShownTexts) or (SameText(AName, 'Items') and (ANode.Kind = mkChoice)) then
        Result := QuotedText(AValue.Value);
    vkSet, vkTuple:
      begin
        var Parts: TArray<string> := nil;
        for var I := 0 to AValue.Items.Count - 1 do
        begin
          var Item := TFormPropNode(AValue.Items[I]);
          if not (Item.Kind in [vkNumber, vkIdent]) then
            Exit('');
          Parts := Parts + [Item.Value];
        end;
        Result := if AValue.Kind = vkSet then '[' + string.Join(', ', Parts) + ']' else '(' + string.Join(', ', Parts) + ')';
      end;
    vkFile:
      if IsOneOf(ExtractFileExt(AValue.Value), PictureFiles) then
        { its path is from the form file that says it, which may be a frame's or a base form's }
        Result := 'file(' + QuotedText(ExtractRelativePath(ExtractFilePath(FForm.FileName),
          ExpandFileName(ExtractFilePath(ASource.FileName) + AValue.Value.Replace('/', '\'))).Replace('\', '/')) + ')';
  end;
end;

procedure TShotWriter.WriteProp(ANode: TFormTreeNode; AValue: TFormPropNode; ASource: TFormSource; const AWhat: string;
  ADepth: Integer);
begin
  var Name := LastPart(AValue.Name);
  if IsOneOf(Name, HiddenValues) then
    Exit;
  var What := AWhat + '.' + AValue.Name;
  if AValue.Kind = vkObject then
  begin
    AddLine(ADepth, AValue.Name + ' = {', What, '', ASource, AValue.Line);
    for var I := 0 to AValue.Props.Count - 1 do
      WriteProp(ANode, TFormPropNode(AValue.Props[I]), ASource, What, ADepth + 1);
    AddLine(ADepth, '}', What, '', ASource, AValue.Line);
    Exit;
  end;
  if AValue.Kind = vkCollection then
  begin
    if not IsOneOf(Name, ShownCollections) and not (SameText(Name, 'Items') and ((ANode.Kind = ckToolBar) or
      (ANode.Kind = ckMenuBar) or (ANode.Kind = mkChoice))) then
      Exit;
    AddLine(ADepth, AValue.Name + ' = [', What, '', ASource, AValue.Line);
    for var I := 0 to AValue.Items.Count - 1 do
    begin
      var Item := TFormPropNode(AValue.Items[I]);
      AddLine(ADepth + 1, '{', What, '', ASource, Item.Line);
      for var J := 0 to Item.Props.Count - 1 do
        WriteProp(ANode, TFormPropNode(Item.Props[J]), ASource, What + '[' + IntToStr(I) + ']', ADepth + 2);
      AddLine(ADepth + 1, '}', What, '', ASource, Item.Line);
    end;
    AddLine(ADepth, ']', What, '', ASource, AValue.Line);
    Exit;
  end;
  var Text := ValueText(ANode, Name, AValue, ASource);
  if Text <> '' then
    AddLine(ADepth, AValue.Name + ' = ' + Text, What, '', ASource, AValue.Line);
end;

procedure TShotWriter.WriteProps(ANode: TFormTreeNode; const AProps: TArray<TFormTreeProp>; ADepth: Integer);
begin
  var IsForm := ANode = FForm.Source.Tree;
  for var Prop in AProps do
  begin
    if IsForm and IsOneOf(Prop.Name, HiddenFormValues) then
      Continue;
    { a form's place is not the picture's: its size alone }
    if IsForm and SameText(Prop.Name, 'Bounds') and (Prop.Value.Kind = vkTuple) and (Prop.Value.Items.Count = 4) then
    begin
      AddLine(ADepth, 'Width = ' + TFormPropNode(Prop.Value.Items[2]).Value + '  Height = ' +
        TFormPropNode(Prop.Value.Items[3]).Value, ANode.Name + '.Bounds', '', Prop.Source, Prop.Value.Line);
      Continue;
    end;
    if (ANode.Kind = mkAction) and not IsOneOf(Prop.Name, ActionValues) then
      Continue;
    WriteProp(ANode, Prop.Value, Prop.Source, ANode.Name, ADepth);
  end;
end;

procedure TShotWriter.WriteComponent(ANode: TFormTreeNode; ADepth: Integer);
begin
  if not IsDrawn(ANode) then
    Exit;
  { of an action a menu shows its caption, its picture and its keys, whatever it does }
  var TypeName := if Assigned(ANode.FrameSource) then 'TFrame' else if ANode.Kind = mkAction then 'TAction' else ANode.TypeName;
  AddLine(ADepth, FNames[ANode] + ': ' + TypeName + ' {', ANode.Name, ANode.TypeName, ANode.Source, ANode.Line);
  { the frame as its own file has it, then what the form says of it }
  if Assigned(ANode.FrameSource) then
    for var Prop in ANode.FrameSource.Tree.Props do
      if not IsOneOf(Prop.Name, HiddenFormValues) and not SameText(Prop.Name, 'Bounds') and not SameText(Prop.Name, 'Caption') then
        WriteProp(ANode, Prop.Value, Prop.Source, ANode.Name, ADepth + 1);
  WriteProps(ANode, ANode.Props, ADepth + 1);
  for var Child in ANode.Children do
    WriteComponent(Child, ADepth + 1);
  AddLine(ADepth, '}', ANode.Name, ANode.TypeName, ANode.Source, ANode.Line);
end;

function TShotWriter.FormText: string;
begin
  var Tree := FForm.Source.Tree;
  FUsed.Add(Tree.Name);
  NameComponents(Tree);
  AddLine(0, 'format ' + FormFormatVersion, Tree.Name, '', Tree.Source, Tree.Line);
  AddLine(0, 'form ' + Tree.Name + ': ' + FForm.FormClass + ' {', Tree.Name, '', Tree.Source, Tree.Line);
  WriteProps(Tree, Tree.Props, 1);
  for var Child in Tree.Children do
    WriteComponent(Child, 1);
  AddLine(0, '}', Tree.Name, '', Tree.Source, Tree.Line);
  Result := FText.ToString;
end;

{$ENDREGION}

{$REGION 'the request, and lumidesign'}

{ the program's sheet - the project's app.css, else the one beside the form, as the IDE's designer finds it - then the
  form's own }
function StylesOf(const AFacts: TManualFacts; AForm: TManualForm): TArray<string>;
begin
  Result := nil;
  if FileExists(AFacts.ProjectDir + 'app.css') then
    Result := [AFacts.ProjectDir + 'app.css']
  else if FileExists(ExtractFilePath(AForm.FileName) + 'app.css') then
    Result := [ExtractFilePath(AForm.FileName) + 'app.css'];
  var Own := ChangeFileExt(AForm.FileName, '.css');
  if FileExists(Own) and not SameText(ExtractFileName(Own), 'app.css') then
    Result := Result + [Own];
end;

function RequestText(const AFacts: TManualFacts; const ATitle: string; const AShots: TArray<TShot>): string;
begin
  var Root := autofree TJsonObject.Create;
  Root.S['title'] := ATitle;
  var Forms := Root.A['forms'];
  for var Shot in AShots do
  begin
    var Styles := TJsonArray.Create;
    for var FileName in StylesOf(AFacts, Shot.Form) do
      Styles.Add(FileName);
    Forms.Add(JsonObjectOf(['class', Shot.Form.FormClass, 'surface', Shot.Form.Source.Surface, 'file', Shot.Form.FileName,
      'css', Styles, 'out', Shot.PictureFile, 'text', Shot.Text]));
  end;
  Result := Root.ToJSON(False);
end;

function ShotProblem(const AFileName: string; ALine: Integer; const AText: string): TManualDiagnostic;
begin
  Result := Default(TManualDiagnostic);
  Result.FileName := AFileName;
  Result.Line := ALine;
  Result.Column := if ALine > 0 then 1 else 0;
  Result.Severity := 'warning';
  Result.Code := 'LUMI0066';
  Result.Text := AText;
end;

function NoPicture(const AShot: TShot; const AReason: string): TManualDiagnostic;
begin
  Result := ShotProblem(AShot.Form.FileName, AShot.Form.Root.Line, 'no picture of ' + AShot.Form.FormClass + ': ' + AReason);
end;

{ what the picture of a form is without }
function NoteProblem(const AShot: TShot; ALine: Integer; const ACode: string): TManualDiagnostic;
begin
  var From := Default(TShotLine);
  if (ALine >= 1) and (ALine <= Length(AShot.Lines)) then
    From := AShot.Lines[ALine - 1];
  var Reason := if ACode = 'LUMI1001' then 'no design package has ' + From.ComponentClass
    else if ACode = 'program' then From.ComponentClass + ' starts a program of its own'
    else ACode;
  Result := ShotProblem(if From.FileName <> '' then From.FileName else AShot.Form.FileName, From.Line,
    'the picture of ' + AShot.Form.FormClass + ' is without ' + From.What + ' (' + Reason + ')');
end;

{ how many forms the answer has now, -1 there is none (lumidesign is not ready); each new one is taken into AShots }
function TakeAnswers(const AResultFile: string; var AShots: TArray<TShot>; var ADiagnostics: TManualDiagnostics): Integer;
begin
  Result := -1;
  if not FileExists(AResultFile) then
    Exit;
  var Answer: TJsonObject := nil;
  try
    try
      Answer := ParseJsonObject(TFile.ReadAllText(AResultFile, TEncoding.UTF8));
    except
      { it is being replaced }
      on E: Exception do
        Exit;
    end;
    if (Answer = nil) or (Answer.Types['forms'] <> jdtArray) then
      Exit;
    var Forms := Answer.A['forms'];
    Result := Forms.Count;
    for var I := 0 to Forms.Count - 1 do
      for var J := 0 to High(AShots) do
      begin
        if AShots[J].IsAnswered or not SameText(AShots[J].Form.FormClass, Forms.O[I].S['class']) then
          Continue;
        AShots[J].IsAnswered := True;
        AShots[J].IsDrawn := Forms.O[I].B['ok'] and FileExists(AShots[J].PictureFile);
        var Notes := Forms.O[I].A['notes'];
        if AShots[J].IsDrawn then
          for var K := 0 to Notes.Count - 1 do
            ADiagnostics := ADiagnostics + [NoteProblem(AShots[J], Notes.O[K].I['line'], Notes.O[K].S['code'])]
        else
          ADiagnostics := ADiagnostics + [NoPicture(AShots[J], Forms.O[I].S['message'])];
      end;
  finally
    Answer.Free;
  end;
end;

{ lumidesign from the form AFirst on. False: it did not get as far as drawing (AReason) }
function RunDesigner(const ADesigner, ARequestFile, AResultFile: string; AFirst: Integer; var AShots: TArray<TShot>;
  var ADiagnostics: TManualDiagnostics; out AReason: string): Boolean;
begin
  AReason := '';
  System.SysUtils.DeleteFile(AResultFile);
  var Process: THandle := 0;
  try
    Process := StartProcess(ADesigner, ['shot', ARequestFile, '--from=' + IntToStr(AFirst)]);
  except
    on E: EOSError do
    begin
      AReason := E.Message;
      Exit(False);
    end;
  end;

  var Known := -1;
  try
    var Since := GetTickCount64;
    while True do
    begin
      { before the answer is read: what it wrote last is in it }
      var HasEnded := WaitForSingleObject(Process, 100) <> WAIT_TIMEOUT;
      var Count := TakeAnswers(AResultFile, AShots, ADiagnostics);
      if Count > Known then
      begin
        Known := Count;
        Since := GetTickCount64;
      end;
      if HasEnded then
      begin
        var ExitCode: DWORD := 0;
        GetExitCodeProcess(Process, ExitCode);
        AReason := 'lumidesign ended with code ' + IntToStr(ExitCode);
        Break;
      end;
      if GetTickCount64 - Since > (if Known < 0 then StartLimit else FormLimit) then
      begin
        AReason := 'lumidesign did not answer in time';
        Break;
      end;
    end;
  finally
    StopProcess(Process);
  end;
  Result := Known >= 0;
end;

function DrawManualForms(const AFacts: TManualFacts; const AOnlyForms: TArray<string>; const ATitle, ADesigner,
  AWorkDir: string): TManualShots;
begin
  Result := Default(TManualShots);
  var Folder := IncludeTrailingPathDelimiter(AWorkDir);
  var Shots: TArray<TShot> := nil;
  for var Form in AFacts.Forms do
  begin
    if not Form.HasPage or ((Length(AOnlyForms) > 0) and not IsOneOf(Form.FormClass, AOnlyForms)) or
      FileExists(OwnPictureOf(AFacts.ProjectDir, Form.FormClass)) then
      Continue;
    var Writer := autofree TShotWriter.Create(Form);
    var Shot := Default(TShot);
    Shot.Form := Form;
    Shot.Text := Writer.FormText;
    Shot.Lines := Writer.Lines;
    Shot.PictureFile := Folder + Form.FormClass + '.png';
    Shots := Shots + [Shot];
  end;
  if Length(Shots) = 0 then
    Exit;

  ForceDirectories(Folder);
  ClearManualShots(Folder);
  var RequestFile := Folder + 'request.json';
  var Request := RequestText(AFacts, ATitle, Shots);
  if not FileExists(RequestFile) or (TFile.ReadAllText(RequestFile, TEncoding.UTF8) <> Request) then
    TAtomicFile.WriteAllText(RequestFile, Request);

  { a form lumidesign ends at, or never comes back from, is left out and the ones after it are drawn }
  var First := 0;
  while First < Length(Shots) do
  begin
    var Reason: string;
    var IsReady := RunDesigner(ADesigner, RequestFile, Folder + 'result.json', First, Shots, Result.Diagnostics, Reason);
    while (First < Length(Shots)) and Shots[First].IsAnswered do
      Inc(First);
    if First >= Length(Shots) then
      Break;
    if not IsReady then
    begin
      Result.Diagnostics := Result.Diagnostics + [ShotProblem(ExcludeTrailingPathDelimiter(AFacts.ProjectDir), 0,
        'the forms are not drawn: ' + Reason)];
      Break;
    end;
    Result.Diagnostics := Result.Diagnostics + [NoPicture(Shots[First], Reason)];
    Inc(First);
  end;

  for var Shot in Shots do
    if Shot.IsDrawn then
    begin
      var Picture: TManualPicture;
      Picture.FormClass := Shot.Form.FormClass;
      Picture.FileName := Shot.PictureFile;
      Result.Pictures := Result.Pictures + [Picture];
    end;
end;

procedure ClearManualShots(const AWorkDir: string);
begin
  var Folder := IncludeTrailingPathDelimiter(AWorkDir);
  var Found: TSearchRec;
  if FindFirst(Folder + '*', faAnyFile and not faDirectory, Found) <> 0 then
    Exit;
  try
    repeat
      if SameText(Found.Name, 'result.json') or IsOneOf(ExtractFileExt(Found.Name), ['.png', '.bmp']) then
        System.SysUtils.DeleteFile(Folder + Found.Name);
    until FindNext(Found) <> 0;
  finally
    System.SysUtils.FindClose(Found);
  end;
end;

{$ENDREGION}

end.
