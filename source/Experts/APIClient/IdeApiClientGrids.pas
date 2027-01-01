/// <summary>
///   Table editor of the lumi-api screen — names and values, assertions, value extraction. The last row is always
///   empty and you add by typing there.
/// </summary>
/// <remarks>
///   <para>Ctrl+Del deletes a row and Alt+↑/↓ moves it. The name-value table can also be edited as text
///   (<c>name: value</c>,
///   <c>#</c> at the start of a line means turned off).</para>
/// </remarks>
unit IdeApiClientGrids;

interface

uses
  System.SysUtils,
  System.Classes,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Panel,
  Vcl.Grid,
  Vcl.GridStyleRules,
  Vcl.TextEditor.CodeEditor,
  Net.ApiClient.Model;

type
  /// <summary>The table being edited. One empty row is always kept at the end.</summary>
  TApiRowGrid = class(TGrid)
  strict private
    FOnChanged: TNotifyEvent;
    FFilling: Boolean;
    procedure Committed(ASender: TObject; ACol, ADataRow: Integer; const AOldValue, ANewValue: string);
    procedure CheckChanged(ASender: TObject; ACol: Integer);
  protected
    { a new row's first values, once something is typed into it }
    procedure RowStarted(ARow: Integer); virtual;
    function IsBlank(ARow: Integer): Boolean; virtual;
    procedure Edited(ACol, ARow: Integer); virtual;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure KeyUp(var AKey: Word; AShift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); override;
    function AddColumn(const ATitle: string; AWidth: Integer; AKind: TEditorKind = ekText;
      AFills: Boolean = False): TGridColumn;
    /// <summary>Called while filling the table — not reported as a change.</summary>
    procedure BeginFill(ARows: Integer);
    procedure EndFill;
    procedure Changed;
    property OnChanged: TNotifyEvent read FOnChanged write FOnChanged;
  end;

  /// <summary>What the name-value table belongs to.</summary>
  TApiPairsKind = (apkQuery, apkHeaders, apkForm, apkMultipart, apkVariables);

  /// <summary>Picks one file (the dialog is the host's). False means it was cancelled.</summary>
  TApiPickFile = reference to function(out AFileName: string): Boolean;

  /// <summary>Name-value table. With <c>AsText</c>, the same thing is edited as text.</summary>
  TApiPairsEditor = class(TPanel)
  strict private
    type
      TPairsGrid = class(TApiRowGrid)
      strict private
        FHasSecrets: Boolean;
      protected
        procedure Edited(ACol, ARow: Integer); override;
        procedure RowStarted(ARow: Integer); override;
        function IsBlank(ARow: Integer): Boolean; override;
      public
        property HasSecrets: Boolean read FHasSecrets write FHasSecrets;
      end;
    var
      FKind: TApiPairsKind;
      FGrid: TPairsGrid;
      FText: TCodeEditor;
      FAsText: Boolean;
      FFilling: Boolean;
      { the secrets of the last rows, by name: the text has no word for them }
      FSecrets: TArray<string>;
      FFiles: TArray<string>;
      FOnChanged: TNotifyEvent;
      FPickFile: TApiPickFile;
    procedure GridChanged(ASender: TObject);
    procedure TextChanged(ASender: TObject);
    procedure CellText(ASender: TObject; ACol, ARow: Integer; var AText: string);
    procedure ButtonClick(ASender: TObject; ACol, ARow: Integer);
    procedure CanCheck(ASender: TObject; ACol, ADataRow: Integer; var ACanCheck: Boolean);
    function Separator: string;
    procedure SetAsText(AValue: Boolean);
    procedure FillGrid(const APairs: TApiKeyValues);
    function GridPairs: TApiKeyValues;
    function GetPairs: TApiKeyValues;
    procedure SetPairs(const AValue: TApiKeyValues);
  public
    constructor CreateKind(AOwner: TComponent; AKind: TApiPairsKind);
    /// <summary>There is no column to turn a row on and off — an environment file has no place to write the off
/// state.</summary>
    procedure HideSwitches;
    procedure FocusFirst;
    /// <summary>Number of rows (excluding the empty row at the end).</summary>
    function Count: Integer;
    property Pairs: TApiKeyValues read GetPairs write SetPairs;
    property AsText: Boolean read FAsText write SetAsText;
    property Grid: TPairsGrid read FGrid;
    property PickFile: TApiPickFile read FPickFile write FPickFile;
    property OnChanged: TNotifyEvent read FOnChanged write FOnChanged;
  end;

  /// <summary>Table of assertions.</summary>
  TApiChecksGrid = class(TApiRowGrid)
  strict private
    function GetChecks: TApiChecks;
    procedure SetChecks(const AValue: TApiChecks);
  protected
    procedure RowStarted(ARow: Integer); override;
    function IsBlank(ARow: Integer): Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    property Checks: TApiChecks read GetChecks write SetChecks;
  end;

  /// <summary>Table of value extractions.</summary>
  TApiCapturesGrid = class(TApiRowGrid)
  strict private
    function GetCaptures: TApiCaptures;
    procedure SetCaptures(const AValue: TApiCaptures);
  protected
    procedure RowStarted(ARow: Integer); override;
    function IsBlank(ARow: Integer): Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    property Captures: TApiCaptures read GetCaptures write SetCaptures;
  end;

  /// <summary>View-only table (cookies, variables, results).</summary>
  TApiListGrid = class(TGrid)
  strict private
    FMarkColumn: Integer;
    procedure MarkStyle(ASender: TObject; ACol, ADataRow: Integer; var AStyle: TGridCellStyle);
  public
    constructor Create(AOwner: TComponent); override;
    function AddColumn(const ATitle: string; AWidth: Integer; AFills: Boolean = False): TGridColumn;
    procedure SetRows(const ARows: TArray<TArray<string>>);
    procedure AppendRow(const ACells: TArray<string>);
    /// <summary>Column showing pass and fail with color. -1 if none.</summary>
    property MarkColumn: Integer read FMarkColumn write FMarkColumn;
  end;

function ApiSubjectText(ASubject: TApiCheckSubject): string;
function ApiTestText(ATest: TApiCheckTest): string;
function ApiSourceText(ASource: TApiCaptureSource): string;

/// <summary>One code editor in the style of this screen.</summary>
function ApiNewEditor(AOwner: TComponent; AParent: TWinControl; const ALanguage: string; AReadOnly: Boolean;
  const AOnChange: TNotifyEvent): TCodeEditor;

implementation

uses
  Winapi.Windows,
  System.Generics.Collections,
  System.Lang,
  Vcl.Base.Controls,
  Vcl.Base.Forms,
  Vcl.Themes,
  Vcl.Graphics,
  Net.ApiClient.Env,
  IdeApiClientStrings;

const
  CHECKED_TEXT = '1';
  HIDDEN_VALUE = '••••••••';
  { the columns of the pairs }
  PC_ON = 0;
  PC_NAME = 1;
  PC_KIND = 2;
  PC_VALUE = 3;
  PC_FILE = 4;
  PC_SECRET = 5;
  { of the checks }
  CC_ON = 0;
  CC_SUBJECT = 1;
  CC_PATH = 2;
  CC_TEST = 3;
  CC_VALUE = 4;
  { of the captures }
  AC_ON = 0;
  AC_NAME = 1;
  AC_SOURCE = 2;
  AC_PATH = 3;
  AC_SECRET = 4;

function IsOn(const AText: string): Boolean;
begin
  Result := (AText = CHECKED_TEXT) or SameText(AText, 'YES') or SameText(AText, 'true');
end;

function OnText(AValue: Boolean): string;
begin
  Result := if AValue then CHECKED_TEXT else '';
end;

function ApiSubjectText(ASubject: TApiCheckSubject): string;
begin
  case ASubject of
    acsStatus:
      Result := SRes(@SApiViewStatus);
    acsTime:
      Result := SRes(@SApiViewTime);
    acsHeader:
      Result := SRes(@SApiViewHeader);
    acsJson:
      Result := 'JSON';
  else
    Result := SRes(@SApiViewBody);
  end;
end;

function ApiTestText(ATest: TApiCheckTest): string;
begin
  case ATest of
    actEqual:
      Result := '=';
    actNotEqual:
      Result := '≠';
    actAtMost:
      Result := '≤';
    actAtLeast:
      Result := '≥';
    actContains:
      Result := SRes(@SApiViewContains);
    actMatches:
      Result := SRes(@SApiViewMatches);
    actExists:
      Result := SRes(@SApiViewExists);
  else
    Result := SRes(@SApiViewIsMissing);
  end;
end;

function ApiSourceText(ASource: TApiCaptureSource): string;
begin
  case ASource of
    acpJson:
      Result := 'JSON';
    acpHeader:
      Result := SRes(@SApiViewHeader);
    acpCookie:
      Result := SRes(@SApiViewCookie);
  else
    Result := SRes(@SApiViewPattern);
  end;
end;

function ApiNewEditor(AOwner: TComponent; AParent: TWinControl; const ALanguage: string; AReadOnly: Boolean;
  const AOnChange: TNotifyEvent): TCodeEditor;
begin
  Result := TCodeEditor.Create(AOwner);
  Result.Parent := AParent;
  Result.Align := alClient;
  Result.SetLanguage(ALanguage);
  Result.SetReadOnly(AReadOnly);
  Result.SetMinimapVisible(False);
  Result.SetWordWrapActive(False);
  { its border is Windows', which does not follow the theme }
  Result.Border.Style := bsNone;
  Result.OnChange := AOnChange;
end;

{$REGION 'TApiRowGrid'}
constructor TApiRowGrid.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Align := alClient;
  Options := [goColResize, goGridLines];
  AutoEdit := True;
  AllowRowMove := True;
  TabNavigatesOut := False;
  OnEditCommitted := Committed;
  OnCheckChange := CheckChanged;
end;

function TApiRowGrid.AddColumn(const ATitle: string; AWidth: Integer; AKind: TEditorKind;
  AFills: Boolean): TGridColumn;
begin
  Result := Columns.Add;
  Result.Title := ATitle;
  Result.Width := AWidth;
  Result.EditorKind := AKind;
  Result.CheckOnSpace := AKind = ekCheckBox;
  { the grid stretches one column only }
  Result.AutoWidth := AFills;
  Result.MinWidth := if AFills then AWidth else Result.MinWidth;
end;

procedure TApiRowGrid.RowStarted(ARow: Integer);
begin
  Cells[0, ARow] := CHECKED_TEXT;
end;

function TApiRowGrid.IsBlank(ARow: Integer): Boolean;
begin
  Result := False;
end;

procedure TApiRowGrid.Edited(ACol, ARow: Integer);
begin
end;

procedure TApiRowGrid.BeginFill(ARows: Integer);
begin
  FFilling := True;
  HideEditor(False);
  BeginUpdate;
  RowCount := 0;
  RowCount := ARows + 1;
end;

procedure TApiRowGrid.EndFill;
begin
  ClearUndo;
  EndUpdate;
  FFilling := False;
end;

procedure TApiRowGrid.Changed;
begin
  if FFilling then
  begin
    Exit;
  end;

  if (RowCount = 0) or not IsBlank(RowCount - 1) then
  begin
    RowCount := RowCount + 1;
  end;

  if Assigned(FOnChanged) then
  begin
    FOnChanged(Self);
  end;
end;

procedure TApiRowGrid.Committed(ASender: TObject; ACol, ADataRow: Integer; const AOldValue, ANewValue: string);
begin
  if FFilling or (AOldValue = ANewValue) then
  begin
    Exit;
  end;

  if (ADataRow = RowCount - 1) and (ANewValue <> '') then
  begin
    RowStarted(ADataRow);
  end;

  Edited(ACol, ADataRow);
  Changed;
end;

procedure TApiRowGrid.CheckChanged(ASender: TObject; ACol: Integer);
begin
  Changed;
end;

procedure TApiRowGrid.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  if (AKey = VK_DELETE) and (AShift = [ssCtrl]) then
  begin
    AKey := 0;
    var LRow := Row;
    { the blank one at the end stays }
    if (LRow >= 0) and (LRow < RowCount - 1) then
    begin
      DeleteRow(LRow);
      Changed;
    end;

    Exit;
  end;

  inherited;
end;

procedure TApiRowGrid.KeyUp(var AKey: Word; AShift: TShiftState);
begin
  { cut, paste, undo and a row moved come without an event of their own }
  if ((ssCtrl in AShift) and (AKey in [Ord('V'), Ord('X'), Ord('Z'), Ord('Y')])) or (AKey = VK_DELETE) or
    ((ssAlt in AShift) and (AKey in [VK_UP, VK_DOWN])) then
  begin
    Changed;
  end;

  inherited;
end;
{$ENDREGION}

{$REGION 'TApiPairsEditor'}
procedure TApiPairsEditor.TPairsGrid.RowStarted(ARow: Integer);
begin
  inherited;
  if Cells[PC_KIND, ARow] = '' then
  begin
    Cells[PC_KIND, ARow] := SRes(@SApiViewIsText);
  end;
end;

procedure TApiPairsEditor.TPairsGrid.Edited(ACol, ARow: Integer);
begin
  { named like one: kept out of the shared file unless the user says otherwise }
  if FHasSecrets and (ACol = PC_NAME) and ApiLooksSecret(Cells[PC_NAME, ARow]) then
  begin
    Cells[PC_SECRET, ARow] := CHECKED_TEXT;
  end;
end;

function TApiPairsEditor.TPairsGrid.IsBlank(ARow: Integer): Boolean;
begin
  Result := (Cells[PC_NAME, ARow] = '') and (Cells[PC_VALUE, ARow] = '');
end;

constructor TApiPairsEditor.CreateKind(AOwner: TComponent; AKind: TApiPairsKind);
begin
  inherited Create(AOwner);
  FKind := AKind;
  Align := alClient;

  FGrid := TPairsGrid.Create(Self);
  FGrid.Parent := Self;
  FGrid.HasSecrets := AKind = apkVariables;
  FGrid.AddColumn('', 32, ekCheckBox);
  FGrid.AddColumn(SRes(@SApiViewName), 130);
  var LKind := FGrid.AddColumn(SRes(@SApiViewKind), 80, ekDropDown);
  LKind.PickList.Add(SRes(@SApiViewIsText));
  LKind.PickList.Add(SRes(@SApiViewIsFile));
  LKind.Visible := AKind = apkMultipart;
  FGrid.AddColumn(SRes(@SApiViewValue), 120, ekText, True);
  var LFile := FGrid.AddColumn('', 36, ekButton);
  LFile.ButtonCaption := '…';
  LFile.Visible := AKind = apkMultipart;
  FGrid.AddColumn(SRes(@SApiViewIsSecret), 50, ekCheckBox).Visible := AKind = apkVariables;
  { a header has a name everybody knows }
  if AKind = apkHeaders then
  begin
    FGrid.Columns[PC_NAME].EditorKind := ekCombo;
    for var LName in ['Accept', 'Accept-Language', 'Authorization', 'Cache-Control', 'Content-Type', 'Cookie',
      'If-Match', 'If-Modified-Since', 'If-None-Match', 'Idempotency-Key', 'Origin', 'Referer', 'User-Agent',
      'X-API-Key', 'X-Requested-With'] do
    begin
      FGrid.Columns[PC_NAME].PickList.Add(LName);
    end;
  end;

  FGrid.OnChanged := GridChanged;
  FGrid.OnGetCellText := CellText;
  FGrid.OnCellButtonClick := ButtonClick;
  FGrid.OnCanCheck := CanCheck;
  FillGrid(nil);
end;

procedure TApiPairsEditor.HideSwitches;
begin
  FGrid.Columns[PC_ON].Visible := False;
end;

function TApiPairsEditor.Separator: string;
begin
  Result := if FKind = apkHeaders then ': ' else '=';
end;

procedure TApiPairsEditor.CanCheck(ASender: TObject; ACol, ADataRow: Integer; var ACanCheck: Boolean);
begin
  { the blank row is no variable to switch }
  ACanCheck := ADataRow < FGrid.RowCount - 1;
end;

procedure TApiPairsEditor.CellText(ASender: TObject; ACol, ARow: Integer; var AText: string);
begin
  if (ACol = PC_VALUE) and (AText <> '') and ((FKind = apkVariables) and IsOn(FGrid.Cells[PC_SECRET, ARow]) or
    (FKind = apkHeaders) and ApiIsSecretHeader(FGrid.Cells[PC_NAME, ARow]) and ApiIsLiteral(AText)) then
  begin
    AText := HIDDEN_VALUE;
  end;
end;

procedure TApiPairsEditor.ButtonClick(ASender: TObject; ACol, ARow: Integer);
begin
  var LFileName: string;
  if (ACol = PC_FILE) and Assigned(FPickFile) and FPickFile(LFileName) then
  begin
    if FGrid.IsBlank(ARow) then
    begin
      FGrid.Cells[PC_ON, ARow] := CHECKED_TEXT;
      FGrid.Cells[PC_NAME, ARow] := 'file';
    end;

    FGrid.Cells[PC_KIND, ARow] := SRes(@SApiViewIsFile);
    FGrid.Cells[PC_VALUE, ARow] := LFileName;
    FGrid.Changed;
  end;
end;

procedure TApiPairsEditor.GridChanged(ASender: TObject);
begin
  if not FFilling and Assigned(FOnChanged) then
  begin
    FOnChanged(Self);
  end;
end;

procedure TApiPairsEditor.TextChanged(ASender: TObject);
begin
  GridChanged(ASender);
end;

procedure TApiPairsEditor.FillGrid(const APairs: TApiKeyValues);
begin
  FGrid.BeginFill(Length(APairs));
  for var I := 0 to High(APairs) do
  begin
    FGrid.Cells[PC_ON, I] := OnText(APairs[I].Enabled);
    FGrid.Cells[PC_NAME, I] := APairs[I].Name;
    FGrid.Cells[PC_KIND, I] := if APairs[I].IsFile then SRes(@SApiViewIsFile) else SRes(@SApiViewIsText);
    FGrid.Cells[PC_VALUE, I] := APairs[I].Value;
    FGrid.Cells[PC_SECRET, I] := OnText(APairs[I].Secret);
  end;

  FGrid.EndFill;
end;

function TApiPairsEditor.GridPairs: TApiKeyValues;
begin
  Result := nil;
  for var I := 0 to FGrid.RowCount - 1 do
  begin
    if FGrid.IsBlank(I) then
    begin
      Continue;
    end;

    var LPair := TApiKeyValue.Create(FGrid.Cells[PC_NAME, I], FGrid.Cells[PC_VALUE, I], IsOn(FGrid.Cells[PC_ON, I]));
    LPair.IsFile := (FKind = apkMultipart) and (FGrid.Cells[PC_KIND, I] = SRes(@SApiViewIsFile));
    LPair.Secret := (FKind = apkVariables) and IsOn(FGrid.Cells[PC_SECRET, I]);
    Result := Result + [LPair];
  end;
end;

function TApiPairsEditor.GetPairs: TApiKeyValues;
begin
  if not FAsText then
  begin
    { what is being typed is part of it }
    FGrid.FinishEdit;
    Exit(GridPairs);
  end;

  Result := ApiPairsFromText(FText.Text, Separator);
  for var I := 0 to High(Result) do
  begin
    Result[I].Secret := TArray.Contains<string>(FSecrets, Result[I].Name);
    Result[I].IsFile := TArray.Contains<string>(FFiles, Result[I].Name);
  end;
end;

procedure TApiPairsEditor.SetPairs(const AValue: TApiKeyValues);
begin
  FFilling := True;
  try
    FSecrets := nil;
    FFiles := nil;
    for var LPair in AValue do
    begin
      if LPair.Secret then
      begin
        FSecrets := FSecrets + [LPair.Name];
      end;

      if LPair.IsFile then
      begin
        FFiles := FFiles + [LPair.Name];
      end;
    end;

    if FAsText then
    begin
      FText.Text := ApiPairsToText(AValue, Separator);
    end
    else
    begin
      FillGrid(AValue);
    end;
  finally
    FFilling := False;
  end;
end;

procedure TApiPairsEditor.SetAsText(AValue: Boolean);
begin
  if AValue = FAsText then
  begin
    Exit;
  end;

  var LPairs := GetPairs;
  if AValue and (FText = nil) then
  begin
    FText := ApiNewEditor(Self, Self, 'Text', False, TextChanged);
    FText.OnKeyDown := FGrid.OnKeyDown;
  end;

  FAsText := AValue;
  FText.Visible := AValue;
  FGrid.Visible := not AValue;
  SetPairs(LPairs);
end;

function TApiPairsEditor.Count: Integer;
begin
  Result := if FAsText then Length(GetPairs) else FGrid.RowCount - 1;
end;

procedure TApiPairsEditor.FocusFirst;
begin
  if FAsText then
  begin
    FText.FocusEditor;
  end
  else if FGrid.CanFocus then
  begin
    FGrid.SetFocus;
  end;
end;
{$ENDREGION}

{$REGION 'TApiChecksGrid'}
constructor TApiChecksGrid.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  AddColumn('', 32, ekCheckBox);
  var LSubject := AddColumn(SRes(@SApiViewSubject), 90, ekDropDown);
  for var LItem := Low(TApiCheckSubject) to High(TApiCheckSubject) do
  begin
    LSubject.PickList.Add(ApiSubjectText(LItem));
  end;

  AddColumn(SRes(@SApiViewPath), 130);
  var LTest := AddColumn(SRes(@SApiViewTest), 80, ekDropDown);
  for var LItem := Low(TApiCheckTest) to High(TApiCheckTest) do
  begin
    LTest.PickList.Add(ApiTestText(LItem));
  end;

  AddColumn(SRes(@SApiViewValue), 90, ekText, True);
  SetChecks(nil);
end;

function TApiChecksGrid.IsBlank(ARow: Integer): Boolean;
begin
  Result := (Cells[CC_SUBJECT, ARow] = '') and (Cells[CC_PATH, ARow] = '') and (Cells[CC_VALUE, ARow] = '') and
    (Cells[CC_TEST, ARow] = '');
end;

procedure TApiChecksGrid.RowStarted(ARow: Integer);
begin
  inherited;
  if Cells[CC_SUBJECT, ARow] = '' then
  begin
    { a path is one into the JSON; a value alone is the status }
    Cells[CC_SUBJECT, ARow] := ApiSubjectText(if Cells[CC_PATH, ARow] <> '' then acsJson else acsStatus);
  end;

  if Cells[CC_TEST, ARow] = '' then
  begin
    Cells[CC_TEST, ARow] := ApiTestText(actEqual);
  end;
end;

function TApiChecksGrid.GetChecks: TApiChecks;
begin
  Result := nil;
  FinishEdit;
  for var I := 0 to RowCount - 1 do
  begin
    if IsBlank(I) then
    begin
      Continue;
    end;

    var LCheck := TApiCheck.Create(acsStatus, Cells[CC_PATH, I], actEqual, Cells[CC_VALUE, I]);
    LCheck.Enabled := IsOn(Cells[CC_ON, I]);
    for var LItem := Low(TApiCheckSubject) to High(TApiCheckSubject) do
    begin
      if ApiSubjectText(LItem) = Cells[CC_SUBJECT, I] then
      begin
        LCheck.Subject := LItem;
      end;
    end;

    for var LItem := Low(TApiCheckTest) to High(TApiCheckTest) do
    begin
      if ApiTestText(LItem) = Cells[CC_TEST, I] then
      begin
        LCheck.Test := LItem;
      end;
    end;

    Result := Result + [LCheck];
  end;
end;

procedure TApiChecksGrid.SetChecks(const AValue: TApiChecks);
begin
  BeginFill(Length(AValue));
  for var I := 0 to High(AValue) do
  begin
    Cells[CC_ON, I] := OnText(AValue[I].Enabled);
    Cells[CC_SUBJECT, I] := ApiSubjectText(AValue[I].Subject);
    Cells[CC_PATH, I] := AValue[I].Path;
    Cells[CC_TEST, I] := ApiTestText(AValue[I].Test);
    Cells[CC_VALUE, I] := AValue[I].Value;
  end;

  EndFill;
end;
{$ENDREGION}

{$REGION 'TApiCapturesGrid'}
constructor TApiCapturesGrid.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  AddColumn('', 32, ekCheckBox);
  AddColumn(SRes(@SApiViewSaveAs), 100);
  var LSource := AddColumn(SRes(@SApiViewOrigin), 90, ekDropDown);
  for var LItem := Low(TApiCaptureSource) to High(TApiCaptureSource) do
  begin
    LSource.PickList.Add(ApiSourceText(LItem));
  end;

  AddColumn(SRes(@SApiViewPath), 100, ekText, True);
  AddColumn(SRes(@SApiViewIsSecret), 50, ekCheckBox);
  SetCaptures(nil);
end;

function TApiCapturesGrid.IsBlank(ARow: Integer): Boolean;
begin
  Result := (Cells[AC_NAME, ARow] = '') and (Cells[AC_PATH, ARow] = '') and (Cells[AC_SOURCE, ARow] = '');
end;

procedure TApiCapturesGrid.RowStarted(ARow: Integer);
begin
  inherited;
  if Cells[AC_SOURCE, ARow] = '' then
  begin
    Cells[AC_SOURCE, ARow] := ApiSourceText(acpJson);
  end;
end;

function TApiCapturesGrid.GetCaptures: TApiCaptures;
begin
  Result := nil;
  FinishEdit;
  for var I := 0 to RowCount - 1 do
  begin
    if IsBlank(I) then
    begin
      Continue;
    end;

    var LCapture := Default(TApiCapture);
    LCapture.Enabled := IsOn(Cells[AC_ON, I]);
    LCapture.Name := Cells[AC_NAME, I];
    LCapture.Path := Cells[AC_PATH, I];
    LCapture.Secret := IsOn(Cells[AC_SECRET, I]);
    for var LItem := Low(TApiCaptureSource) to High(TApiCaptureSource) do
    begin
      if ApiSourceText(LItem) = Cells[AC_SOURCE, I] then
      begin
        LCapture.Source := LItem;
      end;
    end;

    Result := Result + [LCapture];
  end;
end;

procedure TApiCapturesGrid.SetCaptures(const AValue: TApiCaptures);
begin
  BeginFill(Length(AValue));
  for var I := 0 to High(AValue) do
  begin
    Cells[AC_ON, I] := OnText(AValue[I].Enabled);
    Cells[AC_NAME, I] := AValue[I].Name;
    Cells[AC_SOURCE, I] := ApiSourceText(AValue[I].Source);
    Cells[AC_PATH, I] := AValue[I].Path;
    Cells[AC_SECRET, I] := OnText(AValue[I].Secret);
  end;

  EndFill;
end;
{$ENDREGION}

{$REGION 'TApiListGrid'}
constructor TApiListGrid.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Align := alClient;
  Options := [goReadOnly, goColResize, goGridLines];
  FMarkColumn := -1;
  OnGetCellStyle := MarkStyle;
end;

function TApiListGrid.AddColumn(const ATitle: string; AWidth: Integer; AFills: Boolean): TGridColumn;
begin
  Result := Columns.Add;
  Result.Title := ATitle;
  Result.Width := AWidth;
  Result.ReadOnly := True;
  Result.AutoWidth := AFills;
  Result.MinWidth := if AFills then AWidth else Result.MinWidth;
end;

procedure TApiListGrid.SetRows(const ARows: TArray<TArray<string>>);
begin
  BeginUpdate;
  try
    RowCount := 0;
    RowCount := Length(ARows);
    for var I := 0 to High(ARows) do
    begin
      for var K := 0 to High(ARows[I]) do
      begin
        Cells[K, I] := ARows[I][K];
      end;
    end;
  finally
    EndUpdate;
  end;
end;

procedure TApiListGrid.AppendRow(const ACells: TArray<string>);
begin
  var LRow := RowCount;
  RowCount := LRow + 1;
  for var I := 0 to High(ACells) do
  begin
    Cells[I, LRow] := ACells[I];
  end;
end;

procedure TApiListGrid.MarkStyle(ASender: TObject; ACol, ADataRow: Integer; var AStyle: TGridCellStyle);
begin
  if ACol <> FMarkColumn then
  begin
    Exit;
  end;

  var LText := Cells[ACol, ADataRow];
  if LText = SRes(@SApiViewPassed) then
  begin
    AStyle.Flags := AStyle.Flags + [csfFontColor];
    AStyle.FontColor := ThemeColorOr('status.success', clGreen);
  end
  else if (LText = SRes(@SApiViewNotPassed)) or (LText = SRes(@SApiViewOriginNone)) then
  begin
    AStyle.Flags := AStyle.Flags + [csfFontColor];
    AStyle.FontColor := ThemeColorOr('status.danger', clRed);
  end;
end;
{$ENDREGION}

end.
