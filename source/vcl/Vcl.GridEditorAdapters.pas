/// <summary>
///   기존 SC 편집 컨트롤을 <b>그리드 셀 편집기</b>로 쓰게 해 주는 어댑터 모음.
/// </summary>
/// <remarks>
///   주의: <b>이 유닛을 <c>uses</c> 에 넣기만 하면</b> 아래 이름들이 <see cref="TGridEditors"/> 에
///   등록된다(등록은 <c>initialization</c> 에서 일어난다). 그 뒤 컬럼에
///   <c>Columns[N].EditorName := 'color'</c> 처럼 이름만 적으면 된다.
///
///   <para><b>등록되는 이름</b></para>
///   <list>
///     <item><c>color</c> — <c>TColorButton</c>. 셀 값은 <c>ColorToString</c> 형식
///       (<c>clRed</c> 또는 <c>$00RRGGBB</c>)</item>
///     <item><c>font</c> — <c>TFontComboBox</c>. 셀 값은 글꼴 이름</item>
///     <item><c>fontsize</c> — <c>TFontSizeComboBox</c>. 셀 값은 크기(숫자)</item>
///     <item><c>number</c> — <c>TNumberEdit</c>. 셀 값은 로캘과 무관한 숫자 글자(<c>1234.5</c>)</item>
///   </list>
///
///   <para>주의: <b>새 편집기를 직접 만들려면</b> <see cref="IGridInplaceEditor"/> 를 구현한
///   컨트롤을 만들고 <c>TGridEditors.Register</c> 로 얹으면 된다. 이 유닛의 어댑터들이
///   그 본보기다 — 하나가 40줄 안팎이다. 편집 종료(Enter·Esc·포커스 이탈)를 그리드에 알리려면
///   <see cref="IGridEditorHostAware"/> 도 함께 구현한다(안 하면 다른 셀을 눌렀을 때만 닫힌다).</para>
///
///   <para>주의: 여기에 <b>없는</b> 것: 파일·폴더 선택(모달 대화상자를 띄우는 동안 편집 상태를
///   유지하는 처리가 따로 필요하다)과 별점·태그(각각 <c>FBControls.Widgets</c> 패키지에 있어
///   이 유닛이 있는 <c>FBControls.Grid</c> 에서 참조할 수 없다). 필요하면 앱 쪽에서 같은
///   방식으로 등록한다.</para>
/// </remarks>
unit Vcl.GridEditorAdapters;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  System.UITypes,
  Vcl.WinControls,
  Vcl.ColorButton,
  Vcl.ComboBox,
  Vcl.FontComboBox,
  Vcl.Grid,
  Vcl.NumberEdit,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>색상 셀 편집기 — 셀을 편집하면 색 팔레트가 뜬다.</summary>
  /// <remarks>셀 값은 <c>ColorToString</c> 형식이다. 읽을 수 없는 값이면 검정으로 시작한다.</remarks>
  TGridColorInplaceEdit = class(TColorButton, IGridInplaceEditor, IGridEditorHostAware)
  private
    FHost: IGridEditorHost;
    /// <summary>팔레트 팝업이 떠 있는 동안 True. <see cref="DoClick"/> 이 세운다.</summary>
    /// <remarks>주의: <c>ShowPalette</c> 는 자체 추적 루프를 돌며 <b>반환하지 않는다</b> —
    ///   그동안 포커스가 팝업으로 넘어가므로, 이 플래그가 없으면 그리드가 편집을 닫아
    ///   <b>색을 고를 새도 없이 사라진다.</b></remarks>
    FInPalette: Boolean;
  protected
    procedure DoClick; override;
    procedure DoExit; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>편집 확정과 취소를 알릴 그리드 호스트를 저장한다.</summary>
    procedure SetEditorHost(const AHost: IGridEditorHost);

    /// <summary>셀 문자열을 색으로 읽어 셀 위치에 버튼을 표시하고 포커스를 준다. 읽을 수 없으면 검정으로 시작한다.</summary>
    procedure Activate(const ACellRect: TRect; const AContext: TInplaceEditContext;
      const AText: string);
    /// <summary>팔레트는 사용자가 버튼을 누를 때 열린다.</summary>
    procedure PostActivate;
    /// <summary>현재 색을 <c>ColorToString</c> 형식으로 반환하며 <c>AAccepted</c> 는 항상 True로 설정한다.</summary>
    function  GetValue(out AAccepted: Boolean): string;
    /// <summary>셀 위에 표시한 색상 버튼을 숨긴다.</summary>
    procedure Deactivate;
    /// <summary>색 팔레트가 열린 동안 True를 반환해 그리드가 편집을 유지하게 한다.</summary>
    function  IsModalActive: Boolean;
  end;

  /// <summary>글꼴 이름 셀 편집기.</summary>
  TGridFontInplaceEdit = class(TFontComboBox, IGridInplaceEditor, IGridEditorHostAware)
  private
    FHost: IGridEditorHost;
  protected
    procedure DoExit; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>편집 확정과 취소를 알릴 그리드 호스트를 저장한다.</summary>
    procedure SetEditorHost(const AHost: IGridEditorHost);

    /// <summary>셀 문자열을 글꼴 이름으로 설정하고 셀 위치에 콤보 상자를 표시해 포커스를 준다.</summary>
    procedure Activate(const ACellRect: TRect; const AContext: TInplaceEditContext;
      const AText: string);
    /// <summary>활성화 직후 글꼴 콤보 상자의 상태를 그대로 둔다.</summary>
    procedure PostActivate;
    /// <summary>콤보 상자에 입력된 글꼴 이름을 반환하며 <c>AAccepted</c> 는 항상 True로 설정한다.</summary>
    function  GetValue(out AAccepted: Boolean): string;
    /// <summary>셀 위에 표시한 글꼴 콤보 상자를 숨긴다.</summary>
    procedure Deactivate;
    /// <summary>글꼴 목록이 열린 동안 True를 반환해 그리드가 편집을 유지하게 한다.</summary>
    function  IsModalActive: Boolean;
  end;

  /// <summary>글꼴 크기 셀 편집기.</summary>
  TGridFontSizeInplaceEdit = class(TFontSizeComboBox, IGridInplaceEditor, IGridEditorHostAware)
  private
    FHost: IGridEditorHost;
  protected
    procedure DoExit; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>편집 확정과 취소를 알릴 그리드 호스트를 저장한다.</summary>
    procedure SetEditorHost(const AHost: IGridEditorHost);

    /// <summary>셀 문자열을 숫자로 읽어 글꼴 크기를 설정하고 셀 위치에 콤보 상자를 표시해 포커스를 준다. 읽을 수 없으면 10으로 시작한다.</summary>
    procedure Activate(const ACellRect: TRect; const AContext: TInplaceEditContext;
      const AText: string);
    /// <summary>활성화 직후 글꼴 크기 콤보 상자의 상태를 그대로 둔다.</summary>
    procedure PostActivate;
    /// <summary>글꼴 크기를 숫자 문자열로 반환하며 <c>AAccepted</c> 는 항상 True로 설정한다. 정수 크기에는 소수점을 붙이지 않는다.</summary>
    function  GetValue(out AAccepted: Boolean): string;
    /// <summary>셀 위에 표시한 글꼴 크기 콤보 상자를 숨긴다.</summary>
    procedure Deactivate;
    /// <summary>글꼴 크기 목록이 열린 동안 True를 반환해 그리드가 편집을 유지하게 한다.</summary>
    function  IsModalActive: Boolean;
  end;

  /// <summary>숫자 셀 편집기 — 치는 동안 쉼표가 붙고, <c>=1200*3</c> 같은 식을 받고, F4 로 계산기를 연다.</summary>
  /// <remarks>
  ///   소수 자릿수와 쉼표는 컬럼의 <c>DisplayFormat</c> 을 따른다(<c>#,##0.00</c> 은 두 자리). 비어 있으면 자릿수를
  ///   막지 않는다. 값은 <c>TDecimal</c> 로 다루므로 긴 수도 그대로다.
  ///   <para>주의: 컬럼의 <c>MinValue</c>·<c>MaxValue</c> 는 보지 않는다 — 스핀 편집기의 것이고 기본값이 0 과 100 이라,
  ///   따르면 정하지 않은 컬럼이 100 까지만 받는다. 범위는 그리드의 <c>OnValidateEdit</c> 에서 본다.</para>
  ///   <para>숫자로 읽을 수 없는 셀은 빈 칸으로 열리고, 손대지 않고 닫으면 셀은 그대로다.</para>
  /// </remarks>
  TGridNumberInplaceEdit = class(TNumberEdit, IGridInplaceEditor, IGridEditorHostAware)
  private
    FHost: IGridEditorHost;
    procedure UseFormat(const AFormat: string);
  protected
    procedure DoExit; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>편집 확정을 알릴 그리드 호스트를 저장한다.</summary>
    procedure SetEditorHost(const AHost: IGridEditorHost);

    /// <summary>셀의 숫자를 칸에 넣고 모두 선택한 채 셀 위치에 표시해 포커스를 준다.</summary>
    procedure Activate(const ACellRect: TRect; const AContext: TInplaceEditContext;
      const AText: string);
    /// <summary>계산기는 F4 나 Alt+아래로 연다.</summary>
    procedure PostActivate;
    /// <summary>로캘과 무관한 숫자 글자를 반환한다. 빈 칸은 빈 글자다. 치던 식이 틀렸으면 <c>AAccepted</c> 가 False 다.</summary>
    function  GetValue(out AAccepted: Boolean): string;
    /// <summary>셀 위에 표시한 숫자 칸을 숨긴다.</summary>
    procedure Deactivate;
    /// <summary>계산기가 열린 동안 True를 반환해 그리드가 편집을 유지하게 한다.</summary>
    function  IsModalActive: Boolean;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Decimals,
  Winapi.Windows,
  Vcl.Controls,
  Vcl.Edit;
{$ENDREGION}

{ 셀 문자열을 색으로 읽는다. 읽을 수 없으면 ADefault.
  주의: StringToColor 는 알 수 없는 문자열에서 예외를 던진다 — 셀에는 사용자가 무엇이든
  넣을 수 있으므로 반드시 감싼다. }
function GridCellToColor(const AText: string; ADefault: TColor): TColor;
begin
  Result := ADefault;
  if Trim(AText) = '' then
  begin
    Exit;
  end;

  try
    Result := StringToColor(Trim(AText));
  except
    on E: EConvertError do
    begin
      { 색으로 읽을 수 없는 값 — 기본색으로 시작한다(사용자 입력이라 예외가 정상 경로다). }
      Result := ADefault;
    end;
  end;
end;

{$REGION 'TGridColorInplaceEdit'}

constructor TGridColorInplaceEdit.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  { 셀 안에 들어가는 편집기 — 만들어 두고 Activate 에서 보인다. Parent 를 가장 먼저. }
  if AOwner is TWinControl then
  begin
    Parent := TWinControl(AOwner);
  end;

  Visible := False;
  ShowText := True;
end;

procedure TGridColorInplaceEdit.SetEditorHost(const AHost: IGridEditorHost);
begin
  FHost := AHost;
end;

procedure TGridColorInplaceEdit.Activate(const ACellRect: TRect;
  const AContext: TInplaceEditContext; const AText: string);
begin
  Color := GridCellToColor(AText, clBlack);

  SetBounds(ACellRect.Left, ACellRect.Top, ACellRect.Width + 1, ACellRect.Height + 1);
  Visible := True;
  SetFocus;
end;

procedure TGridColorInplaceEdit.PostActivate;
begin
  { 팔레트를 자동으로 띄우지 않는다 — 셀에 들어오기만 해도 팝업이 뜨면 방향키로 셀을
    지나갈 수 없다. 사용자가 한 번 더 누르면 DoClick 이 띄운다. }
end;

function TGridColorInplaceEdit.GetValue(out AAccepted: Boolean): string;
begin
  AAccepted := True;
  Result := ColorToString(Color);
end;

procedure TGridColorInplaceEdit.Deactivate;
begin
  Visible := False;
end;

function TGridColorInplaceEdit.IsModalActive: Boolean;
begin
  Result := FInPalette;
end;

procedure TGridColorInplaceEdit.DoClick;
begin
  { inherited 가 ShowPalette 의 추적 루프를 돌린다 — 그동안 IsModalActive 가 True 여야
    그리드가 편집을 닫지 않는다. }
  FInPalette := True;
  try
    inherited;
  finally
    FInPalette := False;
  end;

  { 색을 고르고 팝업이 닫혔다 — 그 값으로 확정한다. }
  if Assigned(FHost) then
  begin
    FHost.EditorCommit;
  end;
end;

procedure TGridColorInplaceEdit.DoExit;
begin
  inherited;

  if not FInPalette and Assigned(FHost) then
  begin
    FHost.EditorCommit;
  end;
end;

procedure TGridColorInplaceEdit.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if FInPalette then
  begin
    inherited;
    Exit;
  end;

  if (Key = VK_RETURN) and Assigned(FHost) then
  begin
    Key := 0;
    FHost.EditorCommit;
    Exit;
  end;

  if (Key = VK_ESCAPE) and Assigned(FHost) then
  begin
    Key := 0;
    FHost.EditorCancel;
    Exit;
  end;

  inherited;
end;

{$ENDREGION}

{$REGION 'TGridFontInplaceEdit'}

constructor TGridFontInplaceEdit.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  if AOwner is TWinControl then
  begin
    Parent := TWinControl(AOwner);
  end;

  Visible := False;
  Standalone := False;        // 테두리 없음 + 좁은 패딩 — 기본 편집기와 같은 모양
  ShowClearButton := False;   // 셀에서 X 버튼은 자리만 차지한다
end;

procedure TGridFontInplaceEdit.SetEditorHost(const AHost: IGridEditorHost);
begin
  FHost := AHost;
end;

procedure TGridFontInplaceEdit.Activate(const ACellRect: TRect;
  const AContext: TInplaceEditContext; const AText: string);
begin
  SelectedFont := AText;

  SetBounds(ACellRect.Left, ACellRect.Top, ACellRect.Width + 1, ACellRect.Height + 1);
  Visible := True;
  SetFocus;
end;

procedure TGridFontInplaceEdit.PostActivate;
begin
end;

function TGridFontInplaceEdit.GetValue(out AAccepted: Boolean): string;
begin
  AAccepted := True;
  Result := SelectedFont;
end;

procedure TGridFontInplaceEdit.Deactivate;
begin
  Visible := False;
end;

function TGridFontInplaceEdit.IsModalActive: Boolean;
begin
  { 목록이 떠 있는 동안은 포커스도 Enter/Esc 도 목록의 것이다. }
  Result := IsDropdownOpen;
end;

procedure TGridFontInplaceEdit.DoExit;
begin
  inherited;

  if not IsDropdownOpen and Assigned(FHost) then
  begin
    FHost.EditorCommit;
  end;
end;

procedure TGridFontInplaceEdit.KeyDown(var Key: Word; Shift: TShiftState);
begin
  { 드롭다운이 열려 있으면 Enter/Esc 는 목록의 것이다 — 가로채지 않는다. }
  if IsDropdownOpen then
  begin
    inherited;
    Exit;
  end;

  if (Key = VK_RETURN) and Assigned(FHost) then
  begin
    Key := 0;
    FHost.EditorCommit;
    Exit;
  end;

  if (Key = VK_ESCAPE) and Assigned(FHost) then
  begin
    Key := 0;
    FHost.EditorCancel;
    Exit;
  end;

  inherited;
end;

{$ENDREGION}

{$REGION 'TGridFontSizeInplaceEdit'}

constructor TGridFontSizeInplaceEdit.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  if AOwner is TWinControl then
  begin
    Parent := TWinControl(AOwner);
  end;

  Visible := False;
  Standalone := False;
  ShowClearButton := False;
end;

procedure TGridFontSizeInplaceEdit.SetEditorHost(const AHost: IGridEditorHost);
begin
  FHost := AHost;
end;

procedure TGridFontSizeInplaceEdit.Activate(const ACellRect: TRect;
  const AContext: TInplaceEditContext; const AText: string);
begin
  { 주의: 셀 값은 로캘과 무관하게 점(.)으로 읽고 쓴다 — 로캘을 따르면 쉼표 로캘에서 「10.5」 가 10 으로 열리고
    12.5 가 「12,5」 로 저장되어 다른 로캘·다른 앱이 잘못 읽는다. 사람이 쳐 넣은 쉼표 값도 받는다. }
  var LSize: Double;
  if not TryStrToFloat(Trim(AText), LSize, TFormatSettings.Invariant) and
     not TryStrToFloat(Trim(AText), LSize) then
  begin
    LSize := 10;
  end;
  SelectedSize := LSize;

  SetBounds(ACellRect.Left, ACellRect.Top, ACellRect.Width + 1, ACellRect.Height + 1);
  Visible := True;
  SetFocus;
end;

procedure TGridFontSizeInplaceEdit.PostActivate;
begin
end;

function TGridFontSizeInplaceEdit.GetValue(out AAccepted: Boolean): string;
begin
  AAccepted := True;

  { 정수 크기는 소수점을 붙이지 않는다 — 셀에 '10' 이 아니라 '10.0' 이 남으면 눈에 띈다. }
  if SameValue(SelectedSize, Int(SelectedSize)) then
  begin
    Result := IntToStr(Trunc(SelectedSize));
  end
  else
  begin
    Result := FloatToStr(SelectedSize, TFormatSettings.Invariant);
  end;
end;

procedure TGridFontSizeInplaceEdit.Deactivate;
begin
  Visible := False;
end;

function TGridFontSizeInplaceEdit.IsModalActive: Boolean;
begin
  Result := IsDropdownOpen;
end;

procedure TGridFontSizeInplaceEdit.DoExit;
begin
  inherited;

  if not IsDropdownOpen and Assigned(FHost) then
  begin
    FHost.EditorCommit;
  end;
end;

procedure TGridFontSizeInplaceEdit.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if IsDropdownOpen then
  begin
    inherited;
    Exit;
  end;

  if (Key = VK_RETURN) and Assigned(FHost) then
  begin
    Key := 0;
    FHost.EditorCommit;
    Exit;
  end;

  if (Key = VK_ESCAPE) and Assigned(FHost) then
  begin
    Key := 0;
    FHost.EditorCancel;
    Exit;
  end;

  inherited;
end;

{$ENDREGION}

{$REGION 'TGridNumberInplaceEdit'}

constructor TGridNumberInplaceEdit.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  if AOwner is TWinControl then
  begin
    Parent := TWinControl(AOwner);
  end;

  Visible := False;
  Standalone := False;
  ShowClearButton := False;
  ShowCalculator := False;    // 단추만 없다 — F4 와 Alt+아래로 열린다
  NumberKind := nkDecimal;
  { Enter·Esc 가 폼의 기본·취소 단추로 가지 않게 한다 }
  SpecialKeys := [eskReturn, eskEscape];
end;

procedure TGridNumberInplaceEdit.SetEditorHost(const AHost: IGridEditorHost);
begin
  FHost := AHost;
end;

procedure TGridNumberInplaceEdit.UseFormat(const AFormat: string);
begin
  { 양수의 서식만 본다 }
  var LFormat := AFormat;
  var LEnd := LFormat.IndexOf(';');
  if LEnd >= 0 then
  begin
    LFormat := LFormat.Substring(0, LEnd);
  end;

  ThousandSeparator := (LFormat = '') or LFormat.Contains(',');

  { % 는 값과 보이는 수가 다르다 — 자릿수를 옮겨 올 수 없다 }
  if (LFormat.IndexOfAny(['0', '#']) < 0) or LFormat.Contains('%') then
  begin
    DecimalPlaces := -1;

    Exit;
  end;

  var LPlaces := 0;
  var LPad := True;
  var LPoint := LFormat.IndexOf('.');
  if LPoint >= 0 then
  begin
    for var LChar in LFormat.Substring(LPoint + 1) do
    begin
      if not CharInSet(LChar, ['0', '#']) then
      begin
        Break;
      end;

      Inc(LPlaces);
      LPad := LPad and (LChar = '0');
    end;
  end;

  DecimalPlaces := LPlaces;
  PadDecimals := LPad;
end;

procedure TGridNumberInplaceEdit.Activate(const ACellRect: TRect;
  const AContext: TInplaceEditContext; const AText: string);
begin
  if Parent is TCustomControl then
  begin
    Font.Assign(TCustomControl(Parent).Font);
    BaseFontSize := Font.Size;   // 그리드의 글꼴을 기준으로 다시 삼는다
  end;

  Alignment := AContext.Alignment;
  Increment := AContext.Increment;
  Clear;
  UseFormat(Trim(AContext.DisplayFormat));

  { 셀의 숫자는 로캘과 무관하게 적힌다. 사람의 표기로 적어 둔 셀(1.234,5)도 읽는다. }
  var LValue: TDecimal;
  if (Trim(AText) <> '') and (TDecimal.TryParse(Trim(AText), LValue) or ReadText(AText, LValue)) then
  begin
    Value := LValue;
  end;

  ErrorText := '';
  SetBounds(ACellRect.Left, ACellRect.Top, ACellRect.Width + 1, ACellRect.Height + 1);
  SelectAll;
  Visible := True;
  SetFocus;
end;

procedure TGridNumberInplaceEdit.PostActivate;
begin
end;

function TGridNumberInplaceEdit.GetValue(out AAccepted: Boolean): string;
begin
  AAccepted := FinishExpression(False);
  Result := ValueText;
end;

procedure TGridNumberInplaceEdit.Deactivate;
begin
  Visible := False;
end;

function TGridNumberInplaceEdit.IsModalActive: Boolean;
begin
  Result := CalculatorOpen;
end;

procedure TGridNumberInplaceEdit.DoExit;
begin
  inherited;

  if not CalculatorOpen and Assigned(FHost) then
  begin
    FHost.EditorCommit;
  end;
end;

procedure TGridNumberInplaceEdit.KeyDown(var Key: Word; Shift: TShiftState);
begin
  { 글자 칸과 같다: Enter 는 확정하고 다음 칸, Esc 는 취소, 화살표는 확정하고 윗줄·아랫줄. Tab 은 그리드가 건
    OnKeyDown 으로 간다. }
  var LForGrid := (Key = VK_RETURN) or (Key = VK_ESCAPE) or
    (((Key = VK_UP) or (Key = VK_DOWN)) and ([ssCtrl, ssAlt] * Shift = []));
  if LForGrid and not CalculatorOpen and (Parent is TCustomGrid) and
    TCustomGrid(Parent).TakesChildKey(Self, Key, Shift) then
  begin
    Key := 0;

    Exit;
  end;

  inherited;
end;

{$ENDREGION}

initialization
  TGridEditors.Register('color',
    function(AOwner: TWinControl): IGridInplaceEditor
    begin
      Result := TGridColorInplaceEdit.Create(AOwner);
    end);

  TGridEditors.Register('font',
    function(AOwner: TWinControl): IGridInplaceEditor
    begin
      Result := TGridFontInplaceEdit.Create(AOwner);
    end);

  TGridEditors.Register('fontsize',
    function(AOwner: TWinControl): IGridInplaceEditor
    begin
      Result := TGridFontSizeInplaceEdit.Create(AOwner);
    end);

  TGridEditors.Register('number',
    function(AOwner: TWinControl): IGridInplaceEditor
    begin
      Result := TGridNumberInplaceEdit.Create(AOwner);
    end);

end.
