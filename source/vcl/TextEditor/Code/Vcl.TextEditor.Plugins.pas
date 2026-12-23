{ 편집기 플러그인 — <b>바깥에서 만든 변환기</b>를 붙이는 자리.

  주의: <b>플러그인이 할 수 있는 일은 「글을 받아 글을 내는 것」 하나다</b>(사용자 결정
  2026-09-14). 커서·버퍼·문서를 보지 못한다. 그렇게 좁힌 값이 이 설계의 중심이다:
  ①호스트가 내줄 API 가 거의 없고 ②잘못 만든 플러그인이 문서를 망가뜨릴 길이 없으며
  ③계약이 작아 오래 산다. <b>늘리는 것은 나중에도 되지만 줄이는 것은 안 된다.</b>

  주의: <b>편집기의 자리에 끼어든다 — 일반 문서 변환 등록기가 아니다.</b> 그래서 계약이
  「<c>text/html</c> 을 <c>text/markdown</c> 으로」가 아니라 <b>「붙여넣기 자리에서 html 을
  받는다」</b>로 적힌다. 자리는 둘뿐이다:
    · <c>epsPaste</c>     — 편집기가 붙여넣기를 처리하기 <b>직전</b>. 클립보드의 한 갈래를
                            받아 편집기에 넣을 글을 낸다.
    · <c>epsSelection</c> — 사용자가 그 플러그인의 명령을 고를 때. 고른 글을 받아 바꿔 넣을
                            글을 낸다. 플러그인은 <b>이름만</b> 내고 메뉴 자리는 앱이 준다.

  주의: <b>두 갈래가 한 계약이다.</b> 델파이로 쓴 구현은 <c>ITextEditorPlugin</c> 을 직접
  구현해 <b>마샬링 없이</b> 붙고, C/C++/Rust 로 쓴 DLL 은 이 유닛의 어댑터가 같은 인터페이스로
  감싼다 — 부르는 쪽은 둘을 구별하지 않는다.

  주의: <b>스레드 안전하지 않다.</b> 호스트는 UI 스레드에서만 부른다(플러그인도 그 약속에
  기대어 만들면 된다).

  설계 문서: <c>docs\superpowers\specs\2026-09-14-plugin-transform-abi.md</c> }
unit Vcl.TextEditor.Plugins;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Generics.Collections,
  Winapi.Windows;
{$ENDREGION}

const
  /// <summary>이 호스트가 아는 C ABI 판. 플러그인이 이 값을 내지 않으면 싣지 않는다.</summary>
  EDITOR_PLUGIN_ABI = 1;

  { C ABI 의 자리 비트 — <see cref="TTextEditorPluginSlot"/> 와 짝이다. }
  EDIT_SLOT_PASTE = 1;
  EDIT_SLOT_SELECTION = 2;

type
  /// <summary>플러그인이 끼어들 자리.</summary>
  TTextEditorPluginSlot = (
    epsPaste,
    epsSelection
  );

  TTextEditorPluginSlots = set of TTextEditorPluginSlot;

  /// <summary>변환기 하나. 델파이 구현체와 DLL 어댑터가 <b>같은 이것</b>으로 보인다.</summary>
  ITextEditorPlugin = interface
    ['{4F1B6F9C-7A21-4D35-9E64-0B5E8A3C1D72}']
    function  GetCommand: string;
    function  GetId: string;
    function  GetName: string;
    function  GetPriority: Integer;
    function  GetSlots: TTextEditorPluginSlots;
    function  GetVersion: string;

    /// <summary>이 자리에서 그 갈래를 다루는가.</summary>
    /// <param name="AFormat">클립보드 갈래(<c>html</c>·<c>rtf</c>·<c>text</c>) 또는 빈 문자열(선택 영역).</param>
    function  Accepts(ASlot: TTextEditorPluginSlot; const AFormat: string): Boolean;

    /// <summary>옮긴다.</summary>
    /// <returns>
    ///   옮겼으면 True. <b>False 거나 낸 글이 비었으면 「내가 안 하겠다」</b>와 같아서,
    ///   호스트는 다음 플러그인에게 묻고 아무도 없으면 제 길로 간다.
    /// </returns>
    function  Transform(ASlot: TTextEditorPluginSlot; const AFormat, AInput: string;
      out AOutput: string; out AError: string): Boolean;

    /// <summary>선택 영역 자리의 명령 이름 — 앱이 이 이름으로 메뉴를 세운다. 없으면 빈 문자열.</summary>
    property Command: string read GetCommand;
    /// <summary>겹치지 않는 이름(<c>fullbit.html2md</c>). 같은 것이 두 번 실리지 않게 하는 열쇠.</summary>
    property Id: string read GetId;
    /// <summary>사람이 읽을 이름.</summary>
    property Name: string read GetName;
    /// <summary><b>큰 쪽을 먼저 묻는다.</b> 사용자가 넣은 것이 배포본을 이기게 하는 손잡이.</summary>
    property Priority: Integer read GetPriority;
    property Slots: TTextEditorPluginSlots read GetSlots;
    property Version: string read GetVersion;
  end;

  /// <summary>플러그인 등록기 — 프로세스에 하나.</summary>
  /// <remarks>
  ///   주의: <b>경로 규칙을 모른다.</b> 어느 폴더를 훑을지는 <b>앱</b>이 정해 알려 준다
  ///   (<see cref="LoadFolder"/>) — 편집기가 <c>userdata</c> 의 짜임을 알 이유가 없다.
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

    /// <summary>델파이로 쓴 구현을 등록한다. 같은 <c>Id</c> 가 있으면 <b>새 것이 갈아탄다</b>.</summary>
    procedure Add(const APlugin: ITextEditorPlugin);
    /// <summary>그 자리·갈래를 다룰 첫 플러그인(우선순위 큰 것부터). 없으면 nil.</summary>
    function  Find(ASlot: TTextEditorPluginSlot; const AFormat: string): ITextEditorPlugin;
    /// <summary>그 명령 이름을 가진 플러그인. 없으면 nil.</summary>
    function  FindCommand(const ACommand: string): ITextEditorPlugin;
    function  Get(AIndex: Integer): ITextEditorPlugin;
    function  Count: Integer;
    /// <summary>C ABI DLL 하나를 싣는다. 이미 실은 파일이면 아무 일도 하지 않고 True.</summary>
    /// <remarks>
    ///   주의: <b>실패는 「없음」이다</b> — 비트수가 다르거나 ABI 가 다르거나 초기화가 실패하면
    ///   False 를 돌려주고 <b>까닭만 로그에 남긴다</b>. 예외를 올리지 않는다: 플러그인
    ///   하나가 편집기를 못 뜨게 해서는 안 된다.
    /// </remarks>
    function  LoadLibraryFile(const AFileName: string): Boolean;
    /// <summary>폴더 아래의 플러그인을 싣는다(<c>&lt;폴더&gt;\&lt;id&gt;\&lt;id&gt;.dll</c>).</summary>
    /// <returns>실은 개수.</returns>
    function  LoadFolder(const AFolder: string): Integer;
    procedure Remove(const AId: string);
    /// <summary>자리에 맞는 것들에게 차례로 물어 <b>첫 성공</b>을 돌려준다.</summary>
    /// <returns>누군가 옮겼으면 True. 아무도 없거나 전부 물러섰으면 False.</returns>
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
