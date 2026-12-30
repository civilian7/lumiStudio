/// <summary>
///   Workspace computations without UI: judging the drop place (hitting the guides) and reading, writing and computing
///   restore positions of the layout document (<c>workspaces</c>).
/// </summary>
/// <remarks>
///   <para>The view (<c>AppShell.Workspace</c>) only gathers rectangles in screen coordinates and passes them, and the
///   judgment is made here: so tests can see guide judgments and restore positions without windows.</para>
///   <para>Layout document shape:</para>
///   <code>{"version":1,"monitors":[{"id":"\\.\DISPLAY2","work":[1920,0,3840,1040],"dpi":144}],
/// "hosts":[{"id":1,"main":true,"tree":{…}},
///          {"id":2,"placement":{"monitor":"\\.\DISPLAY2","rect":[10,20,800,600],"maximized":false},"tree":{…}}],
/// "screens":{"s:OR0100#3":{"code":"OR0100","menuId":"or.order","state":"…"}}}</code>
///   <para><c>rect</c> is [left, top, width, height] in <b>96dpi logical values</b> measured from the top left of that
///   monitor's work area. When restoring, it is scaled up with that monitor's current scale, and if the monitor is gone
///   it is put on the primary monitor and corrected with <c>FitPlacement</c>.</para>
///   <para>Warning: screen parameters, context and tokens are not put in the document. <c>state</c> is only what a
///   screen gave with <c>IScreenState.SaveState</c>.</para>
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
  /// <summary>Version of the workspace layout document.</summary>
  WORKSPACE_DOC_VERSION = 1;

type
  /// <summary>Hit data of one group (all in screen coordinates).</summary>
  TWsGroupGeometry = record
    /// <summary>Group number (layout tree).</summary>
    GroupId: Integer;
    /// <summary>Body below the tab strip.</summary>
    Body: TRect;
    /// <summary>Tab strip.</summary>
    Strip: TRect;
    /// <summary>Rectangle of each tab (in tab order).</summary>
    Tabs: TArray<TRect>;
    /// <summary>Creates the data.</summary>
    class function Make(AGroupId: Integer; const ABody, AStrip: TRect; const ATabs: TArray<TRect>): TWsGroupGeometry; static;
  end;

  /// <summary>Result of judging the drop place.</summary>
  TWsDropTarget = record
    /// <summary>Host to drop on. If 0, a new floating host.</summary>
    HostId: Integer;
    /// <summary>Place to put it.</summary>
    Spec: TDropSpec;
    /// <summary>If it was over a group body, that place (center or edge). <c>sdzNone</c> for the tab strip or a new
/// host.</summary>
    Zone: TLayoutDropZone;
    /// <summary>The place it will occupy when dropped (screen coordinates). An empty rectangle when inserting into a tab
/// strip.</summary>
    Preview: TRect;
    /// <summary>Marker line when inserting into a tab strip (screen coordinates). Otherwise an empty rectangle.</summary>
    Marker: TRect;
    /// <summary>Group body over which to show the guides (screen coordinates). An empty rectangle if none.</summary>
    GuideBody: TRect;
  end;

  /// <summary>One monitor (for the layout document and restore computations).</summary>
  TWsMonitor = record
    /// <summary>Device name (<c>\\.\DISPLAY1</c>).</summary>
    Id: string;
    /// <summary>Work area (excluding the taskbar, screen coordinates).</summary>
    Work: TRect;
    /// <summary>Scale (96 = 100%).</summary>
    Dpi: Integer;
    /// <summary>Whether it is the primary monitor.</summary>
    Primary: Boolean;
    /// <summary>Creates the data.</summary>
    class function Make(const AId: string; const AWork: TRect; ADpi: Integer; APrimary: Boolean = False): TWsMonitor; static;
  end;

  /// <summary>One screen of the layout document.</summary>
  TWsScreenEntry = record
    /// <summary>Tab key of the layout tree.</summary>
    Key: string;
    /// <summary>Screen code.</summary>
    Code: string;
    /// <summary>Menu ID that opened the screen. Empty if opened directly by code.</summary>
    MenuId: string;
    /// <summary>State the screen gave (<c>IScreenState</c>). Empty if none.</summary>
    State: string;
  end;

  /// <summary>One host of the layout document.</summary>
  TWsHostEntry = record
    /// <summary>Host ID at the time of saving (it gets a new ID when restored).</summary>
    Id: Integer;
    /// <summary>Whether it is the main shell form. The main window position is handled by the form's <c>PositionKey</c>
/// and is not written in the document.</summary>
    Main: Boolean;
    /// <summary>Device name of the monitor it was on.</summary>
    Monitor: string;
    /// <summary>96dpi logical values [left, top, width, height] measured from the top left of the monitor work area:
/// <c>Right</c> and <c>Bottom</c> are width and height.</summary>
    Rect: TRect;
    /// <summary>Whether it was maximized.</summary>
    Maximized: Boolean;
    /// <summary>Layout tree JSON (<c>TLayoutTree.ToJson</c>).</summary>
    Tree: string;
  end;

  /// <summary>Workspace layout document.</summary>
  TWorkspaceDocument = class
  strict private
    FHosts: TList<TWsHostEntry>;
    FMonitors: TList<TWsMonitor>;
    FScreens: TList<TWsScreenEntry>;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Empties everything.</summary>
    procedure Clear;
    /// <summary>Finds a screen by key.</summary>
    function  FindScreen(const AKey: string; out AEntry: TWsScreenEntry): Boolean;
    /// <summary>Writes as JSON.</summary>
    function  ToJson: string;
    /// <summary>
    ///   Reads JSON. If the syntax or shape is wrong or the version is newer than this shell, leaves it empty and
    ///   returns False. If one host is wrong, only that host is skipped.
    /// </summary>
    function  FromJson(const AJson: string): Boolean;

    /// <summary>Hosts (the main one first).</summary>
    property Hosts: TList<TWsHostEntry> read FHosts;
    /// <summary>Monitors at the time of saving.</summary>
    property Monitors: TList<TWsMonitor> read FMonitors;
    /// <summary>Screens.</summary>
    property Screens: TList<TWsScreenEntry> read FScreens;
  end;

/// <summary>
///   Determines the drop place from the cursor position: the pure function of guide judgment.
/// </summary>
/// <param name="AHostId">Host under the cursor (found in window order). If 0, over no host.</param>
/// <param name="AGroups">Groups of that host.</param>
/// <param name="AActiveGroupId">Active group of that host (when dropping on a place that is not a group, over the
/// chrome).</param>
/// <param name="APoint">Cursor (screen coordinates).</param>
/// <param name="AGuideZone">The cell if the cursor is over a guide diamond cell, otherwise <c>sdzNone</c> (then decided
/// by the body strip).</param>
/// <param name="ASplitAllowed">Whether splitting is allowed (<c>wsmSplit</c>). If not, edges count as center.</param>
/// <param name="AMarkerWidth">Thickness of the tab strip marker line (px).</param>
/// <param name="ANewHostSize">Size when putting into a new host (size of the original group).</param>
/// <param name="AWorkAreas">Monitor work areas (the primary monitor is [0]). Corrects the position of a new
/// host.</param>
function WorkspaceResolveDrop(AHostId: Integer; const AGroups: TArray<TWsGroupGeometry>; AActiveGroupId: Integer;
  const APoint: TPoint; AGuideZone: TLayoutDropZone; ASplitAllowed: Boolean; AMarkerWidth: Integer;
  const ANewHostSize: TSize; const AWorkAreas: TArray<TRect>): TWsDropTarget;

/// <summary>Tab number to insert at the cursor position in the tab strip: the number of tab centers the cursor has
/// passed.</summary>
function WorkspaceTabInsertIndex(const ATabs: TArray<TRect>; const APoint: TPoint): Integer;

/// <summary>Converts a screen coordinate rectangle to logical values of the monitor (from the top left of the work
/// area, [left, top, width, height]).</summary>
function WorkspaceToLogical(const AScreenRect: TRect; const AMonitor: TWsMonitor): TRect;

/// <summary>Number of the monitor the rectangle overlaps most. The primary monitor if it overlaps none, -1 if the list
/// is empty.</summary>
function WorkspaceMonitorOf(const AMonitors: TArray<TWsMonitor>; const AScreenRect: TRect): Integer;

/// <summary>
///   Where to put a saved host in the current monitor configuration: if the same device exists, scaled up with that
///   monitor's current scale; otherwise put on the primary monitor; finally corrected with <c>FitPlacement</c>.
/// </summary>
function WorkspacePlaceHost(const AEntry: TWsHostEntry; const AMonitors: TArray<TWsMonitor>): TShellWindowPlacement;

/// <summary>Work areas of the monitors (the primary monitor is [0]).</summary>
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
