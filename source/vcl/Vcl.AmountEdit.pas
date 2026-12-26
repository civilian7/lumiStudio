/// <summary>
///   금액 입력 칸(TAmountEdit) — 정수 금액을 천 단위 구분 기호와 함께 받는 한 줄 입력.
/// </summary>
/// <remarks>
///   <c>TSpinEdit</c>·<c>TCalcEdit</c> 와 다른 점은 셋이다. 값이 <c>Int64</c> 정수이고, <b>빈 칸과 0 을 가르며</b>
///   (<c>IsEmpty</c>), 치는 동안에도 구분 기호가 붙어 있다. 소수·범위·증감 단추가 필요하면 그 둘을 쓴다.
/// </remarks>
unit Vcl.AmountEdit;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.Classes,
  Vcl.WinControls,
  Vcl.Edit;
{$ENDREGION}

type
  /// <summary>
  ///   금액 입력 칸. 숫자만 받고, 천 단위마다 구분 기호를 넣어 오른쪽에 붙여 보입니다.
  /// </summary>
  /// <remarks>
  ///   <code>
  ///   edtAmount.Value := 1234567;          // 「1,234,567」
  ///   if edtAmount.IsEmpty then ...        // 빈 칸 — 0 을 넣은 것과 다르다
  ///   Total := edtAmount.ValueOr(0);
  ///   </code>
  ///   <para>구분 기호는 치는 동안에도 붙어 있고, 캐럿은 <b>같은 숫자 뒤</b>에 머뭅니다. 붙여 넣은 글에서는
  ///   숫자만 남깁니다(구분 기호·공백·통화 글자를 버리고, 소수점 아래는 자릅니다).</para>
  ///   <para>주의: <c>Text</c> 에는 구분 기호가 들어 있다 — 값은 <see cref="Value"/> 로 읽는다.</para>
  ///   <para>주의: 18자리까지 받는다(<c>Int64</c> 에 넘치지 않는 자리수).</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TAmountEdit = class(TCustomEdit)
  private
    FAllowNegative: Boolean;

    function  GetIsEmpty: Boolean;
    function  GetValue: Int64;
    procedure SetValue(AValue: Int64);
    /// <summary>글에서 숫자와 부호만 뽑아 구분 기호를 넣은 글로 만든다.</summary>
    /// <param name="AText">사람이 치거나 붙여 넣은 글.</param>
    /// <param name="ADigitsLeft">
    ///   들어갈 때: 캐럿 왼쪽의 숫자 개수. 나올 때: 새 글에서 그 숫자 바로 뒤의 캐럿 자리.
    /// </param>
    function  Arrange(const AText: string; var ADigitsLeft: Integer): string;
    /// <summary>방금 바뀐 글에 구분 기호를 다시 넣고 캐럿을 같은 숫자 뒤에 둔다.</summary>
    procedure Reformat;
  protected
    /// <summary>값이 오른쪽에 붙으므로 지우기(X) 단추는 왼쪽에 둔다.</summary>
    function  ClearButtonOnLeft: Boolean; override;
    procedure DoChange; override;
    procedure DoExit; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); override;
    /// <summary>숫자만, <see cref="AllowNegative"/> 면 「-」 도 받는다.</summary>
    function  ProcessChar(var AChar: Char; APos: Integer): Boolean; override;
    /// <summary>코드가 넣은 글도 같은 꼴(숫자 + 구분 기호)로 다듬는다.</summary>
    procedure TextAssigned; override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>글을 캐럿 자리에 넣는다. 여러 글자(붙여넣기)면 소수점 아래를 자르고 숫자만 넣는다.</summary>
    procedure InsertText(const AStr: string); override;
    /// <summary>빈 칸이면 <paramref name="AEmpty"/>, 아니면 <see cref="Value"/>.</summary>
    /// <param name="AEmpty">빈 칸일 때 돌려줄 값.</param>
    function  ValueOr(AEmpty: Int64): Int64;

    /// <summary>숫자가 하나도 없는 칸인지. <c>0</c> 을 넣은 칸은 비지 않았습니다.</summary>
    property IsEmpty: Boolean read GetIsEmpty;
    /// <summary>
    ///   금액. 빈 칸은 0 으로 읽힙니다(가르려면 <see cref="IsEmpty"/>). 쓰면 구분 기호를 넣어 보입니다.
    /// </summary>
    /// <remarks>
    ///   비우려면 <c>Clear</c> 를 부릅니다 — <c>Value := 0</c> 은 「0」 을 넣습니다.
    ///   <para>주의: 코드가 넣은 음수는 <see cref="AllowNegative"/> 가 꺼져 있어도 그대로 담긴다 — 부호를 떼면
    ///   -5,000 이 말없이 5,000 이 된다. 꺼진 칸은 <b>사람이</b> 음수를 넣지 못할 뿐이다.</para>
    /// </remarks>
    property Value: Int64 read GetValue write SetValue;
  published
    /// <summary>사람이 음수를 넣을 수 있는지. 기본 False. 켜면 「-」 를 칠 때마다 부호가 뒤집힙니다. 꺼져 있으면 「-」 를
    ///   받지 않고, 음수를 붙여 넣으면 아무것도 넣지 않습니다. 이미 든 값의 부호는 바꾸지 않습니다.</summary>
    property AllowNegative: Boolean read FAllowNegative write FAllowNegative default False;
    /// <summary>금액 맞춤. 기본 오른쪽.</summary>
    property Alignment default taRightJustify;
    /// <summary>입력기. 숫자만 받는 칸이라 기본은 끔(<c>imDisable</c>).</summary>
    property ImeMode default imDisable;
    property TabOrder;
    property TabStop;

    property OnChange;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Winapi.Windows;
{$ENDREGION}

const
  { Int64 에 넘치지 않는 자리수 }
  CMaxDigits = 18;

function IsDigit(AChar: Char): Boolean; inline;
begin
  Result := (AChar >= '0') and (AChar <= '9');
end;

{ 천 단위 구분 기호 — 로캘의 것. 숫자나 부호와 헷갈리는 값이면 쉼표. }
function GroupSeparator: Char;
begin
  Result := FormatSettings.ThousandSeparator;
  if (Result < ' ') or IsDigit(Result) or (Result = '-') then
  begin
    Result := ',';
  end;
end;

{$REGION 'TAmountEdit'}

constructor TAmountEdit.Create(AOwner: TComponent);
begin
  inherited;

  Alignment := taRightJustify;
  ImeMode := imDisable;
end;

function TAmountEdit.ClearButtonOnLeft: Boolean;
begin
  Result := True;
end;

function TAmountEdit.Arrange(const AText: string; var ADigitsLeft: Integer): string;
begin
  { 숫자만 모으고, 「-」 는 개수만 센다 — 음수를 받는 칸에서는 홀수면 음수다(칠 때마다 뒤집힌다). 받지 않는 칸에서는
    사람이 친 「-」 가 여기까지 오지 않으므로, 맨 앞의 「-」 는 코드가 넣은 값의 것이다. }
  var LDigits := '';
  var LMinusCount := 0;
  for var I := 1 to Length(AText) do
  begin
    if IsDigit(AText[I]) then
    begin
      LDigits := LDigits + AText[I];
    end
    else
    if AText[I] = '-' then
    begin
      Inc(LMinusCount);
    end;
  end;

  { 앞의 0 은 뗀다(「007」 → 「7」). 0 하나는 값이다. }
  var LZeros := 0;
  while (LZeros < Length(LDigits) - 1) and (LDigits[LZeros + 1] = '0') do
  begin
    Inc(LZeros);
  end;

  Delete(LDigits, 1, LZeros);
  ADigitsLeft := Max(0, ADigitsLeft - LZeros);

  if Length(LDigits) > CMaxDigits then
  begin
    SetLength(LDigits, CMaxDigits);
  end;

  ADigitsLeft := Min(ADigitsLeft, Length(LDigits));

  var LNegative := if FAllowNegative then Odd(LMinusCount) else TrimLeft(AText).StartsWith('-');
  var LSeparator := GroupSeparator;
  Result := if LNegative then '-' else '';
  var LCaret := Length(Result);

  for var I := 1 to Length(LDigits) do
  begin
    { 뒤에서 세 자리마다 — 남은 자리수가 3의 배수가 되는 곳 앞에 넣는다. }
    if (I > 1) and ((Length(LDigits) - I + 1) mod 3 = 0) then
    begin
      Result := Result + LSeparator;
    end;

    Result := Result + LDigits[I];
    if I = ADigitsLeft then
    begin
      LCaret := Length(Result);
    end;
  end;

  ADigitsLeft := LCaret;
end;

procedure TAmountEdit.Reformat;
begin
  var LCaret := 0;
  for var I := 1 to Min(FCaret, Length(FText)) do
  begin
    if IsDigit(FText[I]) then
    begin
      Inc(LCaret);
    end;
  end;

  var LArranged := Arrange(FText, LCaret);
  if LArranged = FText then
  begin
    Exit;
  end;

  FText := LArranged;
  FCaret := LCaret;
  Deselect;
  EnsureCaretVisible;
  Invalidate;
end;

procedure TAmountEdit.DoChange;
begin
  { 주의: 알리기 <b>전에</b> 다듬는다 — OnChange 의 처리기가 Value·Text 를 읽을 때 이미 구분 기호가 든 글이어야 한다.
    치기·지우기·붙여넣기·잘라내기·실행 취소가 모두 이 한 곳을 지난다. }
  Reformat;

  inherited;
end;

procedure TAmountEdit.TextAssigned;
begin
  var LCaret := 0;
  var LArranged := Arrange(FText, LCaret);
  if LArranged <> FText then
  begin
    AssignText(LArranged);
  end;

  inherited;
end;

procedure TAmountEdit.DoExit;
begin
  { 부호만 남은 칸(「-」)은 값이 아니다 — 비운다. 「-0」 은 0 이다. }
  if (FText <> '') and (FText[1] = '-') and (GetIsEmpty or (GetValue = 0)) then
  begin
    ReplaceTextByUser(if GetIsEmpty then '' else '0');
  end;

  inherited;
end;

function TAmountEdit.ProcessChar(var AChar: Char; APos: Integer): Boolean;
begin
  Result := IsDigit(AChar) or (FAllowNegative and (AChar = '-'));
end;

procedure TAmountEdit.InsertText(const AStr: string);
begin
  { 음수를 받지 않는 칸에 붙여 넣은 음수: 「-」 만 버리면 다른 금액이 되므로 통째로 받지 않는다. }
  if (not FAllowNegative) and TrimLeft(AStr).StartsWith('-') then
  begin
    Exit;
  end;

  { 붙여 넣은 글(여러 글자): 소수점 아래는 금액이 아니다 — 「1,234.50」 을 숫자만 모으면 123450 이 된다. }
  var LText := AStr;
  var LDecimal := FormatSettings.DecimalSeparator;
  if (Length(LText) > 1) and (LDecimal <> GroupSeparator) then
  begin
    var LPoint := Pos(LDecimal, LText);
    if LPoint > 0 then
    begin
      SetLength(LText, LPoint - 1);
    end;
  end;

  inherited InsertText(LText);
end;

procedure TAmountEdit.KeyPress(var Key: Char);
begin
  { Backspace 가 구분 기호를 만나면 그 앞의 숫자를 지운다 — 기호만 지우면 다시 생겨 아무 일도 없는 것처럼 보인다. }
  if (Key = #8) and not IsReadOnly and not HasSel and (FCaret > 0) and (FCaret <= Length(FText)) and
     (FText[FCaret] = GroupSeparator) then
  begin
    Dec(FCaret);
  end;

  inherited;
end;

procedure TAmountEdit.KeyDown(var Key: Word; Shift: TShiftState);
begin
  { Delete 도 같다 — 구분 기호 뒤의 숫자를 지운다. }
  if (Key = VK_DELETE) and (Shift = []) and not IsReadOnly and not HasSel and (FCaret < Length(FText)) and
     (FText[FCaret + 1] = GroupSeparator) then
  begin
    Inc(FCaret);
  end;

  inherited;
end;

function TAmountEdit.GetIsEmpty: Boolean;
begin
  Result := True;

  for var I := 1 to Length(FText) do
  begin
    if IsDigit(FText[I]) then
    begin
      Exit(False);
    end;
  end;
end;

function TAmountEdit.GetValue: Int64;
begin
  Result := 0;

  for var I := 1 to Length(FText) do
  begin
    if IsDigit(FText[I]) then
    begin
      Result := Result * 10 + (Ord(FText[I]) - Ord('0'));
    end;
  end;

  if (FText <> '') and (FText[1] = '-') then
  begin
    Result := -Result;
  end;
end;

procedure TAmountEdit.SetValue(AValue: Int64);
begin
  { 글로 넣으면 TextAssigned 가 같은 길로 다듬는다(구분 기호·부호·자리수). 값이 같아도 빈 칸이면 「0」 을 넣는다. }
  Text := IntToStr(AValue);
end;

function TAmountEdit.ValueOr(AEmpty: Int64): Int64;
begin
  Result := if GetIsEmpty then AEmpty else GetValue;
end;

{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TAmountEdit]);

end.
