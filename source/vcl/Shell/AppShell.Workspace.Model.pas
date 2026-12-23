/// <summary>
///   워크스페이스의 UI 없는 계산 — 끌어 놓을 자리 판정(가이드 맞히기)과 배치 문서(<c>workspaces</c>)의 읽기·쓰기·복원
///   자리 계산.
/// </summary>
/// <remarks>
///   <para>뷰(<c>AppShell.Workspace</c>)는 화면 좌표의 사각형만 모아 넘기고, 판정은 여기서 한다 — 그래서 시험이 창 없이
///   가이드 판정과 복원 자리를 본다.</para>
///   <para>배치 문서 모양:</para>
///   <code>{"version":1,"monitors":[{"id":"\\.\DISPLAY2","work":[1920,0,3840,1040],"dpi":144}],
/// "hosts":[{"id":1,"main":true,"tree":{…}},
///          {"id":2,"placement":{"monitor":"\\.\DISPLAY2","rect":[10,20,800,600],"maximized":false},"tree":{…}}],
/// "screens":{"s:OR0100#3":{"code":"OR0100","menuId":"or.order","state":"…"}}}</code>
///   <para><c>rect</c> 는 그 모니터 작업 영역의 왼쪽 위에서 잰 <b>96dpi 논리값</b> [왼쪽, 위, 폭, 높이]다. 되살릴 때 그
///   모니터의 지금 배율로 키우고, 모니터가 사라졌으면 주 모니터에 두고 <c>FitPlacement</c> 로 보정한다.</para>
///   <para>주의: 문서에 화면 매개변수·컨텍스트·토큰을 싣지 않는다. <c>state</c> 는 화면이
///   <c>IScreenState.SaveState</c> 로 내놓은 것만이다.</para>
/// </remarks>
unit AppShell.Workspace.Model;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.Generics.Collections,
  AppShell.Intf,
  AppShell.LayoutTree,
  AppShell.Api.Workspace;
{$ENDREGION}

const
  /// <summary>워크스페이스 배치 문서의 판.</summary>
  WORKSPACE_DOC_VERSION = 1;

type
  /// <summary>그룹 하나의 맞히기 자료(모두 화면 좌표).</summary>
  TWsGroupGeometry = record
    /// <summary>그룹 번호(배치 나무).</summary>
    GroupId: Integer;
    /// <summary>탭 줄 아래 본문.</summary>
    Body: TRect;
    /// <summary>탭 줄.</summary>
    Strip: TRect;
    /// <summary>탭마다의 사각형(탭 차례).</summary>
    Tabs: TArray<TRect>;
    /// <summary>자료를 만든다.</summary>
    class function Make(AGroupId: Integer; const ABody, AStrip: TRect; const ATabs: TArray<TRect>): TWsGroupGeometry; static;
  end;

  /// <summary>끌어 놓을 자리 판정 결과.</summary>
  TWsDropTarget = record
    /// <summary>놓을 호스트. 0 이면 새 떠 있는 호스트.</summary>
    HostId: Integer;
    /// <summary>놓을 자리.</summary>
    Spec: TDropSpec;
    /// <summary>그룹 본문 위였다면 그 자리(가운데·가장자리). 탭 줄·새 호스트면 <c>sdzNone</c>.</summary>
    Zone: TLayoutDropZone;
    /// <summary>놓으면 차지할 자리(화면 좌표). 탭 줄에 끼우면 빈 사각형.</summary>
    Preview: TRect;
    /// <summary>탭 줄에 끼울 때 표시선(화면 좌표). 아니면 빈 사각형.</summary>
    Marker: TRect;
    /// <summary>가이드를 띄울 그룹 본문(화면 좌표). 없으면 빈 사각형.</summary>
    GuideBody: TRect;
  end;

  /// <summary>모니터 하나(배치 문서·복원 계산용).</summary>
  TWsMonitor = record
    /// <summary>장치 이름(<c>\\.\DISPLAY1</c>).</summary>
    Id: string;
    /// <summary>작업 영역(작업 표시줄 제외, 화면 좌표).</summary>
    Work: TRect;
    /// <summary>배율(96 = 100%).</summary>
    Dpi: Integer;
    /// <summary>주 모니터인가.</summary>
    Primary: Boolean;
    /// <summary>자료를 만든다.</summary>
    class function Make(const AId: string; const AWork: TRect; ADpi: Integer; APrimary: Boolean = False): TWsMonitor; static;
  end;

  /// <summary>배치 문서의 화면 하나.</summary>
  TWsScreenEntry = record
    /// <summary>배치 나무의 탭 키.</summary>
    Key: string;
    /// <summary>화면 코드.</summary>
    Code: string;
    /// <summary>화면을 연 메뉴 ID. 코드로 바로 열었으면 빈다.</summary>
    MenuId: string;
    /// <summary>화면이 내놓은 상태(<c>IScreenState</c>). 없으면 빈다.</summary>
    State: string;
  end;

  /// <summary>배치 문서의 호스트 하나.</summary>
  TWsHostEntry = record
    /// <summary>저장할 때의 호스트 ID(되살리면 새 ID 를 받는다).</summary>
    Id: Integer;
    /// <summary>메인 셸 폼인가. 메인의 창 자리는 폼의 <c>PositionKey</c> 가 맡아 문서에 적지 않는다.</summary>
    Main: Boolean;
    /// <summary>있던 모니터의 장치 이름.</summary>
    Monitor: string;
    /// <summary>모니터 작업 영역 왼쪽 위에서 잰 96dpi 논리값 [왼쪽·위·폭·높이] — <c>Right</c>·<c>Bottom</c> 은 폭·높이다.</summary>
    Rect: TRect;
    /// <summary>최대화돼 있었는가.</summary>
    Maximized: Boolean;
    /// <summary>배치 나무 JSON(<c>TLayoutTree.ToJson</c>).</summary>
    Tree: string;
  end;

  /// <summary>워크스페이스 배치 문서.</summary>
  TWorkspaceDocument = class
  strict private
    FHosts: TList<TWsHostEntry>;
    FMonitors: TList<TWsMonitor>;
    FScreens: TList<TWsScreenEntry>;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>모두 비운다.</summary>
    procedure Clear;
    /// <summary>키로 화면을 찾는다.</summary>
    function  FindScreen(const AKey: string; out AEntry: TWsScreenEntry): Boolean;
    /// <summary>JSON 으로 적는다.</summary>
    function  ToJson: string;
    /// <summary>
    ///   JSON 을 읽는다. 문법·모양이 틀렸거나 판이 이 셸보다 새로우면 비운 채 False. 호스트 하나가 틀렸으면 그 호스트만
    ///   건너뛴다.
    /// </summary>
    function  FromJson(const AJson: string): Boolean;

    /// <summary>호스트들(메인이 먼저).</summary>
    property Hosts: TList<TWsHostEntry> read FHosts;
    /// <summary>저장할 때의 모니터들.</summary>
    property Monitors: TList<TWsMonitor> read FMonitors;
    /// <summary>화면들.</summary>
    property Screens: TList<TWsScreenEntry> read FScreens;
  end;

/// <summary>
///   커서 자리에서 끌어 놓을 자리를 정한다 — 가이드 판정의 순수 함수.
/// </summary>
/// <param name="AHostId">커서 아래의 호스트(창 차례로 찾은 것). 0 이면 어느 호스트 위도 아니다.</param>
/// <param name="AGroups">그 호스트의 그룹들.</param>
/// <param name="AActiveGroupId">그 호스트의 활성 그룹(그룹이 아닌 자리 — 크롬 위 — 에 놓을 때).</param>
/// <param name="APoint">커서(화면 좌표).</param>
/// <param name="AGuideZone">커서가 가이드 다이아몬드 칸 위면 그 칸, 아니면 <c>sdzNone</c>(그러면 본문 띠로 정한다).</param>
/// <param name="ASplitAllowed">나누기를 허용하는가(<c>wsmSplit</c>). 아니면 가장자리도 가운데로 본다.</param>
/// <param name="AMarkerWidth">탭 줄 표시선 두께(px).</param>
/// <param name="ANewHostSize">새 호스트로 놓을 때의 크기(원래 그룹 크기).</param>
/// <param name="AWorkAreas">모니터 작업 영역(주 모니터가 [0]). 새 호스트 자리를 보정한다.</param>
function WorkspaceResolveDrop(AHostId: Integer; const AGroups: TArray<TWsGroupGeometry>; AActiveGroupId: Integer;
  const APoint: TPoint; AGuideZone: TLayoutDropZone; ASplitAllowed: Boolean; AMarkerWidth: Integer;
  const ANewHostSize: TSize; const AWorkAreas: TArray<TRect>): TWsDropTarget;

/// <summary>탭 줄 안 커서 자리에 끼울 탭 번호 — 커서가 지난 탭 가운데의 수.</summary>
function WorkspaceTabInsertIndex(const ATabs: TArray<TRect>; const APoint: TPoint): Integer;

/// <summary>화면 좌표 사각형을 그 모니터의 논리값(작업 영역 왼쪽 위 기준, [왼쪽·위·폭·높이])으로 바꾼다.</summary>
function WorkspaceToLogical(const AScreenRect: TRect; const AMonitor: TWsMonitor): TRect;

/// <summary>사각형이 가장 많이 걸친 모니터의 번호. 걸친 것이 없으면 주 모니터, 목록이 비면 -1.</summary>
function WorkspaceMonitorOf(const AMonitors: TArray<TWsMonitor>; const AScreenRect: TRect): Integer;

/// <summary>
///   저장한 호스트를 지금 모니터 구성에 놓을 자리 — 같은 장치가 있으면 그 모니터의 지금 배율로 키우고, 없으면 주 모니터에
///   두고, 끝으로 <c>FitPlacement</c> 로 보정한다.
/// </summary>
function WorkspacePlaceHost(const AEntry: TWsHostEntry; const AMonitors: TArray<TWsMonitor>): TShellWindowPlacement;

/// <summary>모니터들의 작업 영역(주 모니터가 [0]).</summary>
function WorkspaceWorkAreas(const AMonitors: TArray<TWsMonitor>): TArray<TRect>;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.Math,
  System.Json,
  System.JsonHelpers;
{$ENDREGION}

const
  // 새 호스트를 커서에 붙일 때 창 왼쪽 위가 커서에서 떨어진 거리(px) — 커서가 캡션 띠 안에 오게.
  NEW_HOST_GRAB_X = 40;
  NEW_HOST_GRAB_Y = 10;

{$REGION 'records'}
class function TWsGroupGeometry.Make(AGroupId: Integer; const ABody, AStrip: TRect;
  const ATabs: TArray<TRect>): TWsGroupGeometry;
begin
  Result.GroupId := AGroupId;
  Result.Body := ABody;
  Result.Strip := AStrip;
  Result.Tabs := ATabs;
end;

class function TWsMonitor.Make(const AId: string; const AWork: TRect; ADpi: Integer;
  APrimary: Boolean): TWsMonitor;
begin
  Result.Id := AId;
  Result.Work := AWork;
  Result.Dpi := ADpi;
  Result.Primary := APrimary;
end;
{$ENDREGION}

{$REGION 'drop'}
function WorkspaceTabInsertIndex(const ATabs: TArray<TRect>; const APoint: TPoint): Integer;
begin
  Result := Length(ATabs);
  for var I := 0 to High(ATabs) do
  begin
    if APoint.X < (ATabs[I].Left + ATabs[I].Right) div 2 then
    begin
      Exit(I);
    end;
  end;
end;

function MarkerAt(const AStrip: TRect; const ATabs: TArray<TRect>; AIndex, AWidth: Integer): TRect;
begin
  var LX := AStrip.Left;
  if Length(ATabs) > 0 then
  begin
    if AIndex < Length(ATabs) then
    begin
      LX := ATabs[AIndex].Left;
    end
    else
    begin
      LX := ATabs[High(ATabs)].Right;
    end;
  end;

  var LHalf := Max(1, AWidth) div 2;
  Result := TRect.Create(LX - LHalf, AStrip.Top, LX - LHalf + Max(1, AWidth), AStrip.Bottom);
end;

function AreaIndexOf(const AAreas: TArray<TRect>; const APoint: TPoint): Integer;
begin
  for var I := 0 to High(AAreas) do
  begin
    if AAreas[I].Contains(APoint) then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

function WorkspaceResolveDrop(AHostId: Integer; const AGroups: TArray<TWsGroupGeometry>; AActiveGroupId: Integer;
  const APoint: TPoint; AGuideZone: TLayoutDropZone; ASplitAllowed: Boolean; AMarkerWidth: Integer;
  const ANewHostSize: TSize; const AWorkAreas: TArray<TRect>): TWsDropTarget;
var
  LSide: TLayoutSide;
begin
  Result := Default(TWsDropTarget);
  Result.Zone := sdzNone;

  if AHostId = 0 then
  begin
    // 어느 호스트 위도 아니다 — 커서가 있는 모니터에, 커서가 캡션 띠를 잡은 자리로 새 호스트를 둔다.
    var LPlace := TShellWindowPlacement.Make(APoint.X - NEW_HOST_GRAB_X, APoint.Y - NEW_HOST_GRAB_Y,
      ANewHostSize.cx, ANewHostSize.cy);
    LPlace := FitPlacement(LPlace, AWorkAreas);
    Result.Spec := TDropSpec.NewHost(AreaIndexOf(AWorkAreas, APoint), LPlace.BoundsRect);
    Result.Preview := LPlace.BoundsRect;
    Exit;
  end;

  Result.HostId := AHostId;
  for var LGroup in AGroups do
  begin
    if LGroup.Strip.Contains(APoint) then
    begin
      // 탭 줄 — 가이드 없이 그 자리에 끼운다.
      var LIndex := WorkspaceTabInsertIndex(LGroup.Tabs, APoint);
      Result.Spec := TDropSpec.IntoGroup(LGroup.GroupId, LIndex);
      Result.Marker := MarkerAt(LGroup.Strip, LGroup.Tabs, LIndex, AMarkerWidth);
      Exit;
    end;

    if LGroup.Body.Contains(APoint) then
    begin
      var LZone := AGuideZone;
      if LZone = sdzNone then
      begin
        LZone := LayoutDropZoneAt(LGroup.Body, APoint);
      end;

      if not ASplitAllowed and (LZone <> sdzNone) then
      begin
        LZone := sdzCenter;
      end;

      Result.Zone := LZone;
      Result.GuideBody := LGroup.Body;
      Result.Preview := LayoutDropPreview(LGroup.Body, LZone);
      if LayoutDropZoneSide(LZone, LSide) then
      begin
        Result.Spec := TDropSpec.SplitGroup(LGroup.GroupId, LSide);
      end
      else
      begin
        Result.Spec := TDropSpec.IntoGroup(LGroup.GroupId, -1);
      end;

      Exit;
    end;
  end;

  // 호스트의 크롬(캡션·상태줄) 위 — 그 호스트의 활성 그룹 끝에 넣는다.
  Result.Spec := TDropSpec.IntoGroup(AActiveGroupId, -1);
end;
{$ENDREGION}

{$REGION 'placement'}
function SafeDpi(ADpi: Integer): Integer;
begin
  Result := ADpi;
  if Result <= 0 then
  begin
    Result := 96;
  end;
end;

function WorkspaceToLogical(const AScreenRect: TRect; const AMonitor: TWsMonitor): TRect;
begin
  var LDpi := SafeDpi(AMonitor.Dpi);
  Result := TRect.Create(
    MulDiv(AScreenRect.Left - AMonitor.Work.Left, 96, LDpi),
    MulDiv(AScreenRect.Top - AMonitor.Work.Top, 96, LDpi),
    MulDiv(AScreenRect.Width, 96, LDpi),
    MulDiv(AScreenRect.Height, 96, LDpi));
end;

function WorkspaceMonitorOf(const AMonitors: TArray<TWsMonitor>; const AScreenRect: TRect): Integer;
begin
  Result := -1;
  var LBest := 0;
  for var I := 0 to High(AMonitors) do
  begin
    var LCut := TRect.Intersect(AScreenRect, AMonitors[I].Work);
    var LArea := Int64(Max(0, LCut.Width)) * Max(0, LCut.Height);
    if LArea > LBest then
    begin
      LBest := LArea;
      Result := I;
    end;
  end;

  if Result >= 0 then
  begin
    Exit;
  end;

  for var I := 0 to High(AMonitors) do
  begin
    if AMonitors[I].Primary then
    begin
      Exit(I);
    end;
  end;

  if Length(AMonitors) > 0 then
  begin
    Result := 0;
  end;
end;

function WorkspaceWorkAreas(const AMonitors: TArray<TWsMonitor>): TArray<TRect>;
begin
  Result := nil;
  for var LMonitor in AMonitors do
  begin
    if LMonitor.Primary then
    begin
      Result := [LMonitor.Work] + Result;
    end
    else
    begin
      Result := Result + [LMonitor.Work];
    end;
  end;
end;

function WorkspacePlaceHost(const AEntry: TWsHostEntry; const AMonitors: TArray<TWsMonitor>): TShellWindowPlacement;
begin
  var LIndex := -1;
  for var I := 0 to High(AMonitors) do
  begin
    if SameText(AMonitors[I].Id, AEntry.Monitor) then
    begin
      LIndex := I;
      Break;
    end;
  end;

  if LIndex < 0 then
  begin
    // 모니터가 사라졌다 — 주 모니터의 같은 자리에 두고 아래 보정에 맡긴다.
    for var I := 0 to High(AMonitors) do
    begin
      if AMonitors[I].Primary then
      begin
        LIndex := I;
        Break;
      end;
    end;
  end;

  if (LIndex < 0) and (Length(AMonitors) > 0) then
  begin
    LIndex := 0;
  end;

  if LIndex < 0 then
  begin
    Exit(TShellWindowPlacement.Make(AEntry.Rect.Left, AEntry.Rect.Top, AEntry.Rect.Right, AEntry.Rect.Bottom,
      AEntry.Maximized));
  end;

  var LMonitor := AMonitors[LIndex];
  var LDpi := SafeDpi(LMonitor.Dpi);
  Result := TShellWindowPlacement.Make(
    LMonitor.Work.Left + MulDiv(AEntry.Rect.Left, LDpi, 96),
    LMonitor.Work.Top + MulDiv(AEntry.Rect.Top, LDpi, 96),
    MulDiv(AEntry.Rect.Right, LDpi, 96),
    MulDiv(AEntry.Rect.Bottom, LDpi, 96),
    AEntry.Maximized);
  Result := FitPlacement(Result, WorkspaceWorkAreas(AMonitors));
end;
{$ENDREGION}

{$REGION 'TWorkspaceDocument'}
constructor TWorkspaceDocument.Create;
begin
  inherited Create;
  FHosts := TList<TWsHostEntry>.Create;
  FMonitors := TList<TWsMonitor>.Create;
  FScreens := TList<TWsScreenEntry>.Create;
end;

destructor TWorkspaceDocument.Destroy;
begin
  FScreens.Free;
  FMonitors.Free;
  FHosts.Free;
  inherited;
end;

procedure TWorkspaceDocument.Clear;
begin
  FHosts.Clear;
  FMonitors.Clear;
  FScreens.Clear;
end;

function TWorkspaceDocument.FindScreen(const AKey: string; out AEntry: TWsScreenEntry): Boolean;
begin
  for var LEntry in FScreens do
  begin
    if LEntry.Key = AKey then
    begin
      AEntry := LEntry;
      Exit(True);
    end;
  end;

  AEntry := Default(TWsScreenEntry);
  Result := False;
end;

const
  JSON_NUMBERS = [jdtInt, jdtLong, jdtULong, jdtFloat];

procedure WriteRect(AArray: TJsonArray; const ARect: TRect);
begin
  AArray.Add(ARect.Left);
  AArray.Add(ARect.Top);
  AArray.Add(ARect.Right);
  AArray.Add(ARect.Bottom);
end;

function ReadRect(AObject: TJsonObject; const AName: string; out ARect: TRect): Boolean;
begin
  Result := False;
  ARect := TRect.Empty;
  if (AObject.Types[AName] <> jdtArray) or (AObject.A[AName].Count <> 4) then
  begin
    Exit;
  end;

  var LArray := AObject.A[AName];
  for var I := 0 to 3 do
  begin
    if not (LArray.Types[I] in JSON_NUMBERS) then
    begin
      Exit;
    end;
  end;

  ARect := TRect.Create(LArray.I[0], LArray.I[1], LArray.I[2], LArray.I[3]);
  Result := True;
end;

{ 문자열 칸 — 없거나 글자·숫자가 아니면 빈 문자열(형이 다른 값에 예외를 내지 않는다). }
function ReadText(AObject: TJsonObject; const AName: string): string;
begin
  Result := '';
  if AObject.Types[AName] in [jdtString] + JSON_NUMBERS then
  begin
    Result := AObject.S[AName];
  end;
end;

function ReadFlag(AObject: TJsonObject; const AName: string): Boolean;
begin
  Result := (AObject.Types[AName] = jdtBool) and AObject.B[AName];
end;

function TWorkspaceDocument.ToJson: string;
begin
  var LRoot := TJsonObject.Create;
  try
    LRoot.I['version'] := WORKSPACE_DOC_VERSION;

    var LMonitors := LRoot.A['monitors'];
    for var LMonitor in FMonitors do
    begin
      var LItem := LMonitors.AddObject;
      LItem.S['id'] := LMonitor.Id;
      WriteRect(LItem.A['work'], LMonitor.Work);
      LItem.I['dpi'] := LMonitor.Dpi;
      if LMonitor.Primary then
      begin
        LItem.B['primary'] := True;
      end;
    end;

    var LHosts := LRoot.A['hosts'];
    for var LHost in FHosts do
    begin
      var LItem := LHosts.AddObject;
      LItem.I['id'] := LHost.Id;
      if LHost.Main then
      begin
        LItem.B['main'] := True;
      end
      else
      begin
        var LPlace := LItem.O['placement'];
        LPlace.S['monitor'] := LHost.Monitor;
        WriteRect(LPlace.A['rect'], LHost.Rect);
        LPlace.B['maximized'] := LHost.Maximized;
      end;

      var LTree := TJsonHelper.TryParseObj(LHost.Tree);
      if LTree = nil then
      begin
        LTree := TJsonObject.Create;
      end;

      LItem.O['tree'] := LTree;
    end;

    var LScreens := LRoot.O['screens'];
    for var LScreen in FScreens do
    begin
      var LItem := LScreens.O[LScreen.Key];
      LItem.S['code'] := LScreen.Code;
      if LScreen.MenuId <> '' then
      begin
        LItem.S['menuId'] := LScreen.MenuId;
      end;

      if LScreen.State <> '' then
      begin
        LItem.S['state'] := LScreen.State;
      end;
    end;

    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

function TWorkspaceDocument.FromJson(const AJson: string): Boolean;
begin
  Clear;
  Result := False;
  var LRoot := TJsonHelper.TryParseObj(AJson);
  if LRoot = nil then
  begin
    Exit;
  end;

  try
    if not (LRoot.Types['version'] in JSON_NUMBERS) or (LRoot.I['version'] < 1) or
      (LRoot.I['version'] > WORKSPACE_DOC_VERSION) or (LRoot.Types['hosts'] <> jdtArray) then
    begin
      Exit;
    end;

    if LRoot.Types['monitors'] = jdtArray then
    begin
      var LMonitors := LRoot.A['monitors'];
      for var I := 0 to LMonitors.Count - 1 do
      begin
        if LMonitors.Types[I] <> jdtObject then
        begin
          Continue;
        end;

        var LItem := LMonitors.O[I];
        var LMonitor := Default(TWsMonitor);
        LMonitor.Id := ReadText(LItem, 'id');
        if not ReadRect(LItem, 'work', LMonitor.Work) then
        begin
          Continue;
        end;

        if LItem.Types['dpi'] in JSON_NUMBERS then
        begin
          LMonitor.Dpi := LItem.I['dpi'];
        end;

        LMonitor.Primary := ReadFlag(LItem, 'primary');
        FMonitors.Add(LMonitor);
      end;
    end;

    var LHosts := LRoot.A['hosts'];
    for var I := 0 to LHosts.Count - 1 do
    begin
      if LHosts.Types[I] <> jdtObject then
      begin
        Continue;
      end;

      var LItem := LHosts.O[I];
      var LHost := Default(TWsHostEntry);
      if LItem.Types['id'] in JSON_NUMBERS then
      begin
        LHost.Id := LItem.I['id'];
      end;

      LHost.Main := ReadFlag(LItem, 'main');
      if not LHost.Main then
      begin
        // 떠 있는 호스트는 자리가 있어야 되살린다 — 없으면 그 호스트만 건너뛴다.
        if (LItem.Types['placement'] <> jdtObject) or not ReadRect(LItem.O['placement'], 'rect', LHost.Rect) then
        begin
          Continue;
        end;

        LHost.Monitor := ReadText(LItem.O['placement'], 'monitor');
        LHost.Maximized := ReadFlag(LItem.O['placement'], 'maximized');
      end;

      if LItem.Types['tree'] = jdtObject then
      begin
        LHost.Tree := LItem.O['tree'].ToJSON;
      end;

      FHosts.Add(LHost);
    end;

    if LRoot.Types['screens'] = jdtObject then
    begin
      var LScreens := LRoot.O['screens'];
      for var I := 0 to LScreens.Count - 1 do
      begin
        var LKey := LScreens.Names[I];
        if LScreens.Types[LKey] <> jdtObject then
        begin
          Continue;
        end;

        var LItem := LScreens.O[LKey];
        var LScreen := Default(TWsScreenEntry);
        LScreen.Key := LKey;
        LScreen.Code := ReadText(LItem, 'code');
        if LScreen.Code = '' then
        begin
          Continue;
        end;

        LScreen.MenuId := ReadText(LItem, 'menuId');
        LScreen.State := ReadText(LItem, 'state');
        FScreens.Add(LScreen);
      end;
    end;

    Result := True;
  finally
    LRoot.Free;
  end;
end;
{$ENDREGION}

end.
