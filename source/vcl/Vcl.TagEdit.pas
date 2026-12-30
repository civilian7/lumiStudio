/// <summary>
///   TTagEdit — an input control that stacks up entered phrases as pills (tags).
///   Used for input where several values are collected, such as mail recipients, search filters or category labels.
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
  /// <summary>Occurs when a tag is added or removed.</summary>
  /// <param name="ASender">Control that raised the event.</param>
  /// <param name="ATag">Text of the tag added or removed.</param>
  TTagEvent = procedure(ASender: TObject; const ATag: string) of object;

  /// <summary>
  ///   Occurs just before a tag is added. Set <paramref name="AAllow"/> to False to block it.
  /// </summary>
  /// <param name="ATag">Text about to be added. Leading and trailing spaces are already removed.</param>
  /// <param name="AAllow">Set to False to not add it (default True).</param>
  TTagAllowEvent = procedure(ASender: TObject; const ATag: string; var AAllow: Boolean) of object;

  /// <summary>
  ///   Input control that stacks phrases as pills (tags).
  ///
  ///   Type text and press <c>Enter</c> or a delimiter character (<see cref="Delimiters"/>) to make it a tag;
  ///   pressing <c>Backspace</c> in an empty input removes the last tag. A tag can also be removed individually by
  ///   clicking its ×.
  /// </summary>
  /// <remarks>
  ///   Warning: the input part is a real edit control (<see cref="TEdit"/>) placed on top. Receiving and processing
  ///   key input directly breaks Korean composition (IME) — a character still being composed is not yet a
  ///   character. This is why this control creates one more window.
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
    FTagBounds: TList<TRect>;   // Screen rectangle of each tag — filled by rendering and read by hit testing
    FTags: TStringList;
    { Previous value for the UIA value change notification: the baseline for not sending the same value again. }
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
    /// <summary>Sets the host's tab stop according to whether it is read-only (see the <see cref="SetReadOnly"/>
/// comment).</summary>
    procedure UpdateTabStop;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    function  IsDelimitersStored: Boolean;
    procedure EditChange(ASender: TObject);
  protected
    /// <summary>Fires whenever the user edits the text that is not yet a tag.</summary>
    procedure TextTyped; virtual;
    /// <summary>Text that is not yet a tag.</summary>
    function  PendingText: string;
    /// <summary>Discards the text that is not yet a tag.</summary>
    procedure DropPending;
    /// <summary>Sets the tab stop once after <c>.dfm</c> loading finishes.</summary>
    /// <remarks>
    ///   Warning: setting it in the setter makes the value depend on the streaming order. <c>TabStop</c> is declared
    ///   in the ancestor (<c>TCustomControl</c>) and <c>ReadOnly</c> here, so a <c>.dfm</c> usually writes
    ///   <c>TabStop</c> first — the <c>SetReadOnly</c> that runs afterwards silently overwrites the value set in the
    ///   designer. Deferring the calculation during loading and doing it once here gives the same result whatever
    ///   order the properties arrive in.
    /// </remarks>
    procedure Loaded; override;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure DoTagsChanged; virtual;
    /// <summary>Lays out the tags again when the font changes and the text width differs.</summary>
    /// <remarks>
    ///   Warning: the width of a tag box is set by measuring the text (<c>LayoutTags</c>). The ancestor's default
    ///   implementation only repaints, so without this hook the boxes keep the old width after a font change.
    ///   Warning: <c>LayoutTags</c> defers with <c>FLayoutDirty</c> if there is no canvas yet, so it is safe to call
    ///   during creation (<c>CM_FONTCHANGED</c> fires during creation too).
    /// </remarks>
    procedure MetricsChanged; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;

    // IAccessibleControl — exposes the tag list as the value and gives each tag as an element.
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
    { If there is text, Enter belongs to this box (commit the tag) — if empty, it goes to the form's default button. }
    function  TakesChildKey(AFrom: Vcl.Base.Controls.TControl; AKey: Word; AShift: TShiftState): Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Commits the typed text as a tag. False means text that could not become a tag (a duplicate and so on)
/// remains.</summary>
    function  FinishEdit: Boolean; override;

    /// <summary>
    ///   Adds a tag. Leading and trailing spaces are removed; empty text, duplicates (when
    ///   <see cref="AllowDuplicates"/> is False) and exceeding the count limit are silently ignored.
    /// </summary>
    /// <param name="ATag">Text to add.</param>
    /// <returns>True if actually added.</returns>
    function  AddTag(const ATag: string): Boolean;

    /// <summary>Removes all tags.</summary>
    procedure ClearTags;

    /// <summary>Commits the text being typed as a tag (same action as <c>Enter</c>).</summary>
    procedure CommitPending;

    /// <summary>Removes the tag with the same text.</summary>
    /// <returns>True if removed.</returns>
    function  RemoveTag(const ATag: string): Boolean;

    /// <summary>Removes a tag by index.</summary>
    procedure DeleteTag(AIndex: Integer);

    /// <summary>Current number of tags.</summary>
    property TagCount: Integer read GetTagCount;

    /// <summary>Reads the tag text by index.</summary>
    property TagItems[AIndex: Integer]: string read GetTag;
  published
    /// <summary>
    ///   Whether the same text can be held more than once (default False). When off, duplicate input is ignored.
    /// </summary>
    property AllowDuplicates: Boolean read FAllowDuplicates write FAllowDuplicates default False;

    /// <summary>
    ///   Margin between the remove (×) button and the right end of the pill (96 DPI logical px, default 4).
    /// </summary>
    /// <remarks>
    ///   Warning: with 0 the × sits flush against the right side of the pill, the border and glyph touch, and the
    ///   click target looks narrow.
    /// </remarks>
    property ClosePadding: Integer read FClosePadding write SetClosePadding default 4;

    /// <summary>
    ///   Characters that separate tags. The default is comma (<c>,</c>) and semicolon (<c>;</c>).
    ///   Typing one of these characters commits a tag immediately.
    /// </summary>
    property Delimiters: string read FDelimiters write FDelimiters stored IsDelimitersStored;

    /// <summary>
    ///   Maximum number that can be held. 0 (default) means no limit.
    /// </summary>
    property MaxTags: Integer read FMaxTags write FMaxTags default 0;

    /// <summary>
    ///   True blocks adding and removing and makes it read-only (the × of the tags also disappears).
    /// </summary>
    property ReadOnly: Boolean read FReadOnly write SetReadOnly default False;

    /// <summary>
    ///   Current tag list. Initial tags can be specified in the <c>.dfm</c>.
    /// </summary>
    property Tags: TStringList read FTags write SetTags;

    /// <summary>Occurs after a tag is added.</summary>
    property OnTagAdded: TTagEvent read FOnTagAdded write FOnTagAdded;

    /// <summary>Occurs just before a tag is added (can block it).</summary>
    property OnTagAdding: TTagAllowEvent read FOnTagAdding write FOnTagAdding;

    /// <summary>Occurs when the body of a pill (not the ×) is clicked — it fires even when <c>ReadOnly</c>.</summary>
    /// <remarks>Warning: do not free this control in the handler — it is called from inside <c>MouseDown</c>. If the
    ///   screen has to be rebuilt, defer it with a message.</remarks>
    property OnTagClick: TTagEvent read FOnTagClick write FOnTagClick;

    /// <summary>Occurs after a tag is removed.</summary>
    property OnTagRemoved: TTagEvent read FOnTagRemoved write FOnTagRemoved;

    /// <summary>Occurs when the list changes in any way.</summary>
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
