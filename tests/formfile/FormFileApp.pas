program FormFileApp;

{ The form file syntax: every value kind loads into the components, and
  malformed text gives its diagnostic code. Prints one line per check. }

uses
  SysUtils, Classes, Vcl.Base.Graphics, Vcl.FormFile, Vcl.FormFile.Design, Vcl.FormFile.Check;

type
  TTestMode = (tmSlow, tmFast);
  TTestOption = (toOne, toTwo, toThree);
  TTestOptions = set of TTestOption;

  TTestInner = class(TPersistent)
  private
    FX, FY: Integer;
  published
    property X: Integer read FX write FX;
    property Y: Integer read FY write FY;
  end;

  TTestItem = class(TCollectionItem)
  private
    FCaption: string;
    FSize: Integer;
  published
    property Caption: string read FCaption write FCaption;
    property Size: Integer read FSize write FSize;
  end;

  TTestThing = class(TComponent)
  private
    FText, FNotes: string;
    FCount, FLeft, FTop, FWidth, FHeight: Integer;
    FRatio: Double;
    FFlag: Boolean;
    FMode: TTestMode;
    FOptions: TTestOptions;
    FInner: TTestInner;
    FItems: TCollection;
    FOnPing: TNotifyEvent;
    FLink: TTestThing;
    FPicture: TPicture;
    FLines: TStrings;
    FRemark: string;
    procedure SetCount(AValue: Integer);
    procedure SetPicture(AValue: TPicture);
    procedure SetLines(AValue: TStrings);
  protected
    procedure Loaded; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    property Text: string read FText write FText;
    property Notes: string read FNotes write FNotes;
    property Count: Integer read FCount write SetCount;
    property Ratio: Double read FRatio write FRatio;
    property Flag: Boolean read FFlag write FFlag;
    property Mode: TTestMode read FMode write FMode;
    property Options: TTestOptions read FOptions write FOptions;
    property Left: Integer read FLeft write FLeft;
    property Top: Integer read FTop write FTop;
    property Width: Integer read FWidth write FWidth;
    property Height: Integer read FHeight write FHeight;
    property Inner: TTestInner read FInner;
    property Items: TCollection read FItems;
    property OnPing: TNotifyEvent read FOnPing write FOnPing;
    property Link: TTestThing read FLink write FLink;
    property Picture: TPicture read FPicture write SetPicture;
    property Lines: TStrings read FLines write SetLines;
    property Remark: string read FRemark write FRemark;
  end;

  TTestRoot = class(TComponent)
  published
    First, Second: TTestThing;
    procedure Pinged(Sender: TObject);
  end;

  { a form derived from TTestRoot: Derived.form extends Test.form }
  TTestDerived = class(TTestRoot)
  published
    Third, Extra: TTestThing;
  end;

type
  { a component class nothing registers: a form file finds it as the type of its form's published field }
  TTestUnregistered = class(TComponent)
  private
    FCount: Integer;
  published
    property Count: Integer read FCount write FCount;
  end;

  TTestHolder = class(TComponent)
  published
    Hidden: TTestUnregistered;
  end;

constructor TTestThing.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FInner := TTestInner.Create;
  FItems := TCollection.Create(TTestItem);
  FPicture := TPicture.Create;
  FLines := TStringList.Create;
end;

var
  { what First was told, and in which state it and its form were: L loading, R reading }
  Steps: string = '';

function StateText(AComponent: TComponent): string;
begin
  Result := (if csLoading in AComponent.ComponentState then 'L' else '') +
    (if csReading in AComponent.ComponentState then 'R' else '');
end;

procedure TTestThing.SetCount(AValue: Integer);
begin
  FCount := AValue;
  if Name = 'First' then
    Steps += Format('%d:%s/%s ', [AValue, StateText(Self), StateText(Owner)]);
end;

procedure TTestThing.Loaded;
begin
  inherited Loaded;
  if Name = 'First' then
    Steps += Format('loaded:%s/%s ', [StateText(Self), StateText(Owner)]);
end;

procedure TTestThing.SetPicture(AValue: TPicture);
begin
  FPicture.Assign(AValue);
end;

procedure TTestThing.SetLines(AValue: TStrings);
begin
  FLines.Assign(AValue);
end;

destructor TTestThing.Destroy;
begin
  FLines.Free;
  FPicture.Free;
  FItems.Free;
  FInner.Free;
  inherited Destroy;
end;

var
  Pings: Integer = 0;

procedure TTestRoot.Pinged(Sender: TObject);
begin
  Inc(Pings);
end;

{$embedstr TestFormText 'Test.form'}
{$R 'Test.form'}
{$R 'Derived.form'}

type
  { a form and a data module it refers into }
  TLinkModule = class(TComponent)
  published
    Source: TTestThing;
  public
    procedure AfterConstruction; override;
  end;

  TLinkUser = class(TComponent)
  published
    Reader: TTestThing;
  public
    procedure AfterConstruction; override;
  end;

procedure TLinkModule.AfterConstruction;
begin
  inherited AfterConstruction;
  LoadRegisteredForm(Self);
end;

procedure TLinkUser.AfterConstruction;
begin
  inherited AfterConstruction;
  LoadRegisteredForm(Self);
end;

procedure Check(const AName: string; AOk: Boolean; const ADetail: string);
begin
  WriteLn(if AOk then 'ok   ' else 'FAIL ', AName, ': ', ADetail);
end;

{ the first diagnostic code of a malformed text }
function FirstCode(const AText: string): string;
begin
  var Diags := CheckFormText(TTestRoot, AText, 'bad.form');
  Result := if Length(Diags) > 0 then Format('%s@%d', [Diags[0].Code, Diags[0].Line]) else 'none';
end;

{ --syntax <file>...: the syntax of form files (lumi migrate's output), one line per diagnostic }
function CheckSyntaxFiles: Boolean;
begin
  Result := ParamStr(1) = '--syntax';
  if not Result then
    Exit;
  var Failed := 0;
  for var Index := 2 to ParamCount do
  begin
    var Lines := TStringList.Create;
    Lines.LoadFromFile(ParamStr(Index), TEncoding.UTF8);
    var Text := Lines.Text;
    Lines.Free;
    for var Diag in CheckFormSyntax(Text, ParamStr(Index)) do
    begin
      WriteLn(Diag.ToText);
      Inc(Failed);
    end;
  end;
  WriteLn(Format('syntax: %d files, %d diagnostics', [ParamCount - 1, Failed]));
  ExitCode := if Failed > 0 then 1 else 0;
end;

begin
  if CheckSyntaxFiles then
    Exit;
  RegisterFormClasses([TTestThing]);
  { classes the program declares: no unit for lumi's registration to use }
  RegisterForms([TTestRoot, TTestDerived]);
  RegisterFormText(TLinkModule, 'format 1' + sLineBreak + 'form LinkModule: TLinkModule {' + sLineBreak +
    '  Source: TTestThing {' + sLineBreak + '  }' + sLineBreak + '}', 'LinkModule.form');
  RegisterFormText(TLinkUser, 'format 1' + sLineBreak + 'form LinkUser: TLinkUser {' + sLineBreak +
    '  Reader: TTestThing {' + sLineBreak + '    Link = LinkModule.Source' + sLineBreak + '  }' + sLineBreak + '}',
    'LinkUser.form');
  RegisterForms([TLinkModule, TLinkUser]);
  { lumi build checks the registered forms through this }
  if HandleFormCheck then
    Exit;
  var Diags := CheckRegisteredForms;
  Check('check', Length(Diags) = 0, IntToStr(Length(Diags)) + ' diagnostics' +
    (if Length(Diags) > 0 then ': ' + Diags[0].ToText else ''));
  var Root := TTestRoot.Create(nil);
  try
    LoadRegisteredForm(Root);
    var Thing := Root.First;
    Check('text', Thing.Text = '한글 "인용"' + #9 + '탭 ' + UnicodeString(UCS4String([$1F600, 0])), Thing.Text);
    Check('numbers', (Thing.Count = 42) and (Thing.Ratio = 2.5), Format('%d %g', [Thing.Count, Thing.Ratio]));
    Check('bool and enum', Thing.Flag and (Thing.Mode = tmFast), BoolToStr(Thing.Flag, True));
    Check('set', Thing.Options = [toOne, toThree], 'options');
    Check('bundle', (Thing.Left = 1) and (Thing.Top = 2) and (Thing.Width = 30) and (Thing.Height = 40),
      Format('%d %d %d %d', [Thing.Left, Thing.Top, Thing.Width, Thing.Height]));
    Check('object and path', (Thing.Inner.X = 9) and (Thing.Inner.Y = 8), Format('%d %d', [Thing.Inner.X, Thing.Inner.Y]));
    Check('collection', (Thing.Items.Count = 2) and (TTestItem(Thing.Items.Items[1]).Caption = '둘째') and
      (TTestItem(Thing.Items.Items[1]).Size = 20), IntToStr(Thing.Items.Count) + ' items');
    { the form file's own line breaks (CRLF or LF, by how it was checked out) are kept in the value }
    Check('text block', Thing.Notes.Replace(#13#10, #10) = '첫 줄' + #10 + '  들여쓴 줄', Thing.Notes.Replace(#13#10, '|').Replace(#10, '|'));
    Thing.OnPing(Thing);
    Check('event and reference', (Pings = 1) and (Thing.Link = Root.Second), 'pings=' + IntToStr(Pings));
    { file("..."): a picture (decoded by WIC), a string list, a text (its BOM dropped) }
    Check('file values', (Thing.Picture.Width = 3) and (Thing.Picture.Height = 2) and (Thing.Lines.Count = 2) and
      (Thing.Lines[1] = '다라') and (Thing.Remark = '파일에서 읽은 글'),
      Format('picture=%dx%d lines=%d remark=%s', [Thing.Picture.Width, Thing.Picture.Height, Thing.Lines.Count, Thing.Remark]));

    { the writer: the saved text checks clean, loads back and saves the same;
      only values that differ from a new component's are there }
    var Saved := SaveFormFile(Root);
    var SavedDiags := CheckFormText(TTestRoot, Saved, 'saved.form');
    Check('save checks', Length(SavedDiags) = 0, if Length(SavedDiags) > 0 then SavedDiags[0].ToText else 'clean');
    var Again := TTestRoot.Create(nil);
    try
      LoadFormText(Again, Saved, 'saved.form');
      var SavedAgain := SaveFormFile(Again);
      Check('save round trip', SavedAgain = Saved, if SavedAgain = Saved then 'same text' else SavedAgain);
    finally
      Again.Free;
    end;
    { comments are kept where their component or property is }
    var Commented := SaveFormFile(Root, TestFormText);
    var CommentLines := Commented.Split([#10]);
    var FormLine := -1;
    var ItemsLine := -1;
    for var Index := 0 to High(CommentLines) do
    begin
      if CommentLines[Index].StartsWith('form Root') then
        FormLine := Index;
      if CommentLines[Index].Trim.StartsWith('Items = [') then
        ItemsLine := Index;
    end;
    Check('save keeps comments', (FormLine > 0) and (CommentLines[FormLine - 1] = '// every kind of value the syntax has') and
      (ItemsLine > 0) and (CommentLines[ItemsLine - 1] = '    /* a collection of items */') and
      (SaveFormFile(Root, Commented) = Commented), Commented.Replace(#10, ' / '));
    Check('save writes differences', (Pos('Bounds = (1, 2, 30, 40)', Saved) > 0) and (Pos('Count = 42', Saved) > 0) and
      (Pos('Second: TTestThing {' + #10 + '  }', Saved) > 0) and (Pos('Flag = false', Saved) = 0) and
      { declaration order: Text before Count, events and references where declared }
      (Pos('Text = ', Saved) < Pos('Count = ', Saved)) and (Pos('Picture = file("assets/dot.png")', Saved) > 0) and (Pos('OnPing = Pinged', Saved) > Pos('Link = Second', Saved)),
      Saved.Replace(#10, ' / '));
  finally
    Root.Free;
  end;
  { the derived form: the base's form first, then its changes and additions }
  var Derived := TTestDerived.Create(nil);
  try
    Steps := '';
    LoadRegisteredForm(Derived);
    { Delphi 13, both files in one load: loading and reading while a file is read, Loaded once at the end }
    Check('component states', Steps.Trim = '42:LR/LR 99:LR/LR loaded:/', Steps);
    var Extra := TTestThing(Derived.FindComponent('Extra'));
    Check('inherited', (Derived.First.Count = 99) and (Derived.First.Mode = tmFast) and Assigned(Extra) and
      (Extra.Text = '추가') and Assigned(Derived.Third) and (Derived.Third.Link = Derived.First),
      Format('count=%d extra=%s', [Derived.First.Count, BoolToStr(Assigned(Extra), True)]));
    var SavedDerived := SaveFormFile(Derived);
    Check('save derived', (Pos('form Derived: TTestDerived extends TTestRoot', SavedDerived) > 0) and (Pos('inherited First {', SavedDerived) > 0) and
      (Pos('Count = 99', SavedDerived) > 0) and (Pos('Mode', SavedDerived) = 0) and (Pos('Third: TTestThing', SavedDerived) > 0),
      SavedDerived.Replace(#10, ' / '));
  finally
    Derived.Free;
  end;
  var Holder := TTestHolder.Create(nil);
  try
    var HolderDiags := WalkFormText(TTestHolder, Holder, 'format 1' + sLineBreak + 'form Holder: TTestHolder {' +
      sLineBreak + '  Hidden: TTestUnregistered {' + sLineBreak + '    Count = 7' + sLineBreak + '  }' + sLineBreak + '}',
      'holder.form');
    Check('field class', (Length(HolderDiags) = 0) and Assigned(Holder.Hidden) and (Holder.Hidden.Count = 7),
      if Length(HolderDiags) > 0 then HolderDiags[0].ToText else 'the field''s class, not registered');
  finally
    Holder.Free;
  end;
  { another module's component: linked when the module comes (here after the form), nil when it goes; a form made
    after the module is linked at once }
  begin
    var User := TLinkUser.Create(nil);
    var Before := User.Reader.Link = nil;
    var Module := TLinkModule.Create(nil);
    var Linked := User.Reader.Link = Module.Source;
    var Later := TLinkUser.Create(nil);
    var AtOnce := Later.Reader.Link = Module.Source;
    Module.Free;
    Check('module reference', Before and Linked and AtOnce and (User.Reader.Link = nil) and (Later.Reader.Link = nil),
      Format('before %s linked %s at once %s', [BoolToStr(Before, True), BoolToStr(Linked, True), BoolToStr(AtOnce, True)]));
    Later.Free;
    User.Free;
  end;
  { the build's check of such a name }
  begin
    var Wrong := 'format 1' + sLineBreak + 'form Root: TTestRoot {' + sLineBreak + '  First: TTestThing {' + sLineBreak +
      '    Link = %s' + sLineBreak + '  }' + sLineBreak + '}';
    var NoModule := FirstCode(Format(Wrong, ['Nowhere.Source']));
    var NoMember := FirstCode(Format(Wrong, ['LinkModule.Missing']));
    Check('module reference checked', (NoModule = 'LUMI1006@4') and (NoMember = 'LUMI1006@4'), NoModule + ' ' + NoMember);
  end;
  { Delphi's menu items are not components: the error says what to write }
  begin
    var Diags := CheckFormText(TTestRoot, 'format 1' + sLineBreak + 'form Root: TTestRoot {' + sLineBreak +
      '  Item1: TMenuItem {' + sLineBreak + '  }' + sLineBreak + '}', 'bad.form');
    Check('menu item component', (Length(Diags) > 0) and (Diags[0].Code = 'LUMI1001') and Diags[0].ToText.Contains('Items = ['),
      if Length(Diags) > 0 then Diags[0].ToText else 'none');
  end;
  { malformed text: the code and the line it points at }
  Check('no format line', FirstCode('form Root: TTestRoot {' + sLineBreak + '}') = 'LUMI1011@1',
    FirstCode('form Root: TTestRoot {}'));
  Check('unterminated text', FirstCode('format 1' + sLineBreak + 'form Root: TTestRoot {' + sLineBreak +
    '  First: TTestThing {' + sLineBreak + '    Text = "abc' + sLineBreak + '  }' + sLineBreak + '}') = 'LUMI1008@4',
    'got ' + FirstCode('format 1' + sLineBreak + 'form Root: TTestRoot {' + sLineBreak + '  First: TTestThing {' +
    sLineBreak + '    Text = "abc' + sLineBreak + '  }' + sLineBreak + '}'));
  Check('unclosed block', FirstCode('format 1' + sLineBreak + 'form Root: TTestRoot {' + sLineBreak +
    '  First: TTestThing {' + sLineBreak + '}') = 'LUMI1008@2', 'brace');
  Check('set member', FirstCode('format 1' + sLineBreak + 'form Root: TTestRoot {' + sLineBreak +
    '  First: TTestThing {' + sLineBreak + '    Options = [toOne, toFour]' + sLineBreak + '  }' + sLineBreak + '}') =
    'LUMI1004@4', 'toFour');
  Check('inherited unknown', CheckFormText(TTestDerived, 'format 1' + sLineBreak +
    'form Derived: TTestDerived extends TTestRoot {' + sLineBreak + '  inherited Missing {' + sLineBreak + '  }' +
    sLineBreak + '}', 'bad.form')[0].Code = 'LUMI1014', 'the base form has no Missing');
  Check('file errors', (FirstCode('format 1' + sLineBreak + 'form Root: TTestRoot {' + sLineBreak +
    '  First: TTestThing {' + sLineBreak + '    Picture = file("assets/none.png")' + sLineBreak + '  }' + sLineBreak + '}') =
    'LUMI1013@4') and (FirstCode('format 1' + sLineBreak + 'form Root: TTestRoot {' + sLineBreak +
    '  First: TTestThing {' + sLineBreak + '    Count = file("assets/dot.png")' + sLineBreak + '  }' + sLineBreak + '}') =
    'LUMI1013@4'), 'a missing file, a file for an integer');
  Check('wrong base', CheckFormText(TTestDerived, 'format 1' + sLineBreak +
    'form Derived: TTestDerived extends TTestThing {' + sLineBreak + '}', 'bad.form')[0].Code = 'LUMI1014',
    'extends a class that is not the parent');
  Check('bundle size', FirstCode('format 1' + sLineBreak + 'form Root: TTestRoot {' + sLineBreak +
    '  First: TTestThing {' + sLineBreak + '    Bounds = (1, 2)' + sLineBreak + '  }' + sLineBreak + '}') = 'LUMI1003@4',
    'two of four');
  { true and false as Pascal code writes them: refused, and told how }
  begin
    var Diags := CheckFormText(TTestRoot, 'format 1' + sLineBreak + 'form Root: TTestRoot {' + sLineBreak +
      '  First: TTestThing {' + sLineBreak + '    Flag = True' + sLineBreak + '  }' + sLineBreak + '  Second: TTestThing {' +
      sLineBreak + '    Flag = yes' + sLineBreak + '  }' + sLineBreak + '}', 'bad.form');
    Check('boolean in lower case', (Length(Diags) = 2) and (Diags[0].Code = 'LUMI1003') and
      Diags[0].Message.EndsWith('got True: write it in lower case, true') and Diags[1].Message.EndsWith('got yes'),
      if Length(Diags) > 0 then Diags[0].ToText else 'none');
  end;
end.
