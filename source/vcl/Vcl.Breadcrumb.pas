/// <summary>
///   브레드크럼(경로 내비게이션) 컨트롤. 항목을 구분자로 이어 표시하고 클릭을 처리합니다.
/// </summary>
unit Vcl.Breadcrumb;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.ImgList,
  Vcl.Themes,
  Vcl.UIAProvider;
{$ENDREGION}

type
  TBreadcrumb = class;

  /// <summary>
  ///   브레드크럼 항목
  /// </summary>
  TBreadcrumbItem = class(TCollectionItem)
  private
    FCaption: string;
    FIconName: string;
    FImageIndex: Integer;
    FKey: string;
    FTag: NativeInt;

    procedure SetCaption(const AValue: string);
    procedure SetIconName(const AValue: string);
    procedure SetImageIndex(AValue: Integer);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
  published
    /// <summary>
    ///   표시 텍스트
    /// </summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>
    ///   왼쪽 SVG 아이콘 이름. ImageIndex 가 유효하면 그쪽이 우선.
    /// </summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>TBreadcrumb.Images 의 아이콘 인덱스. -1(기본)이면 IconName 을 쓴다.</summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    /// <summary>
    ///   이 항목이 가리키는 <b>경로 조각</b>(라우트 세그먼트). <see cref="TBreadcrumb.Path"/>
    ///   로 채우면 자동으로 설정됩니다.
    /// </summary>
    property Key: string read FKey write FKey;
    /// <summary>
    ///   사용자 정의 태그
    /// </summary>
    property Tag: NativeInt read FTag write FTag default 0;
  end;

  /// <summary>
  ///   브레드크럼 항목 컬렉션
  /// </summary>
  TBreadcrumbItems = class(TControlOwnedCollection)
  private
    function GetItem(AIndex: Integer): TBreadcrumbItem;
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>
    ///   항목을 추가합니다.
    /// </summary>
    function Add(const ACaption: string; const AIconName: string = ''): TBreadcrumbItem;

    /// <summary>인덱스로 경로 조각에 접근합니다.</summary>
    property Items[AIndex: Integer]: TBreadcrumbItem read GetItem; default;
  end;

  /// <summary>
  ///   항목 클릭 이벤트
  /// </summary>
  TBreadcrumbClickEvent = procedure(ASender: TObject; AIndex: Integer;
    AItem: TBreadcrumbItem) of object;

  /// <summary>
  ///   경로 조각의 <b>표시 이름</b>을 호스트가 정합니다(라우트 id → 사람이 읽는 이름).
  /// </summary>
  /// <param name="ASender">브레드크럼.</param>
  /// <param name="AKey">이 조각까지의 <b>누적 경로</b>(예: <c>home/settings</c>).</param>
  /// <param name="ASegment">이 조각 자체(예: <c>settings</c>).</param>
  /// <param name="ACaption">표시할 이름. 기본값은 조각 문자열입니다.</param>
  TBreadcrumbResolveEvent = procedure(ASender: TObject; const AKey, ASegment: string;
    var ACaption: string) of object;

  /// <summary>
  ///   항목을 눌러 그 경로로 이동할 때 발생합니다.
  /// </summary>
  /// <param name="ASender">브레드크럼.</param>
  /// <param name="APath">누적 경로(그 항목까지).</param>
  TBreadcrumbNavigateEvent = procedure(ASender: TObject; const APath: string) of object;

  /// <summary>
  ///   테마 적용 브레드크럼. 마지막 항목은 현재 위치로 강조되며 클릭 시 OnItemClick 발생.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TBreadcrumb = class(TCustomControl, IAccessibleControl)
  private
    FFocusIndex: Integer;
    FHoverIndex: Integer;
    FImagesLink: TImageListLink;
    FItems: TBreadcrumbItems;
    FPath: string;
    FPathDelimiter: Char;

    FOnNavigate: TBreadcrumbNavigateEvent;
    FOnResolveCaption: TBreadcrumbResolveEvent;

    FOnItemClick: TBreadcrumbClickEvent;

    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    function  GetImages: TImageList;
    function  IndexAtX(AX: Integer): Integer;
    /// <summary>항목별 클라이언트 좌표 사각형. 인덱스는 <c>Items</c> 와 같다.</summary>
    /// <returns>항목 수만큼의 사각형. 항목이 없거나 D2D 를 못 열면 빈 배열.</returns>
    /// <remarks>
    ///   주의: 가로 배치 계산은 <b>여기 한 곳</b>에만 둔다. <c>Paint</c> 와 <c>IndexAtX</c> 가
    ///   같은 누적식을 각자 갖고 있었고 UIA 요소까지 내려면 세 벌이 될 참이었다.
    ///   한쪽만 고치면 <b>그려진 자리와 클릭 판정이 어긋나는데 빌드는 통과한다</b>.
    ///   <para>D2D 텍스트 측정이 필요해 <c>BeginD2DPaint</c> 를 연다 — 메인 스레드 전용.</para>
    /// </remarks>
    function  ItemRects: TArray<TRect>;
    procedure ItemsChanged;
    procedure SetImages(AValue: TImageList);
    procedure SetItems(AValue: TBreadcrumbItems);
    procedure SetPath(const AValue: string);
    procedure SetPathDelimiter(AValue: Char);
    /// <summary>Path 를 조각으로 나눠 Items 를 다시 만든다.</summary>
    procedure RebuildFromPath;
    function  IsItemsStored: Boolean;
  protected
    /// <summary>디자인 중 그 점의 항목.</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    // IAccessibleControl — UIA(브레드크럼: 경로 세그먼트 Invoke) 노출.
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);

    /// <summary>세그먼트 하나를 활성화합니다(OnItemClick → OnNavigate).</summary>
    /// <param name="AIndex">세그먼트 인덱스. 범위 밖이면 아무 일도 하지 않습니다.</param>
    /// <remarks>마우스 클릭·키보드 Enter·UIA Invoke 가 <b>같은 경로</b>를 타도록 여기
    /// 한 곳에 둔다 — 경로가 갈리면 나중에 한쪽만 고쳐진다.</remarks>
    procedure DoItemActivate(AIndex: Integer); virtual;
    procedure DoEnter; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>화살표 키를 직접 받는다. 주의: DLGC_WANTALLKEYS 는 쓰지 않는다 — Tab 까지
    /// 삼켜 탭 이동이 막힌다.</summary>
    function  WantKeyDlgCode: Word; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    /// <summary>
    ///   경로 항목 목록
    /// </summary>
    /// <remarks>
    ///   setter 필수 — setter 없는 published 프로퍼티는 DFM 스트리밍 시
    ///   EReadError(SReadOnlyProperty)로 실패한다(TCollection 은 TPersistent).
    /// </remarks>
    property Items: TBreadcrumbItems read FItems write SetItems stored IsItemsStored;
    /// <summary>
    ///   <b>경로 문자열</b>. 설정하면 구분자로 나눠 <see cref="Items"/> 를 자동으로 채웁니다.
    /// </summary>
    /// <remarks>
    ///   라우팅을 쓰는 화면에서 "지금 어디" 를 한 줄로 넘기기 위한 것이다 — 화면 전환 때
    ///   <c>Path := 'home/설정/디스플레이'</c> 처럼 한 번만 대입하면 깊이가 자동으로 표시된다.
    ///   각 항목의 <c>Key</c> 에는 <b>누적 경로</b>가 들어가므로
    ///   중간을 눌러 상위로 돌아갈 수 있다(<see cref="OnNavigate"/>).
    ///
    ///   표시 이름을 라우트 id 와 다르게 하려면 <see cref="OnResolveCaption"/> 을 쓴다.
    ///   <c>Items</c> 를 직접 편집하면 이 값과 어긋날 수 있다 — 둘 중 하나만 쓰는 것을 권한다.
    /// </remarks>
    property Path: string read FPath write SetPath;
    /// <summary>경로 구분자. 기본 <c>'/'</c>.</summary>
    property PathDelimiter: Char read FPathDelimiter write SetPathDelimiter default '/';
    /// <summary>항목 ImageIndex 로 아이콘을 그릴 SVG 이미지 리스트.</summary>
    property Images: TImageList read GetImages write SetImages;

    /// <summary>
    ///   항목 클릭 시 발생
    /// </summary>
    property OnItemClick: TBreadcrumbClickEvent read FOnItemClick write FOnItemClick;
    /// <summary>
    ///   항목을 눌렀을 때 그 항목까지의 <b>누적 경로</b>와 함께 발생합니다.
    /// </summary>
    property OnNavigate: TBreadcrumbNavigateEvent read FOnNavigate write FOnNavigate;
    /// <summary>
    ///   경로 조각의 표시 이름을 정합니다(<see cref="Path"/> 로 채울 때만 호출).
    /// </summary>
    property OnResolveCaption: TBreadcrumbResolveEvent read FOnResolveCaption write FOnResolveCaption;
  end;

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections,
  System.StrUtils,
  Winapi.Windows,
  Vcl.Color,
  Vcl.Style,
  Vcl.Svg;
{$ENDREGION}

const
  CPadH = 8;
  CIconSize = 14;
  CIconGap = 5;
  CSepSize = 12;
  CSepGap = 4;

{$REGION 'TBreadcrumbItem'}

constructor TBreadcrumbItem.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);
  FImageIndex := -1;
end;

function TBreadcrumbItem.GetDisplayName: string;
begin
  if FCaption <> '' then
    Result := FCaption
  else
    Result := inherited GetDisplayName;
end;

procedure TBreadcrumbItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TBreadcrumbItem.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);
  end;
end;

procedure TBreadcrumbItem.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;
    Changed(False);
  end;
end;

{$ENDREGION}

{$REGION 'TBreadcrumbItems'}

function TBreadcrumbItems.Add(const ACaption: string; const AIconName: string): TBreadcrumbItem;
begin
  Result := TBreadcrumbItem(inherited Add);
  Result.FCaption := ACaption;
  Result.FIconName := AIconName;
  Changed;
end;

function TBreadcrumbItems.GetItem(AIndex: Integer): TBreadcrumbItem;
begin
  Result := TBreadcrumbItem(inherited Items[AIndex]);
end;

procedure TBreadcrumbItems.Update(AItem: TCollectionItem);
begin
  inherited;

  if GetOwner is TBreadcrumb then
    TBreadcrumb(GetOwner).ItemsChanged;
end;

{$ENDREGION}

{$REGION 'TBreadcrumb'}

function TBreadcrumb.IsItemsStored: Boolean;
begin
  Result := Items.Count > 0;
end;

constructor TBreadcrumb.Create(AOwner: TComponent);
begin
  inherited;

  { 세그먼트가 오너드로우라 자식 컨트롤이 없다 — 켜지 않으면 키보드로 경로를 되짚을
    방법이 없다. }
  TabStop := True;

  FFocusIndex := -1;
  FHoverIndex := -1;
  FItems := TBreadcrumbItems.Create(Self, TBreadcrumbItem);
  FImagesLink := TImageListLink.Create(Self);
  FPathDelimiter := '/';
  Width := 320;
  Height := 26;
end;

destructor TBreadcrumb.Destroy;
begin
  FItems.Free;
  FreeAndNil(FImagesLink);

  inherited;
end;

function TBreadcrumb.GetImages: TImageList;
begin
  Result := FImagesLink.Images;
end;

procedure TBreadcrumb.SetImages(AValue: TImageList);
begin
  FImagesLink.Images := AValue;
end;

procedure TBreadcrumb.SetPath(const AValue: string);
begin
  if FPath = AValue then
  begin
    Exit;
  end;

  FPath := AValue;
  RebuildFromPath;
end;

procedure TBreadcrumb.SetPathDelimiter(AValue: Char);
begin
  if FPathDelimiter = AValue then
  begin
    Exit;
  end;

  FPathDelimiter := AValue;
  if FPath <> '' then
  begin
    RebuildFromPath;
  end;
end;

procedure TBreadcrumb.RebuildFromPath;
begin
  FItems.BeginUpdate;
  try
    FItems.Clear;

    var LAccum := '';
    for var LSegment in SplitString(FPath, FPathDelimiter) do
    begin
      { 앞뒤·중복 구분자로 생기는 빈 조각은 버린다('/a//b/' → a, b). }
      if LSegment = '' then
      begin
        Continue;
      end;

      if LAccum = '' then
      begin
        LAccum := LSegment;
      end
      else
      begin
        LAccum := LAccum + FPathDelimiter + LSegment;
      end;

      var LCaption := LSegment;
      if Assigned(FOnResolveCaption) then
      begin
        FOnResolveCaption(Self, LAccum, LSegment, LCaption);
      end;

      var LItem := FItems.Add(LCaption);
      LItem.Key := LAccum;
    end;
  finally
    FItems.EndUpdate;
  end;

  Invalidate;
end;

procedure TBreadcrumb.SetItems(AValue: TBreadcrumbItems);
begin
  FItems.Assign(AValue);
end;

procedure TBreadcrumb.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if Assigned(FImagesLink) then
  begin
    FImagesLink.HandleNotification(AComponent, AOperation);
  end;
end;

procedure TBreadcrumb.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FHoverIndex >= 0 then
  begin
    FHoverIndex := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;
end;

function TBreadcrumb.ItemRects: TArray<TRect>;
begin
  Result := nil;
  if FItems.Count = 0 then
  begin
    Exit;
  end;

  if not BeginD2DPaint then
  begin
    Exit;
  end;

  try
    D2D.SetFont(Font.Name, Font.Size);

    SetLength(Result, FItems.Count);
    var LX := Sc(CPadH);
    for var I := 0 to FItems.Count - 1 do
    begin
      var LItem := FItems[I];
      var LW := D2D.TextWidth(LItem.Caption);
      { Paint 의 ItemIcon(Images, ImageIndex, IconName) 판정과 동일 기준 }
      if Assigned(ItemIcon(FImagesLink.Images, LItem.ImageIndex, LItem.IconName)) then
      begin
        Inc(LW, Sc(CIconSize) + Sc(CIconGap));
      end;

      Result[I] := Rect(LX, 0, LX + LW, Height);
      Inc(LX, LW + Sc(CSepGap) + Sc(CSepSize) + Sc(CSepGap));
    end;
  finally
    D2D.EndDraw;
  end;
end;

function TBreadcrumb.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := nil;

  var LIdx := IndexAtX(AX);
  if (LIdx >= 0) and (LIdx < FItems.Count) then
  begin
    Result := FItems[LIdx];
  end;
end;

function TBreadcrumb.IndexAtX(AX: Integer): Integer;
begin
  Result := -1;

  { 배치 계산은 ItemRects 한 곳 — 그려진 자리와 클릭 판정이 갈리지 않는다. }
  var LRects := ItemRects;
  for var I := 0 to High(LRects) do
  begin
    if (AX >= LRects[I].Left) and (AX < LRects[I].Right) then
    begin
      Exit(I);
    end;
  end;
end;

procedure TBreadcrumb.ItemsChanged;
begin
  FFocusIndex := -1;
  FHoverIndex := -1;
  Invalidate;
end;

procedure TBreadcrumb.DoItemActivate(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  if Assigned(FOnItemClick) then
  begin
    FOnItemClick(Self, AIndex, FItems[AIndex]);
  end;

  { 경로 이동 — Key 가 비어 있으면(Items 를 직접 채운 경우) 발생시키지 않는다. }
  if Assigned(FOnNavigate) and (FItems[AIndex].Key <> '') then
  begin
    FOnNavigate(Self, FItems[AIndex].Key);
  end;
end;

procedure TBreadcrumb.DoEnter;
begin
  inherited;

  { 포커스를 받은 순간 커서가 보여야 한다 — 화살표를 눌러야 나타나면 Enter 가 어디로
    가는지 알 수 없다. }
  if (FFocusIndex < 0) and (FItems.Count > 0) then
  begin
    FFocusIndex := 0;
  end;
end;

function TBreadcrumb.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

procedure TBreadcrumb.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if not Enabled or (FItems.Count = 0) then
  begin
    Exit;
  end;

  if (AKey = VK_RETURN) or (AKey = VK_SPACE) then
  begin
    DoItemActivate(FFocusIndex);
    AKey := 0;

    Exit;
  end;

  if AKey = VK_HOME then
  begin
    FFocusIndex := 0;
    Invalidate;
    AKey := 0;

    Exit;
  end;

  if AKey = VK_END then
  begin
    FFocusIndex := FItems.Count - 1;
    Invalidate;
    AKey := 0;

    Exit;
  end;

  var LDelta: Integer;
  if AKey = VK_LEFT then
  begin
    LDelta := -1;
  end
  else
  if AKey = VK_RIGHT then
  begin
    LDelta := 1;
  end
  else
  begin
    Exit;
  end;

  { 커서가 아직 없으면 진행 방향의 첫 자리에서 출발한다. }
  var LNext := FFocusIndex;
  if LNext < 0 then
  begin
    LNext := -LDelta;
  end;

  FFocusIndex := (LNext + LDelta + FItems.Count) mod FItems.Count;
  Invalidate;
  AKey := 0;
end;

procedure TBreadcrumb.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if AButton = mbLeft then
  begin
    var LIdx := IndexAtX(AX);
    if LIdx >= 0 then
    begin
      { 마우스로 만진 항목이 곧 키보드 커서 — 이어서 화살표를 눌렀을 때 엉뚱한 자리에서
        출발하지 않는다. }
      FFocusIndex := LIdx;
      DoItemActivate(LIdx);
    end;
  end;

  inherited;
end;

procedure TBreadcrumb.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  var LIdx := IndexAtX(AX);

  { 마지막(현재) 항목은 호버 강조하지 않는다. }
  if LIdx = FItems.Count - 1 then
    LIdx := -1;

  if LIdx <> FHoverIndex then
  begin
    FHoverIndex := LIdx;
    ChangeHotPart(LIdx);   { 항목 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;
  end;

  inherited;
end;

procedure TBreadcrumb.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 핫패스 — 활성(마지막 항목)/비활성 스타일은 루프 밖에서 각 1회만 해석. }
  var LStyleNormal := ResolvedStyle(ssNormal);
  var LStyleSelected := ResolvedStyle(ssSelected);

  { 배경 box — 미지정 시 기존 Theme('bg') 폴백 = 회귀 0 }
  var LBgCol: TColor;
  if ResolveStyleColor(LStyleNormal.Bg, Theme('bg'), LBgCol) then
  begin
    D2D.Clear(LBgCol);
  end;

  D2D.SetFont(Font.Name, Font.Size);

  var LX := Sc(CPadH);
  for var I := 0 to FItems.Count - 1 do
  begin
    var LItem := FItems[I];
    var LIsLast := I = FItems.Count - 1;

    var LFg := Theme('text.secondary');
    if LIsLast then
      LFg := Theme('text')
    else
    begin
      { 글자색이 진행률만큼 강조색으로 물든다. }
      LFg := BlendPartColor(LFg, Theme('accent'), PartHoverAlpha(I));
    end;

    { 활성(마지막) 항목은 ssSelected, 그 외는 ssNormal 텍스트색 적용(미지정 시 위 폴백 = 회귀 0) }
    if LIsLast then
    begin
      var LSelFg: TColor;
      if ResolveStyleColor(LStyleSelected.Fg, LFg, LSelFg) then
      begin
        LFg := LSelFg;
      end;
    end
    else
    begin
      var LNormFg: TColor;
      if ResolveStyleColor(LStyleNormal.Fg, LFg, LNormFg) then
      begin
        LFg := LNormFg;
      end;
    end;

    var LItemLeft := LX;
    var LTextX := LX;

    { 아이콘 — Images/ImageIndex 우선, 미지정 시 IconName(레지스트리) }
    var LIcon := ItemIcon(FImagesLink.Images, LItem.ImageIndex, LItem.IconName);
    if LIcon <> nil then
    begin
      LIcon.Draw(D2D, LTextX, (Height - Sc(CIconSize)) div 2, Sc(CIconSize), LFg);
      Inc(LTextX, Sc(CIconSize) + Sc(CIconGap));
    end;

    var LTextW := D2D.TextWidth(LItem.Caption);
    D2D.DrawTextRect(Rect(LTextX, 0, LTextX + LTextW, Height), LItem.Caption,
      taLeftJustify, LFg, 1.0, 0);

    Inc(LX, (LTextX - LX) + LTextW);

    { 키보드 커서 — 마우스 호버("가리키는 중")와 뜻이 다르다. 여기는 "Enter 를 누르면
      이 경로로 이동한다" 이므로 Focused 일 때만 그린다. }
    if Focused and Enabled and (I = FFocusIndex) then
    begin
      D2D.DrawFocusRect(Rect(LItemLeft - Sc(2), Sc(2), LX + Sc(2), Height - Sc(2)), LFg, 0.55);
    end;

    { 구분자(chevron) — 마지막 제외 }
    if not LIsLast then
    begin
      var LSep := SvgIcons.Get('chevron-right');
      if LSep <> nil then
        LSep.Draw(D2D, LX + Sc(CSepGap), (Height - Sc(CSepSize)) div 2, Sc(CSepSize),
          Theme('text.disabled'));

      Inc(LX, Sc(CSepGap) + Sc(CSepSize) + Sc(CSepGap));
    end;
  end;
end;

{$ENDREGION}

{$REGION 'TBreadcrumb UIA'}

function TBreadcrumb.UIARole: TUIARole;
begin
  // 브레드크럼은 표준 UIA ControlType 이 없어 Custom 으로 노출한다.
  Result := urCustom;
end;

function TBreadcrumb.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TBreadcrumb.UIAValue: string;
begin
  // 브레드크럼 루트는 단일 Value 를 갖지 않는다.
  Result := '';
end;

function TBreadcrumb.UIAPatterns: TUIAPatterns;
begin
  // 루트 자체는 패턴 없음(세그먼트 항목이 Invoke 를 노출).
  Result := [];
end;

function TBreadcrumb.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TBreadcrumb.UIAInvoke;
begin
  // 루트는 Invoke 대상 아님(no-op).
end;

function TBreadcrumb.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TBreadcrumb.UIAToggle;
begin
  // no-op.
end;

function TBreadcrumb.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TBreadcrumb.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TBreadcrumb.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 값복사 스냅샷을 반환한다.
  Result := nil;
  if FItems.Count = 0 then
  begin
    Exit;
  end;

  var LRects := ItemRects;

  LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to FItems.Count - 1 do
    begin
      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urButton;
      LElement.Name := FItems[I].Caption;
      LElement.Value := '';

      { 세그먼트 사각형 — ItemRects(그리기·클릭과 같은 계산)에서 온다.
        주의: 빈 사각형을 내면 자동화가 요소를 찾아도 <b>가리킬 자리가 없다</b>.
        측정 비용은 클릭 때마다 어차피 치르는 것이라 아끼지 않는다. }
      if I <= High(LRects) then
      begin
        var LTopLeft := ClientToScreen(LRects[I].TopLeft);
        var LBotRight := ClientToScreen(LRects[I].BottomRight);
        LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      end;

      LElement.Patterns := [upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := False;
      LElement.Enabled := Enabled;
      LElement.Level := -1;
      LElement.ParentId := -1;

      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TBreadcrumb.UIAElementInvoke(const AId: Integer);
begin
  // 세그먼트 활성화 = 해당 경로로 이동. 마우스·키보드와 같은 경로(DoItemActivate).
  DoItemActivate(AId);
end;

procedure TBreadcrumb.UIAElementSelect(const AId: Integer);
begin
  // 세그먼트는 선택 개념 없음(no-op).
end;

procedure TBreadcrumb.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 세그먼트는 확장/축소 개념 없음(no-op).
end;

function TBreadcrumb.UIASelected: Boolean;
begin
  // 루트는 선택 항목형 컨트롤 아님.
  Result := False;
end;

procedure TBreadcrumb.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TBreadcrumb.UIAElementToggle(const AId: Integer);
begin
  // 세그먼트는 체크 토글 개념 없음(no-op).
end;

function TBreadcrumb.UIARange: TUIARange;
begin
  // RangeValue 패턴 미지원 — 기본값 반환.
  Result := Default(TUIARange);
end;

procedure TBreadcrumb.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TBreadcrumb.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원.
  Result := False;
end;

procedure TBreadcrumb.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

end.
