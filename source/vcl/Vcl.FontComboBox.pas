unit Vcl.FontComboBox;

// 재사용 가능한 폰트 컨트롤: 글꼴명 콤보(항목별 미리보기)와 크기 콤보(편집형).

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinForms,
  Vcl.Graphics,
  Vcl.ListBox,
  Vcl.ComboBox,
  Vcl.FontTypes;
{$ENDREGION}

type
  TFontSizeComboBox = class;

  /// <summary>
  ///   설치된 글꼴 목록을 편집형 콤보로 제공하며, 드롭다운 항목을 각자 글꼴로 미리보기 렌더합니다.
  /// </summary>
  /// <remarks>
  ///   TComboBox 는 타이핑마다 DoChange 를 발생시키고(자동 필터용), 드롭다운 목록 선택은
  ///   Text 를 직접 대입(SetText)해 DoChange 를 우회한다. 따라서 "확정된" 값 변경만 typed
  ///   이벤트로 알리기 위해 세 지점을 사용한다: ① 드롭다운 선택 확정(DoConfirm override),
  ///   ② Enter 키(포커스 유지한 채 확정, KeyDown override), ③ 포커스 상실(WMKillFocus) —
  ///   직접 타이핑 후 다른 곳으로 이동한 경우. AutoFilter=True 인 이 콤보는 타이핑 중
  ///   DoEditChanged 가 매 글자 CloseDropdown+ShowDropdown 으로 팝업을 재오픈하는데,
  ///   ShowDropdown→ShowAt 이 팝업 콘텐츠로 포커스를 강제 이전시켜 매 글자 WM_KILLFOCUS 가
  ///   발생한다. 이는 확정이 아니므로 WMKillFocus 시점에 IsDropdownOpen(드롭다운이 열려
  ///   있는가)을 검사해 억제한다. 마지막 통지값과 비교해 실제로 값이 바뀐 경우에만 1회
  ///   발생시킨다(중복 발화 방지).
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TFontComboBox = class(TComboBox)
  private
    FLastNotifiedFont: string;
    FSizeComboBox: TFontSizeComboBox;

    FOnFontChange: TFontNameEvent;

    function  GetSelectedFont: string;
    procedure NotifyFontChanged;
    procedure SetSelectedFont(const AValue: string);
    procedure SetSizeComboBox(AValue: TFontSizeComboBox);
    procedure SyncSizeComboPreview;
    procedure WMKillFocus(var AMsg: TWMKillFocus); message WM_KILLFOCUS;
  protected
    procedure DoConfirm; override;
    procedure InitDropItem(AItem: TListItem; AIndex: Integer); override;
    /// <summary>언제나 False — 목록은 이 컴퓨터에 깔린 글꼴이라 <c>.dfm</c> 에 쓸 값이 아니다.</summary>
    /// <returns>False.</returns>
    function  IsItemsStored: Boolean; override;
    /// <summary>언제나 False — 번호는 컴퓨터마다 다르다. 고른 글꼴은 <c>Text</c>(글꼴 이름)로 저장된다.</summary>
    /// <returns>False.</returns>
    function  IsItemIndexStored: Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    /// <summary>목록을 이 컴퓨터의 글꼴로 다시 채운다.</summary>
    /// <remarks>
    ///   주의: 옛 <c>.dfm</c> 에는 저장한 컴퓨터의 글꼴 목록(<c>Items.Strings</c>)이 들어 있다 — 그대로 두면
    ///   그 목록이 지금 컴퓨터의 글꼴을 덮는다. 고른 글꼴(<c>Text</c>)은 그대로 둔다.
    /// </remarks>
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>
    ///   현재 글꼴 이름(과 짝지어진 크기 콤보가 있으면 크기까지)을 AFont 에 적용합니다.
    /// </summary>
    /// <param name="AFont">대상 글꼴. nil 이면 아무 것도 하지 않습니다.</param>
    procedure ApplyTo(AFont: TFont);

    /// <summary>
    ///   AFont 의 이름(과 짝지어진 크기 콤보가 있으면 크기까지)을 콤보에 반영합니다.
    ///   이벤트는 발생하지 않습니다 — 프로그램이 채우는 값과 사용자가 고른 값을 구분하기 위함입니다.
    /// </summary>
    procedure LoadFrom(AFont: TFont);

    /// <summary>설치된 글꼴 목록을 다시 읽습니다(글꼴 설치/제거 반영).</summary>
    procedure RefreshFonts;

    /// <summary>현재 선택/입력된 글꼴 이름. 설정 시 이벤트를 발생시키지 않습니다.</summary>
    property SelectedFont: string read GetSelectedFont write SetSelectedFont;
  published
    /// <summary>
    ///   짝지을 크기 콤보. 지정하면 <b>크기 목록이 지금 고른 글꼴로 미리보기</b>되고,
    ///   <c>ApplyTo</c>/<c>LoadFrom</c> 이 이름과 크기를 함께 다룹니다.
    ///   주의: 대상이 파괴되면 <c>Notification</c> 이 참조를 끊습니다(허상 포인터 방지).
    /// </summary>
    property SizeComboBox: TFontSizeComboBox read FSizeComboBox write SetSizeComboBox;
    /// <summary>
    ///   지우기(X) 버튼 표시 여부. 글꼴 콤보는 항상 유효한 글꼴 하나를 가지고 있어야 하므로
    ///   "지우기"가 의미 있는 동작이 아닙니다 — 기본을 끕니다.
    /// </summary>
    property ShowClearButton default False;
    /// <summary>입력 방식. 기본 <c>cbsDropDownList</c> — 이 컴퓨터에 깔린 글꼴 중에서 고른다(글자를 누르면 그
    /// 글자로 시작하는 글꼴로 건너뛴다). 깔리지 않은 글꼴 이름도 받으려면 <c>cbsDropDown</c>.</summary>
    /// <remarks>주의: 고르기 전용이어도 프로그램이 넣는 이름(<c>SelectedFont</c>·<c>LoadFrom</c>)은 목록에 없어도 그대로
    /// 보인다 — 다른 컴퓨터에서 저장한 설정의 글꼴이 사라지지 않는다.</remarks>
    property Style default cbsDropDownList;

    /// <summary>사용자가 글꼴을 확정(드롭다운 선택 또는 입력 후 포커스 이동)했을 때 발생합니다.</summary>
    property OnFontChange: TFontNameEvent read FOnFontChange write FOnFontChange;
  end;

  /// <summary>
  ///   표준 글꼴 크기 목록을 편집형 콤보로 제공합니다. 임의 소수 크기 입력이 가능합니다.
  /// </summary>
  /// <remarks>
  ///   확정 통지 경로는 TFontComboBox 와 동일(드롭다운 선택 DoConfirm + Enter 확정 +
  ///   포커스 상실, WMKillFocus 는 IsDropdownOpen 으로 팝업-포커스-이전 오발화를 억제).
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TFontSizeComboBox = class(TComboBox)
  private
    FLastNotifiedSize: Double;
    FPreviewFontName: string;

    FOnSizeChange: TFontSizeEvent;

    function  GetSelectedSize: Double;
    procedure NotifySizeChanged;
    procedure SetPreviewFontName(const AValue: string);
    procedure SetSelectedSize(AValue: Double);
    procedure WMKillFocus(var AMsg: TWMKillFocus); message WM_KILLFOCUS;
  protected
    procedure DoConfirm; override;
    procedure InitDropItem(AItem: TListItem; AIndex: Integer); override;
    /// <summary>목록이 기본 크기 목록과 다를 때만 <c>.dfm</c> 에 쓴다.</summary>
    /// <returns>쓸 것이면 True.</returns>
    function  IsItemsStored: Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>
    ///   크기 목록을 미리보기할 글꼴 이름. 보통 짝지어진 <see cref="TFontComboBox"/> 가
    ///   자동으로 채웁니다. 비우면 컨트롤 기본 글꼴로 그립니다.
    /// </summary>
    property PreviewFontName: string read FPreviewFontName write SetPreviewFontName;

    /// <summary>현재 크기(파싱 실패 시 0). 소수 허용. 설정 시 이벤트를 발생시키지 않습니다.</summary>
    property SelectedSize: Double read GetSelectedSize write SetSelectedSize;
  published
    /// <summary>
    ///   지우기(X) 버튼 표시 여부. 크기 콤보는 항상 유효한 크기 하나를 가지고 있어야 하므로
    ///   "지우기"가 의미 있는 동작이 아닙니다 — 기본을 끕니다.
    /// </summary>
    property ShowClearButton default False;
    /// <summary>입력 방식. 기본 <c>cbsDropDown</c> — 목록에 없는 크기도 칠 수 있다.</summary>
    property Style default cbsDropDown;
    /// <summary>타이핑 시 목록을 거를지. 기본 False — 짧은 숫자 목록이라 거를 일이 없다.</summary>
    property AutoFilter default False;

    /// <summary>사용자가 크기를 확정(드롭다운 선택 또는 입력 후 포커스 이동)했을 때 발생합니다.</summary>
    property OnSizeChange: TFontSizeEvent read FOnSizeChange write FOnSizeChange;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

const
  CStdSizes: array[0..16] of string = (
    '8', '9', '10', '10.5', '11', '12', '14', '16', '18',
    '20', '22', '24', '26', '28', '36', '48', '72'
  );

{$REGION 'TFontComboBox'}
constructor TFontComboBox.Create(AOwner: TComponent);
begin
  inherited;

  AutoFilter := True;   // cbsDropDown 으로 바꿨을 때 타이핑 시 필터(화살표 오픈은 전체표시 — TComboBox.FFilterOnShow)
  { 글꼴 이름은 깔린 것 중에서 고른다: 콤보의 기본(고르기 전용) 그대로 }
  Style := cbsDropDownList;
  ShowClearButton := False;   // published default 와 일치
  RefreshFonts;
  FLastNotifiedFont := SelectedFont;
end;

procedure TFontComboBox.RefreshFonts;
begin
  Items.Assign(Screen.Fonts);
end;

function TFontComboBox.IsItemsStored: Boolean;
begin
  Result := False;
end;

function TFontComboBox.IsItemIndexStored: Boolean;
begin
  Result := False;
end;

procedure TFontComboBox.Loaded;
begin
  inherited;

  var LFont := Text;
  RefreshFonts;
  var LIndex := Items.IndexOf(LFont);
  if (LIndex >= 0) and (ItemIndex <> LIndex) then
  begin
    ItemIndex := LIndex;
  end;

  FLastNotifiedFont := SelectedFont;
end;

procedure TFontComboBox.InitDropItem(AItem: TListItem; AIndex: Integer);
begin
  // 항목 텍스트를 그 글꼴 이름으로 미리보기.
  AItem.FontName := AItem.Caption;
end;

procedure TFontComboBox.SetSizeComboBox(AValue: TFontSizeComboBox);
begin
  if FSizeComboBox = AValue then
  begin
    Exit;
  end;

  FSizeComboBox := AValue;

  { 주의: FreeNotification 을 걸어야 대상이 먼저 파괴될 때 Notification 이 온다. 이게 없으면
    폼을 닫는 순서에 따라 허상 포인터를 그리게 된다. }
  if Assigned(FSizeComboBox) then
  begin
    FSizeComboBox.FreeNotification(Self);
  end;

  SyncSizeComboPreview;
end;

procedure TFontComboBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (AComponent = FSizeComboBox) then
  begin
    FSizeComboBox := nil;
  end;
end;

{ 고른 글꼴을 크기 콤보의 미리보기 글꼴로 넘긴다 — 크기 목록이 실제 글꼴 모양으로 보인다. }
procedure TFontComboBox.SyncSizeComboPreview;
begin
  if Assigned(FSizeComboBox) then
  begin
    FSizeComboBox.PreviewFontName := GetSelectedFont;
  end;
end;

procedure TFontComboBox.ApplyTo(AFont: TFont);
begin
  if not Assigned(AFont) then
  begin
    Exit;
  end;

  var LName := GetSelectedFont;
  if LName <> '' then
  begin
    AFont.Name := LName;
  end;

  if Assigned(FSizeComboBox) then
  begin
    var LSize := FSizeComboBox.SelectedSize;
    if LSize > 0 then
    begin
      AFont.Size := Round(LSize);
    end;
  end;
end;

procedure TFontComboBox.LoadFrom(AFont: TFont);
begin
  if not Assigned(AFont) then
  begin
    Exit;
  end;

  SetSelectedFont(AFont.Name);

  if Assigned(FSizeComboBox) then
  begin
    FSizeComboBox.SelectedSize := AFont.Size;
  end;
end;

function TFontComboBox.GetSelectedFont: string;
begin
  Result := Text;
end;

procedure TFontComboBox.SetSelectedFont(const AValue: string);
begin
  Text := AValue;
  FLastNotifiedFont := AValue;   // 프로그램적 설정은 이벤트 미발생 + 기준값 갱신
  { 이벤트는 없어도 짝지은 크기 목록은 따라간다(도구 막대가 커서 자리의 글꼴을 넣을 때) }
  SyncSizeComboPreview;
end;

procedure TFontSizeComboBox.SetPreviewFontName(const AValue: string);
begin
  if FPreviewFontName = AValue then
  begin
    Exit;
  end;

  FPreviewFontName := AValue;
  Invalidate;
end;

procedure TFontSizeComboBox.InitDropItem(AItem: TListItem; AIndex: Integer);
begin
  { 짝지어진 글꼴 콤보가 채워 준 이름으로 크기 목록을 미리보기한다.
    비어 있으면 FontName 을 건드리지 않아 컨트롤 기본 글꼴로 그려진다. }
  AItem.FontName := FPreviewFontName;
end;

procedure TFontComboBox.NotifyFontChanged;
begin
  if SelectedFont <> FLastNotifiedFont then
  begin
    FLastNotifiedFont := SelectedFont;

    { 크기 콤보 미리보기는 이벤트보다 <b>먼저</b> 맞춘다 — 핸들러가 크기 드롭다운을 여는
      경우에도 이미 새 글꼴로 그려진다. }
    SyncSizeComboPreview;

    if Assigned(FOnFontChange) then
    begin
      FOnFontChange(Self, SelectedFont);
    end;
  end;
end;

procedure TFontComboBox.DoConfirm;
begin
  inherited;

  NotifyFontChanged;
end;

procedure TFontComboBox.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited;

  { Enter 확정 — 포커스를 유지한 채(드롭다운 미오픈) 타이핑을 마친 경우도 확정 통지 }
  if Key = VK_RETURN then
  begin
    NotifyFontChanged;
  end;
end;

procedure TFontComboBox.WMKillFocus(var AMsg: TWMKillFocus);
begin
  inherited;

  { 드롭다운이 열려 포커스가 팝업(리스트박스)으로 강제 이전된 경우는 "확정"이 아니므로
    통지하지 않는다(AutoFilter 타이핑 중 매 글자 CloseDropdown+ShowDropdown 재오픈 →
    ShowAt 이 팝업 콘텐츠로 SetFocus 하여 매 글자 WM_KILLFOCUS 가 발생하는 것을 억제) }
  if IsDropdownOpen then
  begin
    Exit;
  end;

  NotifyFontChanged;
end;
{$ENDREGION}

{$REGION 'TFontSizeComboBox'}
function TFontSizeComboBox.IsItemsStored: Boolean;
begin
  if Items.Count <> Length(CStdSizes) then
  begin
    Exit(True);
  end;

  for var I := 0 to Items.Count - 1 do
  begin
    if Items[I] <> CStdSizes[I] then
    begin
      Exit(True);
    end;
  end;

  Result := csAncestor in ComponentState;
end;

constructor TFontSizeComboBox.Create(AOwner: TComponent);
begin
  inherited;

  AutoFilter := False;   // 짧은 숫자 목록 — 필터 불필요
  { 주의: 합쳐진 콤보의 기본은 <b>고르기 전용</b>이다 — 여기는 직접 입력을 받아야 하므로 명시한다. }
  Style := cbsDropDown;
  ShowClearButton := False;   // published default 와 일치
  for var I := Low(CStdSizes) to High(CStdSizes) do
  begin
    Items.Add(CStdSizes[I]);
  end;

  FLastNotifiedSize := SelectedSize;
end;

function TFontSizeComboBox.GetSelectedSize: Double;
begin
  // 로케일 무관 파싱(소수점 '.'), 실패 시 0.
  if not TryStrToFloat(Text, Result, TFormatSettings.Invariant) then
  begin
    Result := 0;
  end;
end;

procedure TFontSizeComboBox.SetSelectedSize(AValue: Double);
begin
  Text := Format('%g', [AValue], TFormatSettings.Invariant);
  FLastNotifiedSize := AValue;   // 프로그램적 설정은 이벤트 미발생 + 기준값 갱신
end;

procedure TFontSizeComboBox.NotifySizeChanged;
begin
  var LSize := SelectedSize;
  if (LSize > 0) and not SameValue(LSize, FLastNotifiedSize) then
  begin
    FLastNotifiedSize := LSize;
    if Assigned(FOnSizeChange) then
    begin
      FOnSizeChange(Self, LSize);
    end;
  end;
end;

procedure TFontSizeComboBox.DoConfirm;
begin
  inherited;

  NotifySizeChanged;
end;

procedure TFontSizeComboBox.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited;

  { Enter 확정 — 포커스를 유지한 채(드롭다운 미오픈) 타이핑을 마친 경우도 확정 통지 }
  if Key = VK_RETURN then
  begin
    NotifySizeChanged;
  end;
end;

procedure TFontSizeComboBox.WMKillFocus(var AMsg: TWMKillFocus);
begin
  inherited;

  { 드롭다운이 열려 포커스가 팝업(리스트박스)으로 강제 이전된 경우는 "확정"이 아니므로
    통지하지 않는다(화살표 클릭 등으로 타이핑 도중 드롭다운이 열린 경우 대비) }
  if IsDropdownOpen then
  begin
    Exit;
  end;

  NotifySizeChanged;
end;
{$ENDREGION}

end.
