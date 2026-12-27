/// <summary>
///   TTagEdit — 입력한 문구를 알약(태그)으로 쌓아 두는 입력 컨트롤.
///   메일 수신자·검색 필터·분류 라벨처럼 "여러 개를 골라 담는" 입력에 씁니다.
/// </summary>
unit Vcl.TagEdit;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.Base.Controls,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Edit,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>태그가 추가·삭제될 때 발생합니다.</summary>
  /// <param name="ASender">이벤트를 발생시킨 컨트롤.</param>
  /// <param name="ATag">추가되거나 삭제된 태그 문구.</param>
  TTagEvent = procedure(ASender: TObject; const ATag: string) of object;

  /// <summary>
  ///   태그를 추가하기 직전에 발생합니다. <paramref name="AAllow"/> 를 False 로 두면 막습니다.
  /// </summary>
  /// <param name="ATag">추가하려는 문구. 앞뒤 공백은 이미 제거된 상태입니다.</param>
  /// <param name="AAllow">False 로 두면 추가하지 않습니다(기본 True).</param>
  TTagAllowEvent = procedure(ASender: TObject; const ATag: string; var AAllow: Boolean) of object;

  /// <summary>
  ///   문구를 알약(태그)으로 쌓는 입력 컨트롤.
  ///
  ///   글자를 치고 <c>Enter</c> 나 구분 문자(<see cref="Delimiters"/>)를 누르면 태그가 되고,
  ///   빈 입력에서 <c>Backspace</c> 를 누르면 마지막 태그가 지워집니다. 태그의 × 를 눌러
  ///   개별 삭제할 수도 있습니다.
  /// </summary>
  /// <remarks>
  ///   주의: 입력부는 <b>실제 편집 컨트롤</b>(<see cref="TEdit"/>)을 얹어 씁니다. 키 입력을 직접
  ///   받아 처리하면 <b>한글 조합(IME)</b> 이 깨집니다 — 조합 중인 글자는 아직 문자가 아니기
  ///   때문입니다. 이 컨트롤이 창 하나를 더 만드는 이유가 이것입니다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TTagEdit = class(TCustomControl, IAccessibleControl)
  private
    FAllowDuplicates: Boolean;
    FDelimiters: string;
    FEdit: TEdit;
    FHoverClose: Integer;
    FLayoutDirty: Boolean;
    FMaxTags: Integer;
    FClosePadding: Integer;
    FReadOnly: Boolean;
    FTagBounds: TList<TRect>;   // 태그별 화면 사각형 — 렌더에서 채우고 히트테스트가 읽는다
    FTags: TStringList;
    { UIA 값 변경 통지의 직전 값 — 같은 값을 되풀이해 보내지 않기 위한 기준선. }
    FUIAValueLast: string;

    FOnTagAdded: TTagEvent;
    FOnTagClick: TTagEvent;
    FOnTagRemoved: TTagEvent;
    FOnTagsChanged: TNotifyEvent;
    FOnTagAdding: TTagAllowEvent;

    function  CloseRectOf(const ATagRect: TRect): TRect;
    procedure EditKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
    procedure EditKeyPress(ASender: TObject; var AKey: Char);
    procedure EditExit(ASender: TObject);
    function  GetTagCount: Integer;
    function  GetTag(AIndex: Integer): string;
    procedure EnsureLayout;
    procedure LayoutTags;
    procedure SetClosePadding(AValue: Integer);
    procedure SetReadOnly(AValue: Boolean);
    procedure SetTags(AValue: TStringList);
    procedure TagsChanged(ASender: TObject);
    /// <summary>보기 전용 여부로 호스트의 탭 스톱을 정한다(<see cref="SetReadOnly"/> 주석 참조).</summary>
    procedure UpdateTabStop;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    function  IsDelimitersStored: Boolean;
    procedure EditChange(ASender: TObject);
  protected
    /// <summary>아직 태그가 되지 않은 글자를 사용자가 고칠 때마다 온다.</summary>
    procedure TextTyped; virtual;
    /// <summary>아직 태그가 되지 않은 글자.</summary>
    function  PendingText: string;
    /// <summary>아직 태그가 되지 않은 글자를 버린다.</summary>
    procedure DropPending;
    /// <summary><c>.dfm</c> 로드가 끝난 뒤 탭 스톱을 한 번에 정한다.</summary>
    /// <remarks>
    ///   주의: <b>세터에서 정하면 스트리밍 순서에 값이 좌우된다.</b> <c>TabStop</c> 은 조상
    ///   (<c>TCustomControl</c>)에, <c>ReadOnly</c> 는 여기에 선언돼 있어 <c>.dfm</c> 에는
    ///   대개 <c>TabStop</c> 이 <b>먼저</b> 쓰인다 — 뒤이어 도는 <c>SetReadOnly</c> 가
    ///   디자이너에서 지정한 값을 조용히 덮는다. 로드 중에는 계산을 미루고 여기서 한 번만
    ///   하면 프로퍼티가 어떤 순서로 들어오든 결과가 같다.
    /// </remarks>
    procedure Loaded; override;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure DoTagsChanged; virtual;
    /// <summary>글꼴이 바뀌어 <b>글자 폭이 달라졌을 때</b> 태그 배치를 다시 잡는다.</summary>
    /// <remarks>
    ///   주의: 태그 상자의 폭은 글자를 <b>재서</b> 잡는다(<c>LayoutTags</c>). 조상의 기본
    ///   구현은 다시 그리기만 하므로, 이 훅이 없으면 글꼴을 바꿔도 상자는 옛 폭 그대로다.
    ///   주의: <c>LayoutTags</c> 는 캔버스가 아직 없으면 <c>FLayoutDirty</c> 로 미루므로
    ///   생성 중에 불려도 안전하다(<c>CM_FONTCHANGED</c> 는 <b>생성 중에도</b> 뜬다).
    /// </remarks>
    procedure MetricsChanged; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;

    // IAccessibleControl — 태그 목록을 값으로 노출하고, 태그 하나하나를 요소로 준다.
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
    { 글자가 있으면 Enter 는 이 칸의 일(태그 확정)이다 — 비었으면 폼의 기본 단추로 간다. }
    function  TakesChildKey(AFrom: Vcl.Base.Controls.TControl; AKey: Word; AShift: TShiftState): Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>치던 글을 태그로 확정한다. False 면 태그가 되지 못한 글(중복 등)이 남았다.</summary>
    function  FinishEdit: Boolean; override;

    /// <summary>
    ///   태그를 추가합니다. 앞뒤 공백은 제거되며, 빈 문구·중복(<see cref="AllowDuplicates"/>
    ///   가 False 일 때)·개수 초과는 조용히 무시됩니다.
    /// </summary>
    /// <param name="ATag">추가할 문구.</param>
    /// <returns>실제로 추가됐으면 True.</returns>
    function  AddTag(const ATag: string): Boolean;

    /// <summary>모든 태그를 지웁니다.</summary>
    procedure ClearTags;

    /// <summary>입력 중인 글자를 태그로 확정합니다(<c>Enter</c> 와 같은 동작).</summary>
    procedure CommitPending;

    /// <summary>같은 문구의 태그를 지웁니다.</summary>
    /// <returns>지웠으면 True.</returns>
    function  RemoveTag(const ATag: string): Boolean;

    /// <summary>인덱스로 태그를 지웁니다.</summary>
    procedure DeleteTag(AIndex: Integer);

    /// <summary>현재 태그 개수.</summary>
    property TagCount: Integer read GetTagCount;

    /// <summary>인덱스로 태그 문구를 읽습니다.</summary>
    property TagItems[AIndex: Integer]: string read GetTag;
  published
    /// <summary>
    ///   같은 문구를 여러 번 담을 수 있는지 여부(기본 False). 끄면 중복 입력이 무시됩니다.
    /// </summary>
    property AllowDuplicates: Boolean read FAllowDuplicates write FAllowDuplicates default False;

    /// <summary>
    ///   삭제(×) 버튼과 알약 오른쪽 끝 사이 여백(96DPI 논리 px, 기본 4).
    /// </summary>
    /// <remarks>
    ///   주의: 0 이면 × 가 알약 오른쪽 변에 <b>딱 붙어</b> 테두리와 글리프가 맞닿고, 눌러야 할
    ///   곳이 좁아 보인다.
    /// </remarks>
    property ClosePadding: Integer read FClosePadding write SetClosePadding default 4;

    /// <summary>
    ///   태그를 끊는 문자들. 기본은 쉼표(<c>,</c>)와 세미콜론(<c>;</c>) 입니다.
    ///   여기 든 문자를 입력하면 그 즉시 태그로 확정됩니다.
    /// </summary>
    property Delimiters: string read FDelimiters write FDelimiters stored IsDelimitersStored;

    /// <summary>
    ///   담을 수 있는 최대 개수. 0(기본)이면 제한이 없습니다.
    /// </summary>
    property MaxTags: Integer read FMaxTags write FMaxTags default 0;

    /// <summary>
    ///   True 면 입력·삭제를 막고 보기 전용이 됩니다(태그의 × 도 사라집니다).
    /// </summary>
    property ReadOnly: Boolean read FReadOnly write SetReadOnly default False;

    /// <summary>
    ///   현재 태그 목록. <c>.dfm</c> 에서 초기 태그를 지정할 수 있습니다.
    /// </summary>
    property Tags: TStringList read FTags write SetTags;

    /// <summary>태그가 추가된 뒤 발생합니다.</summary>
    property OnTagAdded: TTagEvent read FOnTagAdded write FOnTagAdded;

    /// <summary>태그를 추가하기 직전에 발생합니다(막을 수 있음).</summary>
    property OnTagAdding: TTagAllowEvent read FOnTagAdding write FOnTagAdding;

    /// <summary>알약의 몸(× 가 아닌 곳)을 눌렀을 때 발생합니다 — <c>ReadOnly</c> 여도 옵니다.</summary>
    /// <remarks>주의: 처리기에서 이 컨트롤을 해제하지 말 것 — <c>MouseDown</c> 안에서 불린다. 화면을 다시 지어야 하면
    ///   메시지로 미룬다.</remarks>
    property OnTagClick: TTagEvent read FOnTagClick write FOnTagClick;

    /// <summary>태그가 지워진 뒤 발생합니다.</summary>
    property OnTagRemoved: TTagEvent read FOnTagRemoved write FOnTagRemoved;

    /// <summary>목록이 어떤 식으로든 바뀌면 발생합니다.</summary>
    property OnTagsChanged: TNotifyEvent read FOnTagsChanged write FOnTagsChanged;

    property Align;
    property Anchors;
    property Enabled;
    property Font;
    property Height;
    property TabOrder;
    property TabStop;
    property Visible;
    property Width;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.Style,
  Vcl.UIAutomation,   { UIA_ValueValuePropertyId }
  Vcl.Themes;
{$ENDREGION}

const
  { 96DPI 논리값 — 사용 시점에 CurrentPPI 로 스케일한다. }
  TAG_PAD_H     = 8;    // 알약 좌우 안쪽 여백
  TAG_GAP       = 4;    // 알약 사이 간격
  TAG_HEIGHT    = 22;
  TAG_CLOSE_W   = 14;   // × 영역 폭
  TAG_CLOSE_PAD = 4;    // × 와 알약 오른쪽 끝 사이 여백(ClosePadding 기본값)
  TAG_MARGIN    = 4;    // 컨트롤 안쪽 여백
  TAG_EDIT_MIN  = 60;   // 입력부 최소 폭 — 이보다 좁으면 다음 줄로 내린다

{$REGION 'TTagEdit'}

function TTagEdit.IsDelimitersStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FDelimiters = ',;');
end;

constructor TTagEdit.Create(AOwner: TComponent);
begin
  inherited;

  FTags := TStringList.Create;
  FTags.OnChange := TagsChanged;
  FTagBounds := TList<TRect>.Create;
  FDelimiters := ',;';
  FClosePadding := TAG_CLOSE_PAD;
  FHoverClose := -1;

  Width := 260;
  Height := 32;

  { 주의: Create 직후 Parent 를 먼저 지정한다 — 핸들이 필요한 호출이 그 뒤에 온다. }
  FEdit := TEdit.Create(Self);
  FEdit.Parent := Self;
  FEdit.BorderLine := blsNone;
  FEdit.OnKeyDown := EditKeyDown;
  FEdit.OnKeyPress := EditKeyPress;
  FEdit.OnExit := EditExit;
  FEdit.OnChange := EditChange;

  LayoutTags;
end;

destructor TTagEdit.Destroy;
begin
  { 주의: OnChange 를 먼저 끊는다. 해제 중에 알림이 돌면 이미 사라진 필드를 만진다. }
  FTags.OnChange := nil;
  FreeAndNil(FTags);
  FreeAndNil(FTagBounds);

  inherited;
end;

function TTagEdit.GetTagCount: Integer;
begin
  Result := FTags.Count;
end;

function TTagEdit.GetTag(AIndex: Integer): string;
begin
  Result := FTags[AIndex];
end;

procedure TTagEdit.SetTags(AValue: TStringList);
begin
  { 주의: 참조를 갈아끼우지 않고 Assign 한다 — 대입하면 소유자가 둘이 되어 이중 해제가 난다. }
  FTags.Assign(AValue);
end;

procedure TTagEdit.TagsChanged(ASender: TObject);
begin
  LayoutTags;
  Invalidate;
  DoTagsChanged;
end;

procedure TTagEdit.DoTagsChanged;
begin
  { 주의: 태그를 넣거나 지워도 포커스는 이 컨트롤에 그대로다. }
  var LUIANew := UIAValue;
  NotifyUIAProperty(UIA_ValueValuePropertyId, FUIAValueLast, LUIANew);
  FUIAValueLast := LUIANew;

  if Assigned(FOnTagsChanged) then
  begin
    FOnTagsChanged(Self);
  end;
end;

procedure TTagEdit.SetClosePadding(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FClosePadding <> AValue then
  begin
    FClosePadding := AValue;
    FLayoutDirty := True;   { 알약 폭이 바뀐다 }
    Invalidate;
  end;
end;

procedure TTagEdit.SetReadOnly(AValue: Boolean);
begin
  if FReadOnly = AValue then
  begin
    Exit;
  end;

  FReadOnly := AValue;

  if Assigned(FEdit) then
  begin
    { 보기 전용이면 입력부를 숨긴다 — 읽기 전용 에디트를 남기면 커서가 깜빡여 오해를 준다. }
    FEdit.Visible := not FReadOnly;
  end;

  { 로드 중에는 미룬다 — Loaded 가 마지막에 한 번 정한다(그쪽 주석 참조). }
  if not (csLoading in ComponentState) then
  begin
    UpdateTabStop;
  end;

  LayoutTags;
  Invalidate;
end;

procedure TTagEdit.UpdateTabStop;
begin
  { 주의: <b>입력칸을 숨기면 키보드가 이 컨트롤에 닿을 길이 함께 사라진다.</b> 편집이 될 때는
    입력칸(TabStop=True)이 진입점이라 호스트까지 탭 스톱이면 같은 자리에 두 번 서지만,
    보기 전용에서는 그 입력칸이 없다 — 그때는 호스트가 진입점이 되어야 담긴 태그를
    훑어볼 수 있다(읽기 전용이라고 접근까지 막을 이유는 없다). }
  TabStop := FReadOnly;
end;

procedure TTagEdit.Loaded;
begin
  inherited;

  UpdateTabStop;
end;

{ × 영역은 알약 오른쪽 끝에 붙는다. 렌더와 히트테스트가 같은 함수를 쓰게 해
  둘이 어긋나지 않도록 한다. }
function TTagEdit.CloseRectOf(const ATagRect: TRect): TRect;
begin
  var LCloseW := MulDiv(TAG_CLOSE_W, CurrentPPI, 96);
  var LPad := MulDiv(FClosePadding, CurrentPPI, 96);
  Result := Rect(ATagRect.Right - LPad - LCloseW, ATagRect.Top,
    ATagRect.Right - LPad, ATagRect.Bottom);
end;

{ 알약을 왼쪽부터 흘려 배치하고, 남는 자리에 입력부를 놓는다.
  주의: 태그 사각형을 여기서 <b>한 번만</b> 계산해 FTagBounds 에 담는다. 렌더와 히트테스트가
    각자 계산하면 폰트·여백을 한쪽만 고쳤을 때 클릭 위치가 어긋난다. }
{ 배치를 미뤄 두었다가 그리기 직전에 한 번 수행한다. }
procedure TTagEdit.EnsureLayout;
begin
  if FLayoutDirty then
  begin
    LayoutTags;
  end;
end;

procedure TTagEdit.LayoutTags;
begin
  if not Assigned(FTagBounds) then
  begin
    Exit;
  end;

  { 주의: D2D 캔버스는 창이 만들어진 뒤에야 생긴다. 생성자와 .dfm 스트리밍은 그 전에 돌므로
    여기서 텍스트를 재면 nil 접근으로 죽는다(실제로 데모 프레임이 이 지점에서 터졌다).
    배치를 미뤄 두고 첫 그리기 때 처리한다. }
  if not Assigned(D2D) then
  begin
    FLayoutDirty := True;
    Exit;
  end;

  FLayoutDirty := False;
  FTagBounds.Clear;

  var LMargin := MulDiv(TAG_MARGIN, CurrentPPI, 96);
  var LPadH := MulDiv(TAG_PAD_H, CurrentPPI, 96);
  var LGap := MulDiv(TAG_GAP, CurrentPPI, 96);
  var LTagH := MulDiv(TAG_HEIGHT, CurrentPPI, 96);
  var LCloseW := MulDiv(TAG_CLOSE_W, CurrentPPI, 96);
  var LEditMin := MulDiv(TAG_EDIT_MIN, CurrentPPI, 96);

  D2D.SetFont(Font.Name, Font.Size);

  var LX := LMargin;
  var LY := LMargin;

  for var I := 0 to FTags.Count - 1 do
  begin
    var LW := D2D.TextWidth(FTags[I]) + LPadH * 2;
    if not FReadOnly then
    begin
      { × 폭 + 오른쪽 여백만큼 알약을 넓힌다 — 여백을 폭에 안 넣으면 글자를 침범한다. }
      Inc(LW, LCloseW + MulDiv(FClosePadding, CurrentPPI, 96));
    end;

    { 오른쪽 끝을 넘으면 다음 줄로. 첫 태그는 아무리 길어도 줄을 바꾸지 않는다
      (바꿔 봐야 여전히 넘치고 빈 줄만 생긴다). }
    if (LX > LMargin) and (LX + LW > ClientWidth - LMargin) then
    begin
      LX := LMargin;
      Inc(LY, LTagH + LGap);
    end;

    FTagBounds.Add(Rect(LX, LY, LX + LW, LY + LTagH));
    Inc(LX, LW + LGap);
  end;

  if not Assigned(FEdit) or not FEdit.Visible then
  begin
    Exit;
  end;

  { 남은 폭이 최소치보다 좁으면 입력부를 다음 줄로 내린다. }
  if ClientWidth - LMargin - LX < LEditMin then
  begin
    LX := LMargin;
    Inc(LY, LTagH + LGap);
  end;

  FEdit.SetBounds(LX, LY, ClientWidth - LMargin - LX, LTagH);
end;

procedure TTagEdit.Resize;
begin
  inherited;
  LayoutTags;
end;

procedure TTagEdit.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;
  // 주의: 조상이 MetricsChanged 를 거쳐 이미 한 번 잡지만, 그 시점의 CurrentPPI 가 확정인지에
  // 기대지 않고 여기서 한 번 더 잡는다. 다시 잡는 비용은 태그 몇 개 재는 것뿐이다.
  LayoutTags;
end;

procedure TTagEdit.MetricsChanged;
begin
  LayoutTags;

  inherited;
end;

function TTagEdit.AddTag(const ATag: string): Boolean;
begin
  Result := False;

  var LTag := ATag.Trim;
  if LTag = '' then
  begin
    Exit;
  end;

  if (FMaxTags > 0) and (FTags.Count >= FMaxTags) then
  begin
    Exit;
  end;

  if not FAllowDuplicates then
  begin
    { 대소문자를 무시해 비교한다 — 'Delphi' 와 'delphi' 를 다른 태그로 담으면 대개 실수다. }
    for var I := 0 to FTags.Count - 1 do
    begin
      if SameText(FTags[I], LTag) then
      begin
        Exit;
      end;
    end;
  end;

  var LAllow := True;
  if Assigned(FOnTagAdding) then
  begin
    FOnTagAdding(Self, LTag, LAllow);
  end;

  if not LAllow then
  begin
    Exit;
  end;

  FTags.Add(LTag);   // OnChange → TagsChanged → 재배치·다시 그리기
  Result := True;

  if Assigned(FOnTagAdded) then
  begin
    FOnTagAdded(Self, LTag);
  end;
end;

procedure TTagEdit.DeleteTag(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= FTags.Count) then
  begin
    Exit;
  end;

  var LTag := FTags[AIndex];
  FTags.Delete(AIndex);

  if Assigned(FOnTagRemoved) then
  begin
    FOnTagRemoved(Self, LTag);
  end;
end;

function TTagEdit.RemoveTag(const ATag: string): Boolean;
begin
  Result := False;

  for var I := 0 to FTags.Count - 1 do
  begin
    if SameText(FTags[I], ATag) then
    begin
      DeleteTag(I);
      Exit(True);
    end;
  end;
end;

procedure TTagEdit.ClearTags;
begin
  if FTags.Count = 0 then
  begin
    Exit;
  end;

  FTags.Clear;
end;

procedure TTagEdit.CommitPending;
begin
  if not Assigned(FEdit) then
  begin
    Exit;
  end;

  if AddTag(FEdit.Text) then
  begin
    FEdit.Text := '';
  end;
end;

function TTagEdit.FinishEdit: Boolean;
begin
  if not FReadOnly then
  begin
    CommitPending;
    if FEdit.Text.Trim <> '' then
    begin
      MessageBeep(MB_ICONWARNING);
      Exit(False);
    end;
  end;

  Result := inherited FinishEdit;
end;

procedure TTagEdit.EditChange(ASender: TObject);
begin
  TextTyped;
end;

procedure TTagEdit.TextTyped;
begin
end;

function TTagEdit.PendingText: string;
begin
  Result := FEdit.Text.Trim;
end;

procedure TTagEdit.DropPending;
begin
  FEdit.Text := '';
end;

procedure TTagEdit.EditExit(ASender: TObject);
begin
  { 친 글자가 태그가 되지 않은 채 남으면, 저장한 뒤에야 빠진 것을 안다. }
  if not FReadOnly and not (csDestroying in ComponentState) then
  begin
    CommitPending;
  end;
end;

function TTagEdit.TakesChildKey(AFrom: Vcl.Base.Controls.TControl; AKey: Word; AShift: TShiftState): Boolean;
begin
  Result := (AKey = VK_RETURN) and (AFrom = FEdit) and not FReadOnly and (FEdit.Text.Trim <> '');
  if Result then
  begin
    CommitPending;
  end;
end;

procedure TTagEdit.EditKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if FReadOnly then
  begin
    Exit;
  end;

  case AKey of
    VK_RETURN:
      begin
        CommitPending;
        AKey := 0;
      end;

    VK_BACK:
      begin
        { 입력이 비어 있을 때만 마지막 태그를 지운다 — 글자가 남아 있으면 평범한 지우기다. }
        if (FEdit.Text = '') and (FTags.Count > 0) then
        begin
          DeleteTag(FTags.Count - 1);
          AKey := 0;
        end;
      end;
  end;
end;

procedure TTagEdit.EditKeyPress(ASender: TObject; var AKey: Char);
begin
  if FReadOnly then
  begin
    Exit;
  end;

  { 구분 문자는 태그를 끊는 신호다 — 입력 상자에 들어가지 않도록 삼킨다. }
  if (FDelimiters <> '') and (Pos(AKey, FDelimiters) > 0) then
  begin
    CommitPending;
    AKey := #0;
  end;
end;

procedure TTagEdit.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if not FReadOnly then
  begin
    for var I := 0 to FTagBounds.Count - 1 do
    begin
      if PtInRect(CloseRectOf(FTagBounds[I]), Point(AX, AY)) then
      begin
        DeleteTag(I);
        Exit;
      end;
    end;
  end;

  { 주의: × 를 먼저 본다 — × 는 알약 안에 있어 몸 클릭보다 늦게 보면 지우기가 몸 클릭으로 읽힌다. }
  if Assigned(FOnTagClick) then
  begin
    for var I := 0 to FTagBounds.Count - 1 do
    begin
      if PtInRect(FTagBounds[I], Point(AX, AY)) and (I < FTags.Count) then
      begin
        FOnTagClick(Self, FTags[I]);
        Exit;
      end;
    end;
  end;

  if FReadOnly then
  begin
    Exit;
  end;

  { 빈 곳을 누르면 입력부로 포커스를 준다 — 알약 옆 좁은 틈을 정확히 노리지 않아도 되게. }
  if Assigned(FEdit) and FEdit.Visible and FEdit.CanFocus then
  begin
    FEdit.SetFocus;
  end;
end;

procedure TTagEdit.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  var LHover := -1;
  if not FReadOnly then
  begin
    for var I := 0 to FTagBounds.Count - 1 do
    begin
      if PtInRect(CloseRectOf(FTagBounds[I]), Point(AX, AY)) then
      begin
        LHover := I;
        Break;
      end;
    end;
  end;

  if LHover <> FHoverClose then
  begin
    FHoverClose := LHover;
    Invalidate;
  end;
end;

procedure TTagEdit.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FHoverClose <> -1 then
  begin
    FHoverClose := -1;
    Invalidate;
  end;
end;

procedure TTagEdit.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  EnsureLayout;

  { 시트가 값을 주면 그것을, 없으면 기존 테마 토큰 그대로(무회귀). }
  var LBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('control.bg'), LBg);
  var LBorder: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).BorderColor, Theme('border'), LBorder);
  var LFg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Fg, Theme('text'), LFg);

  D2D.Clear(LBg);
  D2D.DrawRect(ClientRect, LBorder, 0.8);

  D2D.SetFont(Font.Name, Font.Size);

  var LPadH := MulDiv(TAG_PAD_H, CurrentPPI, 96);
  var LCloseW := MulDiv(TAG_CLOSE_W, CurrentPPI, 96);
  var LAccent := Theme('accent');

  for var I := 0 to FTagBounds.Count - 1 do
  begin
    if I >= FTags.Count then
    begin
      Break;
    end;

    var LR := FTagBounds[I];
    var LRadius := LR.Height div 2;   // 알약

    D2D.FillRoundRect(LR, LRadius, LAccent, 0.16);
    D2D.DrawRoundRectOutline(LR, LRadius, LAccent, 0.7, 1.0);

    var LTextRight := LR.Right - LPadH;
    if not FReadOnly then
    begin
      LTextRight := LR.Right - LCloseW - MulDiv(FClosePadding, CurrentPPI, 96);
    end;

    D2D.DrawTextRect(Rect(LR.Left + LPadH, LR.Top, LTextRight, LR.Bottom),
      FTags[I], taLeftJustify, LFg);

    if FReadOnly then
    begin
      Continue;
    end;

    { × — 호버 시에만 진하게. 늘 진하면 알약보다 지우기 버튼이 먼저 눈에 띈다.
      글리프 통합 규칙 3 — 손으로 그린 X 대신 공용 D2D.DrawClose 사용(Vcl.Dock.Panel/Vcl.Grid 와
      동일 헬퍼).
      주의: 크기는 팔 길이를 먼저 스케일한 뒤 2배 한다. MulDiv(6, PPI, 96) 로 구하면 DrawClose 가
      내부에서 다시 div 2 를 해 이중 반올림이 생긴다 — 150%(PPI 144)에서 팔이 5 가 아니라 4 가
      되어 이전보다 1px 작아졌다. }
    var LClose := CloseRectOf(LR);
    var LCX := LClose.Left + LClose.Width div 2;
    var LCY := LClose.Top + LClose.Height div 2;
    var LCloseSize := MulDiv(3, CurrentPPI, 96) * 2;

    var LColor := Theme('text.secondary');
    var LAlpha: Single := 0.7;

    if I = FHoverClose then
    begin
      LColor := LFg;
      LAlpha := 1.0;
    end;

    D2D.DrawClose(LCX, LCY, LCloseSize, LColor, LAlpha, STROKE_THIN);
  end;

  { 키보드 커서 — 보기 전용에서 호스트가 탭 스톱이 되므로(SetReadOnly 주석) 여기가
    포커스를 받는다. 표시가 없으면 Tab 이 어디까지 왔는지 알 수 없다. }
  if Focused then
  begin
    D2D.DrawFocusRect(Rect(MulDiv(2, CurrentPPI, 96), MulDiv(2, CurrentPPI, 96), ClientWidth - MulDiv(2, CurrentPPI, 96), ClientHeight - MulDiv(2, CurrentPPI, 96)), LFg, 0.55);
  end;
end;

function TTagEdit.UIARole: TUIARole;
begin
  Result := urEdit;
end;

function TTagEdit.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TTagEdit.UIAValue: string;
begin
  { 자동화가 "지금 무엇이 담겨 있나"를 한 번에 읽을 수 있게 한 줄로 합친다. }
  Result := string.Join(', ', FTags.ToStringArray);
end;

function TTagEdit.UIAPatterns: TUIAPatterns;
begin
  Result := [upValue];
end;

function TTagEdit.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TTagEdit.UIAInvoke;
begin
  // Invoke 패턴 미지원 — 무동작.
end;

function TTagEdit.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TTagEdit.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TTagEdit.UIAReadOnly: Boolean;
begin
  Result := FReadOnly;
end;

procedure TTagEdit.UIASetValue(const AValue: string);
begin
  { 구분 문자로 끊어 한 번에 채운다 — 자동화가 태그 여러 개를 한 호출로 넣을 수 있다. }
  if FReadOnly then
  begin
    Exit;
  end;

  FTags.Clear;

  var LSep := ',';
  if FDelimiters <> '' then
  begin
    LSep := FDelimiters[1];
  end;

  for var LPart in AValue.Split([LSep]) do
  begin
    AddTag(LPart);
  end;
end;

function TTagEdit.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  Result := nil;
  if FTagBounds.Count = 0 then
  begin
    Exit;
  end;

  LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to FTagBounds.Count - 1 do
    begin
      if I >= FTags.Count then
      begin
        Break;
      end;

      var LR := FTagBounds[I];
      var LTopLeft := ClientToScreen(LR.TopLeft);
      var LBotRight := ClientToScreen(LR.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urListItem;
      LElement.Name := FTags[I];
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);

      { Invoke = 삭제다. 보기 전용이면 할 수 있는 일이 없으므로 패턴을 주지 않는다. }
      if FReadOnly then
      begin
        LElement.Patterns := [];
      end
      else
      begin
        LElement.Patterns := [upInvoke];
      end;

      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Enabled := Enabled and not FReadOnly;
      LElement.Level := -1;
      LElement.ParentId := -1;

      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TTagEdit.UIAElementInvoke(const AId: Integer);
begin
  // 태그 활성화 = 삭제(× 를 누른 것과 같다).
  if not FReadOnly then
  begin
    DeleteTag(AId);
  end;
end;

procedure TTagEdit.UIAElementSelect(const AId: Integer);
begin
  // 선택 개념 없음(no-op).
end;

procedure TTagEdit.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TTagEdit.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TTagEdit.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TTagEdit.UIAElementToggle(const AId: Integer);
begin
  // 토글 개념 없음(no-op).
end;

function TTagEdit.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TTagEdit.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TTagEdit.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TTagEdit.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

end.
