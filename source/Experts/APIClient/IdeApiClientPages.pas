/// <summary>
///   Tabs of the lumi-api screen — request, folder, collection, environment, run results — and the authentication
///   panel and response panel they share.
/// </summary>
/// <remarks>
///   <para>A tab reads the model (<c>TApiItem</c> etc.) with <c>Reload</c> and writes it with <c>Commit</c>.
///   Sending is done on a worker thread with a copy of the model — you may edit or close the tab while it is being
///   sent.</para>
///   <para>Warning: it does not open dialogs. Confirmation and file picking are done by the host through
///   <see cref="TApiWorkspace"/>.</para>
/// </remarks>
unit IdeApiClientPages;

interface

uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Vcl.Base.Controls,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Base.Forms,
  Vcl.Panel,
  Vcl.Bar,
  Vcl.Edit,
  Vcl.NumberEdit,
  Vcl.ComboBox,
  Vcl.CheckControls,
  Vcl.Buttons,
  Vcl.Labels,
  Vcl.Splitter,
  Vcl.PageControl,
  Vcl.FieldPanel,
  Vcl.ImageBox,
  Vcl.TextEditor.CodeEditor,
  Net.ApiClient.Model,
  Net.ApiClient.Env,
  Net.ApiClient.Runner,
  Net.ApiClient.Checks,
  Net.ApiClient.Suite,
  Net.ApiClient.History,
  IdeApiClientGrids;

type
  /// <summary>Whether the caller still exists when the worker thread finished.</summary>
  IApiGuard = interface
    ['{5B0C7C0E-6C0B-4E0B-9C62-0E9B3C1C7A11}']
    function IsAlive: Boolean;
    procedure Drop;
  end;

  TApiGuard = class(TInterfacedObject, IApiGuard)
  strict private
    FIsDropped: Boolean;
  public
    function IsAlive: Boolean;
    procedure Drop;
  end;

  TApiWork = reference to procedure;
  /// <summary>Called on the main thread. If <c>AIsAlive</c> is False, only discard the result.</summary>
  TApiDone = reference to procedure(AIsAlive: Boolean);

  /// <summary>What the tabs share: collection, environment, sending engine, and what they ask the host to
/// do.</summary>
  TApiWorkspace = class(TPanel)
  strict private
    FThreads: TObjectList<TThread>;
    FGuard: IApiGuard;
  protected
    FCollection: TApiCollection;
    FEnvs: TApiEnvironments;
    FRunner: TApiRunner;
    FSession: TApiSession;
    FHistory: TApiHistory;
    { every thread of this screen ended; the engine can go after it }
    procedure EndThreads;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Start(const AGuard: IApiGuard; const AWork: TApiWork; const ADone: TApiDone);

    function NewContext: TApiContext; virtual; abstract;
    procedure Status(const AText: string); virtual; abstract;
    procedure Changed(ASender: TObject); virtual; abstract;
    { a request came back: the history has one more, the variables may have other values }
    procedure Answered; virtual; abstract;
    procedure EnvironmentsChanged(const ACurrent: string); virtual; abstract;
    procedure RunFolder(const AItem: TApiItem); virtual; abstract;
    procedure PasteCurl(const ACommand: string); virtual; abstract;
    function Confirm(const AText: string): Boolean; virtual; abstract;
    function ChooseFile(ASave: Boolean; const ATitle: string; var AFileName: string): Boolean; virtual; abstract;
    procedure ShowTrace(const ATraceId: string); virtual; abstract;
    { False when nobody shows logs here }
    function CanShowTrace: Boolean; virtual; abstract;

    property Collection: TApiCollection read FCollection;
    property Envs: TApiEnvironments read FEnvs;
    property Runner: TApiRunner read FRunner;
    property Session: TApiSession read FSession;
    property History: TApiHistory read FHistory;
  end;

  /// <summary>Authentication editing. The visible fields differ by kind.</summary>
  TApiAuthPanel = class(TPanel)
  strict private
    type
      TField = (afToken, afKeyName, afKeyPlace, afUser, afPassword, afTokenUrl, afClientId, afClientSecret, afScope);
    var
      FFields: TFieldPanel;
      FKindBox: TFieldBox;
      FKind: TComboBox;
      FInherited: TLabel;
      FPlace: TComboBox;
      FBoxes: array[TField] of TFieldBox;
      FEdits: array[TField] of TEdit;
      FCanInherit: Boolean;
      FFilling: Boolean;
      FInheritedText: string;
      FOnChanged: TNotifyEvent;
    procedure KindChanged(ASender: TObject);
    procedure FieldChanged(ASender: TObject);
    procedure ShowFields;
    procedure ShowSecrets;
    function Kind: TApiAuthKind;
    function GetAuth: TApiAuth;
    procedure SetAuth(const AValue: TApiAuth);
    procedure SetInheritedText(const AValue: string);
  public
    constructor CreateFor(AOwner: TComponent; ACanInherit: Boolean);
    property Auth: TApiAuth read GetAuth write SetAuth;
    /// <summary>What is actually used when inheriting ('폴더: Bearer').</summary>
    property InheritedText: string read FInheritedText write SetInheritedText;
    property OnChanged: TNotifyEvent read FOnChanged write FOnChanged;
  end;

  /// <summary>Response view. The response is only borrowed — call <c>Clear</c> before the owner destroys
/// it.</summary>
  TApiResponsePanel = class(TPanel)
  strict private
    FWorkspace: TApiWorkspace;
    FOutcome: TApiOutcome;
    FStatus: TLabel;
    FBar: TToolBar;
    FRaw: TToolItem;
    FLogs: TToolItem;
    FTabs: TPageControl;
    FBodySheet: TPageTabSheet;
    FImageSheet: TPageTabSheet;
    FCookieSheet: TPageTabSheet;
    FHeaderSheet: TPageTabSheet;
    FCheckSheet: TPageTabSheet;
    FBody: TCodeEditor;
    FImage: TImageBox;
    FHeaders: TApiListGrid;
    FCookies: TApiListGrid;
    FChecks: TApiListGrid;
    procedure ToggleRaw;
    procedure CopyBody;
    procedure SaveBody;
    procedure ShowLogs;
    procedure Find;
    procedure ShowBody;
    procedure ShowLists;
    function StatusText: string;
  public
    constructor CreateFor(AOwner: TComponent; AWorkspace: TApiWorkspace; const AOnKeyDown: TKeyEvent);
    procedure Clear(const AText: string = '');
    procedure ShowOutcome(const AOutcome: TApiOutcome);
    property StatusLabel: TLabel read FStatus;
    property Tabs: TPageControl read FTabs;
    property Outcome: TApiOutcome read FOutcome;
    property Body: TCodeEditor read FBody;
  end;

  /// <summary>One tab.</summary>
  TApiPage = class(TPanel)
  strict private
    FWorkspace: TApiWorkspace;
    FItem: TApiItem;
    FFilling: Boolean;
    FGuard: IApiGuard;
    { the upper part's share of the height, until the splitter is moved }
    FUpper: TControl;
    FIsSplitMoved: Boolean;
    procedure SplitMoved(ASender: TObject);
  protected
    procedure Resize; override;
    { AUpper above, a splitter, and the rest below }
    procedure SplitBelow(const AUpper: TControl);
    procedure Fill; virtual; abstract;
    procedure Store; virtual; abstract;
    procedure SetItem(AValue: TApiItem); virtual;
    procedure Edited(ASender: TObject);
    procedure PageKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
    property Filling: Boolean read FFilling;
    property Guard: IApiGuard read FGuard;
  public
    constructor CreateFor(AOwner: TComponent; AWorkspace: TApiWorkspace); virtual;
    destructor Destroy; override;
    function TakesChildKey(AFrom: TControl; AKey: Word; AShift: TShiftState): Boolean; override;
    procedure Reload;
    procedure Commit;
    function Title: string; virtual; abstract;
    function Icon: string; virtual;
    procedure FocusFirst; virtual;
    /// <summary>Sends (cancels if sending).</summary>
    procedure Send; virtual;
    function IsSending: Boolean; virtual;
    /// <summary>A response arrived or the environment changed — look at the variable values again.</summary>
    procedure ValuesChanged; virtual;
    property Workspace: TApiWorkspace read FWorkspace;
    /// <summary>Item the tab edits. <c>nil</c> for collection and environment.</summary>
    property Item: TApiItem read FItem write SetItem;
  end;
  TApiPageClass = class of TApiPage;

  /// <summary>One request.</summary>
  TApiRequestPage = class(TApiPage)
  strict private
    FMethod: TComboBox;
    FUrl: TEdit;
    FSend: TButton;
    FCopyMenu: TPopupMenu;
    FTabs: TPageControl;
    FQuery: TApiPairsEditor;
    FHeaders: TApiPairsEditor;
    FBodyKind: TComboBox;
    FContentType: TEdit;
    FFormat: TButton;
    FBinary: TPanel;
    FBinaryFile: TEdit;
    FText: TCodeEditor;
    FTextLanguage: string;
    FForm: TApiPairsEditor;
    FParts: TApiPairsEditor;
    FGraphHost: TPanel;
    FGraphVariables: TCodeEditor;
    FAuth: TApiAuthPanel;
    FChecks: TApiChecksGrid;
    FCaptures: TApiCapturesGrid;
    FVariables: TApiListGrid;
    FResponse: TApiResponsePanel;
    FOutcome: TApiOutcome;
    FCancel: TApiCancel;
    procedure BuildLine;
    procedure BuildBody(ASheet: TPageTabSheet);
    procedure UrlKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
    procedure UrlExit(ASender: TObject);
    procedure SendClick(ASender: TObject);
    procedure FormatClick(ASender: TObject);
    procedure ChooseBinary(ASender: TObject);
    procedure BodyKindChanged(ASender: TObject);
    procedure TabChanged(ASender: TObject; ATabIndex: Integer);
    procedure MethodChanged(ASender: TObject);
    procedure Counted(ASender: TObject);
    procedure ShowBodyKind;
    procedure ShowCounts;
    procedure ShowVariables;
    procedure ShowSending(AIsSending: Boolean);
    procedure TakeQueryFromUrl;
    function PickFile(out AFileName: string): Boolean;
  protected
    procedure Fill; override;
    procedure Store; override;
    procedure SetItem(AValue: TApiItem); override;
  public
    constructor CreateFor(AOwner: TComponent; AWorkspace: TApiWorkspace); override;
    destructor Destroy; override;
    function Title: string; override;
    procedure FocusFirst; override;
    procedure Send; override;
    function IsSending: Boolean; override;
    procedure ValuesChanged; override;
    /// <summary>The request as text in another format. <c>ADone</c> is received on the main thread.</summary>
    procedure ExportCurl(const ADone: TProc<string>);
    function PascalCode: string;
    property Outcome: TApiOutcome read FOutcome;
    property Response: TApiResponsePanel read FResponse;
    property RequestTabs: TPageControl read FTabs;
    property UrlEdit: TEdit read FUrl;
    property Query: TApiPairsEditor read FQuery;
  end;

  /// <summary>Folder: authentication inherited by the requests inside.</summary>
  TApiFolderPage = class(TApiPage)
  strict private
    FAuth: TApiAuthPanel;
  protected
    procedure Fill; override;
    procedure Store; override;
  public
    constructor CreateFor(AOwner: TComponent; AWorkspace: TApiWorkspace); override;
    function Title: string; override;
    function Icon: string; override;
    procedure Send; override;
  end;

  /// <summary>Collection: variables, authentication, send options.</summary>
  TApiCollectionPage = class(TApiPage)
  strict private
    FTabs: TPageControl;
    FVariables: TApiPairsEditor;
    FAuth: TApiAuthPanel;
    FTimeout: TNumberEdit;
    FRedirects: TCheckBox;
    FCookies: TCheckBox;
    FVerify: TCheckBox;
    FProxyKind: TComboBox;
    FProxy: TEdit;
    FAuthority: TEdit;
    procedure BuildOptions(ASheet: TPageTabSheet);
    procedure ProxyChanged(ASender: TObject);
    procedure VerifyClick(ASender: TObject);
    procedure ClearCookies(ASender: TObject);
    procedure ChooseAuthority(ASender: TObject);
  protected
    procedure Fill; override;
    procedure Store; override;
  public
    constructor CreateFor(AOwner: TComponent; AWorkspace: TApiWorkspace); override;
    function Title: string; override;
    function Icon: string; override;
    procedure Send; override;
    property Tabs: TPageControl read FTabs;
  end;

  /// <summary>Environments and their variables.</summary>
  TApiEnvironmentPage = class(TApiPage)
  strict private
    FChoice: TComboBox;
    FName: TEdit;
    FVariables: TApiPairsEditor;
    FShown: string;
    procedure ChoiceChanged(ASender: TObject);
    procedure NameExit(ASender: TObject);
    procedure NameKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
    procedure AddOne(ACopy: Boolean);
    procedure DeleteOne;
    function FreeName(const AName: string): string;
  protected
    procedure Fill; override;
    procedure Store; override;
  public
    constructor CreateFor(AOwner: TComponent; AWorkspace: TApiWorkspace); override;
    function Title: string; override;
    function Icon: string; override;
    procedure ShowEnvironment(const AName: string);
    property Variables: TApiPairsEditor read FVariables;
  end;

  /// <summary>Results of sending a folder or collection in turn.</summary>
  TApiRunPage = class(TApiPage)
  strict private
    FBar: TToolBar;
    FRun: TToolItem;
    FStopOnFailure: TToolItem;
    FSummary: TLabel;
    FGrid: TApiListGrid;
    FResponse: TApiResponsePanel;
    FOutcomes: TObjectList<TApiOutcome>;
    FCancel: TApiCancel;
    FCount: Integer;
    FElapsedMs: Int64;
    FName: string;
    procedure RowChanged(ASender: TObject);
    procedure Take(const AOutcome: TApiOutcome);
    procedure ShowState;
  protected
    procedure Fill; override;
    procedure Store; override;
    procedure SetItem(AValue: TApiItem); override;
  public
    constructor CreateFor(AOwner: TComponent; AWorkspace: TApiWorkspace); override;
    destructor Destroy; override;
    function Title: string; override;
    function Icon: string; override;
    procedure Send; override;
    function IsSending: Boolean; override;
    property Outcomes: TObjectList<TApiOutcome> read FOutcomes;
  end;

/// <summary>A tab of the same style as the IDE's other tabs. The IDE does match it later, but until then only a
/// new tab looks different.</summary>
function ApiNewTabs(AOwner: TComponent; AParent: TWinControl): TPageControl;
function ApiSizeText(ABytes: Int64): string;
function ApiAuthName(AKind: TApiAuthKind): string;

implementation

uses
  Winapi.Windows,
  System.IOUtils,
  System.DateUtils,
  System.Lang,
  Vcl.Clipbrd,
  Vcl.Graphics,
  Vcl.Themes,
  Vcl.TabStyleRenderer,
  Vcl.TextEditor.FindDialog,
  Net.Http.CookieJar,
  Net.ApiClient.Curl,
  Net.ApiClient.Code,
  IdeApiClientStrings;

const
  METHODS: array[0..6] of string = ('GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'HEAD', 'OPTIONS');
  { more than this makes the editor slow; what is saved or copied is whole }
  SHOWN_CHARS = 1024 * 1024;
  DUMPED_BYTES = 4096;
  HIDDEN_CHAR = '•';

function ApiNewTabs(AOwner: TComponent; AParent: TWinControl): TPageControl;
begin
  Result := TPageControl.Create(AOwner);
  Result.Parent := AParent;
  Result.TabStyle := tsFlat;
  Result.TabBarHeight := 24;
end;

function ApiSizeText(ABytes: Int64): string;
begin
  if ABytes < 1024 then
  begin
    Exit(Format('%d B', [ABytes]));
  end;

  if ABytes < 1024 * 1024 then
  begin
    Exit(Format('%.1f KB', [ABytes / 1024]));
  end;

  Result := Format('%.1f MB', [ABytes / (1024 * 1024)]);
end;

function ApiAuthName(AKind: TApiAuthKind): string;
begin
  case AKind of
    aakInherit:
      Result := SRes(@SApiViewAuthInherit);
    aakNone:
      Result := SRes(@SApiViewAuthNone);
    aakBearer:
      Result := 'Bearer';
    aakBasic:
      Result := 'Basic';
    aakOAuth2Password:
      Result := 'OAuth2 password';
    aakOAuth2Client:
      Result := 'OAuth2 client credentials';
  else
    Result := SRes(@SApiViewAuthApiKey);
  end;
end;

function LanguageOfType(const AContentType: string): string;
begin
  var LType := LowerCase(AContentType);
  if LType.Contains('json') then
  begin
    Exit('JSON');
  end;

  if LType.Contains('html') then
  begin
    Exit('HTML with Scripts');
  end;

  Result := if LType.Contains('xml') then 'XML' else 'Text';
end;

{ the first bytes of what is no text: address, hex, characters }
function DumpOf(const ABytes: TBytes): string;
begin
  var LText := autofree TStringBuilder.Create;
  var LCount := if Length(ABytes) < DUMPED_BYTES then Length(ABytes) else DUMPED_BYTES;
  var LRow := 0;
  while LRow < LCount do
  begin
    var LHex := '';
    var LChars := '';
    for var I := LRow to LRow + 15 do
    begin
      if I < LCount then
      begin
        LHex := LHex + IntToHex(ABytes[I], 2) + ' ';
        LChars := LChars + (if (ABytes[I] >= 32) and (ABytes[I] < 127) then Char(ABytes[I]) else '.');
      end
      else
      begin
        LHex := LHex + '   ';
      end;
    end;

    LText.Append(IntToHex(LRow, 8)).Append('  ').Append(LHex).Append(' ').Append(LChars).Append(#10);
    Inc(LRow, 16);
  end;

  Result := LText.ToString;
end;

procedure AddRow(var ARows: TArray<TArray<string>>; const ACells: TArray<string>);
begin
  SetLength(ARows, Length(ARows) + 1);
  ARows[High(ARows)] := ACells;
end;

function NewBar(AOwner: TComponent; AParent: TWinControl): TToolBar;
begin
  Result := TToolBar.Create(AOwner);
  Result.Parent := AParent;
  Result.Align := alTop;
end;

function NewFields(AOwner: TComponent; AParent: TWinControl): TFieldPanel;
begin
  Result := TFieldPanel.Create(AOwner);
  Result.Parent := AParent;
  Result.AutoSize := False;
  Result.ColumnCount := 1;
  Result.Align := alClient;
end;

function NewBox(AFields: TFieldPanel; const ACaption: string): TFieldBox;
begin
  Result := TFieldBox.Create(AFields.Owner);
  Result.Parent := AFields;
  Result.Caption := ACaption;
end;

{$REGION 'TApiGuard'}
function TApiGuard.IsAlive: Boolean;
begin
  Result := not FIsDropped;
end;

procedure TApiGuard.Drop;
begin
  FIsDropped := True;
end;
{$ENDREGION}

{$REGION 'TApiWorkspace'}
constructor TApiWorkspace.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FGuard := TApiGuard.Create;
  FThreads := TObjectList<TThread>.Create(True);
  FEnvs := TApiEnvironments.Create;
  FRunner := TApiRunner.Create;
  FSession := TApiSession.Create;
  FHistory := TApiHistory.Create;
  FCollection := TApiCollection.Create;
end;

destructor TApiWorkspace.Destroy;
begin
  EndThreads;
  FThreads.Free;
  FCollection.Free;
  FHistory.Free;
  FSession.Free;
  FRunner.Free;
  FEnvs.Free;
  inherited;
end;

procedure TApiWorkspace.EndThreads;
begin
  FGuard.Drop;
  FRunner.Cancel;
  for var LThread in FThreads do
  begin
    LThread.WaitFor;
  end;

  FThreads.Clear;
end;

procedure TApiWorkspace.Start(const AGuard: IApiGuard; const AWork: TApiWork; const ADone: TApiDone);
begin
  var LMine := FGuard;
  var LThread: TThread := nil;
  LThread := TThread.CreateAnonymousThread(
    procedure
    begin
      var LError := '';
      try
        AWork();
      except
        on E: Exception do
        begin
          LError := E.Message;
        end;
      end;

      TThread.Queue(nil,
        procedure
        begin
          ADone(AGuard.IsAlive);
          { this screen may be gone, and its threads with it }
          if LMine.IsAlive then
          begin
            if LError <> '' then
            begin
              Status(Format(SRes(@SApiViewFailed), [LError]));
            end;

            FThreads.Remove(LThread);
          end;
        end);
    end);
  LThread.FreeOnTerminate := False;
  FThreads.Add(LThread);
  LThread.Start;
end;
{$ENDREGION}

{$REGION 'TApiAuthPanel'}
constructor TApiAuthPanel.CreateFor(AOwner: TComponent; ACanInherit: Boolean);

  function AddEdit(AField: TField; const ACaption: string): TEdit;
  begin
    FBoxes[AField] := NewBox(FFields, ACaption);
    Result := TEdit.Create(Self);
    Result.Parent := FBoxes[AField];
    Result.OnChange := FieldChanged;
    FEdits[AField] := Result;
  end;

begin
  inherited Create(AOwner);
  FCanInherit := ACanInherit;
  Align := alClient;
  FFields := NewFields(Self, Self);

  FKindBox := NewBox(FFields, SRes(@SApiViewKind));
  FKind := TComboBox.Create(Self);
  FKind.Parent := FKindBox;
  for var LKind := Low(TApiAuthKind) to High(TApiAuthKind) do
  begin
    if ACanInherit or (LKind <> aakInherit) then
    begin
      FKind.Items.Add(ApiAuthName(LKind));
    end;
  end;

  FKind.ItemIndex := 0;
  FKind.OnChange := KindChanged;
  FInherited := TLabel.Create(Self);
  FInherited.Parent := FKindBox;

  AddEdit(afToken, SRes(@SApiViewAuthToken));
  AddEdit(afKeyName, SRes(@SApiViewAuthKeyName));
  FBoxes[afKeyPlace] := NewBox(FFields, SRes(@SApiViewAuthPlace));
  FPlace := TComboBox.Create(Self);
  FPlace.Parent := FBoxes[afKeyPlace];
  FPlace.Items.Add(SRes(@SApiViewAuthInHeader));
  FPlace.Items.Add(SRes(@SApiViewAuthInQuery));
  FPlace.ItemIndex := 0;
  FPlace.OnChange := FieldChanged;
  AddEdit(afUser, SRes(@SApiViewAuthUser));
  AddEdit(afPassword, SRes(@SApiViewAuthPassword));
  AddEdit(afTokenUrl, SRes(@SApiViewAuthTokenUrl));
  AddEdit(afClientId, SRes(@SApiViewAuthClientId));
  AddEdit(afClientSecret, SRes(@SApiViewAuthClientSecret));
  AddEdit(afScope, SRes(@SApiViewAuthScope));
  ShowFields;
end;

function TApiAuthPanel.Kind: TApiAuthKind;
begin
  var LIndex := if FKind.ItemIndex < 0 then 0 else FKind.ItemIndex;
  Result := TApiAuthKind(if FCanInherit then LIndex else LIndex + 1);
end;

procedure TApiAuthPanel.ShowFields;
begin
  var LKind := Kind;
  var LIsOAuth := LKind in [aakOAuth2Password, aakOAuth2Client];
  FBoxes[afToken].Visible := LKind in [aakBearer, aakApiKey];
  FBoxes[afToken].Caption := if LKind = aakApiKey then SRes(@SApiViewAuthKey) else SRes(@SApiViewAuthToken);
  FBoxes[afKeyName].Visible := LKind = aakApiKey;
  FBoxes[afKeyPlace].Visible := LKind = aakApiKey;
  FBoxes[afUser].Visible := LKind in [aakBasic, aakOAuth2Password];
  FBoxes[afPassword].Visible := LKind in [aakBasic, aakOAuth2Password];
  FBoxes[afTokenUrl].Visible := LIsOAuth;
  FBoxes[afClientId].Visible := LIsOAuth;
  FBoxes[afClientSecret].Visible := LIsOAuth;
  FBoxes[afScope].Visible := LIsOAuth;
  FInherited.Caption := if LKind = aakInherit then FInheritedText else '';
  ShowSecrets;
end;

procedure TApiAuthPanel.ShowSecrets;
begin
  { a variable's name is no secret, and is read while it is typed }
  for var LField in [afToken, afPassword, afClientSecret] do
  begin
    FEdits[LField].PasswordChar := if (FEdits[LField].Text <> '') and ApiIsLiteral(FEdits[LField].Text) and
      not FEdits[LField].Text.StartsWith('{') then HIDDEN_CHAR else #0;
  end;
end;

procedure TApiAuthPanel.KindChanged(ASender: TObject);
begin
  ShowFields;
  FieldChanged(ASender);
end;

procedure TApiAuthPanel.FieldChanged(ASender: TObject);
begin
  if FFilling then
  begin
    Exit;
  end;

  ShowSecrets;
  if Assigned(FOnChanged) then
  begin
    FOnChanged(Self);
  end;
end;

function TApiAuthPanel.GetAuth: TApiAuth;
begin
  Result := Default(TApiAuth);
  Result.Kind := Kind;
  Result.Token := FEdits[afToken].Text;
  Result.KeyName := FEdits[afKeyName].Text;
  Result.KeyInQuery := FPlace.ItemIndex = 1;
  Result.Username := FEdits[afUser].Text;
  Result.Password := FEdits[afPassword].Text;
  Result.TokenUrl := FEdits[afTokenUrl].Text;
  Result.ClientId := FEdits[afClientId].Text;
  Result.ClientSecret := FEdits[afClientSecret].Text;
  Result.Scope := FEdits[afScope].Text;
end;

procedure TApiAuthPanel.SetAuth(const AValue: TApiAuth);
begin
  FFilling := True;
  try
    { the collection has nothing above it: what inherits there has none }
    FKind.ItemIndex := if FCanInherit then Ord(AValue.Kind) else (if AValue.Kind = aakInherit then 0
      else Ord(AValue.Kind) - 1);
    FEdits[afToken].Text := AValue.Token;
    FEdits[afKeyName].Text := AValue.KeyName;
    FPlace.ItemIndex := Ord(AValue.KeyInQuery);
    FEdits[afUser].Text := AValue.Username;
    FEdits[afPassword].Text := AValue.Password;
    FEdits[afTokenUrl].Text := AValue.TokenUrl;
    FEdits[afClientId].Text := AValue.ClientId;
    FEdits[afClientSecret].Text := AValue.ClientSecret;
    FEdits[afScope].Text := AValue.Scope;
    ShowFields;
  finally
    FFilling := False;
  end;
end;

procedure TApiAuthPanel.SetInheritedText(const AValue: string);
begin
  FInheritedText := AValue;
  ShowFields;
end;
{$ENDREGION}

{$REGION 'TApiResponsePanel'}
constructor TApiResponsePanel.CreateFor(AOwner: TComponent; AWorkspace: TApiWorkspace; const AOnKeyDown: TKeyEvent);
begin
  inherited Create(AOwner);
  FWorkspace := AWorkspace;
  Align := alClient;

  FBar := NewBar(Self, Self);
  FRaw := FBar.AddButton('code', procedure begin ToggleRaw; end);
  FRaw.Hint := SRes(@SApiViewRawBody);
  FBar.AddButton('search', procedure begin Find; end).Hint := SRes(@SApiViewFind);
  FBar.AddButton('copy', procedure begin CopyBody; end).Hint := SRes(@SApiViewCopyBody);
  FBar.AddButton('file-save', procedure begin SaveBody; end).Hint := SRes(@SApiViewSaveBody);
  FLogs := FBar.AddButton('list-bullet', procedure begin ShowLogs; end);
  FLogs.Hint := SRes(@SApiViewLogs);
  FLogs.Visible := False;

  FStatus := TLabel.Create(Self);
  FStatus.Parent := Self;
  FStatus.Align := alTop;
  FStatus.AlignWithMargins := True;
  FStatus.Margins.SetBounds(ScaleValue(8), ScaleValue(2), ScaleValue(8), ScaleValue(4));
  FStatus.Top := FBar.Top + FBar.Height + 1;

  FTabs := ApiNewTabs(Self, Self);
  FTabs.Align := alClient;
  FBodySheet := FTabs.AddTab(SRes(@SApiViewBody));
  FBody := ApiNewEditor(Self, FBodySheet, 'JSON', True, nil);
  FBody.OnKeyDown := AOnKeyDown;
  FImageSheet := FTabs.AddTab(SRes(@SApiViewImage));
  FImage := TImageBox.Create(Self);
  FImage.Parent := FImageSheet;
  FImage.Align := alClient;
  FImage.DisplayMode := idmProportional;

  FHeaderSheet := FTabs.AddTab(SRes(@SApiViewHeaders));
  FHeaders := TApiListGrid.Create(Self);
  FHeaders.Parent := FHeaderSheet;
  FHeaders.OnKeyDown := AOnKeyDown;
  FHeaders.AddColumn(SRes(@SApiViewName), 160);
  FHeaders.AddColumn(SRes(@SApiViewValue), 160, True);

  FCookieSheet := FTabs.AddTab(SRes(@SApiViewCookies));
  FCookies := TApiListGrid.Create(Self);
  FCookies.Parent := FCookieSheet;
  FCookies.OnKeyDown := AOnKeyDown;
  FCookies.AddColumn(SRes(@SApiViewName), 140);
  FCookies.AddColumn(SRes(@SApiViewValue), 220, True);
  FCookies.AddColumn(SRes(@SApiViewDomain), 140);
  FCookies.AddColumn(SRes(@SApiViewCookiePath), 80);
  FCookies.AddColumn(SRes(@SApiViewExpires), 130);

  FCheckSheet := FTabs.AddTab(SRes(@SApiViewResults));
  FChecks := TApiListGrid.Create(Self);
  FChecks.Parent := FCheckSheet;
  FChecks.OnKeyDown := AOnKeyDown;
  FChecks.MarkColumn := 0;
  FChecks.AddColumn(SRes(@SApiViewResult), 60);
  FChecks.AddColumn(SRes(@SApiViewSubject), 150);
  FChecks.AddColumn(SRes(@SApiViewTest), 90);
  FChecks.AddColumn(SRes(@SApiViewActual), 90, True);
  { AddTab makes its tab the active one }
  FTabs.ActivePage := FBodySheet;
  Clear;
end;

procedure TApiResponsePanel.Clear(const AText: string);
begin
  FOutcome := nil;
  FStatus.Caption := AText;
  FStatus.TextColor := clNone;
  FBody.Text := '';
  FImage.Data := nil;
  FHeaders.RowCount := 0;
  FCookies.RowCount := 0;
  FChecks.RowCount := 0;
  FImageSheet.TabVisible := False;
  FHeaderSheet.Caption := SRes(@SApiViewHeaders);
  FCookieSheet.Caption := SRes(@SApiViewCookies);
  FCheckSheet.Caption := SRes(@SApiViewResults);
  if FTabs.ActivePage = FImageSheet then
  begin
    FTabs.ActivePage := FBodySheet;
  end;
end;

function TApiResponsePanel.StatusText: string;
begin
  var LResponse := FOutcome.Response;
  if LResponse.Error <> '' then
  begin
    Exit(Format(SRes(@SApiViewFailed), [LResponse.Error]));
  end;

  Result := Format(SRes(@SApiViewSent), [LResponse.StatusCode, LResponse.StatusText, LResponse.ElapsedMs,
    ApiSizeText(Length(LResponse.Body))]);
  Result := Result + '  ·  ' + Format(SRes(@SApiViewFirstByte), [LResponse.FirstByteMs]);
  if LResponse.Hops > 0 then
  begin
    Result := Result + '  ·  ' + Format(SRes(@SApiViewHops), [LResponse.Hops]);
  end;

  var LTitle, LDetail: string;
  if LResponse.TryProblem(LTitle, LDetail) then
  begin
    Result := Result + '  ·  ' + LTitle + (if LDetail <> '' then ' — ' + LDetail else '');
  end;

  Result := Result + '  ·  trace ' + Copy(LResponse.TraceId, 1, 8);
end;

procedure TApiResponsePanel.ShowOutcome(const AOutcome: TApiOutcome);
begin
  Clear;
  FOutcome := AOutcome;
  if FOutcome = nil then
  begin
    Exit;
  end;

  FLogs.Visible := FWorkspace.CanShowTrace;
  FStatus.Caption := StatusText;
  FStatus.TextColor := if (AOutcome.Response.Error <> '') or (AOutcome.Response.StatusCode >= 400) then
    ThemeColorOr('status.danger', clRed) else ThemeColorOr('status.success', clGreen);
  FImageSheet.TabVisible := AOutcome.Response.IsImage;
  if AOutcome.Response.IsImage then
  begin
    FImage.Data := AOutcome.Response.Body;
    if FTabs.ActivePage = FBodySheet then
    begin
      FTabs.ActivePage := FImageSheet;
    end;
  end;

  ShowBody;
  ShowLists;
end;

procedure TApiResponsePanel.ShowBody;
begin
  if FOutcome = nil then
  begin
    Exit;
  end;

  var LResponse := FOutcome.Response;
  if (Length(LResponse.Body) > 0) and not LResponse.IsText then
  begin
    FBody.SetLanguage('Text');
    FBody.Text := DumpOf(LResponse.Body);
    Exit;
  end;

  var LText := if FRaw.Checked or (Length(LResponse.Body) > SHOWN_CHARS) then LResponse.BodyText
    else LResponse.PrettyBody;
  FBody.SetLanguage(LanguageOfType(LResponse.ContentType));
  if Length(LText) > SHOWN_CHARS then
  begin
    LText := Copy(LText, 1, SHOWN_CHARS);
    FStatus.Caption := StatusText + '  ·  ' + Format(SRes(@SApiViewCut), [ApiSizeText(SHOWN_CHARS)]);
  end;

  FBody.Text := LText;
end;

procedure TApiResponsePanel.ShowLists;
begin
  var LResponse := FOutcome.Response;
  var LRows: TArray<TArray<string>> := nil;
  for var LHeader in LResponse.Headers do
  begin
    AddRow(LRows, [LHeader.Name, LHeader.Value]);
  end;

  FHeaders.SetRows(LRows);
  FHeaderSheet.Caption := SRes(@SApiViewHeaders) + (if LRows = nil then '' else Format(' (%d)', [Length(LRows)]));

  LRows := nil;
  if LResponse.Url <> '' then
  begin
    for var LCookie in FWorkspace.Runner.CookiesFor(LResponse.Url) do
    begin
      AddRow(LRows, [LCookie.Name, LCookie.Value, LCookie.Domain, LCookie.Path,
        if LCookie.ExpiresUtc = 0 then SRes(@SApiViewSession)
        else FormatDateTime('yyyy-mm-dd hh:nn', TTimeZone.Local.ToLocalTime(LCookie.ExpiresUtc))]);
    end;
  end;

  FCookies.SetRows(LRows);
  FCookieSheet.Caption := SRes(@SApiViewCookies) + (if LRows = nil then '' else Format(' (%d)', [Length(LRows)]));

  LRows := nil;
  for var LCheck in FOutcome.Checks do
  begin
    AddRow(LRows, [if LCheck.Passed then SRes(@SApiViewPassed) else SRes(@SApiViewNotPassed),
      Trim(ApiSubjectText(LCheck.Check.Subject) + ' ' + LCheck.Check.Path),
      Trim(ApiTestText(LCheck.Check.Test) + ' ' + LCheck.Check.Value), LCheck.Actual]);
  end;

  for var LCapture in FOutcome.Captures do
  begin
    AddRow(LRows, [if LCapture.Found then SRes(@SApiViewPassed) else SRes(@SApiViewNotPassed),
      Trim(ApiSourceText(LCapture.Capture.Source) + ' ' + LCapture.Capture.Path), '→ ' + LCapture.Capture.Name,
      if LCapture.Capture.Secret and LCapture.Found then StringOfChar(HIDDEN_CHAR, 8) else LCapture.Value]);
  end;

  FChecks.SetRows(LRows);
  if LRows <> nil then
  begin
    FCheckSheet.Caption := SRes(@SApiViewResults) + Format(' (%d/%d)', [Length(LRows) - FOutcome.FailureCount,
      Length(LRows)]);
  end;
end;

procedure TApiResponsePanel.ToggleRaw;
begin
  FRaw.Checked := not FRaw.Checked;
  FTabs.ActivePage := FBodySheet;
  ShowBody;
end;

procedure TApiResponsePanel.Find;
begin
  FTabs.ActivePage := FBodySheet;
  FBody.ShowFindDialog(sfmFind);
end;

procedure TApiResponsePanel.CopyBody;
begin
  if FOutcome <> nil then
  begin
    { a body too long for the editor is copied whole }
    Clipboard.AsText := if Length(FOutcome.Response.Body) > SHOWN_CHARS then FOutcome.Response.BodyText else FBody.Text;
  end;
end;

procedure TApiResponsePanel.SaveBody;
begin
  if (FOutcome = nil) or (FOutcome.Response.Error <> '') then
  begin
    Exit;
  end;

  { the dialog lets the screen live on, and another answer can take this one's place }
  var LBody := FOutcome.Response.Body;
  var LType := LowerCase(FOutcome.Response.ContentType);
  var LExt := '.bin';
  for var LKnown in ['json', 'html', 'xml', 'png', 'gif', 'webp', 'pdf', 'csv', 'zip'] do
  begin
    if LType.Contains(LKnown) then
    begin
      LExt := '.' + LKnown;
      Break;
    end;
  end;

  if LExt = '.bin' then
  begin
    LExt := if LType.Contains('jpeg') then '.jpg' else (if FOutcome.Response.IsText then '.txt' else LExt);
  end;

  var LFileName := 'response' + LExt;
  if FWorkspace.ChooseFile(True, SRes(@SApiViewSaveBody), LFileName) then
  begin
    TFile.WriteAllBytes(LFileName, LBody);
    FWorkspace.Status(Format(SRes(@SApiViewFileSaved), [LFileName]));
  end;
end;

procedure TApiResponsePanel.ShowLogs;
begin
  if FOutcome <> nil then
  begin
    FWorkspace.ShowTrace(FOutcome.Response.TraceId);
  end;
end;
{$ENDREGION}

{$REGION 'TApiPage'}
constructor TApiPage.CreateFor(AOwner: TComponent; AWorkspace: TApiWorkspace);
begin
  inherited Create(AOwner);
  FWorkspace := AWorkspace;
  FGuard := TApiGuard.Create;
  Align := alClient;
end;

destructor TApiPage.Destroy;
begin
  FGuard.Drop;
  inherited;
end;

function TApiPage.TakesChildKey(AFrom: TControl; AKey: Word; AShift: TShiftState): Boolean;
begin
  Result := (AKey = VK_ESCAPE) and (AShift = []) and IsSending;
  if Result then
  begin
    Send;
  end;
end;

procedure TApiPage.PageKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  { the editors and tables want Enter for themselves }
  if (AKey = VK_RETURN) and (AShift = [ssCtrl]) then
  begin
    AKey := 0;
    if not IsSending then
    begin
      Send;
    end;
  end
  else if (AKey = VK_ESCAPE) and (AShift = []) and IsSending then
  begin
    AKey := 0;
    Send;
  end;
end;

procedure TApiPage.SplitBelow(const AUpper: TControl);
begin
  var LSplitter := TSplitter.Create(Self);
  LSplitter.Parent := Self;
  LSplitter.Align := alTop;
  LSplitter.Top := AUpper.Top + AUpper.Height + 1;
  LSplitter.OnMoved := SplitMoved;
  FUpper := AUpper;
end;

procedure TApiPage.SplitMoved(ASender: TObject);
begin
  FIsSplitMoved := True;
end;

procedure TApiPage.Resize;
begin
  inherited;
  if (FUpper <> nil) and not FIsSplitMoved and (Height > 0) then
  begin
    FUpper.Height := (Height - FUpper.Top) * 45 div 100;
  end;
end;

procedure TApiPage.SetItem(AValue: TApiItem);
begin
  FItem := AValue;
  Reload;
end;

procedure TApiPage.Reload;
begin
  FFilling := True;
  try
    Fill;
  finally
    FFilling := False;
  end;
end;

procedure TApiPage.Commit;
begin
  if not FFilling then
  begin
    Store;
  end;
end;

procedure TApiPage.Edited(ASender: TObject);
begin
  if not FFilling then
  begin
    FWorkspace.Changed(Self);
  end;
end;

function TApiPage.Icon: string;
begin
  Result := '';
end;

procedure TApiPage.FocusFirst;
begin
end;

procedure TApiPage.Send;
begin
end;

function TApiPage.IsSending: Boolean;
begin
  Result := False;
end;

procedure TApiPage.ValuesChanged;
begin
end;
{$ENDREGION}

{$REGION 'TApiRequestPage'}
constructor TApiRequestPage.CreateFor(AOwner: TComponent; AWorkspace: TApiWorkspace);
begin
  inherited CreateFor(AOwner, AWorkspace);
  BuildLine;

  FTabs := ApiNewTabs(Self, Self);
  FTabs.Align := alTop;
  FTabs.Height := ScaleValue(240);
  FTabs.Top := ScaleValue(100);
  FTabs.TabOrder := 1;

  FQuery := TApiPairsEditor.CreateKind(Self, apkQuery);
  FQuery.Parent := FTabs.AddTab(SRes(@SApiViewQuery));
  FHeaders := TApiPairsEditor.CreateKind(Self, apkHeaders);
  FHeaders.Parent := FTabs.AddTab(SRes(@SApiViewHeaders));
  BuildBody(FTabs.AddTab(SRes(@SApiViewBody)));
  FAuth := TApiAuthPanel.CreateFor(Self, True);
  FAuth.Parent := FTabs.AddTab(SRes(@SApiViewAuth));
  FAuth.OnChanged := Counted;
  FChecks := TApiChecksGrid.Create(Self);
  FChecks.Parent := FTabs.AddTab(SRes(@SApiViewChecks));
  FCaptures := TApiCapturesGrid.Create(Self);
  FCaptures.Parent := FTabs.AddTab(SRes(@SApiViewCaptures));
  FVariables := TApiListGrid.Create(Self);
  FVariables.Parent := FTabs.AddTab(SRes(@SApiViewVariables));
  FVariables.AddColumn(SRes(@SApiViewName), 120);
  FVariables.AddColumn(SRes(@SApiViewValue), 100, True);
  FVariables.AddColumn(SRes(@SApiViewOrigin), 100);
  FVariables.MarkColumn := 2;
  FVariables.OnKeyDown := PageKeyDown;

  for var LEditor in [FQuery, FHeaders, FForm, FParts] do
  begin
    LEditor.Grid.OnKeyDown := PageKeyDown;
    LEditor.OnChanged := Counted;
    LEditor.PickFile := PickFile;
  end;

  for var LGrid in TArray<TApiRowGrid>([FChecks, FCaptures]) do
  begin
    LGrid.OnKeyDown := PageKeyDown;
    LGrid.OnChanged := Counted;
  end;

  { the same rows as text: a table's worth of headers is pasted, not typed }
  var LAsText := FTabs.AddToolbarItem('format');
  LAsText.Hint := SRes(@SApiViewAsText);
  LAsText.OnClick := procedure(ASender: TObject)
    begin
      var LEditor: TApiPairsEditor := nil;
      case FTabs.TabIndex of
        0:
          LEditor := FQuery;
        1:
          LEditor := FHeaders;
        2:
          LEditor := if FForm.Visible then FForm else (if FParts.Visible then FParts else nil);
      end;

      if LEditor <> nil then
      begin
        LEditor.AsText := not LEditor.AsText;
        LEditor.FocusFirst;
      end;
    end;
  FTabs.TabIndex := 0;
  FTabs.OnTabChange := TabChanged;

  SplitBelow(FTabs);

  FResponse := TApiResponsePanel.CreateFor(Self, AWorkspace, PageKeyDown);
  FResponse.Parent := Self;
  FResponse.TabOrder := 2;
end;

destructor TApiRequestPage.Destroy;
begin
  { it is let go of by the thread it stops }
  if FCancel <> nil then
  begin
    FCancel.Cancel;
  end;

  FResponse.Clear;
  FOutcome.Free;
  inherited;
end;

procedure TApiRequestPage.BuildLine;
begin
  var LLine := TPanel.Create(Self);
  LLine.Parent := Self;
  LLine.Align := alTop;
  LLine.Height := ScaleValue(38);
  LLine.Padding.SetBounds(ScaleValue(6), ScaleValue(4), ScaleValue(6), ScaleValue(4));
  LLine.TabOrder := 0;

  FMethod := TComboBox.Create(Self);
  FMethod.Parent := LLine;
  FMethod.Align := alLeft;
  FMethod.Width := ScaleValue(88);
  FMethod.TabOrder := 0;
  for var LMethod in METHODS do
  begin
    FMethod.Items.Add(LMethod);
  end;

  FMethod.OnChange := MethodChanged;

  FCopyMenu := TPopupMenu.Create(Self);
  FCopyMenu.AddItem(SRes(@SApiViewCopyCurl), procedure(ASender: TObject)
    begin
      ExportCurl(procedure(AText: string)
        begin
          Clipboard.AsText := AText;
          Workspace.Status(SRes(@SApiViewCurlCopied));
        end);
    end, '', 'terminal');
  FCopyMenu.AddItem(SRes(@SApiViewCopyPascal), procedure(ASender: TObject)
    begin
      Clipboard.AsText := PascalCode;
      Workspace.Status(SRes(@SApiViewPascalCopied));
    end, '', 'code');
  var LCopy := TMenuButton.Create(Self);
  LCopy.Parent := LLine;
  LCopy.Align := alRight;
  LCopy.Width := ScaleValue(44);
  LCopy.IconName := 'copy';
  LCopy.Hint := SRes(@SApiViewCopyAs);
  LCopy.ShowHint := True;
  LCopy.DropdownMenu := FCopyMenu;
  LCopy.TabOrder := 3;

  FSend := TButton.Create(Self);
  FSend.Parent := LLine;
  FSend.Align := alRight;
  FSend.AlignWithMargins := True;
  FSend.Margins.SetBounds(0, 0, ScaleValue(4), 0);
  FSend.Width := ScaleValue(88);
  FSend.TabOrder := 2;
  FSend.OnClick := SendClick;

  FUrl := TEdit.Create(Self);
  FUrl.Parent := LLine;
  FUrl.Align := alClient;
  FUrl.AlignWithMargins := True;
  FUrl.Margins.SetBounds(ScaleValue(4), 0, ScaleValue(4), 0);
  FUrl.TabOrder := 1;
  FUrl.TextHint := SRes(@SApiViewUrl);
  FUrl.OnChange := Edited;
  FUrl.OnExit := UrlExit;
  FUrl.OnKeyDown := UrlKeyDown;
  ShowSending(False);
end;

procedure TApiRequestPage.BuildBody(ASheet: TPageTabSheet);
begin
  var LBar := TPanel.Create(Self);
  LBar.Parent := ASheet;
  LBar.Align := alTop;
  LBar.Height := ScaleValue(34);
  LBar.Padding.SetBounds(ScaleValue(4), ScaleValue(3), ScaleValue(4), ScaleValue(3));

  FBodyKind := TComboBox.Create(Self);
  FBodyKind.Parent := LBar;
  FBodyKind.Align := alLeft;
  FBodyKind.Width := ScaleValue(130);
  for var LName in [SRes(@SApiViewBodyNone), 'JSON', SRes(@SApiViewBodyForm), SRes(@SApiViewBodyRaw), 'multipart',
    SRes(@SApiViewBodyFile), 'GraphQL'] do
  begin
    FBodyKind.Items.Add(LName);
  end;

  FBodyKind.OnChange := BodyKindChanged;

  FFormat := TButton.Create(Self);
  FFormat.Parent := LBar;
  FFormat.Align := alRight;
  FFormat.Width := ScaleValue(100);
  FFormat.Caption := SRes(@SApiViewFormat);
  FFormat.OnClick := FormatClick;

  FContentType := TEdit.Create(Self);
  FContentType.Parent := LBar;
  FContentType.Align := alClient;
  FContentType.AlignWithMargins := True;
  FContentType.Margins.SetBounds(ScaleValue(6), 0, ScaleValue(6), 0);
  FContentType.TextHint := SRes(@SApiViewContentType);
  FContentType.OnChange := Edited;

  FBinary := TPanel.Create(Self);
  FBinary.Parent := ASheet;
  FBinary.Align := alTop;
  FBinary.Height := ScaleValue(34);
  FBinary.Top := LBar.Top + LBar.Height + 1;
  FBinary.Padding.SetBounds(ScaleValue(4), ScaleValue(3), ScaleValue(4), ScaleValue(3));
  var LChoose := TButton.Create(Self);
  LChoose.Parent := FBinary;
  LChoose.Align := alRight;
  LChoose.Width := ScaleValue(100);
  LChoose.Caption := SRes(@SApiViewChooseFile);
  LChoose.OnClick := ChooseBinary;
  FBinaryFile := TEdit.Create(Self);
  FBinaryFile.Parent := FBinary;
  FBinaryFile.Align := alClient;
  FBinaryFile.AlignWithMargins := True;
  FBinaryFile.Margins.SetBounds(0, 0, ScaleValue(6), 0);
  FBinaryFile.OnChange := Edited;

  FGraphHost := TPanel.Create(Self);
  FGraphHost.Parent := ASheet;
  FGraphHost.Align := alRight;
  FGraphHost.Width := ScaleValue(240);
  var LCaption := TLabel.Create(Self);
  LCaption.Parent := FGraphHost;
  LCaption.Align := alTop;
  LCaption.AlignWithMargins := True;
  LCaption.Caption := SRes(@SApiViewGraphQLVariables);
  FGraphVariables := ApiNewEditor(Self, FGraphHost, 'JSON', False, Edited);
  FGraphVariables.OnKeyDown := PageKeyDown;

  FText := ApiNewEditor(Self, ASheet, 'JSON', False, Edited);
  FText.OnKeyDown := PageKeyDown;
  FForm := TApiPairsEditor.CreateKind(Self, apkForm);
  FForm.Parent := ASheet;
  FParts := TApiPairsEditor.CreateKind(Self, apkMultipart);
  FParts.Parent := ASheet;
end;

function TApiRequestPage.Title: string;
begin
  Result := Item.Name;
end;

procedure TApiRequestPage.FocusFirst;
begin
  if FUrl.CanFocus then
  begin
    FUrl.SetFocus;
  end;
end;

procedure TApiRequestPage.SetItem(AValue: TApiItem);
begin
  { an answer belongs to the request it came for }
  if AValue <> Item then
  begin
    FResponse.Clear;
    FreeAndNil(FOutcome);
  end;

  inherited;
end;

procedure TApiRequestPage.Fill;
begin
  FMethod.ItemIndex := FMethod.Items.IndexOf(ApiNormalizeMethod(Item.Method));
  FUrl.Text := Item.Url;
  FQuery.Pairs := Item.Query;
  FHeaders.Pairs := Item.Headers;
  FBodyKind.ItemIndex := Ord(Item.Body.Kind);
  FContentType.Text := Item.Body.ContentType;
  FText.Text := Item.Body.Text;
  FGraphVariables.Text := Item.Body.Variables;
  FBinaryFile.Text := Item.Body.FileName;
  FForm.Pairs := if Item.Body.Kind = abkForm then Item.Body.Fields else nil;
  FParts.Pairs := if Item.Body.Kind = abkMultipart then Item.Body.Fields else nil;
  FAuth.Auth := Item.Auth;
  FChecks.Checks := Item.Checks;
  FCaptures.Captures := Item.Captures;
  ShowBodyKind;
  ShowCounts;
  ValuesChanged;
end;

procedure TApiRequestPage.Store;
begin
  if FMethod.ItemIndex >= 0 then
  begin
    Item.Method := FMethod.Items[FMethod.ItemIndex];
  end;

  Item.Url := FUrl.Text;
  Item.Query := FQuery.Pairs;
  Item.Headers := FHeaders.Pairs;
  Item.Body.Kind := TApiBodyKind(if FBodyKind.ItemIndex < 0 then 0 else FBodyKind.ItemIndex);
  Item.Body.ContentType := FContentType.Text;
  Item.Body.Text := FText.Text;
  Item.Body.Variables := FGraphVariables.Text;
  Item.Body.FileName := FBinaryFile.Text;
  Item.Body.Fields := if Item.Body.Kind = abkForm then FForm.Pairs else
    (if Item.Body.Kind = abkMultipart then FParts.Pairs else nil);
  Item.Auth := FAuth.Auth;
  Item.Checks := FChecks.Checks;
  Item.Captures := FCaptures.Captures;
end;

procedure TApiRequestPage.ShowBodyKind;
begin
  var LKind := TApiBodyKind(if FBodyKind.ItemIndex < 0 then 0 else FBodyKind.ItemIndex);
  FContentType.Visible := LKind in [abkRaw, abkBinary];
  FFormat.Visible := LKind in [abkJson, abkGraphQL];
  FBinary.Visible := LKind = abkBinary;
  FGraphHost.Visible := LKind = abkGraphQL;
  FForm.Visible := LKind = abkForm;
  FParts.Visible := LKind = abkMultipart;
  var LLanguage := if LKind = abkJson then 'JSON' else 'Text';
  if LLanguage <> FTextLanguage then
  begin
    FTextLanguage := LLanguage;
    FText.SetLanguage(LLanguage);
  end;

  FText.Visible := LKind in [abkJson, abkRaw, abkGraphQL];
end;

procedure TApiRequestPage.BodyKindChanged(ASender: TObject);
begin
  ShowBodyKind;
  Counted(ASender);
end;

procedure TApiRequestPage.Counted(ASender: TObject);
begin
  if Filling then
  begin
    Exit;
  end;

  ShowCounts;
  Edited(ASender);
end;

procedure TApiRequestPage.ShowCounts;

  procedure Show(AIndex: Integer; const ACaption: string; ACount: Integer);
  begin
    var LCaption := if ACount = 0 then ACaption else Format('%s (%d)', [ACaption, ACount]);
    if FTabs.Pages[AIndex].Caption <> LCaption then
    begin
      FTabs.Pages[AIndex].Caption := LCaption;
    end;
  end;

begin
  { the blank row at the end is none }
  Show(0, SRes(@SApiViewQuery), FQuery.Count);
  Show(1, SRes(@SApiViewHeaders), FHeaders.Count);
  Show(4, SRes(@SApiViewChecks), FChecks.RowCount - 1);
  Show(5, SRes(@SApiViewCaptures), FCaptures.RowCount - 1);
end;

procedure TApiRequestPage.MethodChanged(ASender: TObject);
begin
  if not Filling and (FMethod.ItemIndex >= 0) then
  begin
    { the tree shows it }
    Item.Method := FMethod.Items[FMethod.ItemIndex];
    Edited(ASender);
  end;
end;

procedure TApiRequestPage.TabChanged(ASender: TObject; ATabIndex: Integer);
begin
  if (ATabIndex = 6) and (Item <> nil) and not Filling then
  begin
    ShowVariables;
  end;
end;

procedure TApiRequestPage.ValuesChanged;
begin
  if Item = nil then
  begin
    Exit;
  end;

  { where the authentication comes from when this request has none of its own }
  var LFrom := Item.Parent;
  while (LFrom <> nil) and (LFrom.Parent <> nil) and (LFrom.Auth.Kind = aakInherit) do
  begin
    LFrom := LFrom.Parent;
  end;

  var LIsFolder := (LFrom <> nil) and (LFrom.Parent <> nil);
  var LKind := if LIsFolder then LFrom.Auth.Kind else Workspace.Collection.Auth.Kind;
  FAuth.InheritedText := Format(SRes(@SApiViewAuthFrom), [if LIsFolder then LFrom.Name else Workspace.Collection.Name,
    ApiAuthName(if LKind = aakInherit then aakNone else LKind)]);
  if FTabs.TabIndex = 6 then
  begin
    ShowVariables;
  end;
end;

procedure TApiRequestPage.ShowVariables;
begin
  Commit;
  var LItem := autofree ApiSnapshot(Item, Workspace.Collection);
  var LContext := autofree Workspace.NewContext;
  var LRows: TArray<TArray<string>> := nil;
  for var LVariable in ApiVariablesOf(LItem, LContext) do
  begin
    var LOrigin := '';
    case LVariable.Origin of
      aorNone:
        LOrigin := SRes(@SApiViewOriginNone);
      aorDynamic:
        LOrigin := SRes(@SApiViewOriginDynamic);
      aorCaptured:
        LOrigin := SRes(@SApiViewOriginCaptured);
      aorEnvironment:
        LOrigin := SRes(@SApiViewOriginEnv);
    else
      LOrigin := SRes(@SApiViewOriginCollection);
    end;

    AddRow(LRows, [LVariable.Name, if LVariable.Secret and (LVariable.Value <> '') then
      StringOfChar(HIDDEN_CHAR, 8) else LVariable.Value, LOrigin]);
  end;

  FVariables.SetRows(LRows);
end;

procedure TApiRequestPage.TakeQueryFromUrl;
begin
  var LQuery: TApiKeyValues;
  var LUrl := ApiSplitUrl(FUrl.Text, LQuery);
  if Length(LQuery) = 0 then
  begin
    Exit;
  end;

  FQuery.Pairs := FQuery.Pairs + LQuery;
  FUrl.Text := LUrl;
  Counted(FQuery);
end;

procedure TApiRequestPage.UrlExit(ASender: TObject);
begin
  if FUrl.Text.TrimLeft.StartsWith('curl ', True) then
  begin
    Exit;
  end;

  TakeQueryFromUrl;
end;

procedure TApiRequestPage.UrlKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if (AKey <> VK_RETURN) or (AShift - [ssCtrl] <> []) then
  begin
    PageKeyDown(ASender, AKey, AShift);
    Exit;
  end;

  AKey := 0;
  if FUrl.Text.TrimLeft.StartsWith('curl ', True) then
  begin
    { a command pasted where the address goes, as browsers copy it }
    var LCommand := FUrl.Text;
    FUrl.Text := Item.Url;
    Workspace.PasteCurl(LCommand);
    Exit;
  end;

  if not IsSending then
  begin
    TakeQueryFromUrl;
    Send;
  end;
end;

procedure TApiRequestPage.SendClick(ASender: TObject);
begin
  Send;
end;

procedure TApiRequestPage.FormatClick(ASender: TObject);
begin
  if FGraphHost.Visible then
  begin
    FGraphVariables.Text := ApiIndentJson(FGraphVariables.Text);
  end
  else
  begin
    FText.Text := ApiIndentJson(FText.Text);
  end;

  Edited(ASender);
end;

function TApiRequestPage.PickFile(out AFileName: string): Boolean;
begin
  AFileName := '';
  Result := Workspace.ChooseFile(False, SRes(@SApiViewChooseFile), AFileName);
end;

procedure TApiRequestPage.ChooseBinary(ASender: TObject);
begin
  var LFileName: string;
  if PickFile(LFileName) then
  begin
    FBinaryFile.Text := LFileName;
  end;
end;

procedure TApiRequestPage.ShowSending(AIsSending: Boolean);
begin
  FSend.Caption := if AIsSending then SRes(@SApiViewCancel) else SRes(@SApiViewSend);
  FSend.IconName := if AIsSending then 'close' else 'play';
end;

function TApiRequestPage.IsSending: Boolean;
begin
  Result := FCancel <> nil;
end;

procedure TApiRequestPage.Send;
begin
  if IsSending then
  begin
    FCancel.Cancel;
    Exit;
  end;

  Commit;
  var LItem := ApiSnapshot(Item, Workspace.Collection);
  var LContext := Workspace.NewContext;
  var LMissing := '';
  for var LVariable in ApiVariablesOf(LItem, LContext) do
  begin
    if LVariable.Origin = aorNone then
    begin
      LMissing := LMissing + (if LMissing = '' then '' else ', ') + LVariable.Name;
    end;
  end;

  var LCancel := TApiCancel.Create;
  var LRunner := Workspace.Runner;
  var LHistory := Workspace.History;
  var LOutcome: TApiOutcome := nil;
  FCancel := LCancel;
  ShowSending(True);
  FResponse.Clear(Format(SRes(@SApiViewSending), [LItem.Method, LItem.Url]));
  FreeAndNil(FOutcome);

  Workspace.Start(Guard,
    procedure
    begin
      LOutcome := ApiExecute(LRunner, LItem, LContext, LCancel);
      LHistory.Append(LOutcome.Item, LOutcome.Response);
    end,
    procedure(AIsAlive: Boolean)
    begin
      LCancel.Free;
      LContext.Free;
      if not AIsAlive then
      begin
        LOutcome.Free;
        Exit;
      end;

      FCancel := nil;
      ShowSending(False);
      FOutcome := LOutcome;
      FResponse.ShowOutcome(FOutcome);
      Workspace.Status(FResponse.StatusLabel.Caption);
      if LMissing <> '' then
      begin
        Workspace.Status(Format(SRes(@SApiViewMissing), [LMissing]));
      end;

      Workspace.Answered;
    end);
end;

procedure TApiRequestPage.ExportCurl(const ADone: TProc<string>);
begin
  Commit;
  var LItem := ApiSnapshot(Item, Workspace.Collection);
  var LContext := Workspace.NewContext;
  var LRunner := Workspace.Runner;
  var LText := '';
  { a token may have to be asked for }
  Workspace.Start(Guard,
    procedure
    begin
      LText := ApiToCurl(LRunner.Prepare(LItem, LContext));
    end,
    procedure(AIsAlive: Boolean)
    begin
      LItem.Free;
      LContext.Free;
      if AIsAlive and (LText <> '') then
      begin
        ADone(LText);
      end;
    end);
end;

function TApiRequestPage.PascalCode: string;
begin
  Commit;
  var LItem := autofree ApiSnapshot(Item, Workspace.Collection);
  var LContext := autofree Workspace.NewContext;
  Result := ApiToPascal(LItem, LContext);
end;
{$ENDREGION}

{$REGION 'TApiFolderPage'}
constructor TApiFolderPage.CreateFor(AOwner: TComponent; AWorkspace: TApiWorkspace);
begin
  inherited CreateFor(AOwner, AWorkspace);
  var LBar := NewBar(Self, Self);
  LBar.AddButton('play', procedure begin Send; end).Hint := SRes(@SApiViewRunAll);
  var LTabs := ApiNewTabs(Self, Self);
  LTabs.Align := alClient;
  FAuth := TApiAuthPanel.CreateFor(Self, True);
  FAuth.Parent := LTabs.AddTab(SRes(@SApiViewAuth));
  FAuth.OnChanged := Edited;
end;

function TApiFolderPage.Title: string;
begin
  Result := Item.Name;
end;

function TApiFolderPage.Icon: string;
begin
  Result := 'folder';
end;

procedure TApiFolderPage.Fill;
begin
  FAuth.Auth := Item.Auth;
end;

procedure TApiFolderPage.Store;
begin
  Item.Auth := FAuth.Auth;
end;

procedure TApiFolderPage.Send;
begin
  Workspace.RunFolder(Item);
end;
{$ENDREGION}

{$REGION 'TApiCollectionPage'}
constructor TApiCollectionPage.CreateFor(AOwner: TComponent; AWorkspace: TApiWorkspace);
begin
  inherited CreateFor(AOwner, AWorkspace);
  var LBar := NewBar(Self, Self);
  LBar.AddButton('play', procedure begin Send; end).Hint := SRes(@SApiViewRunAll);

  FTabs := ApiNewTabs(Self, Self);
  FTabs.Align := alClient;
  FVariables := TApiPairsEditor.CreateKind(Self, apkVariables);
  FVariables.Parent := FTabs.AddTab(SRes(@SApiViewVariables));
  FVariables.Grid.OnKeyDown := PageKeyDown;
  FVariables.OnChanged := Edited;
  FAuth := TApiAuthPanel.CreateFor(Self, False);
  FAuth.Parent := FTabs.AddTab(SRes(@SApiViewAuth));
  FAuth.OnChanged := Edited;
  BuildOptions(FTabs.AddTab(SRes(@SApiViewOptions)));
  FTabs.TabIndex := 0;
end;

procedure TApiCollectionPage.BuildOptions(ASheet: TPageTabSheet);
begin
  var LFields := NewFields(Self, ASheet);
  var LBox := NewBox(LFields, SRes(@SApiViewTimeout));
  LBox.Size := fsShort;
  FTimeout := TNumberEdit.Create(Self);
  FTimeout.Parent := LBox;
  FTimeout.DecimalPlaces := 0;
  FTimeout.MinValue := '1';
  FTimeout.MaxValue := '3600';
  FTimeout.OnChange := Edited;

  LBox := NewBox(LFields, '');
  FRedirects := TCheckBox.Create(Self);
  FRedirects.Parent := LBox;
  FRedirects.Caption := SRes(@SApiViewRedirects);
  FRedirects.OnClick := Edited;

  LBox := NewBox(LFields, '');
  FCookies := TCheckBox.Create(Self);
  FCookies.Parent := LBox;
  FCookies.Caption := SRes(@SApiViewKeepCookies);
  FCookies.OnClick := Edited;
  var LClear := TButton.Create(Self);
  LClear.Parent := LBox;
  LClear.Caption := SRes(@SApiViewClearCookies);
  LClear.OnClick := ClearCookies;

  LBox := NewBox(LFields, '');
  FVerify := TCheckBox.Create(Self);
  FVerify.Parent := LBox;
  FVerify.Caption := SRes(@SApiViewVerify);
  FVerify.OnClick := VerifyClick;

  LBox := NewBox(LFields, SRes(@SApiViewProxy));
  FProxyKind := TComboBox.Create(Self);
  FProxyKind.Parent := LBox;
  FProxyKind.Items.Add(SRes(@SApiViewProxyDefault));
  FProxyKind.Items.Add(SRes(@SApiViewProxyNone));
  FProxyKind.Items.Add(SRes(@SApiViewProxyCustom));
  FProxyKind.OnChange := ProxyChanged;
  FProxy := TEdit.Create(Self);
  FProxy.Parent := LBox;
  FProxy.OnChange := Edited;

  LBox := NewBox(LFields, SRes(@SApiViewAuthority));
  FAuthority := TEdit.Create(Self);
  FAuthority.Parent := LBox;
  FAuthority.OnChange := Edited;
  var LChoose := TButton.Create(Self);
  LChoose.Parent := LBox;
  LChoose.Caption := SRes(@SApiViewChooseFile);
  LChoose.OnClick := ChooseAuthority;
end;

function TApiCollectionPage.Title: string;
begin
  Result := Workspace.Collection.Name;
end;

function TApiCollectionPage.Icon: string;
begin
  Result := 'globe';
end;

procedure TApiCollectionPage.Fill;
begin
  FVariables.Pairs := Workspace.Collection.Variables;
  FAuth.Auth := Workspace.Collection.Auth;
  var LOptions := Workspace.Collection.Options;
  FTimeout.AsInteger := if LOptions.TimeoutSec > 0 then LOptions.TimeoutSec else API_TIMEOUT_SEC;
  FRedirects.Checked := not LOptions.NoRedirects;
  FCookies.Checked := not LOptions.NoCookies;
  FVerify.Checked := Workspace.Runner.VerifyCert;
  FProxyKind.ItemIndex := Ord(LOptions.ProxyKind);
  FProxy.Text := LOptions.Proxy;
  FProxy.Visible := LOptions.ProxyKind = apkCustom;
  FAuthority.Text := LOptions.AuthorityFile;
end;

procedure TApiCollectionPage.Store;
begin
  Workspace.Collection.Variables := FVariables.Pairs;
  Workspace.Collection.Auth := FAuth.Auth;
  var LOptions := Default(TApiOptions);
  { the usual one is not written down }
  LOptions.TimeoutSec := if FTimeout.AsInteger = API_TIMEOUT_SEC then 0 else Integer(FTimeout.AsInteger);
  LOptions.NoRedirects := not FRedirects.Checked;
  LOptions.NoCookies := not FCookies.Checked;
  LOptions.ProxyKind := TApiProxyKind(if FProxyKind.ItemIndex < 0 then 0 else FProxyKind.ItemIndex);
  LOptions.Proxy := if LOptions.ProxyKind = apkCustom then FProxy.Text else '';
  LOptions.AuthorityFile := FAuthority.Text;
  Workspace.Collection.Options := LOptions;
end;

procedure TApiCollectionPage.ProxyChanged(ASender: TObject);
begin
  FProxy.Visible := FProxyKind.ItemIndex = Ord(apkCustom);
  Edited(ASender);
end;

procedure TApiCollectionPage.VerifyClick(ASender: TObject);
begin
  if not Filling then
  begin
    { of this screen, not of the file: a collection from somebody else must not turn it off }
    Workspace.Runner.VerifyCert := FVerify.Checked;
    Workspace.Changed(nil);
  end;
end;

procedure TApiCollectionPage.ClearCookies(ASender: TObject);
begin
  Workspace.Runner.ClearCookies;
end;

procedure TApiCollectionPage.ChooseAuthority(ASender: TObject);
begin
  var LFileName := '';
  if Workspace.ChooseFile(False, SRes(@SApiViewAuthority), LFileName) then
  begin
    FAuthority.Text := LFileName;
  end;
end;

procedure TApiCollectionPage.Send;
begin
  Workspace.RunFolder(Workspace.Collection.Root);
end;
{$ENDREGION}

{$REGION 'TApiEnvironmentPage'}
constructor TApiEnvironmentPage.CreateFor(AOwner: TComponent; AWorkspace: TApiWorkspace);
begin
  inherited CreateFor(AOwner, AWorkspace);
  var LBar := NewBar(Self, Self);
  LBar.AddButton('add', procedure begin AddOne(False); end).Hint := SRes(@SApiViewNewEnvironment);
  LBar.AddButton('copy', procedure begin AddOne(True); end).Hint := SRes(@SApiViewDuplicate);
  LBar.AddButton('trash', procedure begin DeleteOne; end).Hint := SRes(@SApiViewDelete);

  var LLine := TPanel.Create(Self);
  LLine.Parent := Self;
  LLine.Align := alTop;
  LLine.Height := ScaleValue(38);
  LLine.Top := LBar.Top + LBar.Height + 1;
  LLine.Padding.SetBounds(ScaleValue(6), ScaleValue(4), ScaleValue(6), ScaleValue(4));
  FChoice := TComboBox.Create(Self);
  FChoice.Parent := LLine;
  FChoice.Align := alLeft;
  FChoice.Width := ScaleValue(130);
  FChoice.TabOrder := 0;
  FChoice.OnChange := ChoiceChanged;
  var LName := TLabel.Create(Self);
  LName.Parent := LLine;
  LName.Align := alLeft;
  LName.Left := FChoice.Left + FChoice.Width + 1;
  LName.AlignWithMargins := True;
  LName.Margins.SetBounds(ScaleValue(16), ScaleValue(5), ScaleValue(6), 0);
  LName.Caption := SRes(@SApiViewName);
  FName := TEdit.Create(Self);
  FName.Parent := LLine;
  FName.Align := alLeft;
  FName.Left := LName.Left + LName.Width + 1;
  FName.Width := ScaleValue(130);
  FName.TabOrder := 1;
  FName.OnExit := NameExit;
  FName.OnKeyDown := NameKeyDown;

  FVariables := TApiPairsEditor.CreateKind(Self, apkVariables);
  FVariables.HideSwitches;
  FVariables.Parent := Self;
  FVariables.Grid.OnKeyDown := PageKeyDown;
  FVariables.OnChanged := Edited;
end;

function TApiEnvironmentPage.Title: string;
begin
  Result := SRes(@SApiViewEnv);
end;

function TApiEnvironmentPage.Icon: string;
begin
  Result := 'settings';
end;

procedure TApiEnvironmentPage.Fill;
begin
  var LNames := Workspace.Envs.Names;
  if not Workspace.Envs.Has(FShown) then
  begin
    FShown := if Length(LNames) > 0 then LNames[0] else '';
  end;

  FChoice.Items.Clear;
  for var LName in LNames do
  begin
    FChoice.Items.Add(LName);
  end;

  FChoice.ItemIndex := FChoice.Items.IndexOf(FShown);
  FName.Text := FShown;
  FName.Enabled := FShown <> '';
  FVariables.Enabled := FShown <> '';
  FVariables.Pairs := if FShown <> '' then Workspace.Envs.Variables(FShown) else nil;
end;

procedure TApiEnvironmentPage.Store;
begin
  if Workspace.Envs.Has(FShown) then
  begin
    Workspace.Envs.SetVariables(FShown, FVariables.Pairs);
  end;
end;

procedure TApiEnvironmentPage.ShowEnvironment(const AName: string);
begin
  if (AName <> FShown) or (FChoice.ItemIndex < 0) then
  begin
    Commit;
    FShown := AName;
    Reload;
  end;
end;

procedure TApiEnvironmentPage.ChoiceChanged(ASender: TObject);
begin
  if not Filling and (FChoice.ItemIndex >= 0) then
  begin
    ShowEnvironment(FChoice.Items[FChoice.ItemIndex]);
  end;
end;

procedure TApiEnvironmentPage.NameExit(ASender: TObject);
begin
  if (FShown = '') or (FName.Text = FShown) or not Workspace.Envs.Has(FShown) then
  begin
    Exit;
  end;

  Commit;
  if Workspace.Envs.Rename(FShown, Trim(FName.Text)) then
  begin
    FShown := Trim(FName.Text);
    Workspace.EnvironmentsChanged(FShown);
    Edited(FName);
  end
  else
  begin
    Workspace.Status(Format(SRes(@SApiViewNameTaken), [FName.Text]));
  end;

  Reload;
end;

procedure TApiEnvironmentPage.NameKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if (AShift = []) and (AKey = VK_RETURN) then
  begin
    AKey := 0;
    NameExit(ASender);
  end
  else if (AShift = []) and (AKey = VK_ESCAPE) then
  begin
    AKey := 0;
    FName.Text := FShown;
  end;
end;

function TApiEnvironmentPage.FreeName(const AName: string): string;
begin
  Result := AName;
  var LNumber := 2;
  while Workspace.Envs.Has(Result) do
  begin
    Result := Format('%s %d', [AName, LNumber]);
    Inc(LNumber);
  end;
end;

procedure TApiEnvironmentPage.AddOne(ACopy: Boolean);
begin
  if ACopy and (FShown = '') then
  begin
    Exit;
  end;

  Commit;
  var LName := FreeName(if ACopy then Format(SRes(@SApiViewCopyOf), [FShown]) else SRes(@SApiViewNewEnvironment));
  Workspace.Envs.Add(LName);
  if ACopy then
  begin
    Workspace.Envs.SetVariables(LName, Workspace.Envs.Variables(FShown));
  end;

  FShown := LName;
  Reload;
  Workspace.EnvironmentsChanged(LName);
  Edited(Self);
  if FName.CanFocus then
  begin
    FName.SetFocus;
    FName.SelectAll;
  end;
end;

procedure TApiEnvironmentPage.DeleteOne;
begin
  if (FShown = '') or not Workspace.Confirm(Format(SRes(@SApiViewAskDelete), [FShown])) then
  begin
    Exit;
  end;

  Workspace.Envs.Remove(FShown);
  Reload;
  Workspace.EnvironmentsChanged(FShown);
  Edited(Self);
end;
{$ENDREGION}

{$REGION 'TApiRunPage'}
constructor TApiRunPage.CreateFor(AOwner: TComponent; AWorkspace: TApiWorkspace);
begin
  inherited CreateFor(AOwner, AWorkspace);
  FOutcomes := TObjectList<TApiOutcome>.Create(True);
  FBar := NewBar(Self, Self);
  FRun := FBar.AddButton('play', procedure begin Send; end);
  FStopOnFailure := FBar.AddButton('alert', procedure begin FStopOnFailure.Checked := not FStopOnFailure.Checked; end);
  FStopOnFailure.Hint := SRes(@SApiViewStopOnFailure);

  FSummary := TLabel.Create(Self);
  FSummary.Parent := Self;
  FSummary.Align := alTop;
  FSummary.AlignWithMargins := True;
  FSummary.Margins.SetBounds(ScaleValue(8), ScaleValue(2), ScaleValue(8), ScaleValue(4));
  FSummary.Top := FBar.Top + FBar.Height + 1;

  var LHost := TPanel.Create(Self);
  LHost.Parent := Self;
  LHost.Align := alTop;
  LHost.Height := ScaleValue(240);
  LHost.Top := FSummary.Top + FSummary.Height + 1;
  FGrid := TApiListGrid.Create(Self);
  FGrid.Parent := LHost;
  FGrid.MarkColumn := 0;
  FGrid.AddColumn(SRes(@SApiViewResult), 60);
  FGrid.AddColumn(SRes(@SApiViewMethod), 70);
  FGrid.AddColumn(SRes(@SApiViewRequest), 180);
  FGrid.AddColumn(SRes(@SApiViewStatus), 60).Alignment := taRightJustify;
  FGrid.AddColumn(SRes(@SApiViewTime), 80).Alignment := taRightJustify;
  FGrid.AddColumn(SRes(@SApiViewMessage), 160, True);
  FGrid.OnSelectionChanged := RowChanged;
  FGrid.OnKeyDown := PageKeyDown;

  SplitBelow(LHost);
  FResponse := TApiResponsePanel.CreateFor(Self, AWorkspace, PageKeyDown);
  FResponse.Parent := Self;
  ShowState;
end;

destructor TApiRunPage.Destroy;
begin
  if FCancel <> nil then
  begin
    FCancel.Cancel;
  end;

  FResponse.Clear;
  FOutcomes.Free;
  inherited;
end;

function TApiRunPage.Title: string;
begin
  Result := Format(SRes(@SApiViewRunTitle), [FName]);
end;

function TApiRunPage.Icon: string;
begin
  Result := 'play';
end;

procedure TApiRunPage.SetItem(AValue: TApiItem);
begin
  if AValue <> nil then
  begin
    FName := if AValue.Parent = nil then Workspace.Collection.Name else AValue.Name;
  end;

  inherited;
end;

procedure TApiRunPage.Fill;
begin
end;

procedure TApiRunPage.Store;
begin
end;

function TApiRunPage.IsSending: Boolean;
begin
  Result := FCancel <> nil;
end;

procedure TApiRunPage.ShowState;
begin
  FRun.IconName := if IsSending then 'stop' else 'play';
  FRun.Hint := if IsSending then SRes(@SApiViewStop) else SRes(@SApiViewRunAll);
  if IsSending then
  begin
    FSummary.TextColor := clNone;
    FSummary.Caption := Format(SRes(@SApiViewRunning), [FOutcomes.Count, FCount]);
    Exit;
  end;

  var LPassed := 0;
  for var LOutcome in FOutcomes do
  begin
    Inc(LPassed, Ord(LOutcome.Passed));
  end;

  FSummary.Caption := if FOutcomes.Count = 0 then '' else
    Format(SRes(@SApiViewRunDone), [LPassed, FOutcomes.Count - LPassed, FElapsedMs]);
  FSummary.TextColor := if LPassed = FOutcomes.Count then ThemeColorOr('status.success', clGreen)
    else ThemeColorOr('status.danger', clRed);
end;

procedure TApiRunPage.Take(const AOutcome: TApiOutcome);
begin
  FOutcomes.Add(AOutcome);
  Inc(FElapsedMs, AOutcome.Response.ElapsedMs);
  var LMessage := AOutcome.Response.Error;
  if LMessage = '' then
  begin
    { the first thing that is not as it should be }
    for var LCheck in AOutcome.Checks do
    begin
      if not LCheck.Passed then
      begin
        LMessage := Format('%s %s %s: %s', [Trim(ApiSubjectText(LCheck.Check.Subject) + ' ' + LCheck.Check.Path),
          ApiTestText(LCheck.Check.Test), LCheck.Check.Value, LCheck.Actual]);
        Break;
      end;
    end;
  end;

  FGrid.AppendRow([if AOutcome.Passed then SRes(@SApiViewPassed) else SRes(@SApiViewNotPassed), AOutcome.Item.Method,
    AOutcome.Path, if AOutcome.Response.StatusCode > 0 then IntToStr(AOutcome.Response.StatusCode) else '',
    IntToStr(AOutcome.Response.ElapsedMs), LMessage]);
  ShowState;
end;

procedure TApiRunPage.RowChanged(ASender: TObject);
begin
  var LRow := FGrid.Row;
  if (LRow >= 0) and (LRow < FOutcomes.Count) and (FResponse.Outcome <> FOutcomes[LRow]) then
  begin
    FResponse.ShowOutcome(FOutcomes[LRow]);
  end;
end;

procedure TApiRunPage.Send;
begin
  if IsSending then
  begin
    FCancel.Cancel;
    Exit;
  end;

  if Item = nil then
  begin
    Exit;
  end;

  FResponse.Clear;
  FGrid.RowCount := 0;
  FOutcomes.Clear;
  FElapsedMs := 0;
  var LSuite := TApiSuite.Create(Item, Workspace.Collection);
  var LContext := Workspace.NewContext;
  var LCancel := TApiCancel.Create;
  var LRunner := Workspace.Runner;
  var LStops := FStopOnFailure.Checked;
  var LGuard := Guard;
  FCount := LSuite.Count;
  FCancel := LCancel;
  ShowState;
  Workspace.Start(LGuard,
    procedure
    begin
      LSuite.Run(LRunner, LContext, LCancel, LStops,
        procedure(const AOutcome: TApiOutcome)
        begin
          var LOutcome := AOutcome;
          TThread.Queue(nil,
            procedure
            begin
              if LGuard.IsAlive then
              begin
                Take(LOutcome);
              end
              else
              begin
                LOutcome.Free;
              end;
            end);
        end);
    end,
    procedure(AIsAlive: Boolean)
    begin
      LSuite.Free;
      LContext.Free;
      LCancel.Free;
      if AIsAlive then
      begin
        FCancel := nil;
        ShowState;
        Workspace.Status(Title + ' — ' + FSummary.Caption);
        Workspace.Answered;
        RowChanged(FGrid);
      end;
    end);
end;
{$ENDREGION}

end.
