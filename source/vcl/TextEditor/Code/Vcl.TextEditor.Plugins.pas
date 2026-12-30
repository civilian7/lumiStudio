{ Editor plugins: the place to attach converters made outside.

  Warning: the only thing a plugin can do is "take text and give text". It cannot see the cursor, buffer or
  document. The value of narrowing it that far is the center of this design: (1) the host has almost no API to
  give, (2) a badly made plugin has no way to damage the document, and (3) the contract is small and lives long.
  It can be widened later, but it cannot be narrowed.

  Warning: it plugs into slots of the editor; it is not a general document conversion registry. So the
  contract is written not as "<c>text/html</c> to <c>text/markdown</c>" but as "takes html at the paste
  slot". There are only two slots:
    · <c>epsPaste</c>     : just before the editor handles a paste. Takes one clipboard format and gives
                            the text to put into the editor.
    · <c>epsSelection</c> : when the user picks that plugin's command. Takes the selected text and gives the
                            replacement text. The plugin gives only the name; the app gives the menu place.

  Warning: two kinds, one contract. An implementation written in Delphi implements <c>ITextEditorPlugin</c>
  directly and attaches without marshalling; a DLL written in C/C++/Rust is wrapped in the same interface by
  the adapter of this unit. The caller does not distinguish the two.

  Warning: not thread-safe. The host calls only on the UI thread (a plugin may rely on that promise too).

  Design document: <c>docs\superpowers\specs\2026-09-14-plugin-transform-abi.md</c> }
unit Vcl.TextEditor.Plugins;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Generics.Collections,
  Winapi.Windows;
{$ENDREGION}

const
  /// <summary>The C ABI version this host knows. A plugin that does not report this value is not loaded.</summary>
  EDITOR_PLUGIN_ABI = 1;

  { Slot bits of the C ABI, paired with <see cref="TTextEditorPluginSlot"/>. }
  EDIT_SLOT_PASTE = 1;
  EDIT_SLOT_SELECTION = 2;

type
  /// <summary>The slot a plugin plugs into.</summary>
  TTextEditorPluginSlot = (
    epsPaste,
    epsSelection
  );

  TTextEditorPluginSlots = set of TTextEditorPluginSlot;

  /// <summary>One converter. A Delphi implementation and a DLL adapter both look like this same thing.</summary>
  ITextEditorPlugin = interface
    ['{4F1B6F9C-7A21-4D35-9E64-0B5E8A3C1D72}']
    function  GetCommand: string;
    function  GetId: string;
    function  GetName: string;
    function  GetPriority: Integer;
    function  GetSlots: TTextEditorPluginSlots;
    function  GetVersion: string;

    /// <summary>Whether it handles that format at this slot.</summary>
    /// <param name="AFormat">Clipboard format (<c>html</c>, <c>rtf</c>, <c>text</c>) or an empty string
    ///   (selection).</param>
    function  Accepts(ASlot: TTextEditorPluginSlot; const AFormat: string): Boolean;

    /// <summary>Converts.</summary>
    /// <returns>
    ///   True if converted. False, or empty output text, both mean "I will not do it": the host asks the
    ///   next plugin, and if there is none it goes its own way.
    /// </returns>
    function  Transform(ASlot: TTextEditorPluginSlot; const AFormat, AInput: string;
      out AOutput: string; out AError: string): Boolean;

    /// <summary>Command name of the selection slot: the app builds a menu with this name. An empty string if there is
    ///   none.</summary>
    property Command: string read GetCommand;
    /// <summary>A unique name (<c>fullbit.html2md</c>). The key that keeps the same one from being loaded
    ///   twice.</summary>
    property Id: string read GetId;
    /// <summary>Human-readable name.</summary>
    property Name: string read GetName;
    /// <summary>The larger is asked first. The handle that lets what the user added win over the shipped
    ///   ones.</summary>
    property Priority: Integer read GetPriority;
    property Slots: TTextEditorPluginSlots read GetSlots;
    property Version: string read GetVersion;
  end;

  /// <summary>Plugin registry: one per process.</summary>
  /// <remarks>
  ///   Warning: it knows no path rules. The app decides which folder to scan and tells it
  ///   (<see cref="LoadFolder"/>); the editor has no reason to know the layout of <c>userdata</c>.
  /// </remarks>
  TTextEditorPlugins = class
  strict private
    class var FInstance: TTextEditorPlugins;
    class constructor Create;
    class destructor Destroy;
  private
    FItems: TList<ITextEditorPlugin>;
    FModules: TList<HMODULE>;
    FPaths: TStringList;
    procedure SortByPriority;
  public
    constructor Create;
    destructor Destroy; override;

    class function Instance: TTextEditorPlugins;

    /// <summary>Registers an implementation written in Delphi. If one with the same <c>Id</c> exists, the new one
    ///   replaces it.</summary>
    procedure Add(const APlugin: ITextEditorPlugin);
    /// <summary>The first plugin that handles that slot and format (highest priority first). nil if none.</summary>
    function  Find(ASlot: TTextEditorPluginSlot; const AFormat: string): ITextEditorPlugin;
    /// <summary>The plugin with that command name. nil if none.</summary>
    function  FindCommand(const ACommand: string): ITextEditorPlugin;
    function  Get(AIndex: Integer): ITextEditorPlugin;
    function  Count: Integer;
    /// <summary>Loads one C ABI DLL. If the file is already loaded, does nothing and returns True.</summary>
    /// <remarks>
    ///   Warning: failure means "not there": if the bitness or the ABI differs or initialization fails, it
    ///   returns False and only logs the reason. It does not raise an exception: one plugin must not keep
    ///   the editor from opening.
    /// </remarks>
    function  LoadLibraryFile(const AFileName: string): Boolean;
    /// <summary>Loads the plugins under a folder (<c>&lt;folder&gt;\&lt;id&gt;\&lt;id&gt;.dll</c>).</summary>
    /// <returns>The number loaded.</returns>
    function  LoadFolder(const AFolder: string): Integer;
    procedure Remove(const AId: string);
    /// <summary>Asks those that fit the slot in turn and returns the first success.</summary>
    /// <returns>True if someone converted it. False if there is none or all declined.</returns>
    function  Transform(ASlot: TTextEditorPluginSlot; const AFormat, AInput: string;
      out AOutput: string): Boolean;
  end;

resourcestring
  STextEditorPluginsStatusOk = '좋다';
  STextEditorPluginsStatusNotMine = '내 일이 아니다';
  STextEditorPluginsStatusBadInput = '입력이 잘못됐다';
  STextEditorPluginsStatusFailed = '안에서 실패했다';
  STextEditorPluginsStatusNoMemory = '메모리가 모자라다';
  STextEditorPluginsStatusUnknownFormat = '모르는 상태(%d)';
  STextEditorPluginsNilInfo = 'lumi_editor_plugin_info 가 nil 을 돌려주었습니다.';
  STextEditorPluginsNoId = '플러그 인이 id 를 내지 않았습니다.';
  STextEditorPluginsMissingFunctions = '필수 함수가 없습니다(transform·free): %s';
  STextEditorPluginsShutdownFailed = '플러그 인 %s 를 닫다 실패: %s';
  STextEditorPluginsFreeBufferFailed = '플러그 인 %s 의 버퍼를 풀다 실패: %s';
  STextEditorPluginsRegistered = '플러그 인 등록: %s (%s %s · 우선 %d)';
  STextEditorPluginsLoadFailed = '플러그 인을 싣지 못했습니다(오류 %d): %s';
  STextEditorPluginsNotAPlugin = '플러그 인이 아닙니다(lumi_editor_plugin_abi 없음): %s';
  STextEditorPluginsAbiMismatch = 'ABI 가 다릅니다(플러그 인 %d · 호스트 %d): %s';
  STextEditorPluginsInfoFuncMissing = 'lumi_editor_plugin_info 가 없습니다: %s';
  STextEditorPluginsInitFailed = '플러그 인 초기화가 실패했습니다(%s): %s';
  STextEditorPluginsLoadException = '플러그 인을 읽다 실패했습니다(%s): %s';
  STextEditorPluginsTransformFailed = '플러그 인 %s 가 옮기지 못했습니다: %s';

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.IOUtils,
  System.Generics.Defaults,
  System.Log,
  System.Lang;
{$ENDREGION}

type
  { C ABI 의 문자열 — UTF-8 바이트와 길이. <b>낸 쪽이 소유한다.</b> }
  TStr = record
    Ptr: PAnsiChar;
    Len: NativeUInt;
  end;

  PEditorHost = ^TEditorHost;
  PEditorPluginInfo = ^TEditorPluginInfo;
  TEditorPluginInfo = record
    Abi: UInt32;
    Id: PAnsiChar;
    Name: PAnsiChar;
    Version: PAnsiChar;
    Slots: UInt32;
    Formats: PAnsiChar;
    Command: PAnsiChar;
    Priority: Int32;
  end;

  TEditorLogProc = procedure(ACtx: Pointer; ALevel: Int32; AMsg: TStr); cdecl;

  { 호스트가 플러그인에 건네는 것. 주의: <b>항목은 뒤에만 더한다</b> — <c>Size</c> 가 그 약속이다. }
  TEditorHost = record
    Size: UInt32;
    Log: TEditorLogProc;
    Ctx: Pointer;
  end;

  TAbiFunc = function: UInt32; cdecl;
  TInfoFunc = function: PEditorPluginInfo; cdecl;
  TInitFunc = function(AHost: PEditorHost): Int32; cdecl;
  TShutdownProc = procedure; cdecl;
  TTransformFunc = function(ASlot: UInt32; AFormat, AInput: TStr; out AOut: TStr): Int32; cdecl;
  TFreeProc = procedure(AStr: TStr); cdecl;
  TLastErrorFunc = function: PAnsiChar; cdecl;

const
  { <c>lumi_editor_plugin_transform</c> 의 답. }
  PLUGIN_OK = 0;
  PLUGIN_NOT_MINE = 1;
  PLUGIN_BAD_INPUT = 2;
  PLUGIN_FAILED = 3;
  PLUGIN_NO_MEMORY = 4;

{ 상태 코드를 사람이 읽을 한 줄로. 주의: 코드만 적어 두면 로그를 보고도 무슨 일인지 모른다. }
function StatusText(AStatus: Int32): string;
begin
  case AStatus of
    PLUGIN_OK:
      Result := SRes(@STextEditorPluginsStatusOk);
    PLUGIN_NOT_MINE:
      Result := SRes(@STextEditorPluginsStatusNotMine);
    PLUGIN_BAD_INPUT:
      Result := SRes(@STextEditorPluginsStatusBadInput);
    PLUGIN_FAILED:
      Result := SRes(@STextEditorPluginsStatusFailed);
    PLUGIN_NO_MEMORY:
      Result := SRes(@STextEditorPluginsStatusNoMemory);
  else
    Result := SRes(@STextEditorPluginsStatusUnknownFormat, [AStatus]);
  end;
end;

function SlotBit(ASlot: TTextEditorPluginSlot): UInt32;
begin
  if ASlot = epsPaste then
  begin
    Exit(EDIT_SLOT_PASTE);
  end;

  Result := EDIT_SLOT_SELECTION;
end;

{ 플러그인이 <c>log</c> 로 부르는 자리. 주의: <b>여기서 예외가 나가면 플러그인이 죽는다</b> —
  그쪽은 델파이 예외를 받을 줄 모른다. 그래서 통째로 감싼다. }
procedure HostLog(ACtx: Pointer; ALevel: Int32; AMsg: TStr); cdecl;
begin
  try
    var LText := '';

    if (AMsg.Ptr <> nil) and (AMsg.Len > 0) then
    begin
      var LBytes: TBytes;

      SetLength(LBytes, AMsg.Len);
      Move(AMsg.Ptr^, LBytes[0], AMsg.Len);

      LText := TEncoding.UTF8.GetString(LBytes);
    end;

    if LText = '' then
    begin
      Exit;
    end;

    var LTag := '플러그 인';

    if ALevel >= 3 then
    begin
      TLog.Instance.Error(LText, LTag);
    end
    else
    if ALevel = 2 then
    begin
      TLog.Instance.Warn(LText, LTag);
    end
    else
    begin
      TLog.Instance.Debug(LText, LTag);
    end;
  except
    // 플러그인 경계 — 예외를 넘기지 않는다. 로그를 못 남긴 것뿐이다.
    Exit;
  end;
end;

{$REGION 'TTextEditorLibraryPlugin'}

type
  /// <summary>C ABI DLL 하나를 <see cref="ITextEditorPlugin"/> 으로 감싼다.</summary>
  TTextEditorLibraryPlugin = class(TInterfacedObject, ITextEditorPlugin)
  private
    FCommand: string;
    FFormats: TArray<string>;
    FFree: TFreeProc;
    FId: string;
    FLastError: TLastErrorFunc;
    FName: string;
    FPriority: Integer;
    FShutdown: TShutdownProc;
    FSlots: TTextEditorPluginSlots;
    FTransform: TTransformFunc;
    FVersion: string;
    function  PluginError: string;
  public
    constructor Create(AModule: HMODULE; const AFileName: string);
    destructor Destroy; override;

    function  Accepts(ASlot: TTextEditorPluginSlot; const AFormat: string): Boolean;
    function  GetCommand: string;
    function  GetId: string;
    function  GetName: string;
    function  GetPriority: Integer;
    function  GetSlots: TTextEditorPluginSlots;
    function  GetVersion: string;
    function  Transform(ASlot: TTextEditorPluginSlot; const AFormat, AInput: string;
      out AOutput: string; out AError: string): Boolean;
  end;

{ <c>PAnsiChar</c>(UTF-8, 0 으로 끝남)를 문자열로. nil 이면 빈 문자열. }
function Utf8PtrToString(APtr: PAnsiChar): string;
begin
  if APtr = nil then
  begin
    Exit('');
  end;

  Result := UTF8ToString(APtr);
end;

constructor TTextEditorLibraryPlugin.Create(AModule: HMODULE; const AFileName: string);
{ 주의: <b>함수 포인터는 <c>var</c> 블록에 타입을 적어 둔다</b> — 인라인 추론에 맡기면
  <c>TInfoFunc(포인터)</c> 가 「형 변환」인지 「부르기」인지 모호해져 E2066 이 난다. }
var
  LInfoFunc: TInfoFunc;
  LInfo: PEditorPluginInfo;
begin
  inherited Create;

  LInfoFunc := TInfoFunc(GetProcAddress(AModule, 'lumi_editor_plugin_info'));
  LInfo := LInfoFunc();

  if not Assigned(LInfo) then
  begin
    raise Exception.Create(SRes(@STextEditorPluginsNilInfo));
  end;

  FId := Utf8PtrToString(LInfo.Id);
  FName := Utf8PtrToString(LInfo.Name);
  FVersion := Utf8PtrToString(LInfo.Version);
  FCommand := Utf8PtrToString(LInfo.Command);
  FPriority := LInfo.Priority;

  if FId = '' then
  begin
    raise Exception.Create(SRes(@STextEditorPluginsNoId));
  end;

  if FName = '' then
  begin
    FName := FId;
  end;

  FSlots := [];

  if LInfo.Slots and EDIT_SLOT_PASTE <> 0 then
  begin
    Include(FSlots, epsPaste);
  end;

  if LInfo.Slots and EDIT_SLOT_SELECTION <> 0 then
  begin
    Include(FSlots, epsSelection);
  end;

  { 「html;rtf」처럼 적혀 온다. 빈 목록이면 <b>모든 갈래</b>를 받겠다는 뜻이 아니라
    <b>붙여넣기 자리를 쓰지 않겠다</b>는 뜻이다 — 그래야 빠뜨린 것과 뜻한 것이 갈린다. }
  var LFormats := LowerCase(Utf8PtrToString(LInfo.Formats)).Replace(' ', '', [rfReplaceAll]);

  if LFormats <> '' then
  begin
    FFormats := LFormats.Split([';'], TStringSplitOptions.ExcludeEmpty);
  end;

  FTransform := TTransformFunc(GetProcAddress(AModule, 'lumi_editor_plugin_transform'));
  FFree := TFreeProc(GetProcAddress(AModule, 'lumi_editor_plugin_free'));
  FShutdown := TShutdownProc(GetProcAddress(AModule, 'lumi_editor_plugin_shutdown'));
  FLastError := TLastErrorFunc(GetProcAddress(AModule, 'lumi_editor_plugin_last_error'));

  if not Assigned(FTransform) or not Assigned(FFree) then
  begin
    raise Exception.CreateFmt(SRes(@STextEditorPluginsMissingFunctions), [AFileName]);
  end;
end;

destructor TTextEditorLibraryPlugin.Destroy;
begin
  { 주의: <b>모듈을 내리기 전에 이것이 먼저 돈다</b> — 등록기가 인터페이스를 놓은 뒤에
    <c>FreeLibrary</c> 를 부르는 차례를 지킨다(그 반대면 이미 없는 코드를 부른다). }
  if Assigned(FShutdown) then
  begin
    try
      FShutdown;
    except
      on E: Exception do
      begin
        TLog.Instance.Warn(SRes(@STextEditorPluginsShutdownFailed, [FId, E.Message]), '플러그 인');
      end;
    end;
  end;

  inherited;
end;

function TTextEditorLibraryPlugin.PluginError: string;
begin
  Result := '';

  if not Assigned(FLastError) then
  begin
    Exit;
  end;

  try
    Result := Utf8PtrToString(FLastError());
  except
    // 있어도 되고 없어도 되는 함수다 — 실패하면 없는 것으로 친다.
    Result := '';
  end;
end;

function TTextEditorLibraryPlugin.Accepts(ASlot: TTextEditorPluginSlot; const AFormat: string): Boolean;
begin
  Result := False;

  if not (ASlot in FSlots) then
  begin
    Exit;
  end;

  if ASlot = epsSelection then
  begin
    Exit(True);
  end;

  for var LItem in FFormats do
  begin
    if SameText(LItem, AFormat) then
    begin
      Exit(True);
    end;
  end;
end;

function TTextEditorLibraryPlugin.GetCommand: string;
begin
  Result := FCommand;
end;

function TTextEditorLibraryPlugin.GetId: string;
begin
  Result := FId;
end;

function TTextEditorLibraryPlugin.GetName: string;
begin
  Result := FName;
end;

function TTextEditorLibraryPlugin.GetPriority: Integer;
begin
  Result := FPriority;
end;

function TTextEditorLibraryPlugin.GetSlots: TTextEditorPluginSlots;
begin
  Result := FSlots;
end;

function TTextEditorLibraryPlugin.GetVersion: string;
begin
  Result := FVersion;
end;

function TTextEditorLibraryPlugin.Transform(ASlot: TTextEditorPluginSlot;
  const AFormat, AInput: string; out AOutput: string; out AError: string): Boolean;
begin
  Result := False;
  AOutput := '';
  AError := '';

  var LInBytes := TEncoding.UTF8.GetBytes(AInput);
  var LFmtBytes := TEncoding.UTF8.GetBytes(AFormat);

  var LIn: TStr;
  var LFmt: TStr;
  var LOut: TStr;

  LIn.Len := Length(LInBytes);
  LIn.Ptr := nil;

  if LIn.Len > 0 then
  begin
    LIn.Ptr := @LInBytes[0];
  end;

  LFmt.Len := Length(LFmtBytes);
  LFmt.Ptr := nil;

  if LFmt.Len > 0 then
  begin
    LFmt.Ptr := @LFmtBytes[0];
  end;

  LOut.Ptr := nil;
  LOut.Len := 0;

  var LStatus: Int32;

  { 주의: <b>플러그인이 낸 예외는 여기까지 오지 않는다</b>(C ABI 는 상태 코드로 답한다).
    그래도 감싸는 까닭은 <b>잘못 만든 플러그인이 접근 위반을 내는 경우</b>다 — 그때
    편집기를 세우지 않고 「없음」으로 물러선다. }
  try
    LStatus := FTransform(SlotBit(ASlot), LFmt, LIn, LOut);
  except
    on E: Exception do
    begin
      AError := Format('%s: %s', [E.ClassName, E.Message]);

      Exit;
    end;
  end;

  try
    if LStatus <> PLUGIN_OK then
    begin
      AError := StatusText(LStatus);

      var LDetail := PluginError;

      if LDetail <> '' then
      begin
        AError := AError + ' — ' + LDetail;
      end;

      Exit;
    end;

    if (LOut.Ptr = nil) or (LOut.Len = 0) then
    begin
      { 낸 글이 비었다 = 「안 하겠다」. 오류가 아니다. }
      Exit;
    end;

    var LBytes: TBytes;

    SetLength(LBytes, LOut.Len);
    Move(LOut.Ptr^, LBytes[0], LOut.Len);

    AOutput := TEncoding.UTF8.GetString(LBytes);
    Result := AOutput <> '';
  finally
    { 주의: <b>낸 쪽이 푼다</b> — 호스트의 할당기와 플러그인의 할당기는 다른 물건이다. }
    if LOut.Ptr <> nil then
    begin
      try
        FFree(LOut);
      except
        on E: Exception do
        begin
          TLog.Instance.Warn(SRes(@STextEditorPluginsFreeBufferFailed,
            [FId, E.Message]), '플러그 인');
        end;
      end;
    end;
  end;
end;

{$ENDREGION}

{$REGION 'TTextEditorPlugins'}

class constructor TTextEditorPlugins.Create;
begin
  FInstance := nil;
end;

class destructor TTextEditorPlugins.Destroy;
begin
  FreeAndNil(FInstance);
end;

class function TTextEditorPlugins.Instance: TTextEditorPlugins;
begin
  if not Assigned(FInstance) then
  begin
    FInstance := TTextEditorPlugins.Create;
  end;

  Result := FInstance;
end;

constructor TTextEditorPlugins.Create;
begin
  inherited Create;

  FItems := TList<ITextEditorPlugin>.Create;
  FModules := TList<HMODULE>.Create;
  FPaths := TStringList.Create;
  FPaths.CaseSensitive := False;
end;

destructor TTextEditorPlugins.Destroy;
begin
  { 주의: <b>차례가 목숨이다.</b> 인터페이스를 <u>먼저</u> 놓아 어댑터의 소멸자가
    <c>shutdown</c> 을 부르게 하고, <b>그 뒤에</b> 모듈을 내린다. 뒤집으면 이미 없는
    코드를 부르는 셈이 되어 그 자리에서 죽는다. }
  FItems.Clear;
  FItems.Free;

  for var LModule in FModules do
  begin
    FreeLibrary(LModule);
  end;

  FModules.Free;
  FPaths.Free;

  inherited;
end;

procedure TTextEditorPlugins.SortByPriority;
begin
  { 주의: <b>안정 정렬이 아니어도 된다</b> — 같은 우선순위끼리의 차례는 약속하지 않는다
    (약속하면 등록 순서에 기대는 코드가 생기고, 그것은 폴더를 훑는 순서에 기댄다). }
  FItems.Sort(TComparer<ITextEditorPlugin>.Construct(
    function(const A, B: ITextEditorPlugin): Integer
    begin
      Result := B.Priority - A.Priority;
    end));
end;

procedure TTextEditorPlugins.Add(const APlugin: ITextEditorPlugin);
begin
  if not Assigned(APlugin) then
  begin
    Exit;
  end;

  Remove(APlugin.Id);

  FItems.Add(APlugin);
  SortByPriority;

  TLog.Instance.Debug(SRes(@STextEditorPluginsRegistered,
    [APlugin.Id, APlugin.Name, APlugin.Version, APlugin.Priority]), '플러그 인');
end;

function TTextEditorPlugins.Count: Integer;
begin
  Result := FItems.Count;
end;

function TTextEditorPlugins.Get(AIndex: Integer): ITextEditorPlugin;
begin
  Result := FItems[AIndex];
end;

function TTextEditorPlugins.Find(ASlot: TTextEditorPluginSlot;
  const AFormat: string): ITextEditorPlugin;
begin
  for var LItem in FItems do
  begin
    if LItem.Accepts(ASlot, AFormat) then
    begin
      Exit(LItem);
    end;
  end;

  Result := nil;
end;

function TTextEditorPlugins.FindCommand(const ACommand: string): ITextEditorPlugin;
begin
  for var LItem in FItems do
  begin
    if (LItem.Command <> '') and SameText(LItem.Command, ACommand) then
    begin
      Exit(LItem);
    end;
  end;

  Result := nil;
end;

procedure TTextEditorPlugins.Remove(const AId: string);
begin
  for var I := FItems.Count - 1 downto 0 do
  begin
    if SameText(FItems[I].Id, AId) then
    begin
      FItems.Delete(I);
    end;
  end;
end;

function TTextEditorPlugins.LoadLibraryFile(const AFileName: string): Boolean;
{ 주의: 함수 포인터는 <c>var</c> 블록에 타입을 적는다(<c>TTextEditorLibraryPlugin.Create</c> 의 설명 참조). }
var
  LAbi: UInt32;
  LAbiFunc: TAbiFunc;
  LHost: TEditorHost;
  LInitFunc: TInitFunc;
  LOk: Boolean;
  LPlugin: ITextEditorPlugin;
  LStatus: Int32;
begin
  Result := False;

  if not TFile.Exists(AFileName) then
  begin
    Exit;
  end;

  { 같은 파일을 두 번 싣지 않는다 — 배포본과 사용자 폴더에 같은 것이 있을 수 있다. }
  if FPaths.IndexOf(AFileName) >= 0 then
  begin
    Exit(True);
  end;

  { 주의: <c>LOAD_WITH_ALTERED_SEARCH_PATH</c> — 플러그인이 제 폴더의 DLL 에 기대는 일이 흔하다
    (Rust 의 재배포 런타임 따위). 그것이 없으면 로드가 까닭 없이 실패한 것처럼 보인다. }
  var LModule := LoadLibraryEx(PChar(AFileName), 0, LOAD_WITH_ALTERED_SEARCH_PATH);

  if LModule = 0 then
  begin
    { 비트수가 다른 DLL 이 흔하다 — 오류가 아니라 「우리 것이 아니다」다. }
    TLog.Instance.Warn(SRes(@STextEditorPluginsLoadFailed,
      [GetLastError, AFileName]), '플러그 인');

    Exit;
  end;

  LOk := False;
  try
    LAbiFunc := TAbiFunc(GetProcAddress(LModule, 'lumi_editor_plugin_abi'));

    if not Assigned(LAbiFunc) then
    begin
      TLog.Instance.Debug(SRes(@STextEditorPluginsNotAPlugin,
        [AFileName]), '플러그 인');

      Exit;
    end;

    LAbi := LAbiFunc();

    if LAbi <> EDITOR_PLUGIN_ABI then
    begin
      TLog.Instance.Warn(SRes(@STextEditorPluginsAbiMismatch,
        [LAbi, EDITOR_PLUGIN_ABI, AFileName]), '플러그 인');

      Exit;
    end;

    if not Assigned(GetProcAddress(LModule, 'lumi_editor_plugin_info')) then
    begin
      TLog.Instance.Warn(SRes(@STextEditorPluginsInfoFuncMissing, [AFileName]), '플러그 인');

      Exit;
    end;

    LInitFunc := TInitFunc(GetProcAddress(LModule, 'lumi_editor_plugin_init'));

    if Assigned(LInitFunc) then
    begin
      LHost.Size := SizeOf(LHost);
      LHost.Log := HostLog;
      LHost.Ctx := nil;

      LStatus := LInitFunc(@LHost);

      if LStatus <> PLUGIN_OK then
      begin
        TLog.Instance.Warn(SRes(@STextEditorPluginsInitFailed,
          [StatusText(LStatus), AFileName]), '플러그 인');

        Exit;
      end;
    end;

    LPlugin := TTextEditorLibraryPlugin.Create(LModule, AFileName);

    Add(LPlugin);

    FModules.Add(LModule);
    FPaths.Add(AFileName);

    LOk := True;
  except
    on E: Exception do
    begin
      TLog.Instance.Warn(SRes(@STextEditorPluginsLoadException,
        [E.Message, AFileName]), '플러그 인');
    end;
  end;

  if not LOk then
  begin
    FreeLibrary(LModule);
  end;

  Result := LOk;
end;

function TTextEditorPlugins.LoadFolder(const AFolder: string): Integer;
begin
  Result := 0;

  if (AFolder = '') or not TDirectory.Exists(AFolder) then
  begin
    Exit;
  end;

  { <c>&lt;폴더&gt;\&lt;id&gt;\&lt;id&gt;.dll</c> — 플러그인 하나가 폴더 하나를 쓴다.
    주의: <b>폴더를 통째로 훑지 않는다</b>: 플러그인이 함께 가져온 DLL(런타임·의존물)을
      플러그인으로 잘못 싣지 않으려는 것이다. }
  for var LDir in TDirectory.GetDirectories(AFolder) do
  begin
    var LName := TPath.GetFileName(LDir);
    var LFile := TPath.Combine(LDir, LName + '.dll');

    if TFile.Exists(LFile) and LoadLibraryFile(LFile) then
    begin
      Inc(Result);
    end;
  end;
end;

function TTextEditorPlugins.Transform(ASlot: TTextEditorPluginSlot;
  const AFormat, AInput: string; out AOutput: string): Boolean;
begin
  Result := False;
  AOutput := '';

  if AInput = '' then
  begin
    Exit;
  end;

  for var LItem in FItems do
  begin
    if not LItem.Accepts(ASlot, AFormat) then
    begin
      Continue;
    end;

    var LText := '';
    var LError := '';

    if LItem.Transform(ASlot, AFormat, AInput, LText, LError) and (LText <> '') then
    begin
      AOutput := LText;

      Exit(True);
    end;

    { 주의: <b>물러선 것과 실패한 것을 가른다</b> — 실패는 로그에 남아야 고칠 수 있다. }
    if LError <> '' then
    begin
      TLog.Instance.Warn(SRes(@STextEditorPluginsTransformFailed,
        [LItem.Id, LError]), '플러그 인');
    end;
  end;
end;

{$ENDREGION}

var
  PluginsResStrings: array[0..18] of TResStringItem;

initialization
  PluginsResStrings[0].Res := @STextEditorPluginsStatusOk; PluginsResStrings[0].Name := 'STextEditorPluginsStatusOk';
  PluginsResStrings[1].Res := @STextEditorPluginsStatusNotMine; PluginsResStrings[1].Name := 'STextEditorPluginsStatusNotMine';
  PluginsResStrings[2].Res := @STextEditorPluginsStatusBadInput; PluginsResStrings[2].Name := 'STextEditorPluginsStatusBadInput';
  PluginsResStrings[3].Res := @STextEditorPluginsStatusFailed; PluginsResStrings[3].Name := 'STextEditorPluginsStatusFailed';
  PluginsResStrings[4].Res := @STextEditorPluginsStatusNoMemory; PluginsResStrings[4].Name := 'STextEditorPluginsStatusNoMemory';
  PluginsResStrings[5].Res := @STextEditorPluginsStatusUnknownFormat; PluginsResStrings[5].Name := 'STextEditorPluginsStatusUnknownFormat';
  PluginsResStrings[6].Res := @STextEditorPluginsNilInfo; PluginsResStrings[6].Name := 'STextEditorPluginsNilInfo';
  PluginsResStrings[7].Res := @STextEditorPluginsNoId; PluginsResStrings[7].Name := 'STextEditorPluginsNoId';
  PluginsResStrings[8].Res := @STextEditorPluginsMissingFunctions; PluginsResStrings[8].Name := 'STextEditorPluginsMissingFunctions';
  PluginsResStrings[9].Res := @STextEditorPluginsShutdownFailed; PluginsResStrings[9].Name := 'STextEditorPluginsShutdownFailed';
  PluginsResStrings[10].Res := @STextEditorPluginsFreeBufferFailed; PluginsResStrings[10].Name := 'STextEditorPluginsFreeBufferFailed';
  PluginsResStrings[11].Res := @STextEditorPluginsRegistered; PluginsResStrings[11].Name := 'STextEditorPluginsRegistered';
  PluginsResStrings[12].Res := @STextEditorPluginsLoadFailed; PluginsResStrings[12].Name := 'STextEditorPluginsLoadFailed';
  PluginsResStrings[13].Res := @STextEditorPluginsNotAPlugin; PluginsResStrings[13].Name := 'STextEditorPluginsNotAPlugin';
  PluginsResStrings[14].Res := @STextEditorPluginsAbiMismatch; PluginsResStrings[14].Name := 'STextEditorPluginsAbiMismatch';
  PluginsResStrings[15].Res := @STextEditorPluginsInfoFuncMissing; PluginsResStrings[15].Name := 'STextEditorPluginsInfoFuncMissing';
  PluginsResStrings[16].Res := @STextEditorPluginsInitFailed; PluginsResStrings[16].Name := 'STextEditorPluginsInitFailed';
  PluginsResStrings[17].Res := @STextEditorPluginsLoadException; PluginsResStrings[17].Name := 'STextEditorPluginsLoadException';
  PluginsResStrings[18].Res := @STextEditorPluginsTransformFailed; PluginsResStrings[18].Name := 'STextEditorPluginsTransformFailed';
  RegisterLangStrings('Vcl.TextEditor.Plugins', PluginsResStrings);

finalization
  UnregisterLangStrings(PluginsResStrings);

end.
