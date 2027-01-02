unit LumiManual;

(* The user's manual of the application a project makes, from its form files (docs\design\manual-generator.md).

  Facts: what a form file says is on a screen - its controls, columns, menus, actions, their names and shortcuts -
  read without a class or a running program (System.FormText).
  Texts: what a person or an AI wrote about them, docs\manual\<language>\*.md. A heading that starts with a code span
  names its target: # `TCustomerForm`, ## `SaveButton`; any other ## is a section of its own.
  The lock, docs\manual\manual.lock.json: the facts at the time a text was written, so that a text whose control has
  changed is found.
  The manual: out\manual\ (Markdown) and data\manual\ beside the program (HTML, where TManual of Vcl.Manual opens it).

  Making the manual never writes a text file: only SetManualTexts, RenameManualKey and AddManualPage do, and only the
  sections they are given.

  Only the properties named here leave a form file (Caption, Title, Hint, Placeholder, ShortCut, ReadOnly,
  DisplayLabel, Description, a choice's Items, the names keys are made of). A control's Text, a data set's Rows, an
  address, an SQL statement are never read into a fact, so they reach no output. *)

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Json,
  System.FormText,
  LumiProjectPackages;
{$ENDREGION}

const
  { a target's kind, as the facts and the lock name it }
  mkForm = 'form';
  mkButton = 'button';
  mkInput = 'input';
  mkChoice = 'choice';
  mkCheck = 'check';
  mkGroup = 'group';
  mkGrid = 'grid';
  mkList = 'list';
  mkColumn = 'column';
  mkMenu = 'menu';
  mkMenuItem = 'menuItem';
  mkPopup = 'popup';
  mkAction = 'action';
  { a label: a name for the control beside it, not an entry of the manual }
  mkText = 'text';
  { on the screen, with no element of the manual: in it only when someone wrote about it }
  mkControl = 'control';

  { a form file's component (TFormTreeNode.Kind) is one of the above, or: nothing on the screen; what is on it goes to
    what holds it; and what no other kind says }
  ckNonVisual = 'nonVisual';
  ckContainer = 'container';
  ckToolBar = 'toolBar';
  ckMenuBar = 'menuBar';
  ckActionList = 'actionList';
  ckDecoration = 'decoration';

  { the texts, below the project's folder }
  ManualFolder = 'docs\manual\';
  ManualLockName = 'manual.lock.json';
  { the HTML, below the program's folder }
  ManualHtmlFolder = 'data\manual\';

type
  EManualError = class(Exception);

  { the IDE's open files. OpenText: the text of a file that is changed in an editor or the designer and not saved (False:
    the file's own is read); SaveText: an editor takes a file's new text (False: it is written) }
  TManualOpenText = reference to function(const AFileName: string; out AText: string): Boolean;
  TManualSaveText = reference to function(const AFileName, AText: string): Boolean;

  TManualDiagnostic = record
    FileName: string;
    Line, Column: Integer;
    Severity, Code, Text: string;
    { a text without its target (LUMI0060): its key, and the one it was probably renamed to ('' none) }
    OldKey, RenameKey: string;
  end;
  TManualDiagnostics = TArray<TManualDiagnostic>;

  TFormSource = class;
  TFormTreeNode = class;

  { one thing a text can be about }
  TManualItem = class
  public
    { its key without the form's class: SaveButton, Address.CityEdit, Grid.phone; a form's: '' }
    Key: string;
    { the full keys its text is looked for under, its own first; then the base form's, the frame's class's }
    TextKeys: TArray<string>;
    Kind: string;
    { the control's class, for a message }
    ControlClass: string;
    { its place in the form file that says it }
    FileName: string;
    Line: Integer;
    { the name the form gives it and where that came from: caption, focusControl, position, displayLabel, placeholder,
      hint, action, class }
    LabelText, LabelFrom: string;
    Hint, ShortCutName: string;
    { a data field's own description: shown when nobody wrote a text }
    FieldDescription: string;
    ReadOnly: Boolean;
    { not on the screen as designed: itself or what it is on; HiddenItself: by its own property }
    Hidden, HiddenItself: Boolean;
    { its class is not one the generator knows }
    UnknownClass: Boolean;
    Choices: TArray<string>;
    Handler, HandlerFile: string;
    HandlerLine: Integer;
    { the action it runs: a menu item with one has no key of its own, a button takes its text when it has none }
    Action: TManualItem;
    { an entry of a menu or a tool bar that only stands for its action }
    IsActionEntry: Boolean;
    { an item of a tool bar }
    IsToolItem: Boolean;
    { its columns, menu items, or (a group) the controls in it }
    Children: TObjectList<TManualItem>;
    Node: TFormTreeNode;
    constructor Create;
    destructor Destroy; override;
    function FullKey: string;
  end;

  { a popup menu a form's control opens, and that control }
  TManualPopupUse = record
    Popup, User: TManualItem;
  end;

  TManualForm = class
  public
    FormClass: string;
    { relative to the project's folder, and in full }
    RelativeName, FileName: string;
    { form, dataModule or frame: only a form has a page }
    PageKind: string;
    { left out by .lumiproj "manual"."exclude" }
    Excluded: Boolean;
    { the form itself, its controls below it }
    Root: TManualItem;
    { its own popup menus, and the ones its controls open (another module's too) }
    Popups: TObjectList<TManualItem>;
    PopupUses: TArray<TManualPopupUse>;
    { every target, in the file's order (Root is not in it) }
    Items: TList<TManualItem>;
    Source: TFormSource;
    constructor Create;
    destructor Destroy; override;
    function HasPage: Boolean;
  end;

  { a form file as it was read }
  TFormSource = class
  public
    FileName, RelativeName: string;
    FormClass, BaseClass, RootName: string;
    { a form's: the platform's form class it descends from; TForm with its unit (Vcl.Base.Forms.TForm), there are two }
    Surface: string;
    Node: TFormObjNode;
    Tree: TFormTreeNode;
    Form: TManualForm;
    destructor Destroy; override;
  end;

  TFormTreeProp = record
    Name: string;
    Value: TFormPropNode;
    { the form file that says it: its unit holds the handlers }
    Source: TFormSource;
  end;

  { a form's components with its base forms' and its frames' put in }
  TFormTreeNode = class
  public
    Name, TypeName: string;
    { mkButton ..., ckNonVisual ...; '' its class is not known }
    Kind: string;
    { the file that declares it, the one that changed it last (where a message points) }
    DeclaredIn, Source: TFormSource;
    Line: Integer;
    Props: TArray<TFormTreeProp>;
    Children: TList<TFormTreeNode>;
    { a frame placed on a form: its class's file; and in what such a frame brings: that frame }
    FrameSource: TFormSource;
    Frame: TFormTreeNode;
    Item: TManualItem;
    constructor Create;
    destructor Destroy; override;
    function Find(const AName: string; AFrame: TFormTreeNode): TFormTreeNode;
    function Prop(const AName: string): TFormPropNode;
    function PropSource(const AName: string): TFormSource;
    procedure SetProp(AValue: TFormPropNode; ASource: TFormSource);
    { a text property's value ('' none, or not a text), a name's }
    function Text(const AName: string): string;
    function Ident(const AName: string): string;
  end;

  TManualFacts = class
  public
    ProjectDir: string;
    Forms: TObjectList<TManualForm>;
    Diagnostics: TManualDiagnostics;
    { the classes of form files that could not be read: their texts are not without a target }
    BrokenClasses: TArray<string>;
    constructor Create;
    destructor Destroy; override;
    { .lumiproj "manual"."order", then the main source's CreateForm order, then by name }
    procedure Arrange(const AOrder, AExclude: TArray<string>; const AMainSource: string);
    function FindForm(const AFormClass: string): TManualForm;
    { a target by its full key, nil none }
    function FindTarget(const AFullKey: string): TManualItem;
  private
    FSources: TObjectList<TFormSource>;
    FTargets: TDictionary<string, TManualItem>;
    procedure IndexTargets;
  end;

  { what is known of a target when its text is written }
  TManualLockFacts = record
    Kind, LabelText, ShortCutName, Hint: string;
    ReadOnly: Boolean;
    Choices: TArray<string>;
  end;

  TManualLockEntry = class
  public
    Facts: TManualLockFacts;
    TextHash: string;
    { set's: ai or human; draft until a person accepts it }
    Origin, State: string;
  end;

  { a heading of a text file and what is below it }
  TManualSection = record
    { the target's key without the form's class; '' a section of its own (Title its heading), or the form's own text }
    Key: string;
    IsForm: Boolean;
    { the name the manual shows instead of the form's }
    LabelText: string;
    Title: string;
    { its lines in the file, from 0: the heading, the first and the one after the last of its body }
    HeadLine, BodyStart, BodyEnd: Integer;
    { the body: LF line ends, no blank line around it }
    Body: string;
    { the first of its key in its language: the one that is used }
    IsUsed: Boolean;
  end;

  { a file's lines with their own line ends: an edit leaves the others as they are, to the byte }
  TManualTextFile = class
  public
    FileName, Language: string;
    HasBom: Boolean;
    LineText, LineEnds: TArray<string>;
    { the form's class; '' a page of its own }
    FormClass: string;
    { a page's title }
    Title: string;
    Sections: TArray<TManualSection>;
    { not blank text above the form's heading: its first line, -1 none }
    TextAbove: Integer;
    procedure SetContent(const AText: string);
    procedure ReadSections;
    function Content: string;
    function LineEnd: string;
    procedure Save(const ASaveText: TManualSaveText);
    function IndexOf(const AKey: string): Integer;
    function FullKeyOf(ASection: Integer): string;
  end;

  TManualTexts = class
  public
    ProjectDir: string;
    { the language folders of docs\manual }
    Languages: TArray<string>;
    Files: TObjectList<TManualTextFile>;
    { "language/TForm.Key" and what the lock says }
    LockEntries: TObjectDictionary<string, TManualLockEntry>;
    { a text, the lock or a word file could not be read: nothing is written then }
    Broken: Boolean;
    Diagnostics: TManualDiagnostics;
    SaveText: TManualSaveText;
    constructor Create;
    destructor Destroy; override;
    function FileOf(const ALanguage, AFormClass: string): TManualTextFile;
    { the text of a target in a language: the first of its keys that has a section with a text (else with a name only) }
    function FindText(const ALanguage: string; AItem: TManualItem; out AFile: TManualTextFile; out ASection: Integer): Boolean;
    { missing, ok, stale (the target changed since), draft (an AI's, not accepted) }
    function StateOf(const AFacts: TManualFacts; const ALanguage: string; AItem: TManualItem): string;
    procedure SaveLock;
  private
    { "language/TForm.Key" in small letters: the file and the section }
    FIndex: TDictionary<string, Int64>;
    procedure IndexSections;
    procedure ReadLock;
    function LockText: string;
  end;

  { a form's picture that was drawn: a file to copy }
  TManualPicture = record
    FormClass, FileName: string;
  end;

  TManualOptions = record
    { .lumiproj "manual" }
    Languages: TArray<string>;
    RequireText: Boolean;
    { the forms are drawn (LumiManualShot) }
    Screenshots: Boolean;
    { the index page's title }
    Title: string;
    { --lang, --form: only these ([] all) }
    OnlyLanguages, OnlyForms: TArray<string>;
    { where the pages go: out\manual\ }
    MarkdownDir: string;
    { where the HTML goes, the program's data\manual\ ('' none) }
    HtmlDir: string;
    { a manual made while packaging leaves the sources alone }
    KeepLock: Boolean;
    { the pictures drawn; docs\manual\images\<form's class>.png is shown instead of one }
    Pictures: TArray<TManualPicture>;
    { also the hints a build does not give (LUMI0062, LUMI0063) }
    AllHints: Boolean;
  end;

  TManualResult = record
    { the first language's index page: the HTML when it is made }
    IndexFile, MarkdownDir, HtmlDir: string;
    Pages, Missing, Stale, Orphans, Drafts: Integer;
    { the files written }
    Files: TArray<string>;
    { files of the HTML folder that the manual would write but did not make: somebody's own, left as they are }
    KeptFiles: TArray<string>;
  end;

  { one text for SetManualTexts: Base the hash of the text it was made from ('' the target has none) }
  TManualTextItem = record
    Key, Text, LabelText, Base, Origin: string;
    HasText: Boolean;
  end;

  TManualSetResult = record
    { written, conflict, unknown, invalid }
    Key, Status: string;
    { the hash of the text that is there now; a conflict's text itself }
    TextHash, Current: string;
    { why it is invalid }
    Reason: string;
  end;

{ the facts of every form file in APaths. ASchema: out\formschema.json (nil none), what the classes of the project
  descend from }
function LoadManualFacts(const AProjectDir: string; const APaths: TArray<string>; ASchema: TJsonObject;
  const AOpenText: TManualOpenText = nil): TManualFacts;
{ the facts as a project has them (its .lumiproj): its unit folders, "manual"'s order and exclude, its main source.
  ASchemaFile: the last build's formschema.json, read when it is there - it says what the project's own classes descend
  from; without it their sources do }
function LoadProjectFacts(const AProjectDir: string; AProject: TJsonObject; const ASchemaFile: string;
  const AOpenText: TManualOpenText = nil): TManualFacts;
{ the project's settings: the title (AProjectName when it has none), "manual"'s languages, requireText and screenshots }
function ManualOptionsOf(AProject: TJsonObject; const AProjectName: string): TManualOptions;
function LoadManualTexts(const AProjectDir: string; const AOpenText: TManualOpenText = nil;
  const ASaveText: TManualSaveText = nil): TManualTexts;
{ the author's own picture of a form: it is shown, and none is drawn }
function OwnPictureOf(const AProjectDir, AFormClass: string): string;
{ the languages a manual is made in: the project's, else the folders of docs\manual, else the captions' }
function ManualLanguages(const AFacts: TManualFacts; const ATexts: TManualTexts; const AOptions: TManualOptions): TArray<string>;
{ what is wrong with the texts and the names (nothing is written) }
function CheckManual(const AFacts: TManualFacts; const ATexts: TManualTexts; const AOptions: TManualOptions): TManualDiagnostics;
{ the pages the manual makes, by the names a link in docs\manual\<language>\ gives them: a form's page needs no text file,
  the index and the shortcuts have none }
function ManualPageFiles(const AFacts: TManualFacts; const ATexts: TManualTexts; const AOptions: TManualOptions): TArray<string>;
{ the pages, Markdown and HTML; the lock follows the texts, the texts are not touched }
function WriteManual(const AOptions: TManualOptions; const AFacts: TManualFacts; const ATexts: TManualTexts): TManualResult;
{ the facts and the state of each text as JSON }
function ManualFactsJson(const AProjectName: string; const AFacts: TManualFacts; const ATexts: TManualTexts;
  const ALanguages, AForms: TArray<string>; AMissingOnly: Boolean): string;
{ a language's texts of the forms' targets (AForm: one form's): key, text, label, hash, state (orphan: no such target),
  source }
function ManualTextsJson(const AFacts: TManualFacts; const ATexts: TManualTexts; const ALanguage, AForm: string): TJsonArray;

{ texts from JSON: key, text, label, base, source }
function ManualTextItemsOf(AEntries: TJsonArray): TArray<TManualTextItem>;
function SetManualTexts(const AFacts: TManualFacts; const ATexts: TManualTexts; const ALanguage: string;
  const AItems: TArray<TManualTextItem>): TArray<TManualSetResult>;
{ what became of them, as JSON }
function ManualResultsJson(const AResults: TArray<TManualSetResult>): TJsonArray;
{ the texts of AKeys are right for what their targets are now. The keys that have no target or no text }
function AcceptManualTexts(const AFacts: TManualFacts; const ATexts: TManualTexts; const ALanguages, AKeys: TArray<string>;
  out ACount: Integer): TArray<string>;
{ a target's new name in every language's headings and in the lock (what is below it too: Grid, Grid.phone); the
  headings changed }
function RenameManualKey(const ATexts: TManualTexts; const AOldKey, ANewKey: string): Integer;
{ a form's text file with an empty section for each item without a text; the file }
function AddManualPage(const AFacts: TManualFacts; const ATexts: TManualTexts; const ALanguage, AFormClass: string): string;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.AtomicFile,
  System.Hash.NonCrypto.FNV,
  System.Markdown;
{$ENDREGION}

{$embedstr ManualStyle 'manual.css'}

{$REGION 'small helpers'}

function NewDiagnostic(const AFileName: string; ALine, AColumn: Integer; const ASeverity, ACode, AText: string): TManualDiagnostic;
begin
  Result := Default(TManualDiagnostic);
  Result.FileName := AFileName;
  Result.Line := ALine;
  Result.Column := AColumn;
  Result.Severity := ASeverity;
  Result.Code := ACode;
  Result.Text := AText;
end;

function InList(const AText: string; const AList: TArray<string>): Boolean;
begin
  Result := False;
  for var Entry in AList do
    if SameText(Entry, AText) then
      Exit(True);
end;

function IsNameChar(ACharacter: Char): Boolean;
begin
  Result := CharInSet(ACharacter, ['A'..'Z', 'a'..'z', '0'..'9', '_']) or (Ord(ACharacter) > 127);
end;

{ a UTF-8 file as text without its BOM; False when its bytes are not UTF-8 (written back they would change) }
function ReadUtf8(const AFileName: string; out AText: string; out AHasBom: Boolean): Boolean;
begin
  var Bytes := TFile.ReadAllBytes(AFileName);
  AHasBom := (Length(Bytes) >= 3) and (Bytes[0] = $EF) and (Bytes[1] = $BB) and (Bytes[2] = $BF);
  if AHasBom then
    Delete(Bytes, 0, 3);
  AText := TEncoding.UTF8.GetString(Bytes);

  var Again := TEncoding.UTF8.GetBytes(AText);
  Result := Length(Again) = Length(Bytes);
  if Result and (Length(Bytes) > 0) then
    Result := CompareMem(@Again[0], @Bytes[0], Length(Bytes));
end;

function HasContent(const AFileName: string; const ABytes: TBytes): Boolean;
begin
  if not FileExists(AFileName) then
    Exit(False);
  var Existing := TFile.ReadAllBytes(AFileName);
  Result := (Length(Existing) = Length(ABytes)) and ((Length(ABytes) = 0) or CompareMem(@Existing[0], @ABytes[0], Length(ABytes)));
end;

{ a project's file, as an editor has it when it is open there and changed }
function ReadSource(const AFileName: string; const AOpenText: TManualOpenText; out AText: string; out AHasBom: Boolean): Boolean;
begin
  AHasBom := False;
  if Assigned(AOpenText) and AOpenText(AFileName, AText) then
    Exit(True);
  Result := ReadUtf8(AFileName, AText, AHasBom);
end;

{ written only when it is something else: a manual made again leaves its files as they are }
procedure WriteChanged(const AFileName, AText: string);
begin
  var Bytes := TEncoding.UTF8.GetBytes(AText);
  if not HasContent(AFileName, Bytes) then
    TAtomicFile.WriteAllBytes(AFileName, Bytes);
end;

{ the files (or folders) of AFolder that match, sorted by name: the same order on every machine }
function EntriesOf(const AFolder, APattern: string; AFolders: Boolean): TArray<string>;
begin
  Result := nil;
  var Names := autofree TStringList.Create;
  Names.CaseSensitive := True;
  Names.UseLocale := False;
  var Found: TSearchRec;
  if FindFirst(IncludeTrailingPathDelimiter(AFolder) + APattern, faAnyFile, Found) <> 0 then
    Exit;
  try
    repeat
      if (Found.Name <> '.') and (Found.Name <> '..') and (((Found.Attr and faDirectory) <> 0) = AFolders) then
        Names.Add(Found.Name);
    until FindNext(Found) <> 0;
  finally
    FindClose(Found);
  end;
  Names.Sort;
  for var Name in Names do
    Result := Result + [Name];
end;

{ AFileName as the project names it: src/MainForm.form }
function RelativeTo(const AFolder, AFileName: string): string;
begin
  Result := ExtractRelativePath(IncludeTrailingPathDelimiter(AFolder), AFileName).Replace('\', '/');
end;

{ a caption as it is read: no accelerator ("(&F)", "&File", "&&" is a &) - Vcl.Help.Map's rule -, no line break, no
  "..." or ":" at its end }
function PlainCaption(const ACaption: string): string;
begin
  Result := ACaption.Replace(#13, ' ').Replace(#10, ' ').Replace(#9, ' ');
  var At := Pos('(&', Result);
  while At > 0 do
  begin
    if (Length(Result) < At + 3) or (Result[At + 3] <> ')') then
      Break;
    var From := if (At > 1) and (Result[At - 1] = ' ') then At - 1 else At;
    Delete(Result, From, At + 4 - From);
    At := Pos('(&', Result);
  end;
  Result := Result.Replace('&&', #1).Replace('&', '').Replace(#1, '&');

  repeat
    Result := Trim(Result);
    var Before := Length(Result);
    if Result.EndsWith('...') then
      SetLength(Result, Before - 3)
    else if Result.EndsWith(':') or Result.EndsWith(#$2026) then
      SetLength(Result, Before - 1);
    if Length(Result) = Before then
      Break;
  until False;
end;

{ 'short|long': the part a manual shows, and the short one (a name) }
function LongHint(const AHint: string): string;
begin
  var Bar := Pos('|', AHint);
  Result := Trim(if Bar > 0 then Copy(AHint, Bar + 1, MaxInt) else AHint);
  if (Result = '') and (Bar > 0) then
    Result := Trim(Copy(AHint, 1, Bar - 1));
end;

function ShortHint(const AHint: string): string;
begin
  var Bar := Pos('|', AHint);
  Result := PlainCaption(if Bar > 1 then Copy(AHint, 1, Bar - 1) else AHint.Replace('|', ''));
end;

type
  TKeyName = record
    KeyCode: Integer;
    Name: string;
  end;

const
  { the names a menu shows (Vcl.Menus.ShortCutToText) }
  KeyNames: array[0..24] of TKeyName = ((KeyCode: $08; Name: 'BkSp'), (KeyCode: $09; Name: 'Tab'),
    (KeyCode: $0D; Name: 'Enter'), (KeyCode: $1B; Name: 'Esc'), (KeyCode: $20; Name: 'Space'), (KeyCode: $21; Name: 'PgUp'),
    (KeyCode: $22; Name: 'PgDn'), (KeyCode: $23; Name: 'End'), (KeyCode: $24; Name: 'Home'), (KeyCode: $25; Name: 'Left'),
    (KeyCode: $26; Name: 'Up'), (KeyCode: $27; Name: 'Right'), (KeyCode: $28; Name: 'Down'), (KeyCode: $2D; Name: 'Ins'),
    (KeyCode: $2E; Name: 'Del'), (KeyCode: $6B; Name: 'Num +'), (KeyCode: $6D; Name: 'Num -'), (KeyCode: $6A; Name: 'Num *'),
    (KeyCode: $6F; Name: 'Num /'), (KeyCode: $BB; Name: '+'), (KeyCode: $BD; Name: '-'), (KeyCode: $BC; Name: ','),
    (KeyCode: $BE; Name: '.'), (KeyCode: $BF; Name: '/'), (KeyCode: $BA; Name: ';'));

function ShortCutText(AShortCut: Integer): string;
begin
  var KeyCode := AShortCut and $FF;
  Result := '';
  for var Entry in KeyNames do
    if Entry.KeyCode = KeyCode then
      Result := Entry.Name;
  if Result = '' then
    case KeyCode of
      Ord('0')..Ord('9'), Ord('A')..Ord('Z'): Result := Char(KeyCode);
      $70..$87: Result := 'F' + IntToStr(KeyCode - $6F);
      $60..$69: Result := 'Num ' + IntToStr(KeyCode - $60);
    else
      Exit('');
    end;
  Result := (if AShortCut and $2000 <> 0 then 'Shift+' else '') + (if AShortCut and $4000 <> 0 then 'Ctrl+' else '') +
    (if AShortCut and $8000 <> 0 then 'Alt+' else '') + Result;
end;

{$ENDREGION}

{$REGION 'the model'}

constructor TManualItem.Create;
begin
  inherited Create;
  Children := TObjectList<TManualItem>.Create(True);
end;

destructor TManualItem.Destroy;
begin
  Children.Free;
  inherited Destroy;
end;

function TManualItem.FullKey: string;
begin
  Result := if Length(TextKeys) > 0 then TextKeys[0] else '';
end;

constructor TManualForm.Create;
begin
  inherited Create;
  Root := TManualItem.Create;
  Popups := TObjectList<TManualItem>.Create(True);
  Items := TList<TManualItem>.Create;
end;

destructor TManualForm.Destroy;
begin
  Items.Free;
  Popups.Free;
  Root.Free;
  inherited Destroy;
end;

function TManualForm.HasPage: Boolean;
begin
  Result := (PageKind = 'form') and not Excluded;
end;

destructor TFormSource.Destroy;
begin
  Tree.Free;
  Node.Free;
  inherited Destroy;
end;

constructor TFormTreeNode.Create;
begin
  inherited Create;
  Children := TList<TFormTreeNode>.Create;
end;

destructor TFormTreeNode.Destroy;
begin
  for var Child in Children do
    Child.Free;
  Children.Free;
  inherited Destroy;
end;

{ below this node: the component AName that is the form's own (AFrame nil) or that frame's }
function TFormTreeNode.Find(const AName: string; AFrame: TFormTreeNode): TFormTreeNode;
begin
  Result := nil;
  for var Child in Children do
  begin
    if (Child.Frame = AFrame) and SameText(Child.Name, AName) then
      Exit(Child);
    Result := Child.Find(AName, AFrame);
    if Assigned(Result) then
      Exit;
  end;
end;

function TFormTreeNode.Prop(const AName: string): TFormPropNode;
begin
  Result := nil;
  for var Entry in Props do
    if SameText(Entry.Name, AName) then
      Exit(Entry.Value);
end;

function TFormTreeNode.PropSource(const AName: string): TFormSource;
begin
  Result := nil;
  for var Entry in Props do
    if SameText(Entry.Name, AName) then
      Exit(Entry.Source);
end;

{ a derived form's value over its base's: at the end, so that its Left counts after the base's Bounds }
procedure TFormTreeNode.SetProp(AValue: TFormPropNode; ASource: TFormSource);
begin
  for var I := High(Props) downto 0 do
    if SameText(Props[I].Name, AValue.Name) then
      Delete(Props, I, 1);
  var Entry := Default(TFormTreeProp);
  Entry.Name := AValue.Name;
  Entry.Value := AValue;
  Entry.Source := ASource;
  Props := Props + [Entry];
end;

function NodeText(ANode: TFormPropNode): string;
begin
  Result := if Assigned(ANode) and (ANode.Kind = vkString) then ANode.Value else '';
end;

function NodeIdent(ANode: TFormPropNode): string;
begin
  Result := if Assigned(ANode) and (ANode.Kind = vkIdent) then ANode.Value else '';
end;

function TFormTreeNode.Text(const AName: string): string;
begin
  Result := NodeText(Prop(AName));
end;

function TFormTreeNode.Ident(const AName: string): string;
begin
  Result := NodeIdent(Prop(AName));
end;

{ a property of a collection's item }
function ItemProp(AItem: TFormPropNode; const AName: string): TFormPropNode;
begin
  Result := nil;
  for var I := 0 to AItem.Props.Count - 1 do
    if SameText(TFormPropNode(AItem.Props[I]).Name, AName) then
      Exit(TFormPropNode(AItem.Props[I]));
end;

constructor TManualFacts.Create;
begin
  inherited Create;
  Forms := TObjectList<TManualForm>.Create(True);
  FSources := TObjectList<TFormSource>.Create(True);
  FTargets := TDictionary<string, TManualItem>.Create;
end;

destructor TManualFacts.Destroy;
begin
  FTargets.Free;
  Forms.Free;
  FSources.Free;
  inherited Destroy;
end;

function TManualFacts.FindForm(const AFormClass: string): TManualForm;
begin
  Result := nil;
  for var Form in Forms do
    if SameText(Form.FormClass, AFormClass) then
      Exit(Form);
end;

function TManualFacts.FindTarget(const AFullKey: string): TManualItem;
begin
  if not FTargets.TryGetValue(LowerCase(AFullKey), Result) then
    Result := nil;
end;

procedure TManualFacts.IndexTargets;
begin
  FTargets.Clear;
  for var Form in Forms do
  begin
    FTargets.AddOrSetValue(LowerCase(Form.FormClass), Form.Root);
    for var Item in Form.Items do
      FTargets.AddOrSetValue(LowerCase(Item.FullKey), Item);
  end;
end;

procedure TManualFacts.Arrange(const AOrder, AExclude: TArray<string>; const AMainSource: string);
begin
  { Application.CreateForm(TMainForm, MainForm): the order the program makes them in }
  var Wanted := AOrder;
  var Lower := LowerCase(AMainSource);
  var At := Pos('createform(', Lower);
  while At > 0 do
  begin
    Inc(At, Length('createform('));
    var Finish := At;
    while (Finish <= Length(AMainSource)) and not CharInSet(AMainSource[Finish], [',', ')']) do
      Inc(Finish);
    Wanted := Wanted + [Trim(Copy(AMainSource, At, Finish - At))];
    At := Pos('createform(', Lower, Finish);
  end;

  var Places := autofree TStringList.Create;
  Places.CaseSensitive := True;
  Places.UseLocale := False;
  for var Form in Forms do
  begin
    Form.Excluded := InList(Form.FormClass, AExclude);
    var Place := Length(Wanted);
    for var I := High(Wanted) downto 0 do
      if SameText(Wanted[I], Form.FormClass) then
        Place := I;
    Places.AddObject(Format('%.6d ', [Place]) + UpperCase(Form.FormClass), Form);
  end;
  Places.Sort;

  Forms.OwnsObjects := False;
  Forms.Clear;
  Forms.OwnsObjects := True;
  for var I := 0 to Places.Count - 1 do
    Forms.Add(TManualForm(Places.Objects[I]));
end;

{$ENDREGION}

{$REGION 'facts'}

type
  TClassKind = record
    Kind, Classes: string;
  end;

const
  { a class not here is looked up by what it descends from: the TCustom.. classes stand for those }
  ClassKinds: array[0..15] of TClassKind = (
    (Kind: mkButton; Classes: 'TButton TCustomButton TSpeedButton TCustomSpeedButton TBitBtn TSplitButton TToolButton ' +
      'TToggleButton TLinkLabel TCustomLinkLabel TTitleBarButton TDropDownButton TCustomDropDownButton TListButton ' +
      'TLottieButton'),
    (Kind: mkInput; Classes: 'TEdit TCustomEdit TMemo TCustomMemo TMaskEdit TCustomMaskEdit TSpinEdit TDateTimePicker ' +
      'TMonthCalendar TSearchBox TButtonEdit TPasswordEdit TSlider TStepper TRating TTagEdit TColorButton ' +
      'TValueListEditor TTextEditor TCodeEditor TDBEdit TDBMemo TDBMaskEdit TDBButtonEdit TDBSpinEdit ' +
      'TDBDateTimePicker TDBMonthCalendar TDBSlider TDBRating TDBColorButton TDBTextEditor'),
    (Kind: mkChoice; Classes: 'TComboBox TCustomComboBox TRadioGroup TCustomRadioGroup TRadioButtonGroup TCheckGroup ' +
      'TSegmentedButton TDBComboBox TDBLookupCombo TDBComboEdit TDBRadioGroup TShellTreeComboBox'),
    (Kind: mkCheck; Classes: 'TCheckBox TCustomCheckBox TRadioButton TSwitch TDBCheckBox TDBSwitch TDBRadioButton'),
    (Kind: mkGroup; Classes: 'TGroupBox TCustomGroupBox TPageTabSheet TTabSheet'),
    (Kind: mkGrid; Classes: 'TGrid TCustomGrid TDBGrid TCustomDBGrid TPivotGrid TCustomVerticalGrid'),
    (Kind: mkList; Classes: 'TListView TCustomListView TTreeView TCustomTreeView TListBox TCustomListBox TDBListBox ' +
      'TDBListView TDBTreeView TShellTreeView TShellListView'),
    (Kind: mkPopup; Classes: 'TPopupMenu'),
    (Kind: mkAction; Classes: 'TAction TBasicAction TContainedAction TCustomAction'),
    (Kind: mkText; Classes: 'TLabel TCustomLabel TFieldHeading'),
    (Kind: ckContainer; Classes: 'TPanel TCustomPanel TScrollBox TTitleBar TSplitter TPageControl TTabControl ' +
      'TFieldPanel TFieldBox TCustomTabControl TFlowPanel TCustomFlowPanel TGridPanel TCustomGridPanel TFrame TWinFrame TDockHost TDockPanel ' +
      'TBarContainer TWorkbench TCustomContainer'),
    (Kind: ckToolBar; Classes: 'TToolBar'),
    (Kind: ckMenuBar; Classes: 'TMenuBar'),
    (Kind: ckActionList; Classes: 'TActionList TCustomActionList'),
    (Kind: ckDecoration; Classes: 'TImage TImageBox TShape TBevel TDivider TProgressBar TStatusBar TCustomStatusBar ' +
      'TEditorStatusBar TScrollBar TPaintBox TDBText TDBImage TBarcode TDBBarcode'),
    (Kind: ckNonVisual; Classes: 'TTimer TDataSource TImageList TDataSet TMemoryTable TMemTable TQuery TTable TDatabase TMapper ' +
      'TRestConnection TRestDataSet TPrintDialog TTaskDialog TDialog TFormScript TDBPivotLink TTrayIcon ' +
      'TTextEditorMacroRecorder THighlighterLibrary TField'));

type
  TPlace = record
    IsKnown: Boolean;
    Left, Top, Width, Height: Integer;
    HasWidth: Boolean;
  end;

  { where a procedure's body is: a unit's lines, read once }
  TUnitText = class
  public
    FileName: string;
    Lines: TStringList;
    destructor Destroy; override;
  end;

  TFactsReader = class
  public
    Facts: TManualFacts;
    Schema: TJsonObject;
    OpenText: TManualOpenText;
    Kinds: TDictionary<string, string>;
    Units: TObjectList<TUnitText>;
    { what the project's sources declare: TMyEdit = class(TEdit) }
    Ancestors: TDictionary<string, string>;
    { TMainForm = class(TForm): the unit that TForm is of }
    FormUnits: TDictionary<string, string>;
    constructor Create;
    destructor Destroy; override;
    procedure ReadUnits(const AFolder: string);
    procedure ReadForms(const AFolder: string);
    function SourceOf(const AClass: string): TFormSource;
    function ParentOf(const AClass: string): string;
    { a class's kind by it or the first of its ancestors that has one; '' none }
    function KindOf(const AClass: string): string;
    function DescendsFrom(const AClass: string; const AAncestors: TArray<string>): Boolean;

    procedure MergeProps(ANode: TFormTreeNode; AProps: TList; ASource: TFormSource);
    procedure MergeChildren(ARoot, AInto: TFormTreeNode; ANode: TFormObjNode; ASource: TFormSource; ADepth: Integer);
    function BuildTree(ASource: TFormSource; ADepth: Integer): TFormTreeNode;

    { a full key for each class the node's text can be with }
    function KeysOf(AForm: TManualForm; ANode: TFormTreeNode): TArray<string>;
    function NewItem(AForm: TManualForm; ANode: TFormTreeNode; const AKind: string): TManualItem;
    procedure SetHandler(AItem: TManualItem; AValue: TFormPropNode; ASource: TFormSource);
    procedure ReadControls(AForm: TManualForm; ANode: TFormTreeNode; AHolder: TManualItem; AHidden, AInActionList: Boolean);
    function EntryKey(AItem: TFormPropNode; const ANames: array of string): string;
    procedure ReadEntries(AForm: TManualForm; ANode: TFormTreeNode; AOwner, AInto: TManualItem; ACollection: TFormPropNode;
      ASource: TFormSource; const AKind: string; AUsed: TStringList);
    { AReference (a component's name, Module.Name) as ANode's form sees it }
    function Refer(AForm: TManualForm; ANode: TFormTreeNode; const AReference: string): TFormTreeNode;
    procedure ResolveActions(AForm: TManualForm);
    procedure ResolveFields(AForm: TManualForm);
    procedure ResolveNames(AForm: TManualForm);
    procedure ResolvePopups(AForm: TManualForm);
    procedure DecidePageKinds;
    function SurfaceOf(const AFormClass: string): string;
    procedure Run(const AProjectDir: string; const APaths: TArray<string>);
  end;

destructor TUnitText.Destroy;
begin
  Lines.Free;
  inherited Destroy;
end;

constructor TFactsReader.Create;
begin
  inherited Create;
  Kinds := TDictionary<string, string>.Create;
  Units := TObjectList<TUnitText>.Create(True);
  Ancestors := TDictionary<string, string>.Create;
  FormUnits := TDictionary<string, string>.Create;
  for var Entry in ClassKinds do
    for var ClassName_ in Entry.Classes.Split([' '], TStringSplitOptions.ExcludeEmpty) do
      Kinds.AddOrSetValue(LowerCase(ClassName_), Entry.Kind);
end;

destructor TFactsReader.Destroy;
begin
  FormUnits.Free;
  Ancestors.Free;
  Units.Free;
  Kinds.Free;
  inherited Destroy;
end;

{ the unit a bare TForm is of in a unit: the last one of its uses clause that has a TForm }
function FormUnitIn(ALines: TStrings): string;
begin
  Result := 'Vcl.Forms';
  for var Line in ALines do
  begin
    if SameText(Trim(Line), 'type') or SameText(Trim(Line), 'implementation') then
      Break;
    for var Name in Line.Split([' ', ',', ';']) do
      if SameText(Name, 'Vcl.Forms') then
        Result := 'Vcl.Forms'
      { Vcl.WinForms has Vcl.Base.Forms' names }
      else if SameText(Name, 'Vcl.Base.Forms') or SameText(Name, 'Vcl.WinForms') then
        Result := 'Vcl.Base.Forms';
  end;
end;

{ the project's units: where a handler is, and what a class of the project descends from when it was not built yet }
procedure TFactsReader.ReadUnits(const AFolder: string);
begin
  for var Name in EntriesOf(AFolder, '*.pas', False) do
  begin
    var Unit_ := TUnitText.Create;
    Units.Add(Unit_);
    Unit_.FileName := IncludeTrailingPathDelimiter(AFolder) + Name;
    Unit_.Lines := TStringList.Create;
    var Text: string;
    var HasBom: Boolean;
    ReadSource(Unit_.FileName, OpenText, Text, HasBom);
    Unit_.Lines.Text := Text;

    for var Line in Unit_.Lines do
    begin
      var Equal := Pos('=', Line);
      if (Equal < 2) or (Pos('class', Line) = 0) then
        Continue;
      var Declared := Trim(Copy(Line, 1, Equal - 1));
      var Rest := Trim(Copy(Line, Equal + 1, MaxInt));
      if (Declared = '') or (Pos(' ', Declared) > 0) or not Rest.StartsWith('class', True) then
        Continue;
      Rest := Trim(Copy(Rest, 6, MaxInt));
      if not Rest.StartsWith('(') then
        Continue;
      var Finish := 2;
      while (Finish <= Length(Rest)) and (IsNameChar(Rest[Finish]) or (Rest[Finish] = '.')) do
        Inc(Finish);
      var Ancestor := Copy(Rest, 2, Finish - 2);
      var AncestorUnit := Copy(Ancestor, 1, Ancestor.LastIndexOf('.'));
      Ancestor := Copy(Ancestor, Ancestor.LastIndexOf('.') + 2, MaxInt);
      if (Ancestor <> '') and not SameText(Ancestor, Declared) and not Ancestors.ContainsKey(LowerCase(Declared)) then
      begin
        Ancestors.Add(LowerCase(Declared), Ancestor);
        if SameText(Ancestor, 'TForm') then
          FormUnits.Add(LowerCase(Declared), if AncestorUnit <> '' then AncestorUnit else FormUnitIn(Unit_.Lines));
      end;
    end;
  end;
end;

procedure TFactsReader.ReadForms(const AFolder: string);
begin
  for var Name in EntriesOf(AFolder, '*.form', False) do
  begin
    var FileName := IncludeTrailingPathDelimiter(AFolder) + Name;
    var Text: string;
    var HasBom: Boolean;
    if not ReadSource(FileName, OpenText, Text, HasBom) then
    begin
      Facts.Diagnostics := Facts.Diagnostics + [NewDiagnostic(FileName, 1, 1, 'warning', 'LUMI0065',
        'the form file is not UTF-8: it is left out of the manual')];
      Continue;
    end;

    var Parser := autofree TFormTextParser.Create;
    Parser.FileName := FileName;
    var Root := Parser.Parse(Text);
    if (Length(Parser.Diags) > 0) or (Root = nil) or (Root.TypeName = '') then
    begin
      { the parser's message can quote the file (found "..."): only its code and its place leave it }
      var First := if Length(Parser.Diags) > 0 then Parser.Diags[0] else Default(TFormDiagnostic);
      Facts.Diagnostics := Facts.Diagnostics + [NewDiagnostic(FileName, First.Line, First.Col, 'warning', 'LUMI0065',
        'the form file has a syntax error (' + First.Code + '): it is left out of the manual')];
      if Assigned(Root) and (Root.TypeName <> '') then
        Facts.BrokenClasses := Facts.BrokenClasses + [Root.TypeName];
      Root.Free;
      Continue;
    end;
    if Assigned(SourceOf(Root.TypeName)) then
    begin
      Root.Free;
      Continue;
    end;

    var Source := TFormSource.Create;
    Facts.FSources.Add(Source);
    Source.FileName := FileName;
    Source.RelativeName := RelativeTo(Facts.ProjectDir, FileName);
    Source.FormClass := Root.TypeName;
    Source.BaseClass := Root.BaseTypeName;
    Source.RootName := Root.Name;
    Source.Node := Root;
  end;
end;

function TFactsReader.SourceOf(const AClass: string): TFormSource;
begin
  Result := nil;
  for var Source in Facts.FSources do
    if SameText(Source.FormClass, AClass) then
      Exit(Source);
end;

function TFactsReader.ParentOf(const AClass: string): string;
begin
  Result := '';
  if Assigned(Schema) and (Schema.Types['classes'] = jdtObject) and (Schema.O['classes'].Types[AClass] = jdtObject) then
    Result := Schema.O['classes'].O[AClass].S['parent'];
  if (Result = '') and not Ancestors.TryGetValue(LowerCase(AClass), Result) then
    Result := '';
  if Result = '' then
  begin
    var Source := SourceOf(AClass);
    if Assigned(Source) then
      Result := Source.BaseClass;
  end;
end;

function TFactsReader.KindOf(const AClass: string): string;
begin
  var Current := AClass;
  for var I := 1 to 40 do
  begin
    if Current = '' then
      Break;
    if Kinds.TryGetValue(LowerCase(Current), Result) then
      Exit;
    { past every control: a component nobody sees }
    if SameText(Current, 'TComponent') then
      Exit(ckNonVisual);
    if SameText(Current, 'TControl') then
      Break;
    Current := ParentOf(Current);
  end;
  Result := '';
end;

function TFactsReader.DescendsFrom(const AClass: string; const AAncestors: TArray<string>): Boolean;
begin
  Result := False;
  var Current := AClass;
  for var I := 1 to 40 do
  begin
    if Current = '' then
      Exit;
    if InList(Current, AAncestors) then
      Exit(True);
    Current := ParentOf(Current);
  end;
end;

procedure TFactsReader.MergeProps(ANode: TFormTreeNode; AProps: TList; ASource: TFormSource);
begin
  for var I := 0 to AProps.Count - 1 do
    ANode.SetProp(TFormPropNode(AProps[I]), ASource);
end;

{ the frame's own components: what it brings belongs to the innermost frame that has it }
procedure PutInFrame(ANode, AFrame: TFormTreeNode);
begin
  if ANode.Frame = nil then
    ANode.Frame := AFrame;
  for var Child in ANode.Children do
    PutInFrame(Child, AFrame);
end;

procedure TFactsReader.MergeChildren(ARoot, AInto: TFormTreeNode; ANode: TFormObjNode; ASource: TFormSource; ADepth: Integer);
begin
  for var I := 0 to ANode.Children.Count - 1 do
  begin
    var Child := TFormObjNode(ANode.Children[I]);
    if Child.IsInherited then
    begin
      var Inherited_ := ARoot.Find(Child.Name, nil);
      { the base form is not among the files (a package's): what is changed of it has no name here }
      if Inherited_ = nil then
        Continue;
      Inherited_.Source := ASource;
      Inherited_.Line := Child.Line;
      MergeProps(Inherited_, Child.Props, ASource);
      MergeChildren(ARoot, Inherited_, Child, ASource, ADepth);
      Continue;
    end;

    var Added := TFormTreeNode.Create;
    AInto.Children.Add(Added);
    Added.Name := Child.Name;
    Added.TypeName := Copy(Child.TypeName, Child.TypeName.LastIndexOf('.') + 2, MaxInt);
    Added.DeclaredIn := ASource;
    Added.Source := ASource;
    Added.Line := Child.Line;
    MergeProps(Added, Child.Props, ASource);

    var FrameSource := SourceOf(Added.TypeName);
    if Assigned(FrameSource) and (FrameSource <> ASource) and (ADepth < 16) then
    begin
      Added.FrameSource := FrameSource;
      var Brought := BuildTree(FrameSource, ADepth + 1);
      for var Part in Brought.Children do
      begin
        PutInFrame(Part, Added);
        Added.Children.Add(Part);
      end;
      Brought.Children.Clear;
      Brought.Free;
    end;
    MergeChildren(ARoot, Added, Child, ASource, ADepth);
  end;
end;

function TFactsReader.BuildTree(ASource: TFormSource; ADepth: Integer): TFormTreeNode;
begin
  var Base := if ASource.BaseClass <> '' then SourceOf(ASource.BaseClass) else nil;
  Result := if Assigned(Base) and (Base <> ASource) and (ADepth < 16) then BuildTree(Base, ADepth + 1) else TFormTreeNode.Create;
  Result.Name := ASource.RootName;
  Result.TypeName := ASource.FormClass;
  Result.DeclaredIn := ASource;
  Result.Source := ASource;
  Result.Line := ASource.Node.Line;
  MergeProps(Result, ASource.Node.Props, ASource);
  MergeChildren(Result, Result, ASource.Node, ASource, ADepth);
end;

{ AFrom and its base forms up to the one that declares the component }
function TFactsReader.KeysOf(AForm: TManualForm; ANode: TFormTreeNode): TArray<string>;
begin
  Result := nil;
  var From := AForm.Source;
  if Assigned(ANode.Frame) then
  begin
    for var Prefix in KeysOf(AForm, ANode.Frame) do
      Result := Result + [Prefix + '.' + ANode.Name];
    From := ANode.Frame.FrameSource;
  end;
  for var I := 1 to 16 do
  begin
    if From = nil then
      Break;
    Result := Result + [From.FormClass + '.' + ANode.Name];
    if From = ANode.DeclaredIn then
      Break;
    From := SourceOf(From.BaseClass);
  end;
end;

function TFactsReader.NewItem(AForm: TManualForm; ANode: TFormTreeNode; const AKind: string): TManualItem;
begin
  Result := TManualItem.Create;
  Result.Kind := AKind;
  Result.TextKeys := KeysOf(AForm, ANode);
  Result.Key := Copy(Result.FullKey, Pos('.', Result.FullKey) + 1, MaxInt);
  Result.ControlClass := ANode.TypeName;
  Result.FileName := ANode.Source.FileName;
  Result.Line := ANode.Line;
  Result.Node := ANode;
  Result.Hint := LongHint(ANode.Text('Hint'));
  ANode.Item := Result;
  AForm.Items.Add(Result);
end;

{ AValue: OnClick = SaveClick - the method of the form file's class (or of one it descends from) }
procedure TFactsReader.SetHandler(AItem: TManualItem; AValue: TFormPropNode; ASource: TFormSource);
begin
  AItem.Handler := NodeIdent(AValue);
  if (AItem.Handler = '') or (ASource = nil) then
    Exit;
  var Current := ASource.FormClass;
  for var I := 1 to 40 do
  begin
    if Current = '' then
      Exit;
    var Wanted := LowerCase(Current + '.' + AItem.Handler);
    for var Unit_ in Units do
      for var J := 0 to Unit_.Lines.Count - 1 do
      begin
        var Line := LowerCase(TrimLeft(Unit_.Lines[J]));
        if not Line.StartsWith('procedure ') then
          Continue;
        Line := TrimLeft(Copy(Line, Length('procedure ') + 1, MaxInt));
        if Line.StartsWith(Wanted) and ((Length(Line) = Length(Wanted)) or not IsNameChar(Line[Length(Wanted) + 1])) then
        begin
          AItem.HandlerFile := RelativeTo(Facts.ProjectDir, Unit_.FileName);
          AItem.HandlerLine := J + 1;
          Exit;
        end;
      end;
    Current := ParentOf(Current);
  end;
end;

{ a choice's list: text lines (Items = """..."""), a set of texts, or items with a Caption }
function ChoicesOf(ANode: TFormPropNode): TArray<string>;
begin
  Result := nil;
  if ANode = nil then
    Exit;
  case ANode.Kind of
    vkString:
      for var Line in ANode.Value.Replace(#13, '').Split([#10]) do
        if Trim(Line) <> '' then
          Result := Result + [PlainCaption(Line)];
    vkSet, vkCollection:
      for var I := 0 to ANode.Items.Count - 1 do
      begin
        var Entry := TFormPropNode(ANode.Items[I]);
        var Text := PlainCaption(if Entry.Kind = vkObject then NodeText(ItemProp(Entry, 'Caption')) else NodeText(Entry));
        if Text <> '' then
          Result := Result + [Text];
      end;
  end;
end;

{ the form's controls below ANode into AHolder: a panel holds nothing itself, what is on it goes to its holder }
procedure TFactsReader.ReadControls(AForm: TManualForm; ANode: TFormTreeNode; AHolder: TManualItem; AHidden, AInActionList: Boolean);
begin
  for var Child in ANode.Children do
  begin
    var Kind := if Assigned(Child.FrameSource) then ckContainer else KindOf(Child.TypeName);
    { an action's class that is not known is still an action in its list }
    if AInActionList and (Kind <> mkAction) then
      Kind := mkAction;
    Child.Kind := Kind;
    var IsUnknown := Kind = '';
    if IsUnknown then
      Kind := if (Child.Text('Caption') <> '') and (Child.Ident('OnClick') <> '') then mkButton else mkControl
    else if Kind = ckDecoration then
      Kind := mkControl;

    var HiddenItself := SameText(Child.Ident('Visible'), 'false') or SameText(Child.Ident('TabVisible'), 'false');
    var Holder := AHolder;
    if (Kind <> ckNonVisual) and (Kind <> ckContainer) and (Kind <> ckActionList) and (Kind <> ckToolBar) then
    begin
      var Item := NewItem(AForm, Child, if Kind = ckMenuBar then mkMenu else Kind);
      Item.HiddenItself := HiddenItself;
      Item.Hidden := HiddenItself or AHidden;
      Item.UnknownClass := IsUnknown and (Kind = mkControl);
      if Kind = mkPopup then
        AForm.Popups.Add(Item)
      else
        AHolder.Children.Add(Item);
      if Kind = mkGroup then
        Holder := Item;

      if (Kind = mkInput) or (Kind = mkCheck) then
        Item.ReadOnly := SameText(Child.Ident('ReadOnly'), 'true')
      else if Kind = mkChoice then
        Item.Choices := ChoicesOf(Child.Prop('Items'));
      { TAction.ShortCut a number, a control's own a text }
      var ShortCutValue := Child.Prop('ShortCut');
      if Assigned(ShortCutValue) then
        if ShortCutValue.Kind = vkNumber then
          Item.ShortCutName := ShortCutText(StrToIntDef(ShortCutValue.Value, 0))
        else
          Item.ShortCutName := NodeText(ShortCutValue);

      for var EventName in ['OnClick', 'OnExecute', 'OnChange', 'OnSelect'] do
        if Item.Handler = '' then
          SetHandler(Item, Child.Prop(EventName), Child.PropSource(EventName));

      var Used := autofree TStringList.Create;
      Used.CaseSensitive := False;
      if (Kind = mkGrid) or (Kind = mkList) then
        ReadEntries(AForm, Child, Item, Item, Child.Prop('Columns'), Child.PropSource('Columns'), mkColumn, Used)
      else if (Kind = ckMenuBar) or (Kind = mkPopup) then
        ReadEntries(AForm, Child, Item, Item, Child.Prop('Items'), Child.PropSource('Items'), mkMenuItem, Used);
    end
    else if Kind = ckToolBar then
    begin
      { its buttons are the holder's, named after it: CommandBar.extract }
      var Bar := autofree TManualItem.Create;
      Bar.TextKeys := KeysOf(AForm, Child);
      Bar.Hidden := HiddenItself or AHidden;
      Bar.Node := Child;
      var Used := autofree TStringList.Create;
      Used.CaseSensitive := False;
      ReadEntries(AForm, Child, Bar, AHolder, Child.Prop('Items'), Child.PropSource('Items'), mkButton, Used);
    end;

    ReadControls(AForm, Child, Holder, AHidden or HiddenItself, Kind = ckActionList);
  end;
end;

{ a collection item's name in its owner's keys: its Name, its field, its handler, else its caption in quotes }
function TFactsReader.EntryKey(AItem: TFormPropNode; const ANames: array of string): string;
begin
  Result := '';
  for var Name in ['Name', 'DataField', 'FieldName'] do
    if Result = '' then
      Result := Trim(NodeText(ItemProp(AItem, Name)));
  if Result = '' then
    Result := NodeIdent(ItemProp(AItem, 'OnClick'));
  if Result = '' then
    for var Name in ANames do
      if (Result = '') and (PlainCaption(NodeText(ItemProp(AItem, Name))) <> '') then
        Result := '"' + PlainCaption(NodeText(ItemProp(AItem, Name))) + '"';
  { a code span holds it }
  Result := Result.Replace('`', '''');
end;

procedure TFactsReader.ReadEntries(AForm: TManualForm; ANode: TFormTreeNode; AOwner, AInto: TManualItem;
  ACollection: TFormPropNode; ASource: TFormSource; const AKind: string; AUsed: TStringList);
begin
  if (ACollection = nil) or (ACollection.Kind <> vkCollection) then
    Exit;
  for var I := 0 to ACollection.Items.Count - 1 do
  begin
    var Entry := TFormPropNode(ACollection.Items[I]);
    if Entry.Kind <> vkObject then
      Continue;
    var Caption := NodeText(ItemProp(Entry, if AKind = mkColumn then 'Title' else 'Caption'));
    { a list view's column has a Caption }
    if (Caption = '') and (AKind = mkColumn) then
      Caption := NodeText(ItemProp(Entry, 'Caption'));
    var ItemType := NodeIdent(ItemProp(Entry, 'ItemType'));
    if (Trim(Caption) = '-') or SameText(NodeIdent(ItemProp(Entry, 'IsSeparator')), 'true') or
      InList(ItemType, ['tisSeparator', 'tisSpacer', 'tisText', 'tisControlHost']) then
      Continue;

    var Item := TManualItem.Create;
    AInto.Children.Add(Item);
    Item.Kind := AKind;
    Item.ControlClass := ANode.TypeName;
    Item.FileName := ASource.FileName;
    Item.Line := Entry.Line;
    Item.Node := ANode;
    Item.IsToolItem := AKind = mkButton;
    Item.LabelText := PlainCaption(Caption);
    if Item.LabelText <> '' then
      Item.LabelFrom := 'caption';
    Item.Hint := LongHint(NodeText(ItemProp(Entry, 'Hint')));
    Item.HiddenItself := SameText(NodeIdent(ItemProp(Entry, 'Visible')), 'false');
    Item.Hidden := Item.HiddenItself or AOwner.Hidden or ((AInto <> AOwner) and not Item.IsToolItem and AInto.Hidden);
    Item.ReadOnly := (AKind = mkColumn) and SameText(NodeIdent(ItemProp(Entry, 'ReadOnly')), 'true');
    Item.ShortCutName := Trim(NodeText(ItemProp(Entry, 'Shortcut')));

    { an action's entry: the action's key and text, resolved when every form's actions are read }
    var ActionNode := Refer(AForm, ANode, NodeIdent(ItemProp(Entry, 'Action')));
    if Assigned(ActionNode) then
    begin
      Item.IsActionEntry := True;
      Item.Node := ActionNode;
    end
    else
    begin
      var Key := EntryKey(Entry, ['Caption', 'Title', 'Hint']);
      if Key = '' then
      begin
        { nothing to call it by: no text can be about it }
        Item.Key := '';
      end
      else
      begin
        AUsed.Add(Key);
        var Same := 0;
        for var Taken in AUsed do
          if SameText(Taken, Key) then
            Inc(Same);
        if Same > 1 then
          Key := Key + '#' + IntToStr(Same);
        for var Prefix in AOwner.TextKeys do
          Item.TextKeys := Item.TextKeys + [Prefix + '.' + Key];
        Item.Key := Copy(Item.FullKey, Pos('.', Item.FullKey) + 1, MaxInt);
        AForm.Items.Add(Item);
      end;
      SetHandler(Item, ItemProp(Entry, 'OnClick'), ASource);
    end;

    { a menu's submenu, a tool button's menu: the same owner's keys }
    for var SubName in ['Items', 'SubItems'] do
      if AKind <> mkColumn then
        ReadEntries(AForm, ANode, AOwner, Item, ItemProp(Entry, SubName), ASource, AKind, AUsed);
  end;
end;

function TFactsReader.Refer(AForm: TManualForm; ANode: TFormTreeNode; const AReference: string): TFormTreeNode;
begin
  Result := nil;
  if AReference = '' then
    Exit;
  var Dot := Pos('.', AReference);
  if Dot = 0 then
  begin
    Result := AForm.Source.Tree.Find(AReference, ANode.Frame);
    Exit;
  end;
  { another module's: CustomerModule.GridMenu, by its instance's name }
  for var Source in Facts.FSources do
    if SameText(Source.RootName, Copy(AReference, 1, Dot - 1)) then
      Exit(Source.Tree.Find(Copy(AReference, Dot + 1, MaxInt), nil));
end;

procedure TFactsReader.ResolveActions(AForm: TManualForm);

  procedure Resolve(AItem: TManualItem);
  begin
    var ActionNode: TFormTreeNode := nil;
    if AItem.IsActionEntry then
      ActionNode := AItem.Node
    else if (AItem.Kind = mkButton) and not AItem.IsToolItem then
      ActionNode := Refer(AForm, AItem.Node, AItem.Node.Ident('Action'));
    if Assigned(ActionNode) and Assigned(ActionNode.Item) then
    begin
      AItem.Action := ActionNode.Item;
      { a standard edit action has its key on the menu item only: it is the action's all the same }
      if AItem.Action.ShortCutName = '' then
        AItem.Action.ShortCutName := AItem.ShortCutName;
      if AItem.ShortCutName = '' then
        AItem.ShortCutName := AItem.Action.ShortCutName;
      if AItem.IsActionEntry then
        AItem.TextKeys := AItem.Action.TextKeys
      else
        AItem.TextKeys := AItem.TextKeys + AItem.Action.TextKeys;
    end;
    for var Child in AItem.Children do
      Resolve(Child);
  end;

begin
  Resolve(AForm.Root);
  for var Popup in AForm.Popups do
    Resolve(Popup);
end;

{ a data-aware control's or a column's field: its display label and description, from the data set's field definitions
  (FieldDefs) or its fields }
procedure TFactsReader.ResolveFields(AForm: TManualForm);

  function DataSetOf(ANode: TFormTreeNode): TFormTreeNode;
  begin
    Result := nil;
    var Source := Refer(AForm, ANode, ANode.Ident('DataSource'));
    if Source = nil then
      Exit;
    { a data module's source names its data set as the module sees it }
    Result := if Pos('.', ANode.Ident('DataSource')) > 0 then
      Source.DeclaredIn.Tree.Find(Source.Ident('DataSet'), nil) else Refer(AForm, Source, Source.Ident('DataSet'));
  end;

  procedure TakeField(AItem: TManualItem; const AField: string);
  begin
    var DataSet := DataSetOf(AItem.Node);
    if (DataSet = nil) or (AField = '') then
      Exit;
    var DisplayLabel := '';
    var Definitions := DataSet.Prop('FieldDefs');
    if Assigned(Definitions) and (Definitions.Kind = vkCollection) then
      for var I := 0 to Definitions.Items.Count - 1 do
      begin
        var Definition := TFormPropNode(Definitions.Items[I]);
        if not SameText(NodeText(ItemProp(Definition, 'Name')), AField) then
          Continue;
        DisplayLabel := NodeText(ItemProp(Definition, 'DisplayLabel'));
        AItem.FieldDescription := Trim(NodeText(ItemProp(Definition, 'Description')));
      end;
    for var Field in DataSet.Children do
      if SameText(Field.Text('FieldName'), AField) then
      begin
        if Field.Text('DisplayLabel') <> '' then
          DisplayLabel := Field.Text('DisplayLabel');
        if Field.Text('Description') <> '' then
          AItem.FieldDescription := Trim(Field.Text('Description'));
      end;
    if (AItem.LabelText = '') and (PlainCaption(DisplayLabel) <> '') then
    begin
      AItem.LabelText := PlainCaption(DisplayLabel);
      AItem.LabelFrom := 'displayLabel';
    end;
  end;

begin
  for var Item in AForm.Items do
    if Item.Kind = mkColumn then
    begin
      { the column's field is its key when it has no Name: read from the file again }
      var Columns := Item.Node.Prop('Columns');
      for var I := 0 to Columns.Items.Count - 1 do
        if TFormPropNode(Columns.Items[I]).Line = Item.Line then
          TakeField(Item, NodeText(ItemProp(TFormPropNode(Columns.Items[I]), 'DataField')));
    end
    else if (Item.Kind = mkInput) or (Item.Kind = mkChoice) or (Item.Kind = mkCheck) then
      TakeField(Item, Item.Node.Text('DataField'));
end;

{ a control's place on what holds it. Not known: with an Align it is moved, without Left and Top nobody said }
function PlaceOf(ANode: TFormTreeNode): TPlace;
begin
  Result := Default(TPlace);
  var Align := ANode.Ident('Align');
  if (Align <> '') and not SameText(Align, 'alNone') then
    Exit;
  var HasLeft := False;
  var HasTop := False;
  var HasHeight := False;
  for var Entry in ANode.Props do
    if SameText(Entry.Name, 'Bounds') and (Entry.Value.Kind = vkTuple) and (Entry.Value.Items.Count = 4) then
    begin
      Result.Left := StrToIntDef(TFormPropNode(Entry.Value.Items[0]).Value, 0);
      Result.Top := StrToIntDef(TFormPropNode(Entry.Value.Items[1]).Value, 0);
      Result.Width := StrToIntDef(TFormPropNode(Entry.Value.Items[2]).Value, 0);
      Result.Height := StrToIntDef(TFormPropNode(Entry.Value.Items[3]).Value, 0);
      HasLeft := True;
      HasTop := True;
      HasHeight := True;
      Result.HasWidth := True;
    end
    else if Entry.Value.Kind = vkNumber then
    begin
      var Number := StrToIntDef(Entry.Value.Value, 0);
      if SameText(Entry.Name, 'Left') then
      begin
        Result.Left := Number;
        HasLeft := True;
      end
      else if SameText(Entry.Name, 'Top') then
      begin
        Result.Top := Number;
        HasTop := True;
      end
      else if SameText(Entry.Name, 'Width') then
      begin
        Result.Width := Number;
        Result.HasWidth := True;
      end
      else if SameText(Entry.Name, 'Height') then
      begin
        Result.Height := Number;
        HasHeight := True;
      end;
    end;
  { one line of text: what an input without a Height has }
  if not HasHeight then
    Result.Height := 24;
  Result.IsKnown := HasLeft and HasTop;
end;

{ on the same line: at least half of the lower one's height }
function OnOneLine(const AFirst, ASecond: TPlace): Boolean;
begin
  var Upper := if AFirst.Top > ASecond.Top then AFirst.Top else ASecond.Top;
  var Lower := if AFirst.Top + AFirst.Height < ASecond.Top + ASecond.Height then AFirst.Top + AFirst.Height else
    ASecond.Top + ASecond.Height;
  var Smaller := if AFirst.Height < ASecond.Height then AFirst.Height else ASecond.Height;
  Result := (Lower > Upper) and ((Lower - Upper) * 2 >= Smaller);
end;

procedure TFactsReader.ResolveNames(AForm: TManualForm);
var
  UsedLabels: TList<TFormTreeNode>;

  procedure Take(AItem: TManualItem; const AText, AFrom: string);
  begin
    if (AItem.LabelText = '') and (AText <> '') then
    begin
      AItem.LabelText := AText;
      AItem.LabelFrom := AFrom;
    end;
  end;

  function LabelCaption(ANode: TFormTreeNode): string;
  begin
    Result := if Assigned(ANode.Item) and (ANode.Item.Kind = mkText) and not UsedLabels.Contains(ANode) then
      PlainCaption(ANode.Text('Caption')) else '';
  end;

  { what ANode is on: the label beside a control is on the same }
  function HolderOf(AFrom, ANode: TFormTreeNode): TFormTreeNode;
  begin
    if AFrom.Children.Contains(ANode) then
      Exit(AFrom);
    Result := nil;
    for var Child in AFrom.Children do
    begin
      Result := HolderOf(Child, ANode);
      if Assigned(Result) then
        Exit;
    end;
  end;

  { the nearest label at its left (up to 60) with nothing between, or (AAbove) just above it }
  procedure TakeBeside(AItem: TManualItem; AAbove: Boolean);
  begin
    var Place := PlaceOf(AItem.Node);
    if not Place.IsKnown then
      Exit;
    var Holder := HolderOf(AForm.Source.Tree, AItem.Node);
    var Best: TFormTreeNode := nil;
    var BestGap := MaxInt;
    var Blocked := MaxInt;
    for var Sibling in Holder.Children do
    begin
      if Sibling = AItem.Node then
        Continue;
      var Beside := PlaceOf(Sibling);
      if not Beside.IsKnown or not Beside.HasWidth then
        Continue;
      var Gap: Integer;
      if AAbove then
      begin
        Gap := Place.Top - (Beside.Top + Beside.Height);
        if (Gap < 0) or (Gap > 12) or (Abs(Beside.Left - Place.Left) > 12) then
          Continue;
      end
      else
      begin
        Gap := Place.Left - (Beside.Left + Beside.Width);
        if (Gap < 0) or (Gap > 60) or not OnOneLine(Beside, Place) then
          Continue;
      end;
      if LabelCaption(Sibling) = '' then
      begin
        { an empty label shows nothing: not between }
        if not (Assigned(Sibling.Item) and (Sibling.Item.Kind = mkText) and (Trim(Sibling.Text('Caption')) = '')) and
          (Gap < Blocked) then
          Blocked := Gap;
      end
      else if Gap < BestGap then
      begin
        Best := Sibling;
        BestGap := Gap;
      end;
    end;
    if (Best = nil) or (Blocked <= BestGap) then
      Exit;
    Take(AItem, LabelCaption(Best), 'position');
    UsedLabels.Add(Best);
  end;

begin
  UsedLabels := autofree TList<TFormTreeNode>.Create;

  AForm.Root.LabelText := PlainCaption(AForm.Source.Tree.Text('Caption'));
  AForm.Root.LabelFrom := 'caption';
  if AForm.Root.LabelText = '' then
  begin
    AForm.Root.LabelText := AForm.FormClass;
    AForm.Root.LabelFrom := 'class';
  end;

  { its own caption (an entry of a collection has it already) }
  for var Item in AForm.Items do
    if (Item.Node.Item = Item) and (Item.Kind <> mkInput) and (Item.Kind <> mkPopup) then
      Take(Item, PlainCaption(Item.Node.Text('Caption')), 'caption');

  { a label that hands its focus to the control says its name (UI Automation's rule) }
  for var Item in AForm.Items do
    if Item.Kind = mkText then
    begin
      var Target := Refer(AForm, Item.Node, Item.Node.Ident('FocusControl'));
      if (Target = nil) or (Target.Item = nil) or (LabelCaption(Item.Node) = '') then
        Continue;
      Take(Target.Item, LabelCaption(Item.Node), 'focusControl');
      UsedLabels.Add(Item.Node);
    end;

  for var IsAbove in [False, True] do
    for var Item in AForm.Items do
      if (Item.LabelText = '') and InList(Item.Kind, [mkInput, mkChoice, mkGrid, mkList]) then
        TakeBeside(Item, IsAbove);

  ResolveFields(AForm);

  for var Item in AForm.Items do
  begin
    if Item.Node.Item = Item then
    begin
      if Item.Kind = mkInput then
        Take(Item, PlainCaption(Item.Node.Text('Placeholder')), 'placeholder');
      if InList(Item.Kind, [mkInput, mkChoice]) then
        Take(Item, ShortHint(Item.Node.Text('Hint')), 'hint');
    end;
  end;
end;

{ which popup menus the form's controls open: another module's too }
procedure TFactsReader.ResolvePopups(AForm: TManualForm);

  procedure Look(ANode: TFormTreeNode);
  begin
    for var Child in ANode.Children do
    begin
      var Popup := Refer(AForm, Child, Child.Ident('PopupMenu'));
      if Assigned(Popup) and Assigned(Popup.Item) and (Popup.Item.Kind = mkPopup) then
      begin
        var Use := Default(TManualPopupUse);
        Use.Popup := Popup.Item;
        Use.User := Child.Item;
        AForm.PopupUses := AForm.PopupUses + [Use];
      end;
      Look(Child);
    end;
  end;

begin
  var Own := Refer(AForm, AForm.Source.Tree, AForm.Source.Tree.Ident('PopupMenu'));
  if Assigned(Own) and Assigned(Own.Item) and (Own.Item.Kind = mkPopup) then
  begin
    var Use := Default(TManualPopupUse);
    Use.Popup := Own.Item;
    Use.User := AForm.Root;
    AForm.PopupUses := AForm.PopupUses + [Use];
  end;
  Look(AForm.Source.Tree);
end;

procedure HideAll(AItem: TManualItem);
begin
  AItem.Hidden := True;
  for var Child in AItem.Children do
    if not Child.IsActionEntry then
      HideAll(Child);
end;

procedure TFactsReader.DecidePageKinds;
begin
  for var Form in Facts.Forms do
  begin
    var IsPlaced := False;
    for var Other in Facts.FSources do
      if Other.Form <> Form then
      begin
        var Stack := autofree TList<TFormTreeNode>.Create;
        Stack.Add(Other.Tree);
        while Stack.Count > 0 do
        begin
          var Node := Stack[Stack.Count - 1];
          Stack.Delete(Stack.Count - 1);
          IsPlaced := IsPlaced or (Node.FrameSource = Form.Source);
          for var Child in Node.Children do
            Stack.Add(Child);
        end;
      end;

    { what the class says; when nothing says it: a data module has nothing on the screen }
    if DescendsFrom(Form.FormClass, ['TFrame', 'TWinFrame', 'TCustomFrame']) then
      Form.PageKind := 'frame'
    else if DescendsFrom(Form.FormClass, ['TDataModule']) then
      Form.PageKind := 'dataModule'
    else if DescendsFrom(Form.FormClass, ['TForm', 'TCustomForm', 'TWinForm', 'TCustomWinForm']) then
      Form.PageKind := 'form'
    else if IsPlaced then
      Form.PageKind := 'frame'
    else
    begin
      var HasControls := False;
      for var Item in Form.Items do
        HasControls := HasControls or not InList(Item.Kind, [mkAction, mkPopup, mkMenuItem]);
      Form.PageKind := if HasControls or (Form.Source.Tree.Text('Caption') <> '') then 'form' else 'dataModule';
    end;
  end;
end;

function TFactsReader.SurfaceOf(const AFormClass: string): string;
begin
  var Current := AFormClass;
  for var I := 1 to 40 do
  begin
    var Parent := ParentOf(Current);
    if SameText(Parent, 'TForm') then
    begin
      if not FormUnits.TryGetValue(LowerCase(Current), Result) then
        Result := 'Vcl.Forms';
      Exit(Result + '.TForm');
    end;
    { the platform's own forms: what is above them is not looked for }
    if InList(Parent, ['TFramelessForm', 'TDialog', 'TCustomForm', 'TWinForm', 'TCustomWinForm']) then
      Exit(Parent);
    if Parent = '' then
      Break;
    Current := Parent;
  end;
  Result := 'Vcl.Forms.TForm';
end;

procedure TFactsReader.Run(const AProjectDir: string; const APaths: TArray<string>);
begin
  Facts.ProjectDir := IncludeTrailingPathDelimiter(AProjectDir);
  var Folders: TArray<string> := nil;
  for var Path in APaths do
  begin
    var Folder := ExcludeTrailingPathDelimiter(ExpandFileName(Path));
    if not InList(Folder, Folders) then
      Folders := Folders + [Folder];
  end;
  for var Folder in Folders do
    ReadUnits(Folder);
  for var Folder in Folders do
    ReadForms(Folder);

  { every tree before any item: a menu item may run another module's action }
  for var Source in Facts.FSources do
    Source.Tree := BuildTree(Source, 0);
  for var Source in Facts.FSources do
  begin
    var Form := TManualForm.Create;
    Facts.Forms.Add(Form);
    Source.Form := Form;
    Form.Source := Source;
    Form.FormClass := Source.FormClass;
    Form.FileName := Source.FileName;
    Form.RelativeName := Source.RelativeName;
    Form.Root.Kind := mkForm;
    Form.Root.ControlClass := Source.FormClass;
    Form.Root.FileName := Source.FileName;
    Form.Root.Line := Source.Node.Line;
    Form.Root.Node := Source.Tree;
    Form.Root.TextKeys := [Source.FormClass];
    Source.Tree.Item := Form.Root;
  end;
  for var Form in Facts.Forms do
    ReadControls(Form, Form.Source.Tree, Form.Root, False, False);

  for var Form in Facts.Forms do
    ResolveNames(Form);
  for var Form in Facts.Forms do
    ResolveActions(Form);
  for var Form in Facts.Forms do
    ResolvePopups(Form);

  { a name from the action, a tool button's from its hint - after the actions' own names }
  for var Form in Facts.Forms do
  begin
    var Stack := autofree TList<TManualItem>.Create;
    Stack.Add(Form.Root);
    for var Popup in Form.Popups do
      Stack.Add(Popup);
    while Stack.Count > 0 do
    begin
      var Item := Stack[Stack.Count - 1];
      Stack.Delete(Stack.Count - 1);
      for var Child in Item.Children do
        Stack.Add(Child);
      if (Item.LabelText = '') and Assigned(Item.Action) and (Item.Action.LabelText <> '') then
      begin
        Item.LabelText := Item.Action.LabelText;
        Item.LabelFrom := 'action';
      end;
      if (Item.LabelText = '') and InList(Item.Kind, [mkButton, mkCheck, mkAction]) and (Item.Hint <> '') then
      begin
        Item.LabelText := ShortHint(if Item.Node.Item = Item then Item.Node.Text('Hint') else Item.Hint);
        Item.LabelFrom := 'hint';
      end;
    end;

    { a popup menu no control opens: the code may, or nobody - the manual has it when someone wrote about it }
    for var Popup in Form.Popups do
    begin
      var IsUsed := False;
      for var Other in Facts.Forms do
        for var Use in Other.PopupUses do
          IsUsed := IsUsed or (Use.Popup = Popup);
      if not IsUsed then
        HideAll(Popup);
    end;
  end;

  DecidePageKinds;
  for var Form in Facts.Forms do
    if Form.HasPage then
      Form.Source.Surface := SurfaceOf(Form.FormClass);
  Facts.IndexTargets;
end;

function LoadManualFacts(const AProjectDir: string; const APaths: TArray<string>; ASchema: TJsonObject;
  const AOpenText: TManualOpenText): TManualFacts;
begin
  Result := TManualFacts.Create;
  try
    var Reader := autofree TFactsReader.Create;
    Reader.Facts := Result;
    Reader.Schema := ASchema;
    Reader.OpenText := AOpenText;
    Reader.Run(AProjectDir, APaths);
  except
    Result.Free;
    raise;
  end;
end;

{ a member that is an array of strings }
function StringsOf(AObject: TJsonObject; const AName: string): TArray<string>;
begin
  Result := nil;
  if Assigned(AObject) and (AObject.Types[AName] = jdtArray) then
    for var I := 0 to AObject.A[AName].Count - 1 do
      if AObject.A[AName].Types[I] = jdtString then
        Result := Result + [AObject.A[AName].S[I]];
end;

function TextMember(AObject: TJsonObject; const AName: string): string;
begin
  Result := if AObject.Types[AName] = jdtString then AObject.S[AName] else '';
end;

function SettingsOf(AProject: TJsonObject): TJsonObject;
begin
  Result := if AProject.Types['manual'] = jdtObject then AProject.O['manual'] else nil;
end;

function ManualOptionsOf(AProject: TJsonObject; const AProjectName: string): TManualOptions;
begin
  Result := Default(TManualOptions);
  Result.Title := TextMember(AProject, 'title');
  if Result.Title = '' then
    Result.Title := AProjectName;
  var Settings := SettingsOf(AProject);
  Result.Languages := StringsOf(Settings, 'languages');
  Result.RequireText := Assigned(Settings) and (Settings.Types['requireText'] = jdtBool) and Settings.B['requireText'];
  Result.Screenshots := not Assigned(Settings) or (Settings.Types['screenshots'] <> jdtBool) or Settings.B['screenshots'];
end;

function LoadProjectFacts(const AProjectDir: string; AProject: TJsonObject; const ASchemaFile: string;
  const AOpenText: TManualOpenText): TManualFacts;
begin
  var Folder := IncludeTrailingPathDelimiter(AProjectDir);
  var Folders: TArray<string> := [Folder];
  for var Path in StringsOf(AProject, 'paths') do
    Folders := Folders + [ExpandFileName(Folder + Path)];
  { the forms in the packages of its own are the application's too }
  if HasProjectPackages(AProject) then
  begin
    var Problems: TArray<TPackageProblem>;
    for var Package in ReadProjectPackages(Folder, AProject, ExpandFileName(ExtractFilePath(ParamStr(0)) + '..\'), Problems) do
      Folders := Folders + Package.Folders;
  end;
  var Text: string;
  var HasBom: Boolean;
  var Schema: TJsonObject := nil;
  try
    if FileExists(ASchemaFile) and ReadUtf8(ASchemaFile, Text, HasBom) then
      Schema := ParseJsonObject(Text);
    Result := LoadManualFacts(Folder, Folders, Schema, AOpenText);
  finally
    Schema.Free;
  end;

  var MainText := '';
  var MainFile := Folder + TextMember(AProject, 'main');
  if FileExists(MainFile) then
    ReadSource(MainFile, AOpenText, MainText, HasBom);
  Result.Arrange(StringsOf(SettingsOf(AProject), 'order'), StringsOf(SettingsOf(AProject), 'exclude'), MainText);
end;

{$ENDREGION}

{$REGION 'text files'}

type
  { where a line is: in a fenced code block nothing is a heading }
  TFenceTracker = record
    Mark: Char;
    Count: Integer;
    function IsOpen: Boolean;
    { takes the next line; True when it is the block's or opens it }
    function Take(const ALine: string): Boolean;
  end;

function TFenceTracker.IsOpen: Boolean;
begin
  Result := Count > 0;
end;

function TFenceTracker.Take(const ALine: string): Boolean;
begin
  Result := IsOpen;
  var At := 1;
  while (At <= Length(ALine)) and (At <= 4) and (ALine[At] = ' ') do
    Inc(At);
  if (At > 4) or (At > Length(ALine)) or not CharInSet(ALine[At], ['`', '~']) then
    Exit;
  var Found := ALine[At];
  var Marks := 0;
  while (At <= Length(ALine)) and (ALine[At] = Found) do
  begin
    Inc(At);
    Inc(Marks);
  end;
  var Rest := Trim(Copy(ALine, At, MaxInt));
  if IsOpen then
  begin
    if (Found = Mark) and (Marks >= Count) and (Rest = '') then
      Count := 0;
    Exit;
  end;
  { ```a``` on one line is a code span }
  if (Marks < 3) or ((Found = '`') and (Pos('`', Rest) > 0)) then
    Exit;
  Mark := Found;
  Count := Marks;
  Result := True;
end;

{ # Title: its level, 0 when the line is no heading }
function HeadingLevel(const ALine: string; out AText: string): Integer;
begin
  AText := '';
  var At := 1;
  while (At <= Length(ALine)) and (At <= 4) and (ALine[At] = ' ') do
    Inc(At);
  Result := 0;
  while (At <= Length(ALine)) and (ALine[At] = '#') do
  begin
    Inc(At);
    Inc(Result);
  end;
  if (At - Result > 4) or (Result > 6) or ((At <= Length(ALine)) and not CharInSet(ALine[At], [' ', #9])) then
    Exit(0);
  if Result = 0 then
    Exit;
  AText := Trim(Copy(ALine, At, MaxInt));
  { # Title ## }
  var Finish := Length(AText);
  while (Finish > 0) and (AText[Finish] = '#') do
    Dec(Finish);
  if (Finish = 0) or ((Finish < Length(AText)) and CharInSet(AText[Finish], [' ', #9])) then
    AText := TrimRight(Copy(AText, 1, Finish));
end;

{ `Key` name: a heading about a target }
function TargetHeading(const AText: string; out AKey, AName: string): Boolean;
begin
  AKey := '';
  AName := '';
  Result := False;
  if not AText.StartsWith('`') then
    Exit;
  var Finish := Pos('`', AText, 2);
  if Finish < 3 then
    Exit;
  AKey := Trim(Copy(AText, 2, Finish - 2));
  AName := Trim(Copy(AText, Finish + 1, MaxInt));
  Result := AKey <> '';
end;

function IsFormClassName(const AText: string): Boolean;
begin
  Result := (Length(AText) > 1) and (AText[1] = 'T');
  for var Character in AText do
    Result := Result and IsNameChar(Character);
end;

{ the text's lines, LF between them, no blank line around them: what its hash is of }
function NormalText(const ALines: TArray<string>; AFrom, ATo: Integer): string;
begin
  while (AFrom < ATo) and (Trim(ALines[AFrom]) = '') do
    Inc(AFrom);
  while (ATo > AFrom) and (Trim(ALines[ATo - 1]) = '') do
    Dec(ATo);
  Result := '';
  for var I := AFrom to ATo - 1 do
    Result := Result + (if I > AFrom then #10 else '') + ALines[I];
end;

function LinesOf(const AText: string): TArray<string>;
begin
  Result := AText.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
end;

function TextHash(const AText: string): string;
begin
  var Bytes := TEncoding.UTF8.GetBytes(AText);
  if Length(Bytes) = 0 then
    Exit('');
  Result := LowerCase(IntToHex(HashFnv1a64(Bytes[0], Length(Bytes)), 16));
end;

procedure TManualTextFile.SetContent(const AText: string);
begin
  LineText := nil;
  LineEnds := nil;
  var Start := 1;
  while Start <= Length(AText) do
  begin
    var Finish := Start;
    while (Finish <= Length(AText)) and not CharInSet(AText[Finish], [#10, #13]) do
      Inc(Finish);
    LineText := LineText + [Copy(AText, Start, Finish - Start)];
    var EndText := '';
    if Finish <= Length(AText) then
      EndText := if (AText[Finish] = #13) and (Finish < Length(AText)) and (AText[Finish + 1] = #10) then #13#10 else AText[Finish];
    LineEnds := LineEnds + [EndText];
    Start := Finish + Length(EndText);
    if EndText = '' then
      Break;
  end;
  ReadSections;
end;

procedure TManualTextFile.ReadSections;
begin
  Sections := nil;
  FormClass := '';
  Title := '';
  TextAbove := -1;
  var Fence := Default(TFenceTracker);
  var HasHeading := False;
  for var I := 0 to High(LineText) do
  begin
    if Fence.Take(LineText[I]) then
      Continue;
    var Text: string;
    var Level := HeadingLevel(LineText[I], Text);
    if Level = 0 then
    begin
      if not HasHeading and (TextAbove < 0) and (Trim(LineText[I]) <> '') then
        TextAbove := I;
      Continue;
    end;

    var Key, Name: string;
    if not HasHeading then
    begin
      HasHeading := True;
      Title := Text;
      { the first heading says what the file is, not its name }
      if (Level <> 1) or not TargetHeading(Text, Key, Name) or not IsFormClassName(Key) then
        Exit;
      FormClass := Key;
      var Section := Default(TManualSection);
      Section.IsForm := True;
      Section.LabelText := Name;
      Section.HeadLine := I;
      Sections := [Section];
      Continue;
    end;
    if Level <> 2 then
      Continue;
    var Section := Default(TManualSection);
    Section.HeadLine := I;
    if TargetHeading(Text, Key, Name) then
    begin
      Section.Key := Key;
      Section.LabelText := Name;
    end
    else
      Section.Title := Text;
    Sections := Sections + [Section];
  end;

  for var I := 0 to High(Sections) do
  begin
    Sections[I].BodyStart := Sections[I].HeadLine + 1;
    Sections[I].BodyEnd := if I < High(Sections) then Sections[I + 1].HeadLine else Length(LineText);
    Sections[I].Body := NormalText(LineText, Sections[I].BodyStart, Sections[I].BodyEnd);
  end;
end;

function TManualTextFile.Content: string;
begin
  var Builder := autofree TStringBuilder.Create;
  for var I := 0 to High(LineText) do
    Builder.Append(LineText[I]).Append(LineEnds[I]);
  Result := Builder.ToString;
end;

{ the file's own line end: what an added line gets }
function TManualTextFile.LineEnd: string;
begin
  Result := #10;
  for var EndText in LineEnds do
    if EndText <> '' then
      Exit(EndText);
end;

procedure TManualTextFile.Save(const ASaveText: TManualSaveText);
begin
  if Assigned(ASaveText) and ASaveText(FileName, Content) then
    Exit;
  var Bytes := TEncoding.UTF8.GetBytes(Content);
  if HasBom then
    Bytes := TBytes([$EF, $BB, $BF]) + Bytes;
  TAtomicFile.WriteAllBytes(FileName, Bytes);
end;

{ the used section of a key (without the form's class; '' the form's own), -1 none }
function TManualTextFile.IndexOf(const AKey: string): Integer;
begin
  Result := -1;
  for var I := 0 to High(Sections) do
    if (Sections[I].Title = '') and SameText(Sections[I].Key, AKey) and (Sections[I].IsForm = (AKey = '')) and
      ((AKey <> '') or Sections[I].IsForm) then
      Exit(I);
end;

function TManualTextFile.FullKeyOf(ASection: Integer): string;
begin
  Result := FormClass + (if Sections[ASection].IsForm then '' else '.' + Sections[ASection].Key);
end;

constructor TManualTexts.Create;
begin
  inherited Create;
  Files := TObjectList<TManualTextFile>.Create(True);
  LockEntries := TObjectDictionary<string, TManualLockEntry>.Create([doOwnsValues]);
  FIndex := TDictionary<string, Int64>.Create;
end;

destructor TManualTexts.Destroy;
begin
  FIndex.Free;
  LockEntries.Free;
  Files.Free;
  inherited Destroy;
end;

{ a section's heading alone (an empty section) is no text }
function IsWritten(const ASection: TManualSection): Boolean;
begin
  Result := (ASection.Body <> '') or (ASection.LabelText <> '');
end;

function IsTarget(const ASection: TManualSection): Boolean;
begin
  Result := ASection.IsForm or (ASection.Key <> '');
end;

procedure TManualTexts.IndexSections;
begin
  FIndex.Clear;
  for var I := 0 to Files.Count - 1 do
    for var J := 0 to High(Files[I].Sections) do
    begin
      Files[I].Sections[J].IsUsed := False;
      if not IsTarget(Files[I].Sections[J]) then
        Continue;
      var Key := LowerCase(Files[I].Language + '/' + Files[I].FullKeyOf(J));
      if FIndex.ContainsKey(Key) then
        Continue;
      FIndex.Add(Key, Int64(I) shl 32 or J);
      Files[I].Sections[J].IsUsed := True;
    end;
end;

function TManualTexts.FileOf(const ALanguage, AFormClass: string): TManualTextFile;
begin
  Result := nil;
  for var TextFile_ in Files do
    if SameText(TextFile_.Language, ALanguage) and SameText(TextFile_.FormClass, AFormClass) then
      Exit(TextFile_);
end;

function TManualTexts.FindText(const ALanguage: string; AItem: TManualItem; out AFile: TManualTextFile;
  out ASection: Integer): Boolean;
begin
  AFile := nil;
  ASection := -1;
  for var WantsBody in [True, False] do
    for var Key in AItem.TextKeys do
    begin
      var Place: Int64;
      if not FIndex.TryGetValue(LowerCase(ALanguage + '/' + Key), Place) then
        Continue;
      var Found := Files[Integer(Place shr 32)];
      var Section := Integer(Place and $FFFFFFFF);
      if (if WantsBody then Found.Sections[Section].Body <> '' else Found.Sections[Section].LabelText <> '') then
      begin
        AFile := Found;
        ASection := Section;
        Exit(True);
      end;
    end;
  Result := False;
end;

function LoadManualTexts(const AProjectDir: string; const AOpenText: TManualOpenText; const ASaveText: TManualSaveText): TManualTexts;
begin
  Result := TManualTexts.Create;
  try
    Result.ProjectDir := IncludeTrailingPathDelimiter(AProjectDir);
    Result.SaveText := ASaveText;
    var Folder := Result.ProjectDir + ManualFolder;
    if not DirectoryExists(Folder) then
      Exit;
    for var Language in EntriesOf(Folder, '*', True) do
    begin
      if SameText(Language, 'images') then
        Continue;
      Result.Languages := Result.Languages + [Language];
      for var Name in EntriesOf(Folder + Language, '*.md', False) do
      begin
        var TextFile_ := TManualTextFile.Create;
        Result.Files.Add(TextFile_);
        TextFile_.FileName := Folder + Language + '\' + Name;
        TextFile_.Language := Language;
        var Text: string;
        if ReadSource(TextFile_.FileName, AOpenText, Text, TextFile_.HasBom) then
          TextFile_.SetContent(Text)
        else
        begin
          Result.Broken := True;
          Result.Diagnostics := Result.Diagnostics + [NewDiagnostic(TextFile_.FileName, 1, 1, 'error', 'LUMI0065',
            'the text file is not UTF-8')];
        end;
      end;
    end;
    Result.IndexSections;
    Result.ReadLock;
  except
    Result.Free;
    raise;
  end;
end;

{$ENDREGION}

{$REGION 'the lock'}

function LockFactsOf(AItem: TManualItem): TManualLockFacts;
begin
  Result := Default(TManualLockFacts);
  Result.Kind := AItem.Kind;
  Result.LabelText := AItem.LabelText;
  Result.ShortCutName := AItem.ShortCutName;
  Result.Hint := AItem.Hint;
  Result.ReadOnly := AItem.ReadOnly;
  Result.Choices := AItem.Choices;
end;

{ what changed: label "조회" -> "불러오기"; '' nothing }
function FactsChange(const AOld, ANew: TManualLockFacts): string;
var
  Changes: string;

  procedure Compare(const AName, ABefore, AAfter: string);
  begin
    if ABefore <> AAfter then
      Changes := Changes + (if Changes <> '' then ', ' else '') + Format('%s "%s" -> "%s"', [AName, ABefore, AAfter]);
  end;

begin
  Changes := '';
  Compare('kind', AOld.Kind, ANew.Kind);
  Compare('label', AOld.LabelText, ANew.LabelText);
  Compare('shortcut', AOld.ShortCutName, ANew.ShortCutName);
  Compare('hint', AOld.Hint, ANew.Hint);
  Compare('readOnly', if AOld.ReadOnly then 'true' else 'false', if ANew.ReadOnly then 'true' else 'false');
  Compare('items', string.Join(', ', AOld.Choices), string.Join(', ', ANew.Choices));
  Result := Changes;
end;

function JsonText(const AText: string): string;
begin
  Result := '"' + FormFileJsonEscape(AText) + '"';
end;

function JsonTexts(const ATexts: TArray<string>): string;
begin
  Result := '';
  for var Text in ATexts do
    Result := Result + (if Result <> '' then ',' else '') + JsonText(Text);
  Result := '[' + Result + ']';
end;

{ a line for a text, by key: two branches' changes merge }
function TManualTexts.LockText: string;
begin
  var Keys := autofree TStringList.Create;
  Keys.CaseSensitive := True;
  Keys.UseLocale := False;
  for var Key in LockEntries.Keys do
    Keys.Add(Key);
  Keys.Sort;

  var Builder := autofree TStringBuilder.Create;
  Builder.Append('{"format":1,"texts":{'#10);
  for var I := 0 to Keys.Count - 1 do
  begin
    var Entry := LockEntries[Keys[I]];
    Builder.Append(JsonText(Keys[I])).Append(':{"facts":{"kind":').Append(JsonText(Entry.Facts.Kind));
    if Entry.Facts.LabelText <> '' then
      Builder.Append(',"label":').Append(JsonText(Entry.Facts.LabelText));
    if Entry.Facts.ShortCutName <> '' then
      Builder.Append(',"shortcut":').Append(JsonText(Entry.Facts.ShortCutName));
    if Entry.Facts.Hint <> '' then
      Builder.Append(',"hint":').Append(JsonText(Entry.Facts.Hint));
    if Entry.Facts.ReadOnly then
      Builder.Append(',"readOnly":true');
    if Length(Entry.Facts.Choices) > 0 then
      Builder.Append(',"items":').Append(JsonTexts(Entry.Facts.Choices));
    Builder.Append('},"text":').Append(JsonText(Entry.TextHash));
    if Entry.Origin <> '' then
      Builder.Append(',"source":').Append(JsonText(Entry.Origin));
    if Entry.State <> '' then
      Builder.Append(',"state":').Append(JsonText(Entry.State));
    Builder.Append('}').Append(if I < Keys.Count - 1 then ',' else '').Append(#10);
  end;
  Builder.Append('}}'#10);
  Result := Builder.ToString;
end;

procedure TManualTexts.SaveLock;
begin
  var FileName := ProjectDir + ManualFolder + ManualLockName;
  if (LockEntries.Count = 0) and not FileExists(FileName) then
    Exit;
  var Text := LockText;
  if FileExists(FileName) then
  begin
    { git may have given it the system's line ends: that is no change }
    var Existing: string;
    var HasBom: Boolean;
    if ReadUtf8(FileName, Existing, HasBom) and (Existing.Replace(#13#10, #10) = Text) then
      Exit;
  end;
  WriteChanged(FileName, Text);
end;

procedure TManualTexts.ReadLock;
begin
  var FileName := ProjectDir + ManualFolder + ManualLockName;
  if not FileExists(FileName) then
    Exit;
  var Problem := '';
  var Line := 1;
  var Text: string;
  var HasBom: Boolean;
  if not ReadUtf8(FileName, Text, HasBom) then
    Problem := 'not UTF-8'
  else
  begin
    { a merge left as it was: its place }
    var Lines := LinesOf(Text);
    for var I := High(Lines) downto 0 do
      if Lines[I].StartsWith('<<<<<<<') then
      begin
        Problem := 'an unresolved merge';
        Line := I + 1;
      end;
  end;
  if Problem = '' then
  begin
    var Root: TJsonObject := nil;
    try
      try
        Root := ParseJsonObject(Text);
      except
        on EJsonException do
          Root := nil;
      end;
      if Root = nil then
        Problem := 'not a JSON object'
      else if (Root.Types['format'] <> jdtInt) or (Root.I['format'] <> 1) then
        Problem := 'not the format this lumi reads (1)'
      else if Root.Types['texts'] <> jdtObject then
        Problem := 'no "texts"'
      else
      begin
        var Texts := Root.O['texts'];
        for var I := 0 to Texts.Count - 1 do
        begin
          var Key := Texts.Names[I];
          if (Texts.Types[Key] <> jdtObject) or (Texts.O[Key].Types['facts'] <> jdtObject) then
          begin
            Problem := 'no "facts" for ' + Key;
            Break;
          end;
          var Saved := Texts.O[Key];
          var SavedFacts := Saved.O['facts'];
          var Entry := TManualLockEntry.Create;
          LockEntries.AddOrSetValue(Key, Entry);
          if SavedFacts.Types['kind'] = jdtString then
            Entry.Facts.Kind := SavedFacts.S['kind'];
          if SavedFacts.Types['label'] = jdtString then
            Entry.Facts.LabelText := SavedFacts.S['label'];
          if SavedFacts.Types['shortcut'] = jdtString then
            Entry.Facts.ShortCutName := SavedFacts.S['shortcut'];
          if SavedFacts.Types['hint'] = jdtString then
            Entry.Facts.Hint := SavedFacts.S['hint'];
          Entry.Facts.ReadOnly := (SavedFacts.Types['readOnly'] = jdtBool) and SavedFacts.B['readOnly'];
          if SavedFacts.Types['items'] = jdtArray then
            for var J := 0 to SavedFacts.A['items'].Count - 1 do
              Entry.Facts.Choices := Entry.Facts.Choices + [SavedFacts.A['items'].S[J]];
          if Saved.Types['text'] = jdtString then
            Entry.TextHash := Saved.S['text'];
          if Saved.Types['source'] = jdtString then
            Entry.Origin := Saved.S['source'];
          if Saved.Types['state'] = jdtString then
            Entry.State := Saved.S['state'];
        end;
      end;
    finally
      Root.Free;
    end;
  end;
  if Problem = '' then
    Exit;
  Broken := True;
  Diagnostics := Diagnostics + [NewDiagnostic(FileName, Line, 1, 'error', 'LUMI0065',
    'the lock cannot be read (' + Problem + '): it is not written over, its record of what changed would be lost')];
end;

{ the lock's name of a used section: the keys as the text file writes them, so a name's case does not make a new line }
function LockKeyOf(ATexts: TManualTexts; const ALanguage, AFullKey: string): string;
begin
  Result := ALanguage + '/' + AFullKey;
  if ATexts.LockEntries.ContainsKey(Result) then
    Exit;
  for var Key in ATexts.LockEntries.Keys do
    if SameText(Key, Result) then
      Exit(Key);
end;

function TManualTexts.StateOf(const AFacts: TManualFacts; const ALanguage: string; AItem: TManualItem): string;
begin
  var TextFile_: TManualTextFile;
  var Section: Integer;
  if not FindText(ALanguage, AItem, TextFile_, Section) or (TextFile_.Sections[Section].Body = '') then
    Exit('missing');
  Result := 'ok';
  var FullKey := TextFile_.FullKeyOf(Section);
  var Entry: TManualLockEntry;
  if not LockEntries.TryGetValue(LockKeyOf(Self, ALanguage, FullKey), Entry) or
    (Entry.TextHash <> TextHash(TextFile_.Sections[Section].Body)) then
    Exit;
  var Target := AFacts.FindTarget(FullKey);
  if Assigned(Target) and (FactsChange(Entry.Facts, LockFactsOf(Target)) <> '') then
    Exit('stale');
  if Entry.State = 'draft' then
    Result := 'draft';
end;

{$ENDREGION}

{$REGION 'what the manual shows'}

function ManualLanguages(const AFacts: TManualFacts; const ATexts: TManualTexts; const AOptions: TManualOptions): TArray<string>;
begin
  if Length(AOptions.OnlyLanguages) > 0 then
    Exit(AOptions.OnlyLanguages);
  if Length(AOptions.Languages) > 0 then
    Exit(AOptions.Languages);
  if Length(ATexts.Languages) > 0 then
    Exit(ATexts.Languages);
  for var Form in AFacts.Forms do
  begin
    var Names := Form.Root.LabelText;
    for var Item in Form.Items do
      Names := Names + Item.LabelText;
    for var Character in Names do
      if (Ord(Character) >= $AC00) and (Ord(Character) <= $D7A3) then
        Exit(['ko']);
  end;
  Result := ['en'];
end;

type
  { one language's view of the facts: names and texts, and what is on a page }
  TManualView = class
  public
    Facts: TManualFacts;
    Texts: TManualTexts;
    Language: string;
    { the text's body ('' none) }
    function BodyOf(AItem: TManualItem): string;
    { the text's own name, else the form's }
    function NameOf(AItem: TManualItem): string;
    { someone wrote a text or a name }
    function IsWritten(AItem: TManualItem): Boolean;
    { the page has it: on the screen, or written about }
    function IsShown(AItem: TManualItem): Boolean;
    { a popup menu's place on the page: a control opens it, or it or an item of it is written about }
    function IsPopupShown(APopup: TManualItem): Boolean;
    { the popup menus of a page: the ones its controls open, then its own that are written about }
    function PopupsOf(AForm: TManualForm): TArray<TManualPopupUse>;
    { the items of a form a reader wants a text for }
    function WantedOf(AForm: TManualForm): TArray<TManualItem>;
  end;

function TManualView.BodyOf(AItem: TManualItem): string;
begin
  var TextFile_: TManualTextFile;
  var Section: Integer;
  Result := if Texts.FindText(Language, AItem, TextFile_, Section) then TextFile_.Sections[Section].Body else '';
end;

function TManualView.NameOf(AItem: TManualItem): string;
begin
  { the first of its keys that gives a name: a derived form's text without one leaves the base's }
  for var Key in AItem.TextKeys do
  begin
    var Place: Int64;
    if not Texts.FIndex.TryGetValue(LowerCase(Language + '/' + Key), Place) then
      Continue;
    var Section := Texts.Files[Integer(Place shr 32)].Sections[Integer(Place and $FFFFFFFF)];
    if Section.LabelText <> '' then
      Exit(Section.LabelText);
  end;
  Result := AItem.LabelText;
end;

function TManualView.IsWritten(AItem: TManualItem): Boolean;
begin
  var TextFile_: TManualTextFile;
  var Section: Integer;
  Result := Texts.FindText(Language, AItem, TextFile_, Section);
end;

function TManualView.IsShown(AItem: TManualItem): Boolean;
begin
  if AItem.IsActionEntry then
    Exit(not AItem.HiddenItself and not (Assigned(AItem.Action) and AItem.Action.Hidden and not IsWritten(AItem)));
  Result := IsWritten(AItem) or not (AItem.Hidden or (AItem.Kind = mkControl) or (AItem.Kind = mkText));
end;

function TManualView.IsPopupShown(APopup: TManualItem): Boolean;

  function HasWritten(AItem: TManualItem): Boolean;
  begin
    Result := not AItem.IsActionEntry and IsWritten(AItem);
    for var Child in AItem.Children do
      Result := Result or HasWritten(Child);
  end;

begin
  Result := not APopup.Hidden or HasWritten(APopup);
end;

function TManualView.PopupsOf(AForm: TManualForm): TArray<TManualPopupUse>;
begin
  Result := nil;
  for var Use in AForm.PopupUses do
  begin
    var IsThere := False;
    for var Added in Result do
      IsThere := IsThere or (Added.Popup = Use.Popup);
    if not IsThere then
      Result := Result + [Use];
  end;
  for var Popup in AForm.Popups do
    if Popup.Hidden and IsPopupShown(Popup) then
    begin
      var Use := Default(TManualPopupUse);
      Use.Popup := Popup;
      Result := Result + [Use];
    end;
end;

function TManualView.WantedOf(AForm: TManualForm): TArray<TManualItem>;
var
  Wanted: TArray<TManualItem>;

  procedure Want(AItem: TManualItem);
  begin
    { an action's entry stands for its action }
    var Target := if AItem.IsActionEntry then AItem.Action else AItem;
    if (Target = nil) or (Target.Key = '') then
      Exit;
    for var Added in Wanted do
      if Added = Target then
        Exit;
    Wanted := Wanted + [Target];
  end;

  procedure Look(AItem: TManualItem; AIsShown: Boolean);
  begin
    for var Child in AItem.Children do
    begin
      var ChildShown := AIsShown and (if AItem.Kind = mkPopup then not Child.HiddenItself else IsShown(Child));
      if ChildShown and (InList(Child.Kind, [mkButton, mkInput, mkChoice, mkCheck]) or
        ((Child.Kind = mkMenuItem) and (Child.Children.Count = 0))) then
        Want(Child);
      Look(Child, if (Child.Kind = mkGroup) or (Child.Kind = mkMenu) then AIsShown else ChildShown);
    end;
  end;

begin
  Wanted := nil;
  Look(AForm.Root, True);
  for var Use in PopupsOf(AForm) do
    Look(Use.Popup, True);
  { an action only its shortcut runs }
  for var Item in AForm.Items do
    if (Item.Kind = mkAction) and (Item.ShortCutName <> '') and IsShown(Item) then
      Want(Item);
  Result := Wanted;
end;

{$ENDREGION}

{$REGION 'checks'}

{ docs\manual\<language>\words.json, an object of the generator's words in another language (item, kind, ..: ManualWords);
  False when it cannot be read }
function ReadWords(const AFileName: string; AWords: TDictionary<string, string>): Boolean; forward;

{ a page of the author's own that has the file name of a form's page }
function PageOfForm(const AFacts: TManualFacts; AFile: TManualTextFile): TManualForm;
begin
  Result := AFacts.FindForm(ChangeFileExt(ExtractFileName(AFile.FileName), ''));
  if Assigned(Result) and not Result.HasPage then
    Result := nil;
end;

{ a text without its target: the one item of the same kind and name that has neither a text nor a lock line }
function RenamedTo(const AFacts: TManualFacts; const ATexts: TManualTexts; const ALanguage, AFullKey: string): string;
begin
  Result := '';
  var Entry: TManualLockEntry;
  if not ATexts.LockEntries.TryGetValue(LockKeyOf(ATexts, ALanguage, AFullKey), Entry) then
    Exit;
  var Form := AFacts.FindForm(Copy(AFullKey, 1, Pos('.', AFullKey + '.') - 1));
  if (Form = nil) or (Entry.Facts.LabelText = '') then
    Exit;
  for var Item in Form.Items do
  begin
    if (Item.Kind <> Entry.Facts.Kind) or (Item.LabelText <> Entry.Facts.LabelText) then
      Continue;
    var Place: Int64;
    if ATexts.LockEntries.ContainsKey(LockKeyOf(ATexts, ALanguage, Item.FullKey)) or
      (ATexts.FIndex.TryGetValue(LowerCase(ALanguage + '/' + Item.FullKey), Place) and
      IsWritten(ATexts.Files[Integer(Place shr 32)].Sections[Integer(Place and $FFFFFFFF)])) then
      Continue;
    if Result <> '' then
      Exit('');
    Result := Item.FullKey;
  end;
end;

{ a text file without its form: the one form without a text file that has most (60%) of its keys }
function FormRenamedTo(const AFacts: TManualFacts; const ATexts: TManualTexts; AFile: TManualTextFile): string;
begin
  Result := '';
  for var Form in AFacts.Forms do
  begin
    if Assigned(ATexts.FileOf(AFile.Language, Form.FormClass)) then
      Continue;
    var Keys := 0;
    var Found := 0;
    for var Section in AFile.Sections do
      if Section.Key <> '' then
      begin
        Inc(Keys);
        if Assigned(AFacts.FindTarget(Form.FormClass + '.' + Section.Key)) then
          Inc(Found);
      end;
    if (Keys = 0) or (Found * 100 < Keys * 60) then
      Continue;
    if Result <> '' then
      Exit('');
    Result := Form.FormClass;
  end;
end;

function CheckManual(const AFacts: TManualFacts; const ATexts: TManualTexts; const AOptions: TManualOptions): TManualDiagnostics;
var
  Found: TManualDiagnostics;

  procedure Add(const AFileName: string; ALine: Integer; const ASeverity, ACode, AText: string;
    const AOldKey: string = ''; const ARenameKey: string = '');
  begin
    var Diagnostic := NewDiagnostic(AFileName, ALine, 1, ASeverity, ACode, AText);
    Diagnostic.OldKey := AOldKey;
    Diagnostic.RenameKey := ARenameKey;
    for var Existing in Found do
      if (Existing.FileName = AFileName) and (Existing.Line = ALine) and (Existing.Text = AText) then
        Exit;
    Found := Found + [Diagnostic];
  end;

begin
  Found := ATexts.Diagnostics + AFacts.Diagnostics;
  var Languages := ManualLanguages(AFacts, ATexts, AOptions);
  var Words := autofree TDictionary<string, string>.Create;
  for var Language in Languages do
  begin
    var WordFile := ATexts.ProjectDir + ManualFolder + Language + '\words.json';
    if not ReadWords(WordFile, Words) then
      Add(WordFile, 1, 'error', 'LUMI0065', 'the word file is not a JSON object');
  end;

  for var TextFile_ in ATexts.Files do
  begin
    if not InList(TextFile_.Language, Languages) then
      Continue;
    if TextFile_.FormClass = '' then
    begin
      var Taken := PageOfForm(AFacts, TextFile_);
      if Assigned(Taken) then
        Add(TextFile_.FileName, 1, 'warning', 'LUMI0065',
          Format('the page has the file name of %s''s page but does not start with # `%s`: it is left out',
          [Taken.FormClass, Taken.FormClass]));
      Continue;
    end;
    if TextFile_.TextAbove >= 0 then
      Add(TextFile_.FileName, TextFile_.TextAbove + 1, 'warning', 'LUMI0065',
        'text above the form''s heading: it is left out of the manual');
    if InList(TextFile_.FormClass, AFacts.BrokenClasses) then
      Continue;
    if AFacts.FindForm(TextFile_.FormClass) = nil then
    begin
      var NewClass := FormRenamedTo(AFacts, ATexts, TextFile_);
      Add(TextFile_.FileName, TextFile_.Sections[0].HeadLine + 1, 'warning', 'LUMI0060',
        Format('no form %s; its texts are left out', [TextFile_.FormClass]) +
        (if NewClass <> '' then Format(' (renamed to %s?)', [NewClass]) else ''),
        TextFile_.FormClass, NewClass);
      Continue;
    end;

    for var I := 0 to High(TextFile_.Sections) do
    begin
      var Section := TextFile_.Sections[I];
      if not IsTarget(Section) then
        Continue;
      var FullKey := TextFile_.FullKeyOf(I);
      if not Section.IsUsed then
      begin
        Add(TextFile_.FileName, Section.HeadLine + 1, 'warning', 'LUMI0064',
          Format('a second text for %s; the first is used', [FullKey]));
        Continue;
      end;
      if not IsWritten(Section) then
        Continue;
      var Target := AFacts.FindTarget(FullKey);
      if Target = nil then
      begin
        var NewKey := RenamedTo(AFacts, ATexts, TextFile_.Language, FullKey);
        Add(TextFile_.FileName, Section.HeadLine + 1, 'warning', 'LUMI0060',
          Format('no %s in %s; its text is left out', [Section.Key, TextFile_.FormClass]) +
          (if NewKey <> '' then Format(' (renamed to %s?)', [Copy(NewKey, Pos('.', NewKey) + 1, MaxInt)]) else ''),
          FullKey, NewKey);
        Continue;
      end;
      var Entry: TManualLockEntry;
      if (Section.Body = '') or not ATexts.LockEntries.TryGetValue(LockKeyOf(ATexts, TextFile_.Language, FullKey), Entry) or
        (Entry.TextHash <> TextHash(Section.Body)) then
        Continue;
      var Change := FactsChange(Entry.Facts, LockFactsOf(Target));
      if Change <> '' then
        Add(TextFile_.FileName, Section.HeadLine + 1, 'warning', 'LUMI0061',
          Format('%s changed since its text was written: %s', [if Section.IsForm then TextFile_.FormClass else Section.Key, Change]));
    end;
  end;

  if not AOptions.RequireText and not AOptions.AllHints then
    Exit(Found);
  var View := autofree TManualView.Create;
  View.Facts := AFacts;
  View.Texts := ATexts;
  for var Language in Languages do
  begin
    View.Language := Language;
    for var Form in AFacts.Forms do
    begin
      if not Form.HasPage and not ((Form.PageKind = 'dataModule') and not Form.Excluded) then
        Continue;
      var Wanted := View.WantedOf(Form);
      var Missing := 0;
      for var Item in Wanted do
        if View.BodyOf(Item) = '' then
          Inc(Missing);
      if Missing > 0 then
      begin
        var TextFile_ := ATexts.FileOf(Language, Form.FormClass);
        Add(if Assigned(TextFile_) then TextFile_.FileName else Form.FileName,
          if Assigned(TextFile_) then TextFile_.Sections[0].HeadLine + 1 else Form.Root.Line,
          if AOptions.RequireText then 'warning' else 'hint', 'LUMI0062',
          Format('%s: %d of %d items of %s have no text', [Language, Missing, Length(Wanted), Form.FormClass]));
      end;

      if not AOptions.AllHints or not Form.HasPage then
        Continue;
      if (Form.Root.LabelFrom = 'class') and (View.NameOf(Form.Root) = Form.FormClass) then
        Add(Form.Root.FileName, Form.Root.Line, 'hint', 'LUMI0063',
          Format('%s has no caption: its page is titled with its class', [Form.FormClass]));
      for var Item in Form.Items do
        if Item.UnknownClass and not Item.Hidden and not View.IsWritten(Item) then
          Add(Item.FileName, Item.Line, 'hint', 'LUMI0063',
            Format('%s: the manual does not know what a %s is; it is left out until a text is written for it',
            [Item.Key, Item.ControlClass]))
        else if InList(Item.Kind, [mkButton, mkInput, mkChoice, mkCheck, mkColumn, mkMenuItem, mkControl]) and
          View.IsShown(Item) and (View.NameOf(Item) = '') then
          Add(Item.FileName, Item.Line, 'hint', 'LUMI0063',
            Format('%s has no caption, label or hint: it is left out (name it in its text: ## `%s` Name)', [Item.Key, Item.Key]));
    end;
  end;
  Result := Found;
end;

{$ENDREGION}

{$REGION 'pages'}

type
  TManualWord = record
    Id, English, Korean: string;
  end;

const
  ManualWords: array[0..17] of TManualWord = (
    (Id: 'item'; English: 'Item'; Korean: '항목'), (Id: 'kind'; English: 'Kind'; Korean: '종류'),
    (Id: 'shortcut'; English: 'Shortcut'; Korean: '단축키'), (Id: 'description'; English: 'Description'; Korean: '설명'),
    (Id: 'note'; English: 'Note'; Korean: '비고'), (Id: 'column'; English: 'Column'; Korean: '열'),
    (Id: 'command'; English: 'Command'; Korean: '기능'), (Id: 'button'; English: 'Button'; Korean: '버튼'),
    (Id: 'input'; English: 'Input'; Korean: '입력란'), (Id: 'choice'; English: 'Choice'; Korean: '선택'),
    (Id: 'check'; English: 'Option'; Korean: '확인란'), (Id: 'control'; English: 'Control'; Korean: '컨트롤'),
    (Id: 'text'; English: 'Text'; Korean: '글자'), (Id: 'list'; English: 'List'; Korean: '목록'),
    (Id: 'menu'; English: 'Menu'; Korean: '메뉴'), (Id: 'popupMenu'; English: 'Shortcut menu'; Korean: '바로 가기 메뉴'),
    (Id: 'shortcuts'; English: 'Keyboard shortcuts'; Korean: '단축키'),
    (Id: 'readOnly'; English: 'Read-only'; Korean: '읽기 전용'));

type
  { a table being made: a column whose cells are all empty is left out }
  TManualTable = record
    Heads: TArray<string>;
    Rows: TArray<TArray<string>>;
    procedure Add(const ACells: TArray<string>);
    function ToMarkdown: string;
  end;

  TPageWriter = class
  public
    View: TManualView;
    Words: TDictionary<string, string>;
    Page: TStringBuilder;
    { the unnamed lists of a page: "List 1", "List 2" when there are more than one }
    UnnamedLists: TList<TManualItem>;
    { the long texts already on the page: an action's stands in a menu and on a button }
    Detailed: TList<TManualItem>;
    constructor Create;
    destructor Destroy; override;
    function Word(const AId: string): string;
    procedure Block(const AText: string);
    procedure Heading(ALevel: Integer; const AText: string);
    function Shown(AItem: TManualItem): Boolean;
    function ListName(AItem: TManualItem): string;
    { the description cell; ALong gets the item when its text needs a section of its own }
    function Describe(AItem: TManualItem; var ALong: TArray<TManualItem>): string;
    procedure WriteLong(const AItems: TArray<TManualItem>; ALevel: Integer);
    function HasList(AItem: TManualItem): Boolean;
    procedure FindLists(AItem: TManualItem);
    procedure WriteHolder(AHolder: TManualItem; ALevel: Integer);
    procedure WriteList(AItem: TManualItem; ALevel: Integer);
    procedure WriteMenuTable(const AItems: TArray<TManualItem>; ALevel: Integer; AInPopup: Boolean);
    procedure WriteMenu(AMenu: TManualItem; ALevel: Integer);
    procedure WritePopups(AForm: TManualForm; ALevel: Integer);
    function FormPage(AForm: TManualForm; const AImage: string): string;
    function ShortcutsPage: string;
  end;

{ a name from a form as Markdown text: its characters stand for themselves }
function MarkdownText(const AText: string): string;
begin
  Result := '';
  for var I := 1 to Length(AText) do
  begin
    var Character := AText[I];
    { an underscore inside a word is no emphasis }
    var IsInWord := (Character = '_') and (I > 1) and (I < Length(AText)) and IsNameChar(AText[I - 1]) and IsNameChar(AText[I + 1]);
    if CharInSet(Character, ['\', '`', '*', '_', '<', '[', ']', '|']) and not IsInWord then
      Result := Result + '\';
    Result := Result + (if CharInSet(Character, [#10, #13, #9]) then ' ' else Character);
  end;
end;

{ a written text in a table's cell: its bars escaped }
function CellText(const AText: string): string;
begin
  Result := '';
  for var I := 1 to Length(AText) do
  begin
    if (AText[I] = '|') and ((I = 1) or (AText[I - 1] <> '\')) then
      Result := Result + '\';
    Result := Result + AText[I];
  end;
end;

{ a list, a quotation, a heading, a table, code: not a line of a paragraph }
function StartsBlock(const ALine: string): Boolean;
begin
  var Text := TrimLeft(ALine);
  Result := Text.StartsWith('#') or Text.StartsWith('>') or Text.StartsWith('|') or Text.StartsWith('```') or
    Text.StartsWith('~~~') or Text.StartsWith('- ') or Text.StartsWith('* ') or Text.StartsWith('+ ') or
    ALine.StartsWith('    ') or ALine.StartsWith(#9);
  if Result then
    Exit;
  var Digits := 1;
  while (Digits <= Length(Text)) and CharInSet(Text[Digits], ['0'..'9']) do
    Inc(Digits);
  Result := (Digits > 1) and (Digits < Length(Text)) and CharInSet(Text[Digits], ['.', ')']) and (Text[Digits + 1] = ' ');
end;

{ the text's first paragraph as one line ('' when it starts with something else); AIsAll: there is nothing more }
function FirstParagraph(const ABody: string; out AIsAll: Boolean): string;
begin
  Result := '';
  var Lines := LinesOf(ABody);
  var At := 0;
  while (At < Length(Lines)) and (Trim(Lines[At]) <> '') and not StartsBlock(Lines[At]) do
  begin
    Result := Result + (if Result <> '' then ' ' else '') + Trim(Lines[At]);
    Inc(At);
  end;
  { a picture does not go in a cell }
  if Pos('![', Result) > 0 then
    Result := '';
  AIsAll := (At = Length(Lines)) and (Result <> '');
end;

procedure TManualTable.Add(const ACells: TArray<string>);
begin
  Rows := Rows + [ACells];
end;

function TManualTable.ToMarkdown: string;
begin
  if Length(Rows) = 0 then
    Exit('');
  var Kept: TArray<Integer> := nil;
  for var I := 0 to High(Heads) do
  begin
    var IsEmpty := True;
    for var Row in Rows do
      IsEmpty := IsEmpty and (Row[I] = '');
    if not IsEmpty then
      Kept := Kept + [I];
  end;
  var Line := '|';
  var Rule := '|';
  for var I in Kept do
  begin
    Line := Line + ' ' + Heads[I] + ' |';
    Rule := Rule + '---|';
  end;
  Result := Line + #10 + Rule;
  for var Row in Rows do
  begin
    Line := '|';
    for var I in Kept do
      Line := Line + ' ' + Row[I] + ' |';
    Result := Result + #10 + Line;
  end;
end;

constructor TPageWriter.Create;
begin
  inherited Create;
  View := TManualView.Create;
  Words := TDictionary<string, string>.Create;
  Page := TStringBuilder.Create;
  UnnamedLists := TList<TManualItem>.Create;
  Detailed := TList<TManualItem>.Create;
end;

destructor TPageWriter.Destroy;
begin
  Detailed.Free;
  UnnamedLists.Free;
  Page.Free;
  Words.Free;
  View.Free;
  inherited Destroy;
end;

function TPageWriter.Word(const AId: string): string;
begin
  if Words.TryGetValue(AId, Result) then
    Exit;
  Result := AId;
  for var Entry in ManualWords do
    if Entry.Id = AId then
      Result := if SameText(View.Language, 'ko') then Entry.Korean else Entry.English;
end;

{ a block of the page, a blank line before it }
procedure TPageWriter.Block(const AText: string);
begin
  if AText = '' then
    Exit;
  if Page.Length > 0 then
    Page.Append(#10);
  Page.Append(AText).Append(#10);
end;

procedure TPageWriter.Heading(ALevel: Integer; const AText: string);
begin
  Block(StringOfChar('#', if ALevel > 6 then 6 else ALevel) + ' ' + AText);
end;

{ in the manual: shown and with a name }
function TPageWriter.Shown(AItem: TManualItem): Boolean;
begin
  Result := View.IsShown(AItem) and (View.NameOf(AItem) <> '');
end;

function TPageWriter.ListName(AItem: TManualItem): string;
begin
  Result := MarkdownText(View.NameOf(AItem));
  if Result <> '' then
    Exit;
  Result := Word('list');
  if UnnamedLists.Count > 1 then
    Result := Result + ' ' + IntToStr(UnnamedLists.IndexOf(AItem) + 1);
end;

function TPageWriter.Describe(AItem: TManualItem; var ALong: TArray<TManualItem>): string;
begin
  var Body := View.BodyOf(AItem);
  if Body <> '' then
  begin
    var IsAll: Boolean;
    Result := CellText(FirstParagraph(Body, IsAll));
    if not IsAll then
      ALong := ALong + [AItem];
    Exit;
  end;
  { nobody wrote one: what the program itself says }
  var Hint := AItem.Hint;
  if (Hint = '') and Assigned(AItem.Action) then
    Hint := AItem.Action.Hint;
  if Hint = '' then
    Hint := AItem.FieldDescription;
  Result := if SameText(PlainCaption(Hint), View.NameOf(AItem)) then '' else MarkdownText(Hint);
end;

procedure TPageWriter.WriteLong(const AItems: TArray<TManualItem>; ALevel: Integer);
begin
  for var Item in AItems do
  begin
    var Target := if Item.IsActionEntry and Assigned(Item.Action) then Item.Action else Item;
    if Detailed.Contains(Target) then
      Continue;
    Detailed.Add(Target);
    Heading(ALevel, MarkdownText(View.NameOf(Item)));
    Block(View.BodyOf(Item));
  end;
end;

{ a list with something to say: columns, a name or a text }
function TPageWriter.HasList(AItem: TManualItem): Boolean;
begin
  Result := False;
  if not View.IsShown(AItem) then
    Exit;
  Result := (View.NameOf(AItem) <> '') or (View.BodyOf(AItem) <> '');
  for var Column in AItem.Children do
    Result := Result or Shown(Column);
end;

procedure TPageWriter.FindLists(AItem: TManualItem);
begin
  for var Child in AItem.Children do
    if (Child.Kind = mkGrid) or (Child.Kind = mkList) then
    begin
      if HasList(Child) and (View.NameOf(Child) = '') then
        UnnamedLists.Add(Child);
    end
    else
      FindLists(Child);
end;

procedure TPageWriter.WriteList(AItem: TManualItem; ALevel: Integer);
begin
  if not HasList(AItem) then
    Exit;
  Heading(ALevel, ListName(AItem));
  Block(View.BodyOf(AItem));
  var Long: TArray<TManualItem> := nil;
  var Table := Default(TManualTable);
  { a column's note stands even when it is empty: what is not read-only can be changed }
  Table.Heads := [Word('column'), Word('description'), Word('note')];
  for var Column in AItem.Children do
    if Shown(Column) then
      Table.Add([MarkdownText(View.NameOf(Column)), Describe(Column, Long), if Column.ReadOnly then Word('readOnly') else '']);
  Block(Table.ToMarkdown);
  WriteLong(Long, ALevel + 1);
end;

{ a holder's controls: one table for what is directly in it (a panel's, an untitled group's too), then a part for each
  group and list, then the menus }
procedure TPageWriter.WriteHolder(AHolder: TManualItem; ALevel: Integer);
var
  Table: TManualTable;
  Long: TArray<TManualItem>;
  Parts: TArray<TManualItem>;

  procedure AddRow(AItem: TManualItem; const APath: string);
  begin
    var Name := View.NameOf(AItem);
    if View.IsShown(AItem) and (Name <> '') then
    begin
      var Note := if AItem.ReadOnly then Word('readOnly') else '';
      if (AItem.Kind = mkChoice) and (Length(AItem.Choices) > 0) and (Length(AItem.Choices) <= 12) then
        Note := MarkdownText(string.Join(', ', AItem.Choices));
      Table.Add([MarkdownText(APath + Name), Word(AItem.Kind), MarkdownText(AItem.ShortCutName), Describe(AItem, Long), Note]);
    end;
    { a tool button's menu: its entries after it, "압축 풀기 > 여기에 풀기" }
    if AItem.IsToolItem then
      for var Child in AItem.Children do
        AddRow(Child, APath + Name + ' > ');
  end;

  procedure Collect(AItem: TManualItem);
  begin
    for var Child in AItem.Children do
      if InList(Child.Kind, [mkButton, mkInput, mkChoice, mkCheck, mkControl, mkText]) then
        AddRow(Child, '')
      else if (Child.Kind = mkGroup) and (View.NameOf(Child) = '') then
        Collect(Child)
      else if InList(Child.Kind, [mkGroup, mkGrid, mkList, mkMenu]) then
        Parts := Parts + [Child];
  end;

begin
  Table := Default(TManualTable);
  Table.Heads := [Word('item'), Word('kind'), Word('shortcut'), Word('description'), Word('note')];
  Long := nil;
  Parts := nil;
  Collect(AHolder);
  Block(Table.ToMarkdown);
  WriteLong(Long, ALevel + 1);

  for var Part in Parts do
    if Part.Kind = mkMenu then
      WriteMenu(Part, ALevel)
    else if Part.Kind <> mkGroup then
      WriteList(Part, ALevel)
    else
    begin
      { a group with nothing in it to show has no heading either }
      var Before := Page.Length;
      Heading(ALevel, MarkdownText(View.NameOf(Part)));
      Block(View.BodyOf(Part));
      var Empty := Page.Length;
      WriteHolder(Part, ALevel + 1);
      if (Page.Length = Empty) and (View.BodyOf(Part) = '') then
        Page.Length := Before;
    end;
end;

{ menu items as rows, a submenu's by their path: "편집 > 복사" }
procedure TPageWriter.WriteMenuTable(const AItems: TArray<TManualItem>; ALevel: Integer; AInPopup: Boolean);
var
  Table: TManualTable;
  Long: TArray<TManualItem>;

  procedure AddRow(AItem: TManualItem; const APath: string);
  begin
    { a popup menu the code opens is hidden as a whole: its items are not }
    if (if AInPopup then AItem.HiddenItself and not View.IsWritten(AItem) else not View.IsShown(AItem)) then
      Exit;
    var Name := View.NameOf(AItem);
    if Name = '' then
      Exit;
    if (AItem.Children.Count = 0) or (View.BodyOf(AItem) <> '') then
      Table.Add([MarkdownText(APath + Name), MarkdownText(AItem.ShortCutName), Describe(AItem, Long)]);
    for var Child in AItem.Children do
      AddRow(Child, APath + Name + ' > ');
  end;

begin
  Table := Default(TManualTable);
  Table.Heads := [Word('item'), Word('shortcut'), Word('description')];
  Long := nil;
  for var Item in AItems do
    AddRow(Item, '');
  Block(Table.ToMarkdown);
  WriteLong(Long, ALevel);
end;

procedure TPageWriter.WriteMenu(AMenu: TManualItem; ALevel: Integer);
begin
  if not View.IsShown(AMenu) then
    Exit;
  var Name := View.NameOf(AMenu);
  Heading(ALevel, if Name <> '' then MarkdownText(Name) else Word('menu'));
  Block(View.BodyOf(AMenu));
  var Direct: TArray<TManualItem> := nil;
  for var Item in AMenu.Children do
    if Item.Children.Count = 0 then
      Direct := Direct + [Item];
  WriteMenuTable(Direct, ALevel + 1, False);
  for var Item in AMenu.Children do
    if (Item.Children.Count > 0) and Shown(Item) then
    begin
      Heading(ALevel + 1, MarkdownText(View.NameOf(Item)));
      Block(View.BodyOf(Item));
      WriteMenuTable(Item.Children.ToArray, ALevel + 2, False);
    end;
end;

procedure TPageWriter.WritePopups(AForm: TManualForm; ALevel: Integer);
begin
  var HasTitle := False;
  for var Use in View.PopupsOf(AForm) do
  begin
    if Use.Popup.Children.Count = 0 then
      Continue;
    if not HasTitle then
      Heading(ALevel, Word('popupMenu'));
    HasTitle := True;
    { its own name, else the name of what opens it }
    var Name := MarkdownText(View.NameOf(Use.Popup));
    if (Name = '') and Assigned(Use.User) and (Use.User.Kind <> mkForm) then
      Name := if (Use.User.Kind = mkGrid) or (Use.User.Kind = mkList) then ListName(Use.User) else MarkdownText(View.NameOf(Use.User));
    if Name <> '' then
      Heading(ALevel + 1, Name);
    Block(View.BodyOf(Use.Popup));
    WriteMenuTable(Use.Popup.Children.ToArray, ALevel + 2, True);
  end;
end;

{ AImage: the page's picture as the page names it, '' none }
function TPageWriter.FormPage(AForm: TManualForm; const AImage: string): string;
begin
  Page.Clear;
  Detailed.Clear;
  UnnamedLists.Clear;
  FindLists(AForm.Root);

  var Title := MarkdownText(View.NameOf(AForm.Root));
  Heading(1, Title);
  Block(View.BodyOf(AForm.Root));
  if AImage <> '' then
    Block('![' + Title + '](' + AImage + ')');
  WriteHolder(AForm.Root, 2);
  WritePopups(AForm, 2);

  { the sections that are about no control, as they are written }
  var TextFile_ := View.Texts.FileOf(View.Language, AForm.FormClass);
  if Assigned(TextFile_) then
    for var Section in TextFile_.Sections do
      if not IsTarget(Section) then
      begin
        Heading(2, Section.Title);
        Block(Section.Body);
      end;
  Result := Page.ToString;
end;

{ every form's shortcuts, '' when there are none }
function TPageWriter.ShortcutsPage: string;
begin
  Page.Clear;
  var Tables: TArray<string> := nil;
  var Titles: TArray<string> := nil;
  for var Form in View.Facts.Forms do
  begin
    if Form.Excluded or (Form.PageKind = 'frame') then
      Continue;
    var Table := Default(TManualTable);
    Table.Heads := [Word('shortcut'), Word('command'), Word('description')];
    var Long: TArray<TManualItem> := nil;
    for var Item in Form.Items do
      if ((Item.Kind = mkAction) or (Item.Kind = mkMenuItem)) and (Item.ShortCutName <> '') and Shown(Item) then
        Table.Add([MarkdownText(Item.ShortCutName), MarkdownText(View.NameOf(Item)), Describe(Item, Long)]);
    if Length(Table.Rows) = 0 then
      Continue;
    Tables := Tables + [Table.ToMarkdown];
    { a data module has no name a user knows }
    Titles := Titles + [if Form.PageKind = 'form' then MarkdownText(View.NameOf(Form.Root)) else ''];
  end;
  if Length(Tables) = 0 then
    Exit('');
  Heading(1, Word('shortcuts'));
  for var I := 0 to High(Tables) do
  begin
    if (Length(Tables) > 1) and (Titles[I] <> '') then
      Heading(2, Titles[I]);
    Block(Tables[I]);
  end;
  Result := Page.ToString;
end;

function ReadWords(const AFileName: string; AWords: TDictionary<string, string>): Boolean;
begin
  AWords.Clear;
  if not FileExists(AFileName) then
    Exit(True);
  var Text: string;
  var HasBom: Boolean;
  Result := ReadUtf8(AFileName, Text, HasBom);
  if not Result then
    Exit;
  var Root: TJsonObject := nil;
  try
    try
      Root := ParseJsonObject(Text);
    except
      on EJsonException do
        Root := nil;
    end;
    if Root = nil then
      Exit(False);
    for var I := 0 to Root.Count - 1 do
      if Root.Types[Root.Names[I]] = jdtString then
        AWords.AddOrSetValue(Root.Names[I], Root.S[Root.Names[I]]);
  finally
    Root.Free;
  end;
end;

{ the lock's lines follow the texts (6.3): a text new or edited takes the facts of now; one that is the same keeps its
  line, so what changed since stays told; a line whose text is gone goes }
procedure FollowTexts(const AFacts: TManualFacts; const ATexts: TManualTexts; const ALanguages: TArray<string>);
begin
  var Seen := autofree TStringList.Create;
  Seen.CaseSensitive := False;
  for var TextFile_ in ATexts.Files do
  begin
    if not InList(TextFile_.Language, ALanguages) then
      Continue;
    for var I := 0 to High(TextFile_.Sections) do
    begin
      var Section := TextFile_.Sections[I];
      if not IsTarget(Section) or not Section.IsUsed or (Section.Body = '') then
        Continue;
      var FullKey := TextFile_.FullKeyOf(I);
      var LockKey := LockKeyOf(ATexts, TextFile_.Language, FullKey);
      Seen.Add(LockKey);
      var Target := AFacts.FindTarget(FullKey);
      if Target = nil then
        Continue;
      var Entry: TManualLockEntry;
      var Hash := TextHash(Section.Body);
      if ATexts.LockEntries.TryGetValue(LockKey, Entry) and (Entry.TextHash = Hash) then
        Continue;
      Entry := TManualLockEntry.Create;
      Entry.Facts := LockFactsOf(Target);
      Entry.TextHash := Hash;
      ATexts.LockEntries.AddOrSetValue(LockKey, Entry);
    end;
  end;

  for var Key in ATexts.LockEntries.Keys.ToArray do
  begin
    { a --lang run leaves the other languages' lines; so does a language whose folder went, until a run without it }
    var Language := Copy(Key, 1, Pos('/', Key) - 1);
    if (InList(Language, ALanguages) or not InList(Language, ATexts.Languages)) and (Seen.IndexOf(Key) < 0) then
      ATexts.LockEntries.Remove(Key);
  end;
end;

{$ENDREGION}

{$REGION 'HTML'}

const
  FileListName = '_files.json';
  { the page a form's F1 opens (Vcl.Manual) }
  FormMapName = '_forms.json';
  { a page of ours, known by it when the list of files is gone }
  GeneratorTag = '<meta name="generator" content="lumi manual">';

type
  { data\manual\: the files made the last time are known by _files.json. Only those are deleted, and only those (or a page
    with our mark) are written over: a file put there by hand stays }
  THtmlFolder = class
  strict private
    FDir, FTitle: string;
    FListed, FWritten: TStringList;
    FKept: TArray<string>;
    procedure ReadList;
    procedure WriteBytes(const AName: string; const ABytes: TBytes; AHasMark: Boolean);
  public
    constructor Create(const ADir, ATitle: string);
    destructor Destroy; override;
    procedure AddPicture(const AName, ASource: string);
    { a page of a language from its Markdown: ko, 10-start.md }
    procedure AddPage(const ALanguage, AMarkdownName, ATitle, AMarkdown: string);
    procedure AddFormMap(const ALanguage: string; const AFacts: TManualFacts);
    { the files made the last time and not now go; a manual of some forms only (not AIsWhole) or some languages keeps the rest }
    procedure Finish(AIsWhole: Boolean; const AOnlyLanguages: TArray<string>);
    property KeptFiles: TArray<string> read FKept;
  end;

constructor THtmlFolder.Create(const ADir, ATitle: string);
begin
  inherited Create;
  FDir := IncludeTrailingPathDelimiter(ADir);
  FTitle := ATitle;
  FListed := TStringList.Create;
  FListed.CaseSensitive := False;
  FWritten := TStringList.Create;
  FWritten.CaseSensitive := False;
  FWritten.UseLocale := False;
  ReadList;
end;

destructor THtmlFolder.Destroy;
begin
  FWritten.Free;
  FListed.Free;
  inherited Destroy;
end;

procedure THtmlFolder.ReadList;
begin
  var Text: string;
  var HasBom: Boolean;
  if not FileExists(FDir + FileListName) or not ReadUtf8(FDir + FileListName, Text, HasBom) then
    Exit;
  var Root: TJsonObject := nil;
  try
    try
      Root := ParseJsonObject(Text);
    except
      { a list that cannot be read: nothing is known to be ours }
      on EJsonException do
        Exit;
    end;
    if (Root = nil) or (Root.Types['files'] <> jdtArray) then
      Exit;
    var Names := Root.A['files'];
    for var I := 0 to Names.Count - 1 do
      { a name in this folder only: the list is a file anybody can change, and what it names is deleted }
      if (Names.Types[I] = jdtString) and (Names.S[I] <> '') and (Pos('..', Names.S[I]) = 0) and (Pos(':', Names.S[I]) = 0) and
        (Pos('\', Names.S[I]) = 0) and not Names.S[I].StartsWith('/') then
        FListed.Add(Names.S[I]);
  finally
    Root.Free;
  end;
end;

procedure THtmlFolder.WriteBytes(const AName: string; const ABytes: TBytes; AHasMark: Boolean);
begin
  var FileName := FDir + AName.Replace('/', '\');
  if not HasContent(FileName, ABytes) then
  begin
    if FileExists(FileName) and (FListed.IndexOf(AName) < 0) then
    begin
      var Existing: string;
      var HasBom: Boolean;
      if not AHasMark or not ReadUtf8(FileName, Existing, HasBom) or (Pos(GeneratorTag, Existing) = 0) then
      begin
        FKept := FKept + [FileName];
        Exit;
      end;
    end;
    ForceDirectories(ExtractFilePath(FileName));
    TAtomicFile.WriteAllBytes(FileName, ABytes);
  end;
  if FWritten.IndexOf(AName) < 0 then
    FWritten.Add(AName);
end;

procedure THtmlFolder.AddPicture(const AName, ASource: string);
begin
  WriteBytes('images/' + AName, TFile.ReadAllBytes(ASource), False);
end;

procedure THtmlFolder.AddPage(const ALanguage, AMarkdownName, ATitle, AMarkdown: string);
begin
  var IsIndex := SameText(AMarkdownName, 'index.md');
  var Page := autofree TStringBuilder.Create;
  Page.Append('<!DOCTYPE html>'#10'<html lang="').Append(HtmlEscape(ALanguage)).Append('">'#10'<head>'#10'<meta charset="utf-8">'#10)
    .Append('<meta name="viewport" content="width=device-width, initial-scale=1">'#10).Append(GeneratorTag).Append(#10'<title>')
    .Append(HtmlEscape(ATitle + (if IsIndex or (ATitle = FTitle) then '' else ' - ' + FTitle))).Append('</title>'#10'<style>'#10)
    .Append(string(ManualStyle).Replace(#13#10, #10)).Append('</style>'#10'</head>'#10'<body>'#10);
  if not IsIndex then
    Page.Append('<nav><a href="index.html">').Append(HtmlEscape(FTitle)).Append('</a></nav>'#10);
  Page.Append(MarkdownPageToHtml(AMarkdown, [moHeadingIds, moPageLinks])).Append('</body>'#10'</html>'#10);
  WriteBytes(ALanguage + '/' + ChangeFileExt(AMarkdownName, '.html'), TEncoding.UTF8.GetBytes(Page.ToString), True);
end;

procedure THtmlFolder.AddFormMap(const ALanguage: string; const AFacts: TManualFacts);
begin
  var Map := '';
  for var Form in AFacts.Forms do
    if Form.HasPage then
      Map := Map + (if Map <> '' then ',' else '') + #10'  ' + JsonText(Form.FormClass) + ': ' + JsonText(Form.FormClass);
  WriteBytes(ALanguage + '/' + FormMapName, TEncoding.UTF8.GetBytes('{' + Map + #10'}'#10), False);
end;

procedure THtmlFolder.Finish(AIsWhole: Boolean; const AOnlyLanguages: TArray<string>);
begin
  for var Name in FListed do
  begin
    if FWritten.IndexOf(Name) >= 0 then
      Continue;
    var FileName := FDir + Name.Replace('/', '\');
    var Folder := Copy(Name, 1, Pos('/', Name) - 1);
    { every language's pages show the pictures: they go with a manual of all of them }
    if AIsWhole and ((Length(AOnlyLanguages) = 0) or InList(Folder, AOnlyLanguages)) then
    begin
      DeleteFile(FileName);
      { a language that is gone: its folder too, when nothing else is in it }
      RemoveDir(ExtractFilePath(FileName));
    end
    else if FileExists(FileName) then
      FWritten.Add(Name);
  end;
  FWritten.Sort;
  var Names: TArray<string> := nil;
  for var Name in FWritten do
    Names := Names + [JsonText(Name)];
  ForceDirectories(FDir);
  WriteChanged(FDir + FileListName, '{"format":1,"files":['#10'  ' + string.Join(','#10'  ', Names) + #10']}'#10);
end;

{$ENDREGION}

{$REGION 'making the manual'}

function OwnPictureOf(const AProjectDir, AFormClass: string): string;
begin
  Result := IncludeTrailingPathDelimiter(AProjectDir) + ManualFolder + 'images\' + AFormClass + '.png';
end;

function LinkTo(const AName: string): string;
begin
  Result := AName.Replace('%', '%25').Replace(' ', '%20').Replace('(', '%28').Replace(')', '%29');
end;

function ManualPageFiles(const AFacts: TManualFacts; const ATexts: TManualTexts; const AOptions: TManualOptions): TArray<string>;
begin
  Result := nil;
  var Writer := autofree TPageWriter.Create;
  Writer.View.Facts := AFacts;
  Writer.View.Texts := ATexts;
  for var Language in ManualLanguages(AFacts, ATexts, AOptions) do
  begin
    Writer.View.Language := Language;
    var Folder := ATexts.ProjectDir + ManualFolder + Language + '\';
    Result := Result + [Folder + 'index.md'];
    if Writer.ShortcutsPage <> '' then
      Result := Result + [Folder + 'shortcuts.md'];
    for var Form in AFacts.Forms do
      if Form.HasPage then
        Result := Result + [Folder + Form.FormClass + '.md'];
  end;
end;

function WriteManual(const AOptions: TManualOptions; const AFacts: TManualFacts; const ATexts: TManualTexts): TManualResult;
var
  Written: TArray<string>;
  Html: THtmlFolder;

  procedure WritePage(const AFolder, AName, ATitle, AText: string);
  begin
    WriteChanged(AFolder + AName, AText);
    Written := Written + [AFolder + AName];
    if Assigned(Html) then
      Html.AddPage(ExtractFileName(ExcludeTrailingPathDelimiter(AFolder)), AName, ATitle, AText);
  end;

begin
  if ATexts.Broken then
    raise EManualError.Create('the manual''s texts cannot be read');
  Result := Default(TManualResult);
  Result.MarkdownDir := IncludeTrailingPathDelimiter(AOptions.MarkdownDir);
  Written := nil;
  var Languages := ManualLanguages(AFacts, ATexts, AOptions);
  var Writer := autofree TPageWriter.Create;
  Writer.View.Facts := AFacts;
  Writer.View.Texts := ATexts;

  { every word file before anything is written }
  for var Language in Languages do
  begin
    var WordFile := ATexts.ProjectDir + ManualFolder + Language + '\words.json';
    if not ReadWords(WordFile, Writer.Words) then
      raise EManualError.Create(WordFile + ' is not a JSON object');
  end;

  Html := autofree (if AOptions.HtmlDir <> '' then THtmlFolder.Create(AOptions.HtmlDir, AOptions.Title) else nil);
  { pictures: docs\manual\images as it is, so that ../images/x.png is right in a text and in a page }
  var ImageDir := ATexts.ProjectDir + ManualFolder + 'images\';
  if DirectoryExists(ImageDir) then
    for var Name in EntriesOf(ImageDir, '*', False) do
    begin
      var Target := Result.MarkdownDir + 'images\' + Name;
      ForceDirectories(ExtractFilePath(Target));
      TFile.Copy(ImageDir + Name, Target, True);
      Written := Written + [Target];
      if Assigned(Html) then
        Html.AddPicture(Name, ImageDir + Name);
    end;

  { and the ones drawn; the author's own of the same name is there already }
  var Pictured: TArray<string> := nil;
  for var Form in AFacts.Forms do
    if FileExists(OwnPictureOf(ATexts.ProjectDir, Form.FormClass)) then
      Pictured := Pictured + [Form.FormClass];
  for var Picture in AOptions.Pictures do
  begin
    if InList(Picture.FormClass, Pictured) then
      Continue;
    var Name := Picture.FormClass + '.png';
    var Target := Result.MarkdownDir + 'images\' + Name;
    var Bytes := TFile.ReadAllBytes(Picture.FileName);
    ForceDirectories(ExtractFilePath(Target));
    if not HasContent(Target, Bytes) then
      TAtomicFile.WriteAllBytes(Target, Bytes);
    Written := Written + [Target];
    if Assigned(Html) then
      Html.AddPicture(Name, Picture.FileName);
    Pictured := Pictured + [Picture.FormClass];
  end;

  for var Language in Languages do
  begin
    var View := Writer.View;
    View.Language := Language;
    ReadWords(ATexts.ProjectDir + ManualFolder + Language + '\words.json', Writer.Words);
    var Folder := Result.MarkdownDir + Language + '\';
    ForceDirectories(Folder);

    var Index := autofree TStringBuilder.Create;
    var HasIndex := False;
    var HasShortcuts := False;
    { the pages of their own first, by file name: 10-시작하기.md }
    for var TextFile_ in ATexts.Files do
    begin
      if not SameText(TextFile_.Language, Language) or (TextFile_.FormClass <> '') then
        Continue;
      var Name := ExtractFileName(TextFile_.FileName);
      if Assigned(PageOfForm(AFacts, TextFile_)) then
        Continue;
      HasIndex := HasIndex or SameText(Name, 'index.md');
      HasShortcuts := HasShortcuts or SameText(Name, 'shortcuts.md');
      var Title := if TextFile_.Title <> '' then TextFile_.Title else ChangeFileExt(Name, '');
      if Length(AOptions.OnlyForms) = 0 then
        WritePage(Folder, Name, MarkdownToPlainText(Title), TextFile_.Content.Replace(#13#10, #10).Replace(#13, #10));
      if not SameText(Name, 'index.md') then
        Index.Append('- [').Append(Title).Append('](')
          .Append(LinkTo(Name)).Append(')'#10);
      Inc(Result.Pages);
    end;

    for var Form in AFacts.Forms do
    begin
      if not Form.HasPage then
        Continue;
      if (Length(AOptions.OnlyForms) = 0) or InList(Form.FormClass, AOptions.OnlyForms) then
        WritePage(Folder, Form.FormClass + '.md', View.NameOf(Form.Root), Writer.FormPage(Form,
          if InList(Form.FormClass, Pictured) then '../images/' + Form.FormClass + '.png' else ''));
      Index.Append('- [').Append(MarkdownText(View.NameOf(Form.Root))).Append('](').Append(Form.FormClass).Append('.md)'#10);
      Inc(Result.Pages);
    end;

    { a page the author made under one of these names stands }
    var Shortcuts := Writer.ShortcutsPage;
    if (Shortcuts <> '') and not HasShortcuts then
    begin
      WritePage(Folder, 'shortcuts.md', Writer.Word('shortcuts'), Shortcuts);
      Index.Append('- [').Append(Writer.Word('shortcuts')).Append('](shortcuts.md)'#10);
      Inc(Result.Pages);
    end;
    if not HasIndex then
      WritePage(Folder, 'index.md', AOptions.Title, '# ' + MarkdownText(AOptions.Title) + #10 +
        (if Index.Length > 0 then #10 + Index.ToString else ''));
    if Result.IndexFile = '' then
      Result.IndexFile := if Assigned(Html) then IncludeTrailingPathDelimiter(AOptions.HtmlDir) + Language + '\index.html'
        else Folder + 'index.md';
    if Assigned(Html) then
      Html.AddFormMap(Language, AFacts);

    for var Form in AFacts.Forms do
      if Form.HasPage or ((Form.PageKind = 'dataModule') and not Form.Excluded) then
        for var Item in View.WantedOf(Form) do
          if View.BodyOf(Item) = '' then
            Inc(Result.Missing);
  end;

  { a whole manual: the pages of forms and languages that are gone go too (out\manual holds nothing else) }
  if Length(AOptions.OnlyForms) = 0 then
    for var Folder in EntriesOf(Result.MarkdownDir, '*', True) do
    begin
      var IsImages := SameText(Folder, 'images');
      if (Length(AOptions.OnlyLanguages) > 0) and not InList(Folder, Languages) then
        Continue;
      for var Name in EntriesOf(Result.MarkdownDir + Folder, if IsImages then '*' else '*.md', False) do
        if not InList(Result.MarkdownDir + Folder + '\' + Name, Written) then
          DeleteFile(Result.MarkdownDir + Folder + '\' + Name);
      if not IsImages and not InList(Folder, Languages) then
        RemoveDir(Result.MarkdownDir + Folder);
    end;

  if Assigned(Html) then
  begin
    Html.Finish(Length(AOptions.OnlyForms) = 0, AOptions.OnlyLanguages);
    Result.HtmlDir := IncludeTrailingPathDelimiter(AOptions.HtmlDir);
    Result.KeptFiles := Html.KeptFiles;
  end;

  if not AOptions.KeepLock then
  begin
    FollowTexts(AFacts, ATexts, Languages);
    ATexts.SaveLock;
  end;
  for var Pair in ATexts.LockEntries do
    if (Pair.Value.State = 'draft') and InList(Copy(Pair.Key, 1, Pos('/', Pair.Key) - 1), Languages) then
      Inc(Result.Drafts);
  Result.Files := Written;
end;

{$ENDREGION}

{$REGION 'facts as JSON'}

function ManualFactsJson(const AProjectName: string; const AFacts: TManualFacts; const ATexts: TManualTexts;
  const ALanguages, AForms: TArray<string>; AMissingOnly: Boolean): string;

  { a list, a group and a column speak for themselves: no text is not a gap }
  function WantsText(AItem: TManualItem): Boolean;
  begin
    Result := InList(AItem.Kind, [mkForm, mkButton, mkInput, mkChoice, mkCheck, mkAction]) or
      ((AItem.Kind = mkMenuItem) and (AItem.Children.Count = 0));
  end;

  function IsMissing(AItem: TManualItem): Boolean;
  begin
    Result := False;
    if WantsText(AItem) then
      for var Language in ALanguages do
        Result := Result or (ATexts.StateOf(AFacts, Language, AItem) = 'missing');
  end;

  function StatesJson(AItem: TManualItem): string;
  begin
    Result := '';
    for var Language in ALanguages do
    begin
      var State := ATexts.StateOf(AFacts, Language, AItem);
      if (State <> 'missing') or WantsText(AItem) then
        Result := Result + (if Result <> '' then ',' else '') + JsonText(Language) + ':' + JsonText(State);
    end;
    if Result <> '' then
      Result := ',"text":{' + Result + '}';
  end;

  function ItemJson(AForm: TManualForm; AItem: TManualItem): string;
  begin
    Result := '{"key":' + JsonText(AItem.Key) + ',"kind":' + JsonText(AItem.Kind) + ',"label":' + JsonText(AItem.LabelText);
    if AItem.LabelText <> '' then
      Result := Result + ',"labelFrom":' + JsonText(AItem.LabelFrom);
    if AItem.ShortCutName <> '' then
      Result := Result + ',"shortcut":' + JsonText(AItem.ShortCutName);
    if AItem.Hint <> '' then
      Result := Result + ',"hint":' + JsonText(AItem.Hint);
    if AItem.FieldDescription <> '' then
      Result := Result + ',"description":' + JsonText(AItem.FieldDescription);
    if AItem.ReadOnly then
      Result := Result + ',"readOnly":true';
    if Length(AItem.Choices) > 0 then
      Result := Result + ',"items":' + JsonTexts(AItem.Choices);
    if Assigned(AItem.Action) then
      Result := Result + ',"action":' + JsonText(AItem.Action.FullKey);
    if AItem.Hidden then
      Result := Result + ',"hidden":true';
    { an inherited one's or a frame's place is in another file }
    if not SameText(AItem.FileName, AForm.FileName) then
      Result := Result + ',"file":' + JsonText(RelativeTo(AFacts.ProjectDir, AItem.FileName));
    Result := Result + ',"line":' + IntToStr(AItem.Line);
    if AItem.Handler <> '' then
      Result := Result + ',"handler":' + JsonText(AItem.Handler);
    if AItem.HandlerFile <> '' then
      Result := Result + ',"handlerFile":' + JsonText(AItem.HandlerFile) + ',"handlerLine":' + IntToStr(AItem.HandlerLine);
    Result := Result + StatesJson(AItem) + '}';
  end;

begin
  var Builder := autofree TStringBuilder.Create;
  Builder.Append('{"format":1,"project":').Append(JsonText(AProjectName)).Append(',"forms":[');
  var IsFirst := True;
  for var Form in AFacts.Forms do
  begin
    if (Length(AForms) > 0) and not InList(Form.FormClass, AForms) then
      Continue;
    { a frame's items are asked for on the forms it is on }
    if AMissingOnly and (Form.Excluded or (Form.PageKind = 'frame')) then
      Continue;
    var ItemsJson := '';
    for var Item in Form.Items do
      if not (AMissingOnly and not IsMissing(Item)) and not ((Item.Kind = mkText) and (Item.LabelText = '')) then
        ItemsJson := ItemsJson + (if ItemsJson <> '' then ',' else '') + #10'  ' + ItemJson(Form, Item);
    if AMissingOnly and (ItemsJson = '') and not ((Form.PageKind = 'form') and IsMissing(Form.Root)) then
      Continue;
    Builder.Append(if IsFirst then #10 else ','#10);
    IsFirst := False;
    Builder.Append(' {"key":').Append(JsonText(Form.FormClass)).Append(',"file":').Append(JsonText(Form.RelativeName))
      .Append(',"line":').Append(IntToStr(Form.Root.Line)).Append(',"label":').Append(JsonText(Form.Root.LabelText));
    if Form.PageKind <> 'form' then
      Builder.Append(',"kind":').Append(JsonText(Form.PageKind))
    else
      Builder.Append(StatesJson(Form.Root));
    if Form.Excluded then
      Builder.Append(',"excluded":true');
    Builder.Append(',"items":[').Append(ItemsJson).Append(']}');
  end;
  Builder.Append(']}');
  Result := Builder.ToString;
end;

function ManualTextsJson(const AFacts: TManualFacts; const ATexts: TManualTexts; const ALanguage, AForm: string): TJsonArray;
begin
  Result := TJsonArray.Create;
  for var TextFile_ in ATexts.Files do
  begin
    if not SameText(TextFile_.Language, ALanguage) or ((AForm <> '') and not SameText(TextFile_.FormClass, AForm)) then
      Continue;
    for var I := 0 to High(TextFile_.Sections) do
    begin
      var Section := TextFile_.Sections[I];
      if not IsTarget(Section) or not Section.IsUsed or not IsWritten(Section) then
        Continue;
      var FullKey := TextFile_.FullKeyOf(I);
      var Target := AFacts.FindTarget(FullKey);
      var Entry: TManualLockEntry;
      if not ATexts.LockEntries.TryGetValue(LockKeyOf(ATexts, ALanguage, FullKey), Entry) then
        Entry := nil;
      Result.Add(JsonObjectOf(['key', FullKey, 'text', Section.Body, 'label', Section.LabelText, 'hash', TextHash(Section.Body),
        'state', if Assigned(Target) then ATexts.StateOf(AFacts, ALanguage, Target) else 'orphan',
        'source', if Assigned(Entry) then Entry.Origin else '']));
    end;
  end;
end;

{$ENDREGION}

{$REGION 'writing texts'}

{ why AText cannot be a section's body ('' it can): a heading of the sections' level, or a code block left open,
  would take the ones after it }
function TextProblem(const AText: string): string;
begin
  Result := '';
  var Fence := Default(TFenceTracker);
  for var Line in LinesOf(AText) do
  begin
    if Fence.Take(Line) then
      Continue;
    var Title: string;
    if HeadingLevel(Line, Title) in [1, 2] then
      Exit('a heading of level 1 or 2 in the text: use ### and below');
  end;
  if Fence.IsOpen then
    Exit('a code block in the text is not closed');
  if Trim(AText) = '' then
    Exit('the text is empty');
end;

{ a section's body replaced: the lines around it, and the blank ones between, stay }
procedure ReplaceBody(AFile: TManualTextFile; ASection: Integer; const AText: string);
begin
  var Section := AFile.Sections[ASection];
  var EndText := AFile.LineEnd;
  var NewLines := LinesOf(AText);
  while (Length(NewLines) > 0) and (Trim(NewLines[0]) = '') do
    Delete(NewLines, 0, 1);
  while (Length(NewLines) > 0) and (Trim(NewLines[High(NewLines)]) = '') do
    SetLength(NewLines, Length(NewLines) - 1);

  var From := Section.BodyStart;
  var Until_ := Section.BodyEnd;
  while (From < Until_) and (Trim(AFile.LineText[From]) = '') do
    Inc(From);
  while (Until_ > From) and (Trim(AFile.LineText[Until_ - 1]) = '') do
    Dec(Until_);
  var HasNext := Section.BodyEnd < Length(AFile.LineText);
  var LastEnd := EndText;
  if From < Until_ then
    LastEnd := AFile.LineEnds[Until_ - 1]
  else
  begin
    { an empty section: a blank line under its heading, the text, a blank line before the next one }
    if AFile.LineEnds[Section.HeadLine] = '' then
      AFile.LineEnds[Section.HeadLine] := EndText;
    From := Section.BodyStart;
    Until_ := Section.BodyEnd;
    NewLines := [''] + NewLines;
    if HasNext then
      NewLines := NewLines + [''];
  end;

  var NewEnds: TArray<string> := nil;
  for var I := 0 to High(NewLines) do
    NewEnds := NewEnds + [if I < High(NewLines) then EndText else LastEnd];
  AFile.LineText := Copy(AFile.LineText, 0, From) + NewLines + Copy(AFile.LineText, Until_, MaxInt);
  AFile.LineEnds := Copy(AFile.LineEnds, 0, From) + NewEnds + Copy(AFile.LineEnds, Until_, MaxInt);
  AFile.ReadSections;
end;

{ a new section with an empty body: before the first section of its own, else at the end }
procedure AddSection(AFile: TManualTextFile; const AKey, AName: string);
begin
  var EndText := AFile.LineEnd;
  var At := Length(AFile.LineText);
  for var I := High(AFile.Sections) downto 0 do
    if not IsTarget(AFile.Sections[I]) then
      At := AFile.Sections[I].HeadLine;
  if (At > 0) and (AFile.LineEnds[At - 1] = '') then
    AFile.LineEnds[At - 1] := EndText;

  var Added: TArray<string> := ['## `' + AKey + '`' + (if AName <> '' then ' ' + AName else '')];
  if (At > 0) and (Trim(AFile.LineText[At - 1]) <> '') then
    Added := [''] + Added;
  if At < Length(AFile.LineText) then
    Added := Added + [''];
  var Ends: TArray<string> := nil;
  for var I := 0 to High(Added) do
    Ends := Ends + [EndText];
  AFile.LineText := Copy(AFile.LineText, 0, At) + Added + Copy(AFile.LineText, At, MaxInt);
  AFile.LineEnds := Copy(AFile.LineEnds, 0, At) + Ends + Copy(AFile.LineEnds, At, MaxInt);
  AFile.ReadSections;
end;

{ a target heading's line with another key (its form's class) or name; the hashes and spaces before it stay }
procedure ReplaceHeading(AFile: TManualTextFile; ALine: Integer; const AKey, AName: string);
begin
  var Line := AFile.LineText[ALine];
  AFile.LineText[ALine] := Copy(Line, 1, Pos('`', Line)) + AKey + '`' + (if AName <> '' then ' ' + AName else '');
end;

{ a form's text file, a new one in memory when it has none }
function OpenTextFile(const ATexts: TManualTexts; const ALanguage, AFormClass: string): TManualTextFile;
begin
  Result := ATexts.FileOf(ALanguage, AFormClass);
  if Assigned(Result) then
    Exit;
  Result := TManualTextFile.Create;
  ATexts.Files.Add(Result);
  Result.Language := ALanguage;
  Result.FileName := ATexts.ProjectDir + ManualFolder + ALanguage + '\' + AFormClass + '.md';
  if FileExists(Result.FileName) then
    raise EManualError.Create(Result.FileName + ' is there and is not the text of ' + AFormClass + ' (its first heading is not # `' +
      AFormClass + '`)');
  Result.SetContent('# `' + AFormClass + '`'#10);
end;

procedure SplitKey(const AFullKey: string; out AFormClass, AKey: string);
begin
  var Dot := Pos('.', AFullKey);
  AFormClass := if Dot > 0 then Copy(AFullKey, 1, Dot - 1) else AFullKey;
  AKey := if Dot > 0 then Copy(AFullKey, Dot + 1, MaxInt) else '';
end;

procedure RequireReadable(const ATexts: TManualTexts);
begin
  if ATexts.Broken then
    raise EManualError.Create('the manual''s texts cannot be read: nothing is written');
end;

procedure RequireLanguage(const ALanguage: string);
begin
  { a folder's name }
  var IsName := ALanguage <> '';
  for var Character in ALanguage do
    IsName := IsName and CharInSet(Character, ['A'..'Z', 'a'..'z', '0'..'9', '-', '_']);
  if not IsName or SameText(ALanguage, 'images') then
    raise EManualError.Create('not a language: "' + ALanguage + '"');
end;

function ManualTextItemsOf(AEntries: TJsonArray): TArray<TManualTextItem>;
begin
  Result := nil;
  for var I := 0 to AEntries.Count - 1 do
  begin
    if AEntries.Types[I] <> jdtObject then
      raise EManualError.Create('the texts are a JSON array of objects');
    var Entry := AEntries.O[I];
    var Item := Default(TManualTextItem);
    Item.Key := TextMember(Entry, 'key');
    Item.HasText := Entry.Types['text'] = jdtString;
    Item.Text := TextMember(Entry, 'text');
    Item.LabelText := TextMember(Entry, 'label');
    Item.Base := TextMember(Entry, 'base');
    Item.Origin := if Entry.Contains('source') then TextMember(Entry, 'source') else 'ai';
    Result := Result + [Item];
  end;
end;

function ManualResultsJson(const AResults: TArray<TManualSetResult>): TJsonArray;
begin
  Result := TJsonArray.Create;
  for var Answer in AResults do
  begin
    var Entry := JsonObjectOf(['key', Answer.Key, 'status', Answer.Status, 'text', Answer.TextHash]);
    if Answer.Status = 'conflict' then
      Entry.S['current'] := Answer.Current;
    if Answer.Reason <> '' then
      Entry.S['reason'] := Answer.Reason;
    Result.Add(Entry);
  end;
end;

function SetManualTexts(const AFacts: TManualFacts; const ATexts: TManualTexts; const ALanguage: string;
  const AItems: TArray<TManualTextItem>): TArray<TManualSetResult>;
begin
  RequireReadable(ATexts);
  RequireLanguage(ALanguage);
  Result := nil;
  var Changed := autofree TList<TManualTextFile>.Create;
  for var Item in AItems do
  begin
    var Answer := Default(TManualSetResult);
    Answer.Key := Item.Key;
    Answer.Status := 'written';
    var Target := AFacts.FindTarget(Item.Key);
    if Target = nil then
      Answer.Status := 'unknown'
    else
    begin
      if Item.HasText then
        Answer.Reason := TextProblem(Item.Text)
      else if Item.LabelText = '' then
        Answer.Reason := 'neither a text nor a label';
      if (Pos('`', Item.LabelText) > 0) or (Pos(#10, Item.LabelText) > 0) or (Pos(#13, Item.LabelText) > 0) then
        Answer.Reason := 'a label is one line without `';
      if (Item.Origin <> 'ai') and (Item.Origin <> 'human') then
        Answer.Reason := '"source" is ai or human';
      if Answer.Reason <> '' then
        Answer.Status := 'invalid';
    end;

    if Answer.Status = 'written' then
    begin
      { the name as the form file writes it, whatever the case it was asked in }
      var FormClass, Key: string;
      SplitKey(Target.FullKey, FormClass, Key);
      var TextFile_ := ATexts.FileOf(ALanguage, FormClass);
      var Section := if Assigned(TextFile_) then TextFile_.IndexOf(Key) else -1;
      var Current := if Section >= 0 then TextFile_.Sections[Section].Body else '';
      Answer.TextHash := TextHash(Current);
      { a text that is there is written over only by who read it: base is its hash }
      if not SameText(Item.Base, Answer.TextHash) then
      begin
        Answer.Status := 'conflict';
        Answer.Current := Current;
      end
      else
      begin
        if TextFile_ = nil then
          TextFile_ := OpenTextFile(ATexts, ALanguage, FormClass);
        if TextFile_.IndexOf(Key) < 0 then
          AddSection(TextFile_, Key, Item.LabelText);
        Section := TextFile_.IndexOf(Key);
        if (Item.LabelText <> '') and (TextFile_.Sections[Section].LabelText <> Trim(Item.LabelText)) then
        begin
          var Written := if Key = '' then TextFile_.FormClass else TextFile_.Sections[Section].Key;
          ReplaceHeading(TextFile_, TextFile_.Sections[Section].HeadLine, Written, Trim(Item.LabelText));
          TextFile_.ReadSections;
        end;
        if Item.HasText then
        begin
          ReplaceBody(TextFile_, Section, Item.Text);
          Answer.TextHash := TextHash(TextFile_.Sections[Section].Body);
          var Entry := TManualLockEntry.Create;
          Entry.Facts := LockFactsOf(Target);
          Entry.TextHash := Answer.TextHash;
          Entry.Origin := Item.Origin;
          Entry.State := if Item.Origin = 'ai' then 'draft' else 'reviewed';
          ATexts.LockEntries.AddOrSetValue(LockKeyOf(ATexts, ALanguage, TextFile_.FullKeyOf(Section)), Entry);
        end;
        if not Changed.Contains(TextFile_) then
          Changed.Add(TextFile_);
      end;
    end;
    Result := Result + [Answer];
  end;

  for var TextFile_ in Changed do
    TextFile_.Save(ATexts.SaveText);
  if Changed.Count > 0 then
  begin
    ATexts.IndexSections;
    ATexts.SaveLock;
  end;
end;

function AcceptManualTexts(const AFacts: TManualFacts; const ATexts: TManualTexts; const ALanguages, AKeys: TArray<string>;
  out ACount: Integer): TArray<string>;
begin
  RequireReadable(ATexts);
  ACount := 0;
  Result := nil;
  for var FullKey in AKeys do
  begin
    var Target := AFacts.FindTarget(FullKey);
    var FormClass, Key: string;
    SplitKey(FullKey, FormClass, Key);
    var HasText := False;
    if Assigned(Target) then
      for var Language in ALanguages do
      begin
        var TextFile_ := ATexts.FileOf(Language, FormClass);
        var Section := if Assigned(TextFile_) then TextFile_.IndexOf(Key) else -1;
        if (Section < 0) or (TextFile_.Sections[Section].Body = '') then
          Continue;
        HasText := True;
        var LockKey := LockKeyOf(ATexts, Language, TextFile_.FullKeyOf(Section));
        var Entry := TManualLockEntry.Create;
        var Hash := TextHash(TextFile_.Sections[Section].Body);
        var Existing: TManualLockEntry;
        { edited since: it is no longer what the AI wrote }
        if ATexts.LockEntries.TryGetValue(LockKey, Existing) and (Existing.TextHash = Hash) then
          Entry.Origin := Existing.Origin;
        Entry.Facts := LockFactsOf(Target);
        Entry.TextHash := Hash;
        Entry.State := 'reviewed';
        ATexts.LockEntries.AddOrSetValue(LockKey, Entry);
        Inc(ACount);
      end;
    if not HasText then
      Result := Result + [FullKey];
  end;
  if ACount > 0 then
    ATexts.SaveLock;
end;

function RenameManualKey(const ATexts: TManualTexts; const AOldKey, ANewKey: string): Integer;

  { AKey (a full one) with the new name in place of the old: itself or below it; '' neither }
  function Renamed(const AKey: string): string;
  begin
    Result := '';
    if SameText(AKey, AOldKey) then
      Result := ANewKey
    else if AKey.StartsWith(AOldKey + '.', True) then
      Result := ANewKey + Copy(AKey, Length(AOldKey) + 1, MaxInt);
  end;

begin
  RequireReadable(ATexts);
  Result := 0;
  var OldClass, OldName, NewClass, NewName: string;
  SplitKey(AOldKey, OldClass, OldName);
  SplitKey(ANewKey, NewClass, NewName);
  if (OldClass = '') or (NewClass = '') or ((OldName = '') <> (NewName = '')) or
    ((OldName <> '') and not SameText(OldClass, NewClass)) or (Pos('`', ANewKey) > 0) then
    raise EManualError.Create('a key takes another name on the same form (TForm.Old TForm.New), or a form another class (TOld TNew)');
  if SameText(AOldKey, ANewKey) then
    Exit;

  { a name that has a text already: neither is lost }
  for var TextFile_ in ATexts.Files do
    if SameText(TextFile_.FormClass, OldClass) then
    begin
      if OldName = '' then
      begin
        if Assigned(ATexts.FileOf(TextFile_.Language, NewClass)) then
          raise EManualError.Create(NewClass + ' has a text file in ' + TextFile_.Language);
        Continue;
      end;
      for var I := 0 to High(TextFile_.Sections) do
        if IsTarget(TextFile_.Sections[I]) and (Renamed(TextFile_.FullKeyOf(I)) <> '') then
        begin
          var Taken := TextFile_.IndexOf(Copy(Renamed(TextFile_.FullKeyOf(I)), Length(NewClass) + 2, MaxInt));
          if (Taken >= 0) and IsWritten(TextFile_.Sections[Taken]) then
            raise EManualError.Create(Renamed(TextFile_.FullKeyOf(I)) + ' has a text in ' + TextFile_.Language);
        end;
    end;

  for var TextFile_ in ATexts.Files do
  begin
    if not SameText(TextFile_.FormClass, OldClass) then
      Continue;
    var Count := 0;
    for var I := 0 to High(TextFile_.Sections) do
    begin
      var Section := TextFile_.Sections[I];
      if not IsTarget(Section) or ((OldName = '') <> Section.IsForm) then
        Continue;
      var NewKey := Renamed(TextFile_.FullKeyOf(I));
      if NewKey = '' then
        Continue;
      ReplaceHeading(TextFile_, Section.HeadLine, if Section.IsForm then NewKey else Copy(NewKey, Length(NewClass) + 2, MaxInt),
        Section.LabelText);
      Inc(Count);
    end;
    if Count = 0 then
      Continue;
    Inc(Result, Count);
    TextFile_.ReadSections;
    TextFile_.Save(ATexts.SaveText);
  end;

  for var LockKey in ATexts.LockEntries.Keys.ToArray do
  begin
    var Slash := Pos('/', LockKey);
    var NewKey := Renamed(Copy(LockKey, Slash + 1, MaxInt));
    if NewKey = '' then
      Continue;
    var Entry := ATexts.LockEntries.ExtractPair(LockKey).Value;
    ATexts.LockEntries.AddOrSetValue(Copy(LockKey, 1, Slash) + NewKey, Entry);
  end;
  ATexts.IndexSections;
  ATexts.SaveLock;
end;

function AddManualPage(const AFacts: TManualFacts; const ATexts: TManualTexts; const ALanguage, AFormClass: string): string;
begin
  RequireReadable(ATexts);
  RequireLanguage(ALanguage);
  var Form := AFacts.FindForm(AFormClass);
  if Form = nil then
    raise EManualError.Create('no form ' + AFormClass);
  var IsNew := ATexts.FileOf(ALanguage, Form.FormClass) = nil;
  var TextFile_ := OpenTextFile(ATexts, ALanguage, Form.FormClass);
  var View := autofree TManualView.Create;
  View.Facts := AFacts;
  View.Texts := ATexts;
  View.Language := ALanguage;
  ATexts.IndexSections;
  var IsChanged := IsNew;
  for var Item in View.WantedOf(Form) do
  begin
    { another module's action is written about in that module's file }
    var FormClass, Key: string;
    SplitKey(Item.FullKey, FormClass, Key);
    if not SameText(FormClass, Form.FormClass) or (View.BodyOf(Item) <> '') or (TextFile_.IndexOf(Key) >= 0) then
      Continue;
    AddSection(TextFile_, Key, '');
    IsChanged := True;
  end;
  if IsChanged then
    TextFile_.Save(ATexts.SaveText);
  ATexts.IndexSections;
  Result := TextFile_.FileName;
end;

{$ENDREGION}

end.
