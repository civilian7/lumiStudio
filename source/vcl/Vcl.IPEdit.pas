/// <summary>
///   IPv4 address input box <see cref="TIPEdit"/>: four cells separated by dots, each 0 to 255.
/// </summary>
/// <remarks>
///   <c>Text</c> is exactly what is shown on screen. It is an empty string if all four cells are empty; if only some
///   are filled, the three dots remain (<c>192.168..</c>) and it does not read as an address. Check with
///   <see cref="TCustomIPEdit.IsComplete"/> or <see cref="TCustomIPEdit.TryGetAddress"/> before using it as an
///   address.
///   <para>All functionality is in <see cref="TCustomIPEdit"/>; <see cref="TIPEdit"/> only exposes properties.</para>
/// </remarks>
unit Vcl.IPEdit;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  Winapi.Windows,
  Vcl.Base.Controls,
  Vcl.WinControls,
  Vcl.Direct2D,
  Vcl.EditMenu,
  Vcl.Edit;
{$ENDREGION}

type
  /// <summary>
  ///   Base of the IPv4 address input box.
  /// </summary>
  TCustomIPEdit = class(TCustomEdit)
  private
    const
      CLastPart = 3;
      CPartDigits = 3;
      CLargest = 255;
    type
      TParts = array[0..CLastPart] of string;
  private
    { the text last notified }
    FKnownText: string;
    { where it stopped by itself after filling a cell. A dot typed out of habit is skipped, and extra digits are not accepted }
    FFilledText: string;
    FFilledCaret: Integer;
    { three digits were typed in the last cell. No more are accepted even if dropping a leading 0 makes it look short }
    FFilledWhole: Boolean;
    { a selection it made itself. Not one made by a person }
    FOwnStart: Integer;
    FOwnLength: Integer;
    function  AtFilled: Boolean;
    function  CellWidth: Single;
    function  DotWidth: Single;
    procedure DeletePart(AForward: Boolean);
    function  FaultyPart(out AReason: string): Integer;
    procedure FinishInput;
    function  GetAddress: Cardinal;
    function  GetIsComplete: Boolean;
    function  GetIsEmpty: Boolean;
    function  GetOctet(AIndex: Integer): Byte;
    function  PartAt(APos: Integer): Integer;
    function  PartStart(AIndex: Integer): Integer;
    procedure SelectPart(AIndex: Integer);
    procedure SetAddress(AValue: Cardinal);
    procedure SetOctet(AIndex: Integer; AValue: Byte);
    procedure TypeDigit(ADigit: Char);
    procedure TypeSeparator;
    procedure WidenOwnSelection;
    class function JoinParts(const AParts: TParts): string; static;
    class function PartOffset(AIndex: Integer; ACellWidth, ADotWidth, ATextWidth: Single): Single; static;
    class function ReadParts(const AText: string; out AParts: TParts; out AReason: string): Boolean; static;
    class function SplitParts(const AText: string): TParts; static;
    class function WithoutZeros(const APart: string): string; static;
  protected
    function  ClipboardText: string; override;
    procedure DeleteSelection; override;
    procedure DoChange; override;
    procedure DoExit; override;
    procedure DrawShownText(const AText: string; AX, AY: Single; const AColor: TColorArgb); override;
    function  EditMenuCommands: TEditMenuCommands; override;
    function  IsFilled: Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); override;
    function  MeasureUpTo(const AStr: string; ACount: Integer): Single; override;
    procedure PasteText(const AText: string); override;
    function  PosAtX(X: Single): Integer; override;
    procedure SelectWordAt(APos: Integer); override;
    procedure SetMessageText(const AValue: string); override;
    procedure TextAssigned; override;
    function  TextLeft: Single; override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>
    ///   Copies the whole address. If a person selected a part, copies only that.
    /// </summary>
    procedure CopyToClipboard; override;
    /// <summary>Cuts the whole address. If a person selected a part, cuts only that.</summary>
    procedure CutToClipboard; override;
    function  FinishEdit: Boolean; override;
    /// <summary>
    ///   Inserts as if typed. If not a single character, it must be a whole address (<c>10.0.0.1</c>) or digits to put in
    ///   one cell; otherwise it is not accepted and the reason is shown.
    /// </summary>
    procedure InsertText(const AStr: string); override;
    /// <summary>See <see cref="Vcl.Base.Controls.TControl.InputUnread"/>.</summary>
    function  InputUnread(out AReason: string): Boolean; override;
    function  LeaveByKey: Boolean; override;
    /// <summary>Reads the address.</summary>
    /// <param name="AAddress">32-bit value with the first cell as the highest byte. 192.168.0.1 is $C0A80001.</param>
    /// <returns>True if all four cells are filled. Otherwise <c>AAddress</c> is 0.</returns>
    function  TryGetAddress(out AAddress: Cardinal): Boolean;
    function  ValidateInput(out AError: string): Boolean; override;
    procedure UIASetValue(const AValue: string); override;

    /// <summary>
    ///   32-bit value with the first cell as the highest byte (the form <c>TIpAddress.FromUInt32</c> and <c>ToUInt32</c> of <c>Net.IpUtils</c> use).
    /// </summary>
    /// <exception cref="EConvertError">When read while the four cells are not all filled.</exception>
    property Address: Cardinal read GetAddress write SetAddress;
    /// <summary>True if all four cells are empty. <c>0.0.0.0</c> is not empty.</summary>
    property IsEmpty: Boolean read GetIsEmpty;
    /// <summary>True if all four cells are values from 0 to 255.</summary>
    property IsComplete: Boolean read GetIsComplete;
    /// <summary>Value of one cell. 0, 1, 2, 3 from the left.</summary>
    /// <exception cref="EConvertError">When read while that cell is empty or over 255.</exception>
    /// <exception cref="ERangeError">A cell other than 0 to 3.</exception>
    property Octets[AIndex: Integer]: Byte read GetOctet write SetOctet;
  end;

  /// <summary>
  ///   IPv4 address input box. Move between four cells accepting 0 to 255 with the dot or space.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TIPEdit = class(TCustomIPEdit)
  published
    property ImeMode default imDisable;
    property TabOrder;
    property TabStop;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Math;
{$ENDREGION}

resourcestring
  SIPEditNoAddress = '"%s" is not an IPv4 address';
  SIPEditNoOctet = 'Part %d of the IP address has no value';
  SIPEditNoSuchOctet = 'An IPv4 address has no part %d';

const
  { 숫자와 점 사이의 틈(96DPI) }
  CDotGap = 2;

{ 빈칸으로 보는 글자 }
function IsBlank(AChar: Char): Boolean;
begin
  Result := (AChar <= ' ') or (AChar = #$00A0) or (AChar = #$3000) or (AChar = #$FEFF) or (AChar = #$200B);
end;

{ 전각 글자는 반각으로, 고리점은 점으로. }
function HalfWidth(AChar: Char): Char;
begin
  Result := AChar;
  if (AChar >= #$FF01) and (AChar <= #$FF5E) then
  begin
    Result := Char(Ord(AChar) - $FEE0);
  end
  else
  if (AChar = #$3002) or (AChar = #$FF61) then
  begin
    Result := '.';
  end;
end;

{ 앞뒤의 빈칸을 떼고 반각으로 }
function Plain(const AText: string): string;
begin
  var LFirst := 1;
  var LLast := Length(AText);
  while (LFirst <= LLast) and IsBlank(AText[LFirst]) do
  begin
    Inc(LFirst);
  end;

  while (LLast >= LFirst) and IsBlank(AText[LLast]) do
  begin
    Dec(LLast);
  end;

  Result := Copy(AText, LFirst, LLast - LFirst + 1);
  for var I := 1 to Length(Result) do
  begin
    Result[I] := HalfWidth(Result[I]);
  end;
end;

function IsNumber(const AText: string): Boolean;
begin
  Result := AText <> '';
  for var LChar in AText do
  begin
    Result := Result and CharInSet(LChar, ['0'..'9']);
  end;
end;

function RangeReason: string;
begin
  Result := OutsideRange('0', '255');
end;

{$REGION 'TCustomIPEdit: 네 칸'}

constructor TCustomIPEdit.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle - [csSetCaption];
  { 한글 상태에서도 숫자와 점이 그대로 들어온다 }
  ImeMode := imDisable;
  FFilledCaret := -1;
  FOwnStart := -1;
end;

class function TCustomIPEdit.SplitParts(const AText: string): TParts;
begin
  { 문자열의 배열은 부른 쪽의 것이 남아 있다 }
  Result := Default(TParts);

  var LPart := 0;
  for var LChar in AText do
  begin
    if (LChar = '.') and (LPart < CLastPart) then
    begin
      Inc(LPart);
    end
    else
    begin
      Result[LPart] := Result[LPart] + LChar;
    end;
  end;
end;

{ 모두 비었으면 빈 글, 하나라도 찼으면 점 셋 }
class function TCustomIPEdit.JoinParts(const AParts: TParts): string;
begin
  Result := AParts[0] + '.' + AParts[1] + '.' + AParts[2] + '.' + AParts[3];
  if Length(Result) = CLastPart then
  begin
    Result := '';
  end;
end;

class function TCustomIPEdit.WithoutZeros(const APart: string): string;
begin
  Result := if APart = '' then '' else IntToStr(StrToInt(APart));
end;

{ 네 칸의 꼴이면 True. 빈 칸은 받는다 — 네 칸이 다 있어야 하는지는 부른 쪽이 본다. }
class function TCustomIPEdit.ReadParts(const AText: string; out AParts: TParts; out AReason: string): Boolean;
begin
  AReason := SLangDef('input.pattern', '형식이 맞지 않습니다.');
  AParts := Default(TParts);

  var LText := Plain(AText);
  if LText = '' then
  begin
    AReason := '';

    Exit(True);
  end;

  if LText.CountChar('.') <> CLastPart then
  begin
    Exit(False);
  end;

  AParts := SplitParts(LText);
  for var LPart in AParts do
  begin
    if (LPart <> '') and (not IsNumber(LPart) or (Length(LPart) > CPartDigits)) then
    begin
      Exit(False);
    end;
  end;

  for var I := 0 to CLastPart do
  begin
    AParts[I] := WithoutZeros(AParts[I]);
    if StrToIntDef(AParts[I], 0) > CLargest then
    begin
      AReason := RangeReason;

      Exit(False);
    end;
  end;

  AReason := '';
  Result := True;
end;

{ 캐럿 자리가 든 칸 }
function TCustomIPEdit.PartAt(APos: Integer): Integer;
begin
  Result := 0;
  for var I := 1 to Min(APos, Length(FText)) do
  begin
    if FText[I] = '.' then
    begin
      Inc(Result);
    end;
  end;
end;

function TCustomIPEdit.PartStart(AIndex: Integer): Integer;
begin
  Result := 0;
  var LParts := SplitParts(FText);
  for var I := 0 to AIndex - 1 do
  begin
    Inc(Result, Length(LParts[I]) + 1);
  end;

  Result := Min(Result, Length(FText));
end;

procedure TCustomIPEdit.SelectPart(AIndex: Integer);
begin
  var LStart := PartStart(AIndex);
  SelectRange(LStart, LStart + Length(SplitParts(FText)[AIndex]));
  FOwnStart := SelStart;
  FOwnLength := SelLength;
end;

{ 스스로 고른 칸이거나 고른 것이 없으면 전체를 고른다 — 복사와 잘라내기는 주소 하나가 단위다 }
procedure TCustomIPEdit.WidenOwnSelection;
begin
  if not HasSel or ((SelStart = FOwnStart) and (SelLength = FOwnLength)) then
  begin
    SelectAll;
  end;
end;

{ 받을 수 없는 칸의 번호와 까닭. 없으면 -1. 넘친 칸이 빈 칸보다 먼저다. }
function TCustomIPEdit.FaultyPart(out AReason: string): Integer;
begin
  Result := -1;
  AReason := '';
  if FText = '' then
  begin
    Exit;
  end;

  var LParts := SplitParts(FText);
  for var I := 0 to CLastPart do
  begin
    if StrToIntDef(LParts[I], 0) > CLargest then
    begin
      AReason := RangeReason;

      Exit(I);
    end;
  end;

  for var I := 0 to CLastPart do
  begin
    if LParts[I] = '' then
    begin
      AReason := SLangDef('input.ipaddress', 'IP 주소의 네 칸을 모두 입력하십시오.');

      Exit(I);
    end;
  end;
end;

{$ENDREGION}

{$REGION 'TCustomIPEdit: 값'}

function TCustomIPEdit.GetIsEmpty: Boolean;
begin
  Result := FText = '';
end;

function TCustomIPEdit.GetIsComplete: Boolean;
begin
  var LReason: string;
  Result := (FText <> '') and (FaultyPart(LReason) < 0);
end;

function TCustomIPEdit.TryGetAddress(out AAddress: Cardinal): Boolean;
begin
  AAddress := 0;
  Result := GetIsComplete;
  if not Result then
  begin
    Exit;
  end;

  for var LPart in SplitParts(FText) do
  begin
    AAddress := (AAddress shl 8) or Cardinal(StrToInt(LPart));
  end;
end;

function TCustomIPEdit.GetAddress: Cardinal;
begin
  if not TryGetAddress(Result) then
  begin
    raise EConvertError.CreateFmt(SIPEditNoAddress, [FText]);
  end;
end;

procedure TCustomIPEdit.SetAddress(AValue: Cardinal);
begin
  Text := Format('%d.%d.%d.%d', [AValue shr 24, (AValue shr 16) and $FF, (AValue shr 8) and $FF, AValue and $FF]);
end;

function TCustomIPEdit.GetOctet(AIndex: Integer): Byte;
begin
  if (AIndex < 0) or (AIndex > CLastPart) then
  begin
    raise ERangeError.CreateFmt(SIPEditNoSuchOctet, [AIndex]);
  end;

  var LValue := StrToIntDef(SplitParts(FText)[AIndex], -1);
  if (LValue < 0) or (LValue > CLargest) then
  begin
    raise EConvertError.CreateFmt(SIPEditNoOctet, [AIndex]);
  end;

  Result := LValue;
end;

procedure TCustomIPEdit.SetOctet(AIndex: Integer; AValue: Byte);
begin
  if (AIndex < 0) or (AIndex > CLastPart) then
  begin
    raise ERangeError.CreateFmt(SIPEditNoSuchOctet, [AIndex]);
  end;

  var LParts := SplitParts(FText);
  LParts[AIndex] := IntToStr(AValue);
  Text := JoinParts(LParts);
end;

{ 코드가 Text 에 넣은 글. 주소의 꼴이 아니면 원래 글로 되돌리고 알린다. }
procedure TCustomIPEdit.TextAssigned;
begin
  if csDestroying in ComponentState then
  begin
    inherited;

    Exit;
  end;

  var LParts: TParts;
  var LReason: string;
  var LGiven := FText;
  var LTaken := ReadParts(LGiven, LParts, LReason);
  var LText := if LTaken then JoinParts(LParts) else FKnownText;

  { 01.2.3.4 를 1.2.3.4 에 넣은 것처럼 다듬으면 같은 글이면 바뀐 것이 아니다 }
  var LChanged := LText <> FKnownText;
  FText := LText;
  FCaret := if Focused then Length(FText) else 0;
  FKnownText := FText;

  if not LTaken then
  begin
    raise EConvertError.CreateFmt(SIPEditNoAddress, [LGiven]);
  end;

  ClearRuleError;
  if LChanged then
  begin
    inherited;
  end;
end;

procedure TCustomIPEdit.SetMessageText(const AValue: string);
begin
  var LParts: TParts;
  var LReason: string;
  if ReadParts(AValue, LParts, LReason) then
  begin
    inherited SetMessageText(JoinParts(LParts));
  end;
end;

procedure TCustomIPEdit.UIASetValue(const AValue: string);
begin
  var LParts: TParts;
  var LReason: string;
  if not IsReadOnly and ReadParts(AValue, LParts, LReason) then
  begin
    ReplaceTextByUser(JoinParts(LParts));
  end;
end;

{$ENDREGION}

{$REGION 'TCustomIPEdit: 입력'}

function TCustomIPEdit.AtFilled: Boolean;
begin
  Result := (FFilledCaret = FCaret) and (FFilledText = FText);
end;

procedure TCustomIPEdit.InsertText(const AStr: string);
begin
  if IsReadOnly or (AStr = '') then
  begin
    Exit;
  end;

  if Length(AStr) > 1 then
  begin
    PasteText(AStr);

    Exit;
  end;

  var LChar := HalfWidth(AStr[1]);
  if CharInSet(LChar, ['0'..'9']) then
  begin
    TypeDigit(LChar);
  end
  else
  { 쉼표: 소수점이 쉼표인 로캘의 숫자 키패드 }
  if (LChar = '.') or (LChar = ',') or IsBlank(LChar) then
  begin
    TypeSeparator;
  end;
end;

{ 점은 다음 칸으로 간다. 빈 칸은 건너뛰지 않는다 — 두 번 친 점이 칸 하나를 비워 두지 않게. }
procedure TCustomIPEdit.TypeSeparator;
begin
  if AtFilled then
  begin
    { 192 를 채워 이미 넘어온 뒤에 습관으로 친 점 }
    FFilledCaret := -1;

    Exit;
  end;

  var LPart := PartAt(SelLo);
  var LParts := SplitParts(FText);
  if (LPart = CLastPart) or (LParts[LPart] = '') then
  begin
    Exit;
  end;

  if StrToInt(LParts[LPart]) > CLargest then
  begin
    TellReason(RangeReason);

    Exit;
  end;

  SelectPart(LPart + 1);
end;

procedure TCustomIPEdit.TypeDigit(ADigit: Char);
begin
  { 점만 고른 것은 고른 숫자가 없는 것이다 }
  if HasSel and (StringReplace(SelText, '.', '', [rfReplaceAll]) = '') then
  begin
    MoveCaret(SelLo, False);
  end;

  if not HasSel and ((Length(SplitParts(FText)[PartAt(FCaret)]) >= CPartDigits) or
    (AtFilled and FFilledWhole)) then
  begin
    { 숫자를 말없이 버리지 않는다 }
    TellReason(TooManyDigits(CPartDigits));

    Exit;
  end;

  PushUndo(if HasSel then 0 else 1);
  DeleteSelection;

  var LPart := PartAt(FCaret);
  var LColumn := FCaret - PartStart(LPart) + 1;
  var LParts := SplitParts(FText);
  Insert(ADigit, LParts[LPart], LColumn);

  var LAtEnd := LColumn = Length(LParts[LPart]);
  var LValue := StrToInt(LParts[LPart]);
  var LWhole := Length(LParts[LPart]) = CPartDigits;
  if LWhole then
  begin
    { 앞의 0 은 뗀다 — 010 을 8진수로 읽는 프로그램이 있다 }
    var LShort := WithoutZeros(LParts[LPart]);
    LColumn := Max(LColumn - (Length(LParts[LPart]) - Length(LShort)), 0);
    LParts[LPart] := LShort;
  end;

  { 한 자리를 더 치면 255 를 넘는다 }
  var LFull := LWhole or (LParts[LPart][1] <> '0') and (LValue * 10 > CLargest);

  FText := JoinParts(LParts);
  FCaret := PartStart(LPart) + LColumn;
  Deselect;
  FFilledCaret := -1;

  if LFull and LAtEnd and (LValue <= CLargest) then
  begin
    if LPart < CLastPart then
    begin
      SelectPart(LPart + 1);
      if FreedInEvent then
      begin
        Exit;
      end;
    end;

    FFilledWhole := LWhole and (LPart = CLastPart);
    FFilledText := FText;
    FFilledCaret := FCaret;
  end;

  EnsureCaretVisible;
  Invalidate;
  DoChange;
end;

{ 주소 전체면 통째로 바꾸고, 숫자만이면 지금 칸에 친 것처럼 넣는다. 나머지는 받지 않는다. }
procedure TCustomIPEdit.PasteText(const AText: string);
begin
  var LText := Plain(AText);
  if IsReadOnly or (LText = '') then
  begin
    Exit;
  end;

  if IsNumber(LText) and (Length(LText) <= CPartDigits) then
  begin
    if StrToInt(LText) > CLargest then
    begin
      TellReason(RangeReason);

      Exit;
    end;

    { 한 칸 안에서만 — 넘친 숫자가 다음 칸으로 흘러가면 다른 주소가 된다 }
    var LStart := if HasSel then SelLo else FCaret;
    var LPart := PartAt(LStart);
    var LParts := SplitParts(FText);
    var LFrom := LStart - PartStart(LPart);
    var LCount := if HasSel then Min(SelHi - LStart, Length(LParts[LPart]) - LFrom) else 0;
    if Length(LParts[LPart]) - LCount + Length(LText) > CPartDigits then
    begin
      TellReason(TooManyDigits(CPartDigits));

      Exit;
    end;

    PushUndo(0);
    DeleteSelection;
    LParts := SplitParts(FText);
    Insert(LText, LParts[LPart], LFrom + 1);
    LFrom := Length(LParts[LPart]) - LFrom - Length(LText);
    LParts[LPart] := WithoutZeros(LParts[LPart]);
    FText := JoinParts(LParts);
    FCaret := PartStart(LPart) + Max(Length(LParts[LPart]) - LFrom, 0);
    Deselect;
    EnsureCaretVisible;
    Invalidate;
    DoChange;

    Exit;
  end;

  var LParts: TParts;
  var LReason: string;
  if ReadParts(LText, LParts, LReason) then
  begin
    for var LPart in LParts do
    begin
      if LPart = '' then
      begin
        LReason := SLangDef('input.pattern', '형식이 맞지 않습니다.');
      end;
    end;
  end;

  if LReason <> '' then
  begin
    TellReason(LReason);

    Exit;
  end;

  ReplaceTextByUser(JoinParts(LParts));
  MoveCaret(Length(FText), False);
end;

{ 숫자만 지운다. 점은 칸의 경계라 남는다. }
procedure TCustomIPEdit.DeleteSelection;
begin
  if not HasSel then
  begin
    Exit;
  end;

  var LStart := SelLo;
  var LLeft := Copy(FText, 1, LStart);
  for var I := LStart + 1 to SelHi do
  begin
    if FText[I] = '.' then
    begin
      LLeft := LLeft + '.';
    end;
  end;

  FText := JoinParts(SplitParts(LLeft + Copy(FText, SelHi + 1, MaxInt)));
  FCaret := Min(LStart, Length(FText));
  Deselect;
end;

{ Ctrl+Delete, Ctrl+Backspace: 캐럿에서 칸의 끝(앞)까지. 이미 끝이면 옆 칸을 지운다. }
procedure TCustomIPEdit.DeletePart(AForward: Boolean);
begin
  if IsReadOnly then
  begin
    Exit;
  end;

  if not HasSel then
  begin
    var LPart := PartAt(FCaret);
    var LEdge := PartStart(LPart);
    if AForward then
    begin
      Inc(LEdge, Length(SplitParts(FText)[LPart]));
    end;

    if LEdge <> FCaret then
    begin
      SelectRange(LEdge, FCaret);
    end
    else
    begin
      LPart := if AForward then LPart + 1 else LPart - 1;
      if (LPart < 0) or (LPart > CLastPart) or (FText = '') then
      begin
        Exit;
      end;

      SelectPart(LPart);
    end;
  end;

  EditDelete;
end;

procedure TCustomIPEdit.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if (ssCtrl in Shift) and not (ssAlt in Shift) then
  begin
    var LHandled := True;
    case Key of
      VK_LEFT:
        MoveCaret(0, ssShift in Shift);

      VK_RIGHT:
        MoveCaret(Length(FText), ssShift in Shift);

      VK_DELETE:
        DeletePart(True);
    else
      LHandled := False;
    end;

    if LHandled then
    begin
      Key := 0;

      Exit;
    end;
  end;

  { 칸의 끝에서 Delete 는 다음 칸의 첫 숫자를 지운다 }
  if (Key = VK_DELETE) and (Shift = []) and not IsReadOnly and not HasSel and (FCaret < Length(FText)) and
    (FText[FCaret + 1] = '.') then
  begin
    if SplitParts(FText)[PartAt(FCaret) + 1] = '' then
    begin
      MoveCaret(FCaret + 1, False);
      Key := 0;

      Exit;
    end;

    Inc(FCaret);
  end;

  inherited;
end;

procedure TCustomIPEdit.KeyPress(var Key: Char);
begin
  { Ctrl+Backspace }
  if Key = #127 then
  begin
    DeletePart(False);
    Key := #0;

    Exit;
  end;

  { 칸의 처음에서 Backspace 는 앞 칸의 끝 숫자를 지운다 }
  if (Key = #8) and not IsReadOnly and not HasSel and (FCaret > 0) and (FText[FCaret] = '.') then
  begin
    if SplitParts(FText)[PartAt(FCaret) - 1] = '' then
    begin
      MoveCaret(FCaret - 1, False);
      Key := #0;

      Exit;
    end;

    Dec(FCaret);
  end;

  inherited;
end;

function TCustomIPEdit.IsFilled: Boolean;
begin
  Result := AtFilled and (PartAt(FCaret) = CLastPart) and not HasSel and GetIsComplete;
end;

{ 지우기, 잘라내기, 실행 취소가 모두 이곳을 지난다. }
procedure TCustomIPEdit.DoChange;
begin
  HideRequiredWarning;

  { 마지막 숫자를 지우면 점만 남는다 }
  var LParts := SplitParts(FText);
  if (FText <> '') and (JoinParts(LParts) = '') then
  begin
    FText := '';
    FCaret := 0;
    Deselect;
  end;

  if FText = FKnownText then
  begin
    { 점만 골라 지웠다 }
    Invalidate;

    Exit;
  end;

  FKnownText := FText;

  { 넘친 수는 친 그대로 두고 오류로 보인다. 다 치지 않은 것은 떠날 때 본다. }
  var LReason: string;
  var LPart := FaultyPart(LReason);
  if (LPart >= 0) and (LParts[LPart] <> '') then
  begin
    if RuleError <> LReason then
    begin
      MessageBeep(MB_ICONWARNING);
    end;

    SetRuleError(LReason);
  end
  else
  begin
    ClearRuleError;
  end;

  inherited;
end;

{$ENDREGION}

{$REGION 'TCustomIPEdit: 떠날 때'}

{ 01 은 1 로. 값은 그대로라 알리지 않는다. }
procedure TCustomIPEdit.FinishInput;
begin
  if IsReadOnly or ([csLoading, csDestroying] * ComponentState <> []) then
  begin
    Exit;
  end;

  var LParts := SplitParts(FText);
  for var I := 0 to CLastPart do
  begin
    LParts[I] := WithoutZeros(LParts[I]);
  end;

  var LText := JoinParts(LParts);
  if LText <> FText then
  begin
    FText := LText;
    FKnownText := LText;
    FCaret := Min(FCaret, Length(FText));
    Deselect;
    Invalidate;
  end;

  var LReason: string;
  if FaultyPart(LReason) >= 0 then
  begin
    SetRuleError(LReason);
  end;
end;

procedure TCustomIPEdit.DoExit;
begin
  FinishInput;
  FFilledCaret := -1;

  inherited;
end;

{ 일부만 찬 칸은 떠날 수 있다 — 다른 칸을 보고 와서 마저 칠 수 있게. 넘친 수는 고칠 때까지 막는다. }
function TCustomIPEdit.LeaveByKey: Boolean;
begin
  var LReason: string;
  var LPart := FaultyPart(LReason);
  if not IsReadOnly and (LPart >= 0) and (SplitParts(FText)[LPart] <> '') then
  begin
    SelectPart(LPart);
    SetRuleError(LReason);
    TellReason(LReason);

    Exit(False);
  end;

  Result := inherited;
end;

function TCustomIPEdit.FinishEdit: Boolean;
begin
  { 손대지 않은 칸은 그대로 둔다 }
  if Vcl.Base.Controls.FinishingInPlace and not BeforeKept then
  begin
    Exit(inherited);
  end;

  FinishInput;

  var LReason: string;
  if InputUnread(LReason) then
  begin
    TellReason(LReason);

    Exit(False);
  end;

  Result := inherited;
end;

function TCustomIPEdit.InputUnread(out AReason: string): Boolean;
begin
  AReason := '';
  Result := not IsReadOnly and (FaultyPart(AReason) >= 0);
  if Result then
  begin
    SetRuleError(AReason);
  end;
end;

function TCustomIPEdit.ValidateInput(out AError: string): Boolean;
begin
  if FaultyPart(AError) < 0 then
  begin
    Exit(inherited);
  end;

  var LName := ValidationDisplayName;
  if LName <> '' then
  begin
    AError := LName + ': ' + AError;
  end;

  Result := False;
end;

{$ENDREGION}

{$REGION 'TCustomIPEdit: 클립보드'}

procedure TCustomIPEdit.CopyToClipboard;
begin
  WidenOwnSelection;

  inherited;
end;

procedure TCustomIPEdit.CutToClipboard;
begin
  if not IsReadOnly then
  begin
    WidenOwnSelection;
  end;

  inherited;
end;

function TCustomIPEdit.ClipboardText: string;
begin
  { 01 을 다 치지 않은 채 복사해도 1 로 }
  Result := inherited;
  if Result = FText then
  begin
    var LParts := SplitParts(FText);
    for var I := 0 to CLastPart do
    begin
      LParts[I] := WithoutZeros(LParts[I]);
    end;

    Result := JoinParts(LParts);
  end;
end;

function TCustomIPEdit.EditMenuCommands: TEditMenuCommands;
begin
  Result := inherited;

  { 고른 것이 없어도 전체를 복사하고 잘라낸다 }
  if FText <> '' then
  begin
    Include(Result, emcCopy);
    if not IsReadOnly then
    begin
      Include(Result, emcCut);
    end;
  end;
end;

{$ENDREGION}

{$REGION 'TCustomIPEdit: 놓기와 그리기'}

function TCustomIPEdit.CellWidth: Single;
begin
  Result := D2D.TextPrefixWidth('000', CPartDigits);
end;

function TCustomIPEdit.DotWidth: Single;
begin
  Result := D2D.TextPrefixWidth('.', 1) + 2 * MulDiv(CDotGap, CurrentPPI, 96);
end;

{ 칸의 글이 시작하는 X — 칸 가운데에 놓는다 }
class function TCustomIPEdit.PartOffset(AIndex: Integer; ACellWidth, ADotWidth, ATextWidth: Single): Single;
begin
  Result := AIndex * (ACellWidth + ADotWidth) + (ACellWidth - ATextWidth) / 2;
end;

function TCustomIPEdit.TextLeft: Single;
begin
  var LContent := GetEditContentRect;
  Result := LContent.Left - FScrollX;
  if D2D = nil then
  begin
    Exit;
  end;

  { 정렬은 네 칸 전체로 셈한다 — 치는 동안 자리가 움직이지 않는다 }
  var LSpare := LContent.Width - (CellWidth * (CLastPart + 1) + DotWidth * CLastPart);
  if LSpare > 0 then
  begin
    case EffectiveAlignment of
      taRightJustify:
        Result := Result + LSpare;

      taCenter:
        Result := Result + LSpare / 2;
    end;
  end;
end;

function TCustomIPEdit.MeasureUpTo(const AStr: string; ACount: Integer): Single;
begin
  if D2D = nil then
  begin
    Exit(0);
  end;

  var LPart := 0;
  var LStart := 0;
  for var I := 1 to Min(ACount, Length(AStr)) do
  begin
    if (AStr[I] = '.') and (LPart < CLastPart) then
    begin
      Inc(LPart);
      LStart := I;
    end;
  end;

  var LParts := SplitParts(AStr);
  Result := PartOffset(LPart, CellWidth, DotWidth, D2D.TextPrefixWidth(LParts[LPart], Length(LParts[LPart]))) +
    D2D.TextPrefixWidth(LParts[LPart], Max(Min(ACount, Length(AStr)) - LStart, 0));
end;

function TCustomIPEdit.PosAtX(X: Single): Integer;
begin
  if (D2D = nil) or (FText = '') then
  begin
    Exit(0);
  end;

  { 점은 가까운 쪽 칸의 것이다 }
  var LStep := CellWidth + DotWidth;
  var LX := X - TextLeft;
  var LPart := EnsureRange(Floor((LX + DotWidth / 2) / LStep), 0, CLastPart);
  Result := PartStart(LPart);

  var LParts := SplitParts(FText);
  var LLength := Length(LParts[LPart]);
  var LColumnX := LX - PartOffset(LPart, CellWidth, DotWidth, D2D.TextPrefixWidth(LParts[LPart], LLength));
  if (LLength > 0) and (LColumnX > 0) then
  begin
    Inc(Result, EnsureRange(D2D.ColumnFromX(LParts[LPart], LColumnX), 0, LLength));
  end;
end;

procedure TCustomIPEdit.DrawShownText(const AText: string; AX, AY: Single; const AColor: TColorArgb);
begin
  var LParts := SplitParts(AText);
  var LCell := CellWidth;
  var LDot := DotWidth;
  for var I := 0 to CLastPart do
  begin
    if LParts[I] <> '' then
    begin
      D2D.DrawText(LParts[I],
        AX + PartOffset(I, LCell, LDot, D2D.TextPrefixWidth(LParts[I], Length(LParts[I]))), AY, AColor);
    end;

    if I < CLastPart then
    begin
      D2D.DrawText('.', AX + I * (LCell + LDot) + LCell + MulDiv(CDotGap, CurrentPPI, 96), AY, AColor);
    end;
  end;
end;

procedure TCustomIPEdit.SelectWordAt(APos: Integer);
begin
  { 두 번 누르면 그 칸을 고른다. 사람이 고른 것이라 복사도 그 칸만 한다. }
  SelectPart(PartAt(APos));
  FOwnStart := -1;
end;

{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TIPEdit]);

end.
