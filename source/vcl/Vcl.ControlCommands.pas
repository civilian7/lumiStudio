/// <summary>
///   컨트롤이 자기 명령 목록을 내놓는 계약. 전용 툴바(<c>TControlToolBar</c>)와 기본 컨텍스트 메뉴는 이 목록을 보일 뿐, 컨트롤의 종류를 모른다.
/// </summary>
unit Vcl.ControlCommands;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Generics.Collections,
  System.Json,
  Vcl.ActionList,
  Vcl.WinControls,
  Vcl.Bar,
  Vcl.ActionTargets,
  Vcl.StdActns;
{$ENDREGION}

type
  /// <summary>명령이 스스로 나오는 자리. 비어 있으면 목록에만 있고, <c>TControlToolBar.Commands</c> 에 적어야 나온다.</summary>
  TCommandPlace = (cpToolBar, cpMenu);
  TCommandPlaces = set of TCommandPlace;

  /// <summary>묻는 말 — 할 수 있는가, 켜져 있는가.</summary>
  TCommandAsk = reference to function: Boolean;

  /// <summary>JSON 으로 부를 때 받는 값의 종류.</summary>
  TCommandParamKind = (pkText, pkNumber, pkSwitch);

  /// <summary>JSON 으로 부를 때 받는 값 하나의 설명.</summary>
  TCommandParam = record
    Name: string;
    Kind: TCommandParamKind;
    Description: string;
    IsRequired: Boolean;
    { 고를 수 있는 값. 비어 있으면 아무 값이나 }
    Choices: TArray<string>;
  end;

  /// <summary>JSON 으로 불렸을 때의 일. 값은 이름·종류를 검사한 뒤 넘어온다. 돌려줄 것은 <c>AResult</c> 에 넣는다.</summary>
  TControlCall = reference to procedure(AParams, AResult: TJsonObject);

  /// <summary>명령에 줄 값을 채우거나 명령의 결과를 읽는 람다. 객체는 부르는 동안만 살아 있다.</summary>
  TCommandJson = reference to procedure(AJson: TJsonObject);

  /// <summary>목록의 명령 하나.</summary>
  TControlCommand = class
  private
    FAction: TCustomAction;
    FFolder: string;
    FFolderCaption: string;
    FFolderIcon: string;
    FId: string;
    FKeys: string;
    FPlaces: TCommandPlaces;
    FStartsGroup: Boolean;
    FHidesWhenOff: Boolean;
    FNeedsUser: Boolean;
    FIsCallOnly: Boolean;
    FParams: TArray<TCommandParam>;
    FCall: TControlCall;
  public
    /// <summary>JSON 으로 부를 때 받을 값을 더한다.</summary>
    /// <returns>자기 자신 — 이어서 부른다.</returns>
    function Param(const AName: string; AKind: TCommandParamKind; const ADescription: string; AIsRequired: Boolean = True;
      const AChoices: TArray<string> = nil): TControlCommand;
    /// <summary>캡션·아이콘·상태·실행을 가진 액션. 목록이 소유한다.</summary>
    property Action: TCustomAction read FAction;
    /// <summary>바뀌지 않는 이름. <c>TControlToolBar.Commands</c> 에 적는 이름이다.</summary>
    property Id: string read FId;
    /// <summary>들어 있는 묶음(드롭다운·하위 메뉴)의 이름. 없으면 빈 문자열.</summary>
    property Folder: string read FFolder;
    property FolderCaption: string read FFolderCaption;
    property FolderIcon: string read FFolderIcon;
    /// <summary>메뉴와 힌트에 보일 단축키 글자. 보이기만 한다 — 글쇠는 컨트롤이 스스로 처리한다.</summary>
    property Keys: string read FKeys write FKeys;
    /// <summary>스스로 나오는 자리.</summary>
    property Places: TCommandPlaces read FPlaces write FPlaces;
    /// <summary>앞에 구분선을 둔다.</summary>
    property StartsGroup: Boolean read FStartsGroup;
    /// <summary>메뉴에서는 할 수 없을 때 흐리게 두지 않고 뺀다.</summary>
    property HidesWhenOff: Boolean read FHidesWhenOff write FHidesWhenOff;
    /// <summary>사람이 화면에서 해야 하는 명령(묻거나, 창을 열거나, 지운다). JSON 으로는 실행되지 않는다.</summary>
    property NeedsUser: Boolean read FNeedsUser write FNeedsUser;
    /// <summary>JSON 으로만 부르는 명령 — 값을 받아야 해서 버튼이 될 수 없다.</summary>
    property IsCallOnly: Boolean read FIsCallOnly;
  end;

  /// <summary>컨트롤 하나의 명령 목록. 더한 차례대로 나온다.</summary>
  TControlCommands = class
  private
    FControl: TControl;
    FItems: TObjectList<TControlCommand>;
    FFolder: string;
    FFolderCaption: string;
    FFolderIcon: string;
    FLine: Boolean;
    function GetCount: Integer;
    function GetItem(AIndex: Integer): TControlCommand;
    procedure AddProbe(const AId: string; AAction: TControlAction; const AKeys: string = '');
  public
    /// <param name="AControl">명령을 받을 컨트롤.</param>
    constructor Create(AControl: TControl);
    destructor Destroy; override;
    /// <summary>액션을 더한다. 액션은 이 목록이 소유하고, 대상은 이 컨트롤로 고정된다.</summary>
    /// <param name="AId">바뀌지 않는 이름. 이미 있으면 예외.</param>
    /// <param name="AAction">명령을 정해 둔 액션.</param>
    /// <param name="APlaces">스스로 나오는 자리.</param>
    /// <param name="AKeys">보일 단축키 글자.</param>
    /// <returns>더한 명령.</returns>
    function Add(const AId: string; AAction: TControlAction; APlaces: TCommandPlaces = [cpToolBar, cpMenu];
      const AKeys: string = ''): TControlCommand; overload;
    /// <summary>액션 클래스 없이 코드로 명령을 더한다.</summary>
    /// <param name="ACan">할 수 있는가. nil 이면 언제나.</param>
    /// <param name="AIsOn">켜져 있는가(체크 표시). nil 이면 켜고 끄는 명령이 아니다.</param>
    function Add(const AId, ACaption, AIconName: string; const ARun: TProc; const ACan: TCommandAsk = nil;
      const AIsOn: TCommandAsk = nil; APlaces: TCommandPlaces = [cpToolBar, cpMenu]; const AKeys: string = ''): TControlCommand; overload;
    /// <summary>JSON 으로만 부르는 명령을 더한다. 툴바와 메뉴에는 나오지 않는다. 받을 값은 <c>Param</c> 으로 잇는다.</summary>
    function AddCall(const AId, ACaption: string; const ACall: TControlCall; const ACan: TCommandAsk = nil): TControlCommand;
    /// <summary>다음 명령 앞에 구분선을 둔다.</summary>
    procedure Line;
    /// <summary>다음 명령부터 <see cref="CloseFolder"/> 까지를 드롭다운(메뉴에서는 하위 메뉴) 하나에 담는다.</summary>
    procedure OpenFolder(const AId, ACaption, AIconName: string);
    procedure CloseFolder;
    /// <summary>「내보내기」 묶음을 더한다.</summary>
    /// <param name="AFormats">담을 형식.</param>
    procedure AddExport(const AFormats: array of TExportFormat);
    /// <summary>
    ///   컨트롤이 구현한 계약(편집·되돌리기·찾기·보기·이동·내용·내보내기·인쇄)에서 명령을 만들어 더한다.
    ///   한 번도 할 수 있었던 적이 없는 명령은 보이지 않는다.
    /// </summary>
    procedure AddStandard;
    /// <summary>파일 이름과 형식을 받아 창을 열지 않고 내보내는 명령(<c>ExportFile</c>)을 더한다. 있는 파일은 <c>overwrite</c> 가 참일 때만 덮는다.</summary>
    procedure AddExportCall(const AFormats: array of TExportFormat);
    /// <summary>명령 모두를 JSON 으로 설명한다 — 이름, 캡션, 지금 할 수 있는지, 받을 값(JSON Schema).</summary>
    function Describe: string;
    /// <summary>명령을 이름으로 실행한다. 예외를 내지 않고 결과를 JSON 으로 돌려준다.</summary>
    /// <param name="AId">명령 이름.</param>
    /// <param name="AParams">값을 담은 JSON 객체. 받을 값이 없으면 비운다.</param>
    /// <returns><c>{"ok":true, …}</c> 또는 <c>{"ok":false,"error":"까닭"}</c>.</returns>
    /// <remarks>주의: 주 스레드에서만 부른다. 다른 스레드에서 부르면 실행하지 않고 오류를 돌려준다.</remarks>
    function Execute(const AId: string; const AParams: string = ''): string; overload;
    /// <summary>값을 람다로 채워 실행하고, 결과도 람다로 받는다.</summary>
    /// <param name="AFill">값을 채운다. 받을 값이 없는 명령이면 nil.</param>
    /// <param name="ADone">결과를 읽는다. 실패해도 불리며 <c>ok</c> 가 거짓이고 <c>error</c> 에 까닭이 있다. 실행이 끝난 뒤 같은 스레드에서 불린다.</param>
    /// <returns>실행했으면 True.</returns>
    function Execute(const AId: string; const AFill: TCommandJson; const ADone: TCommandJson = nil): Boolean; overload;
    /// <summary>JSON 글로 실행하고 결과를 람다로 받는다.</summary>
    /// <returns>실행했으면 True.</returns>
    function Execute(const AId, AParams: string; const ADone: TCommandJson): Boolean; overload;
    /// <summary>이름으로 찾는다. 없으면 nil.</summary>
    function Find(const AId: string): TControlCommand;
    property Control: TControl read FControl;
    property Count: Integer read GetCount;
    property Items[AIndex: Integer]: TControlCommand read GetItem; default;
  end;

  /// <summary>
  ///   자기 명령 목록을 내놓는 컨트롤의 계약. 구현하면 <c>TControlToolBar</c> 의 <c>Control</c> 로 지정하는 것만으로 버튼이 채워지고,
  ///   <c>PopupMenu</c> 가 없을 때 기본 컨텍스트 메뉴가 뜬다.
  /// </summary>
  ICommandProvider = interface
    ['{C2D4B6A8-3E51-4F7C-9B20-6A8E1D5F7C93}']
    /// <summary>목록을 채운다.</summary>
    procedure ListCommands(AList: TControlCommands);
    /// <summary>오른쪽 클릭에 이 목록의 메뉴를 띄우는가. 메뉴를 스스로 띄우는 컨트롤은 False.</summary>
    function ShowsDefaultMenu: Boolean;
  end;

/// <summary>컨트롤의 명령 목록을 만든다. <see cref="ICommandProvider"/> 가 아니면 구현한 계약들에서 만든다.</summary>
/// <param name="AControl">컨트롤. nil 이면 빈 목록.</param>
/// <returns>목록. 부른 쪽이 해제한다.</returns>
function CommandsOf(AControl: TControl): TControlCommands;

/// <summary>컨트롤의 명령을 JSON 으로 설명한다. <see cref="TControlCommands.Describe"/> 참조.</summary>
function DescribeControlCommands(AControl: TControl): string;

/// <summary>
///   컨트롤의 명령을 이름과 JSON 값으로 실행한다 — 스크립트·AI·원격 호출의 입구. 예: <c>ExecuteControlCommand(Grid1, 'Sort', '{"column":"금액"}')</c>.
/// </summary>
/// <returns><see cref="TControlCommands.Execute"/> 참조.</returns>
function ExecuteControlCommand(AControl: TControl; const AId: string; const AParams: string = ''): string; overload;

/// <summary>값을 람다로 채워 실행하고, 결과도 람다로 받는다.</summary>
/// <returns>실행했으면 True. 까닭은 <c>ADone</c> 의 <c>error</c>.</returns>
/// <example>
///   <code>
///   ExecuteControlCommand(Grid1, 'Sort',
///     procedure(P: TJsonObject) begin P.S['column'] := '금액'; end);
///   </code>
/// </example>
function ExecuteControlCommand(AControl: TControl; const AId: string; const AFill: TCommandJson;
  const ADone: TCommandJson = nil): Boolean; overload;

/// <summary>JSON 글로 실행하고 결과를 람다로 받는다.</summary>
/// <returns>실행했으면 True.</returns>
function ExecuteControlCommand(AControl: TControl; const AId, AParams: string; const ADone: TCommandJson): Boolean; overload;

/// <summary>
///   컨트롤의 명령을 앱의 명령(<c>Vcl.Commands</c>)으로 연다. 앱이 <c>Vcl.CommandServer</c> 를 켜면 AI(MCP)와 다른 프로그램이
///   <c>control.list</c>(연 컨트롤), <c>control.commands</c>(할 수 있는 명령과 받을 값), <c>control.run</c>(실행)으로 부른다.
/// </summary>
/// <param name="AControl">열 컨트롤. 해제되면 저절로 닫힌다.</param>
/// <param name="AName">부를 이름. 비우면 컨트롤의 <c>Name</c>.</param>
/// <remarks>주의: 이렇게 연 컨트롤만 밖에서 보인다. 그리드의 내용도 읽을 수 있게 되므로 열어도 되는 것만 연다.</remarks>
/// <exception cref="EArgumentException">이름이 없거나 다른 컨트롤이 이미 쓰는 이름일 때.</exception>
procedure PublishControl(AControl: TControl; const AName: string = '');

/// <summary><see cref="PublishControl"/> 로 연 컨트롤을 닫는다.</summary>
procedure UnpublishControl(AControl: TControl);

/// <summary>목록에서 메뉴에 나올 명령을 메뉴에 더한다. 목록은 그 항목보다 오래 살아야 한다.</summary>
procedure FillCommandMenu(AMenu: TPopupMenu; AList: TControlCommands);

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Winapi.Windows,
  Vcl.Commands,
  Vcl.Controls,
  Vcl.EditTarget,
  Vcl.WinForms,
  Vcl.Printers;
{$ENDREGION}

type
  { a command that is code, not a class of its own }
  TRunAction = class(TControlAction)
  private
    FRun: TProc;
    FCan: TCommandAsk;
    FIsOn: TCommandAsk;
  protected
    function TargetClass: TControlClass; override;
  public
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
  end;

  { a command of a contract: whether the control knows it at all shows only when it can be done for the first time }
  TProbeAction = class(TControlAction)
  private
    FInner: TControlAction;
    FWasOn: Boolean;
  protected
    function TargetClass: TControlClass; override;
  public
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
  end;

function TRunAction.TargetClass: TControlClass;
begin
  Result := TControl;
end;

procedure TRunAction.UpdateTarget(Target: TObject);
begin
  Enabled := not Assigned(FCan) or FCan();
  if Assigned(FIsOn) then
    Checked := FIsOn();
end;

procedure TRunAction.ExecuteTarget(Target: TObject);
begin
  FRun();
end;

function TProbeAction.TargetClass: TControlClass;
begin
  Result := TControl;
end;

procedure TProbeAction.UpdateTarget(Target: TObject);
begin
  FInner.UpdateTarget(Target);
  Enabled := FInner.Enabled;
  FWasOn := FWasOn or Enabled;
  Visible := FWasOn or (csDesigning in Control.ComponentState);
end;

procedure TProbeAction.ExecuteTarget(Target: TObject);
begin
  FInner.ExecuteTarget(Target);
end;

{ ---- TControlCommand ---- }

function TControlCommand.Param(const AName: string; AKind: TCommandParamKind; const ADescription: string;
  AIsRequired: Boolean; const AChoices: TArray<string>): TControlCommand;
begin
  var Item: TCommandParam;
  Item.Name := AName;
  Item.Kind := AKind;
  Item.Description := ADescription;
  Item.IsRequired := AIsRequired;
  Item.Choices := AChoices;
  FParams := FParams + [Item];
  Result := Self;
end;

{ ---- TControlCommands ---- }

constructor TControlCommands.Create(AControl: TControl);
begin
  inherited Create;
  FControl := AControl;
  FItems := TObjectList<TControlCommand>.Create(True);
end;

destructor TControlCommands.Destroy;
begin
  if Assigned(FItems) then
    for var I := 0 to FItems.Count - 1 do
      FItems[I].FAction.Free;
  FItems.Free;
  inherited;
end;

function TControlCommands.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TControlCommands.GetItem(AIndex: Integer): TControlCommand;
begin
  Result := FItems[AIndex];
end;

function TControlCommands.Find(const AId: string): TControlCommand;
begin
  for var I := 0 to FItems.Count - 1 do
    if SameText(FItems[I].FId, AId) then
      Exit(FItems[I]);
  Result := nil;
end;

function TControlCommands.Add(const AId: string; AAction: TControlAction; APlaces: TCommandPlaces;
  const AKeys: string): TControlCommand;
begin
  if (AId = '') or Assigned(Find(AId)) then
  begin
    AAction.Free;
    raise EArgumentException.CreateFmt(SLangDef('action.commands.twice', '명령 이름이 비었거나 이미 있습니다: %s'), [AId]);
  end;
  AAction.Control := FControl;
  Result := TControlCommand.Create;
  Result.FId := AId;
  Result.FAction := AAction;
  Result.FPlaces := APlaces;
  Result.FKeys := AKeys;
  Result.FStartsGroup := FLine;
  Result.FFolder := FFolder;
  Result.FFolderCaption := FFolderCaption;
  Result.FFolderIcon := FFolderIcon;
  FLine := False;
  FItems.Add(Result);
end;

function TControlCommands.Add(const AId, ACaption, AIconName: string; const ARun: TProc; const ACan, AIsOn: TCommandAsk;
  APlaces: TCommandPlaces; const AKeys: string): TControlCommand;
begin
  var Action := TRunAction.Create(nil);
  Action.FRun := ARun;
  Action.FCan := ACan;
  Action.FIsOn := AIsOn;
  ApplyDefaultCaption(Action, '', ACaption);
  ApplyDefaultIcon(Action, '', AIconName);
  Result := Add(AId, Action, APlaces, AKeys);
end;

function TControlCommands.AddCall(const AId, ACaption: string; const ACall: TControlCall;
  const ACan: TCommandAsk): TControlCommand;
begin
  Result := Add(AId, ACaption, '',
    procedure
    begin
    end, ACan, nil, []);
  Result.FCall := ACall;
  Result.FIsCallOnly := True;
end;

procedure TControlCommands.Line;
begin
  FLine := FItems.Count > 0;
end;

procedure TControlCommands.OpenFolder(const AId, ACaption, AIconName: string);
begin
  FFolder := AId;
  FFolderCaption := ACaption;
  FFolderIcon := AIconName;
end;

procedure TControlCommands.CloseFolder;
begin
  OpenFolder('', '', '');
end;

const
  ExportNames: array[TExportFormat] of string = ('', 'Csv', 'Xlsx', 'Html', 'Png', 'Svg', 'Json', 'Markdown');

procedure TControlCommands.AddExport(const AFormats: array of TExportFormat);
begin
  OpenFolder('Export', SLangDef('action.commands.export', '내보내기'), 'export');
  for var I := Low(AFormats) to High(AFormats) do
  begin
    var Action := TExportAction.Create(nil);
    Action.Command := AFormats[I];
    Add('Export' + ExportNames[AFormats[I]], Action).NeedsUser := True;
  end;
  CloseFolder;
  AddExportCall(AFormats);
end;

procedure SaveControl(AControl: TControl; AParams, AResult: TJsonObject);
begin
  var Target: IExportTarget;
  if not Supports(AControl, IExportTarget, Target) then
    Exit;
  for var Format := Succ(Low(TExportFormat)) to High(TExportFormat) do
    if SameText(ExportNames[Format], AParams.S['format']) then
    begin
      var FileName := AParams.S['file'];
      if not Target.CanExport(Format) then
        raise EInvalidOperation.Create(SLangDef('action.commands.cannotnow', '지금은 할 수 없습니다'));
      if FileExists(FileName) and not AParams.B['overwrite'] then
        raise EInvalidOperation.CreateFmt(SLangDef('action.commands.exists', '파일이 이미 있습니다: %s'), [FileName]);
      Target.ExportFile(Format, FileName);
      AResult.S['file'] := FileName;
    end;
end;

procedure TControlCommands.AddExportCall(const AFormats: array of TExportFormat);
begin
  var Choices: TArray<string> := nil;
  for var I := Low(AFormats) to High(AFormats) do
    Choices := Choices + [ExportNames[AFormats[I]].ToLower];
  AddCall('ExportFile', SLangDef('action.commands.export', '내보내기'),
    procedure(AParams, AResult: TJsonObject)
    begin
      SaveControl(FControl, AParams, AResult);
    end).
    Param('format', pkText, 'File format', True, Choices).
    Param('file', pkText, 'Full path of the file to write').
    Param('overwrite', pkSwitch, 'Replace a file that is already there', False);
end;

{ ---- by name and JSON ---- }

function TControlCommands.Describe: string;
const
  Kinds: array[TCommandParamKind] of string = ('string', 'number', 'boolean');
begin
  var Root := TJsonObject.Create;
  try
    Root.S['control'] := FControl.Name;
    Root.S['class'] := FControl.ClassName;
    for var I := 0 to FItems.Count - 1 do
    begin
      var Command := FItems[I];
      Command.FAction.UpdateTarget(FControl);
      var Item := Root.A['commands'].AddObject;
      Item.S['name'] := Command.FId;
      Item.S['caption'] := Command.FAction.Caption;
      Item.B['enabled'] := Command.FAction.Enabled;
      if Command.FAction.Checked then
        Item.B['checked'] := True;
      if Command.FNeedsUser then
        Item.B['needsUser'] := True;
      { as MCP and JSON Schema write it }
      var Schema := Item.O['inputSchema'];
      Schema.S['type'] := 'object';
      Schema.B['additionalProperties'] := False;
      for var J := 0 to High(Command.FParams) do
      begin
        var One := Command.FParams[J];
        var Shape := Schema.O['properties'].O[One.Name];
        Shape.S['type'] := Kinds[One.Kind];
        Shape.S['description'] := One.Description;
        for var K := 0 to High(One.Choices) do
          Shape.A['enum'].Add(One.Choices[K]);
        if One.IsRequired then
          Schema.A['required'].Add(One.Name);
      end;
    end;
    Result := Root.ToJSON(True);
  finally
    Root.Free;
  end;
end;

{ '' or what is wrong with the values }
function ProblemOf(ACommand: TControlCommand; AParams: TJsonObject): string;
begin
  for var I := 0 to AParams.Count - 1 do
  begin
    var IsKnown := False;
    for var J := 0 to High(ACommand.FParams) do
      IsKnown := IsKnown or (ACommand.FParams[J].Name = AParams.Names[I]);
    if not IsKnown then
      Exit(Format(SLangDef('action.commands.unknownparam', '모르는 파라미터입니다: %s'), [AParams.Names[I]]));
  end;
  for var J := 0 to High(ACommand.FParams) do
  begin
    var One := ACommand.FParams[J];
    if not AParams.Contains(One.Name) then
    begin
      if One.IsRequired then
        Exit(Format(SLangDef('action.commands.missingparam', '파라미터가 없습니다: %s'), [One.Name]));
      Continue;
    end;
    var Kind := AParams.Types[One.Name];
    var Fits := False;
    case One.Kind of
      pkText: Fits := Kind = jdtString;
      pkNumber: Fits := Kind in [jdtInt, jdtLong, jdtULong, jdtFloat];
      pkSwitch: Fits := Kind = jdtBool;
    end;
    if Fits and (Length(One.Choices) > 0) then
    begin
      Fits := False;
      for var K := 0 to High(One.Choices) do
        Fits := Fits or SameText(One.Choices[K], AParams.S[One.Name]);
    end;
    if not Fits then
      Exit(Format(SLangDef('action.commands.wrongparam', '파라미터 값이 맞지 않습니다: %s'), [One.Name]));
  end;
  Result := '';
end;

function TControlCommands.Execute(const AId, AParams: string): string;

  procedure Run(AResult: TJsonObject);
  begin
    if GetCurrentThreadId <> MainThreadID then
      raise EInvalidOperation.Create(SLangDef('action.commands.thread', '주 스레드에서만 실행할 수 있습니다'));
    var Command := Find(AId);
    if Command = nil then
      raise EInvalidOperation.CreateFmt(SLangDef('action.commands.unknown', '없는 명령입니다: %s'), [AId]);
    if Command.FNeedsUser then
      raise EInvalidOperation.CreateFmt(SLangDef('action.commands.needsuser', '사용자가 화면에서 직접 해야 하는 명령입니다: %s'), [AId]);
    var Text := AParams.Trim;
    if Text = '' then
      Text := '{}';
    var Parsed := TJsonBaseObject.Parse(Text);
    try
      if not (Parsed is TJsonObject) then
        raise EInvalidOperation.Create(SLangDef('action.commands.notobject', '파라미터는 JSON 객체여야 합니다'));
      var Problem := ProblemOf(Command, TJsonObject(Parsed));
      if Problem <> '' then
        raise EInvalidOperation.Create(Problem);
      Command.FAction.UpdateTarget(FControl);
      if not Command.FAction.Enabled then
        raise EInvalidOperation.Create(SLangDef('action.commands.cannotnow', '지금은 할 수 없습니다'));
      if Assigned(Command.FCall) then
        Command.FCall(TJsonObject(Parsed), AResult)
      else if not Command.FAction.Execute then
        raise EInvalidOperation.Create(SLangDef('action.commands.cannotnow', '지금은 할 수 없습니다'));
    finally
      Parsed.Free;
    end;
  end;

begin
  var Answer := TJsonObject.Create;
  try
    try
      Answer.B['ok'] := True;
      Run(Answer);
    except
      on E: Exception do
      begin
        Answer.Clear;
        Answer.B['ok'] := False;
        Answer.S['error'] := E.Message;
      end;
    end;
    Result := Answer.ToJSON(True);
  finally
    Answer.Free;
  end;
end;

function TControlCommands.Execute(const AId, AParams: string; const ADone: TCommandJson): Boolean;
begin
  var Answer := TJsonBaseObject.Parse(Execute(AId, AParams)) as TJsonObject;
  try
    Result := Answer.B['ok'];
    if Assigned(ADone) then
      ADone(Answer);
  finally
    Answer.Free;
  end;
end;

function TControlCommands.Execute(const AId: string; const AFill, ADone: TCommandJson): Boolean;
begin
  var Params := TJsonObject.Create;
  try
    if Assigned(AFill) then
      AFill(Params);
    Result := Execute(AId, Params.ToJSON(True), ADone);
  finally
    Params.Free;
  end;
end;

function DescribeControlCommands(AControl: TControl): string;
begin
  var List := CommandsOf(AControl);
  try
    Result := List.Describe;
  finally
    List.Free;
  end;
end;

function ExecuteControlCommand(AControl: TControl; const AId, AParams: string): string;
begin
  var List := CommandsOf(AControl);
  try
    Result := List.Execute(AId, AParams);
  finally
    List.Free;
  end;
end;

procedure TControlCommands.AddProbe(const AId: string; AAction: TControlAction; const AKeys: string);
begin
  if Assigned(Find(AId)) then
  begin
    AAction.Free;
    Exit;
  end;
  var Probe := TProbeAction.Create(nil);
  Probe.FInner := AAction;
  { goes with the one that wraps it }
  Probe.InsertComponent(AAction);
  AAction.Control := FControl;
  Probe.Caption := AAction.Caption;
  Probe.Hint := AAction.Hint;
  Probe.ImageName := AAction.ImageName;
  var Command := Add(AId, Probe, [cpToolBar, cpMenu], AKeys);
  Command.HidesWhenOff := True;
  { these ask, open a window or take something away }
  Command.NeedsUser := (AAction is TExportAction) or (AAction is TPrintAction) or (AAction is TFindAction) or
    (AId = 'Clear') or (AId = 'Delete');
end;

procedure TControlCommands.AddStandard;

  procedure Edit(const AId: string; ACommand: TEditCommand; const AKeys: string);
  begin
    var Action := TEditAction.Create(nil);
    Action.Command := ACommand;
    AddProbe(AId, Action, AKeys);
  end;

  procedure View(const AId: string; ACommand: TViewCommand);
  begin
    var Action := TViewAction.Create(nil);
    Action.Command := ACommand;
    AddProbe(AId, Action);
  end;

  procedure Navigate(const AId: string; ACommand: TNavigateCommand);
  begin
    var Action := TNavigateAction.Create(nil);
    Action.Command := ACommand;
    AddProbe(AId, Action);
  end;

  procedure Search(const AId: string; ACommand: TFindCommand; const AKeys: string);
  begin
    var Action := TFindAction.Create(nil);
    Action.Command := ACommand;
    AddProbe(AId, Action, AKeys);
  end;

  procedure Content(const AId: string; ACommand: TContentCommand);
  begin
    var Action := TContentAction.Create(nil);
    Action.Command := ACommand;
    AddProbe(AId, Action);
  end;

  procedure Save(const AId: string; AFormat: TExportFormat);
  begin
    var Action := TExportAction.Create(nil);
    Action.Command := AFormat;
    AddProbe(AId, Action);
  end;

  procedure Print(const AId: string; ACommand: TPrintCommand);
  begin
    var Action := TPrintAction.Create(nil);
    Action.Command := ACommand;
    AddProbe(AId, Action);
  end;

begin
  if Supports(FControl, IUndoTarget) then
  begin
    Edit('Undo', ecUndo, 'Ctrl+Z');
    Edit('Redo', ecRedo, 'Ctrl+Y');
  end;
  if Supports(FControl, IEditTarget) then
  begin
    Edit('Cut', ecCut, 'Ctrl+X');
    Edit('Copy', ecCopy, 'Ctrl+C');
    Edit('Paste', ecPaste, 'Ctrl+V');
    Edit('Delete', ecDelete, 'Del');
    Edit('SelectAll', ecSelectAll, 'Ctrl+A');
  end;
  if Supports(FControl, IFindTarget) then
  begin
    Search('Find', fdFind, 'Ctrl+F');
    Search('FindPrevious', fdFindPrev, 'Shift+F3');
    Search('FindNext', fdFindNext, 'F3');
    Search('Replace', fdReplace, 'Ctrl+H');
  end;
  if Supports(FControl, INavigateTarget) then
  begin
    Navigate('Back', nvBack);
    Navigate('Forward', nvForward);
    Navigate('First', nvFirst);
    Navigate('Prior', nvPrior);
    Navigate('Next', nvNext);
    Navigate('Last', nvLast);
    Navigate('Today', nvToday);
  end;
  if Supports(FControl, IViewTarget) then
  begin
    View('ExpandAll', vwExpandAll);
    View('CollapseAll', vwCollapseAll);
    View('ZoomIn', vwZoomIn);
    View('ZoomOut', vwZoomOut);
    View('ZoomReset', vwZoomReset);
    View('ZoomFit', vwZoomFit);
    View('Refresh', vwRefresh);
  end;
  if Supports(FControl, IContentTarget) then
  begin
    Content('RotateLeft', ccRotateLeft);
    Content('RotateRight', ccRotateRight);
    Content('FlipHorizontal', ccFlipHorizontal);
    Content('FlipVertical', ccFlipVertical);
    Content('Clear', ccClear);
  end;
  if Supports(FControl, IExportTarget) then
  begin
    Save('ExportCsv', exCsv);
    Save('ExportXlsx', exXlsx);
    Save('ExportHtml', exHtml);
    Save('ExportPng', exPng);
    Save('ExportSvg', exSvg);
    Save('ExportJson', exJson);
    Save('ExportMarkdown', exMarkdown);
  end;
  if Supports(FControl, IPrintable) then
  begin
    Print('Print', prPrint);
    Print('PrintPreview', prPreview);
  end;
end;

function CommandsOf(AControl: TControl): TControlCommands;
begin
  Result := TControlCommands.Create(AControl);
  if AControl = nil then
    Exit;
  try
    var Provider: ICommandProvider;
    if Supports(AControl, ICommandProvider, Provider) then
      Provider.ListCommands(Result)
    else
      Result.AddStandard;
  except
    Result.Free;
    raise;
  end;
end;

{ ---- the default menu ---- }

procedure FillCommandMenu(AMenu: TPopupMenu; AList: TControlCommands);
begin
  var FolderItem: TMenuItem := nil;
  var FolderName := '';
  var NeedsLine := False;
  var IsFirst := True;
  for var I := 0 to AList.Count - 1 do
  begin
    var Command := AList[I];
    NeedsLine := NeedsLine or Command.StartsGroup;
    if not (cpMenu in Command.Places) then
      Continue;
    Command.Action.UpdateTarget(AList.Control);
    if Command.HidesWhenOff and not Command.Action.Enabled then
      Continue;
    if (Command.Folder = '') or (Command.Folder <> FolderName) then
    begin
      if NeedsLine and not IsFirst then
        AMenu.AddSeparator;
      FolderItem := nil;
      if Command.Folder <> '' then
      begin
        FolderItem := AMenu.AddSubmenu(Command.FolderCaption);
        FolderItem.IconName := Command.FolderIcon;
      end;
      FolderName := Command.Folder;
    end
    else if NeedsLine then
      FolderItem.AddSeparator;
    NeedsLine := False;
    IsFirst := False;
    var Item: TMenuItem;
    if Assigned(FolderItem) then
      Item := FolderItem.AddItem('', nil, Command.Keys)
    else
      Item := AMenu.AddItem('', nil, Command.Keys);
    Item.Action := Command.Action;
  end;
end;

function FillDefaultItems(AControl: TControl; AMenu: TPopupMenu; const ASpot: TPoint): TObject;
begin
  Result := nil;
  var Own: IDefaultMenu;
  if Supports(AControl, IDefaultMenu, Own) then
    Exit(Own.FillDefaultMenu(AMenu, ASpot));
  if not Supports(AControl, ICommandProvider) then
    Exit;
  var List := CommandsOf(AControl);
  FillCommandMenu(AMenu, List);
  Result := List;
end;

type
  TWindowAccess = class(TCustomWinControl);

{ a panel or a form that has a menu of its own comes first: the menu goes up to it }
function AncestorHasMenu(AControl: TControl): Boolean;
begin
  var Up := AControl.Parent;
  while Assigned(Up) do
  begin
    if (Up is TCustomWinControl) and ((TWindowAccess(Up).PopupMenu <> nil) or
      Assigned(TWindowAccess(Up).OnContextPopup)) then
      Exit(True);
    if (Up is TCustomWinForm) and Assigned(TCustomWinForm(Up).OnContextPopup) then
      Exit(True);
    Up := Up.Parent;
  end;
  Result := False;
end;

function ShowDefaultMenu(AControl: TControl; const AMousePos: TPoint): Boolean;
begin
  Result := False;
  var Provider: ICommandProvider;
  if not Supports(AControl, ICommandProvider, Provider) or not Provider.ShowsDefaultMenu or AncestorHasMenu(AControl) then
    Exit;
  var Menu := TPopupMenu.Create(nil);
  var Kept: TObject := nil;
  try
    Kept := FillDefaultItems(AControl, Menu, AMousePos);
    if Menu.Items.Count > 0 then
      Result := PopupContextMenu(AControl, Menu, AMousePos);
  finally
    Menu.Free;
    Kept.Free;
  end;
end;

function ExecuteControlCommand(AControl: TControl; const AId: string; const AFill, ADone: TCommandJson): Boolean;
begin
  var List := CommandsOf(AControl);
  try
    Result := List.Execute(AId, AFill, ADone);
  finally
    List.Free;
  end;
end;

function ExecuteControlCommand(AControl: TControl; const AId, AParams: string; const ADone: TCommandJson): Boolean;
begin
  var List := CommandsOf(AControl);
  try
    Result := List.Execute(AId, AParams, ADone);
  finally
    List.Free;
  end;
end;

{ ---- open to the application's commands ---- }

type
  TPublished = class(TComponent)
  private
    FNames: TStringList;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function Called(ACall: TCommandCall): TControl;
    procedure Remove(AControl: TObject);
  end;

var
  Published: TPublished;

constructor TPublished.Create(AOwner: TComponent);
begin
  inherited;
  FNames := TStringList.Create;
end;

destructor TPublished.Destroy;
begin
  FreeAndNil(FNames);
  inherited;
end;

procedure TPublished.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if AOperation = opRemove then
    Remove(AComponent);
end;

procedure TPublished.Remove(AControl: TObject);
begin
  if Assigned(FNames) then
    for var I := FNames.Count - 1 downto 0 do
      if FNames.Objects[I] = AControl then
        FNames.Delete(I);
end;

function TPublished.Called(ACall: TCommandCall): TControl;
begin
  var Index := FNames.IndexOf(ACall.ArgText('control'));
  if Index < 0 then
    raise ECommandError.CreateFmt(SLangDef('action.commands.nocontrol', '열려 있지 않은 컨트롤입니다: %s'),
      [ACall.ArgText('control')]);
  Result := TControl(FNames.Objects[Index]);
end;

procedure RegisterControlCommands;
const
  NameSchema = '"control":{"type":"string","description":"Name of the control, from control.list"}';
begin
  RegisterCommand('control.list',
    function: string
    begin
      Result := SLangDef('action.commands.controls', '컨트롤 목록');
    end,
    procedure(ACall: TCommandCall)
    begin
      var List := TJsonArray.Create;
      ACall.ResultDoc := List;
      for var I := 0 to Published.FNames.Count - 1 do
      begin
        var Item := List.AddObject;
        Item.S['name'] := Published.FNames[I];
        Item.S['class'] := Published.FNames.Objects[I].ClassName;
      end;
    end);
  RegisterCommand('control.commands',
    function: string
    begin
      Result := SLangDef('action.commands.ofcontrol', '컨트롤의 명령');
    end,
    procedure(ACall: TCommandCall)
    begin
      ACall.ResultDoc := TJsonBaseObject.Parse(DescribeControlCommands(Published.Called(ACall)));
    end, '', '', '', '{"type":"object","properties":{' + NameSchema + '},"required":["control"]}');
  RegisterCommand('control.run',
    function: string
    begin
      Result := SLangDef('action.commands.runcontrol', '컨트롤의 명령 실행');
    end,
    procedure(ACall: TCommandCall)
    begin
      var Params := '';
      if ACall.HasArg('params') then
      begin
        if ACall.Args.Types['params'] <> jdtObject then
          raise ECommandError.Create(SLangDef('action.commands.notobject', '파라미터는 JSON 객체여야 합니다'));
        Params := ACall.Args.O['params'].ToJSON(True);
      end;
      ACall.ResultDoc := TJsonBaseObject.Parse(
        ExecuteControlCommand(Published.Called(ACall), ACall.ArgText('command'), Params));
    end, '', '', '', '{"type":"object","properties":{' + NameSchema +
      ',"command":{"type":"string","description":"Name of the command, from control.commands"}' +
      ',"params":{"type":"object","description":"Its parameters, by its inputSchema"}},"required":["control","command"]}');
end;

procedure PublishControl(AControl: TControl; const AName: string);
begin
  var Name := if AName = '' then AControl.Name else AName;
  if Name = '' then
    raise EArgumentException.Create(SLangDef('action.commands.noname', '컨트롤을 부를 이름이 없습니다'));
  if Published = nil then
  begin
    Published := TPublished.Create(nil);
    RegisterControlCommands;
  end;
  var Index := Published.FNames.IndexOf(Name);
  if (Index >= 0) and (Published.FNames.Objects[Index] <> AControl) then
    raise EArgumentException.CreateFmt(SLangDef('action.commands.nametwice', '다른 컨트롤이 이미 쓰는 이름입니다: %s'), [Name]);
  Published.Remove(AControl);
  Published.FNames.AddObject(Name, AControl);
  AControl.FreeNotification(Published);
end;

procedure UnpublishControl(AControl: TControl);
begin
  if Assigned(Published) then
    Published.Remove(AControl);
end;

initialization
  DefaultMenuFiller := FillDefaultItems;
  DefaultMenuHook := ShowDefaultMenu;


finalization
  FreeAndNil(Published);

end.
