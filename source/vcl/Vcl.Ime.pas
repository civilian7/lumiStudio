/// <summary>
///   Input method (IME) mode control helpers. Gathers only what is needed to set the input state to one of
///   alphanumeric/native/disabled when an edit control receives focus.
/// </summary>
/// <remarks>
///   <para>Korean and Chinese: <c>imOpen</c> and every value named after a language (<c>imHanguel</c>,
///   <c>imChinese</c>, <c>imHira</c> ...) are the input method's own language; <c>imClose</c>, <c>imSAlpha</c> and
///   <c>imAlpha</c> are English letters. Japanese: each value is the mode it names - hiragana, full or half width
///   katakana, full width letters - and <c>imClose</c> and <c>imSAlpha</c> turn the input method off.</para>
///
///   <para>An environment without an IME is the normal path. Without an input method, as on US English
///   Windows, <c>ImmGetContext</c> returns 0 — not a failure but "nothing to do", so all functions quietly exit.</para>
/// </remarks>
unit Vcl.Ime;

interface

{$REGION 'uses'}
uses
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  Winapi.Imm,
  Vcl.Base.Controls;
{$ENDREGION}

type
  /// <summary>Lets the enumeration name of the input method mode be read as a string.</summary>
  TImeModeHelper = record helper for TImeMode
    /// <summary>Returns the enumeration name of the input method mode.</summary>
    function ToString: string;
  end;

/// <summary>
///   Whether the keyboard layout active now is a CJK input method.
/// </summary>
/// <returns>True for a Korean, Japanese or Chinese input method.</returns>
/// <remarks>
///   Warning: always ask before setting native mode. Setting the NATIVE bit on an English layout is ignored for lack
///   of an input method (luckily) or turns on the native mode of some unrelated input method.
/// </remarks>
function ImeIsCjkLayout: Boolean;

/// <summary>
///   Applies an input method mode to a window. Call it when focus is received.
/// </summary>
/// <param name="AHandle">Target window handle. Does nothing if 0.</param>
/// <param name="AMode">Mode to apply.</param>
/// <param name="ASavedContext">
///   Variable to keep the input context detached by <c>imDisable</c>. Needed for restoring.
/// </param>
/// <remarks>
///   Warning: <c>imDisable</c> detaches the context, so it must be restored with
///   <see cref="ImeRestore"/> — otherwise the input method stays dead forever when that window is used again.
/// </remarks>
procedure ImeApply(AHandle: HWND; AMode: TImeMode; var ASavedContext: HIMC);

/// <summary>
///   Restores the input context detached by <see cref="ImeApply"/>.
///   Call it when losing focus or destroying the window.
/// </summary>
procedure ImeRestore(AHandle: HWND; var ASavedContext: HIMC);

/// <summary>
///   Positions the composition and candidate windows at the caret.
/// </summary>
/// <param name="AHandle">Target window handle.</param>
/// <param name="ACaret">Top left of the caret (client coordinates).</param>
/// <param name="ALineHeight">Height of one line (pixels).</param>
/// <param name="AClient">Control client area.</param>
/// <remarks>
///   Warning: setting only the composition window makes the candidate list cover the input point in Japanese and
///   Chinese. The candidate window position (<c>CFS_CANDIDATEPOS</c>) and exclusion area (<c>CFS_EXCLUDE</c>) are
///   given together.
/// </remarks>
procedure ImeSetCompositionPos(AHandle: HWND; const ACaret: TPoint;
  ALineHeight: Integer; const AClient: TRect); overload;
/// <summary>The same, with the candidate list under ATarget: the part being converted, which is not always the first
/// of a long Japanese composition.</summary>
procedure ImeSetCompositionPos(AHandle: HWND; const ACaret, ATarget: TPoint;
  ALineHeight: Integer; const AClient: TRect); overload;

/// <summary>Where the input method's own cursor is in the text being composed, 0 to ALength. ALength (after it) for a
/// single syllable, and when the input method does not say.</summary>
function ImeCursor(AHandle: HWND; ALength: Integer): Integer;

/// <summary>The part of the composition being converted now: its start from 0 and its length. Length 0 when there is
/// none, as while a Korean syllable is typed.</summary>
procedure ImeTarget(AHandle: HWND; out AStart, ALength: Integer);

/// <summary>Answers WM_IME_REQUEST of an input method that converts finished text again (the Hanja key on a word):
/// gives it the line, or reads the part of it to select.</summary>
/// <param name="ALine">The line the caret is in.</param>
/// <param name="AStart">In: the selection's start in the line, from 0. Out: the start of what to select.</param>
/// <param name="ALength">In: the selection's length. Out: how much to select.</param>
/// <param name="AResult">The message's result.</param>
/// <returns>True when the part AStart, ALength is to be selected now; what is composed next takes its place.</returns>
function ImeReconverts(var AMessage: TMessage; const ALine: string; var AStart, ALength: Integer): Boolean;

/// <summary>
///   Reads the string being composed (<c>GCS_COMPSTR</c>) or committed (<c>GCS_RESULTSTR</c>).
/// </summary>
/// <param name="AHandle">Target window handle.</param>
/// <param name="AType"><c>GCS_COMPSTR</c> or <c>GCS_RESULTSTR</c>.</param>
/// <returns>The string. Empty if not composing or there is no input method.</returns>
/// <remarks>
///   Warning: <c>ImmGetCompositionString</c> returns a byte count, not a character count.
///   Put straight into <c>SetLength</c>, the string doubles in length and the tail fills with garbage.
/// </remarks>
function ImeGetString(AHandle: HWND; AType: DWORD): string;

/// <summary>
///   Makes the composing text show in the same font as the body.
/// </summary>
/// <param name="AHandle">Target window handle.</param>
/// <param name="AFamily">Font family.</param>
/// <param name="AHeightPx">Character cell height (pixels). If 0 or less, the font size is not touched.</param>
/// <param name="ABold">Bold.</param>
/// <param name="AItalic">Italic.</param>
/// <remarks>
///   Warning: without this, the input method draws the composing text in the default UI font (usually 9pt
///   Malgun Gothic), so where the body font is large or small the text size jumps only during composition.
/// </remarks>
procedure ImeSetCompositionFont(AHandle: HWND; const AFamily: string;
  AHeightPx: Integer; ABold, AItalic: Boolean);

/// <summary>
///   Cancels the composition in progress (not completes).
/// </summary>
/// <param name="AHandle">Target window handle.</param>
/// <remarks>
///   Warning: completing it (<c>CPS_COMPLETE</c>) sends the committed string back via <c>WM_IME_COMPOSITION</c>, and
///   one more character is appended after the text already read.
/// </remarks>
procedure ImeCancel(AHandle: HWND);

/// <summary>
///   Commits the composition in progress. Call it just before losing focus.
/// </summary>
/// <param name="AHandle">Target window handle.</param>
/// <remarks>
///   Warning: if focus leaves during composition, the text disappears. The input method does not commit the
///   composition by itself even when the window loses focus — the composing text vanishes without going anywhere.
///   This is the symptom where the just-typed character evaporates when tabbing to the next cell.
///
///   <para>The committed string comes back synchronously via <c>WM_IME_COMPOSITION</c>
///   (<c>GCS_RESULTSTR</c>), so by the time this call ends it is already in the body.</para>
/// </remarks>
procedure ImeComplete(AHandle: HWND);

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.TypInfo;
{$ENDREGION}

{ the window the input method works with: a control without a window of its own takes its keys through the one
  drawing it (its Handle is a message-only window) }
function ImeWindow(AHandle: HWND): HWND;
begin
  var Unused := Point(0, 0);
  Result := KeyWindowOf(AHandle, Unused);
end;


{$REGION 'TImeModeHelper'}

function TImeModeHelper.ToString: string;
begin
  Result := GetEnumName(TypeInfo(TImeMode), Ord(Self));
end;

{$ENDREGION}

function ImeIsCjkLayout: Boolean;
begin
  var LHkl := GetKeyboardLayout(0);
  if LHkl = 0 then
  begin
    Exit(False);
  end;

  { 입력기가 아닌 순수 키보드 레이아웃이면 조합 자체가 없다. }
  if not ImmIsIME(LHkl) then
  begin
    Exit(False);
  end;

  var LLang := PRIMARYLANGID(LOWORD(NativeUInt(LHkl)));
  Result := LLang in [LANG_KOREAN, LANG_JAPANESE, LANG_CHINESE];
end;

{ opens or closes the input method and changes the conversion's bits: AClear out, ASet in }
procedure SetMode(AHandle: HWND; AIsOpen: Boolean; AClear, ASet: DWORD);
begin
  var LImc := ImmGetContext(AHandle);
  if LImc = 0 then
    Exit;
  try
    { opened first: some input methods take a conversion only while open }
    if ImmGetOpenStatus(LImc) <> AIsOpen then
      ImmSetOpenStatus(LImc, AIsOpen);
    var LConv: DWORD := 0;
    var LSent: DWORD := 0;
    if not ImmGetConversionStatus(LImc, LConv, LSent) then
      Exit;
    var LNew := (LConv and not AClear) or ASet;
    if LNew <> LConv then
      ImmSetConversionStatus(LImc, LNew, LSent);
  finally
    ImmReleaseContext(AHandle, LImc);
  end;
end;

function HasConversion(AHandle: HWND; ABits: DWORD): Boolean;
begin
  var LImc := ImmGetContext(AHandle);
  if LImc = 0 then
    Exit(False);
  var LConv: DWORD := 0;
  var LSent: DWORD := 0;
  Result := ImmGetConversionStatus(LImc, LConv, LSent) and (LConv and ABits = ABits);
  ImmReleaseContext(AHandle, LImc);
end;

procedure ApplyJapanese(AHandle: HWND; AMode: TImeMode);
const
  KANA = IME_CMODE_NATIVE or IME_CMODE_KATAKANA or IME_CMODE_FULLSHAPE;
begin
  case AMode of
    imClose, imSAlpha:
      SetMode(AHandle, False, 0, 0);
    imAlpha:
      SetMode(AHandle, True, KANA, IME_CMODE_FULLSHAPE);
    imKata:
      SetMode(AHandle, True, KANA, KANA);
    imSKata:
      SetMode(AHandle, True, KANA, IME_CMODE_NATIVE or IME_CMODE_KATAKANA);
    imHira:
      SetMode(AHandle, True, KANA, IME_CMODE_NATIVE or IME_CMODE_FULLSHAPE);
  else
    { the kana last used, hiragana when it was letters }
    if HasConversion(AHandle, IME_CMODE_NATIVE) then
      SetMode(AHandle, True, 0, 0)
    else
      SetMode(AHandle, True, KANA, IME_CMODE_NATIVE or IME_CMODE_FULLSHAPE);
  end;
end;

procedure ImeApply(AHandle: HWND; AMode: TImeMode; var ASavedContext: HIMC);
begin
  AHandle := ImeWindow(AHandle);
  if AHandle = 0 then
  begin
    Exit;
  end;

  { 모드가 imDisable 가 아니면 먼저 떼어낸 컨텍스트를 되돌린다 —
    Disabled 였다가 다른 모드로 바뀌는 경우가 있다. }
  if (AMode <> imDisable) and (ASavedContext <> 0) then
  begin
    ImeRestore(AHandle, ASavedContext);
  end;

  case AMode of
    imDisable:
      begin
        { 이미 떼어낸 상태면 두 번 떼지 않는다(원본을 0 으로 덮어써 복원 불능이 된다). }
        if ASavedContext = 0 then
        begin
          ASavedContext := ImmAssociateContext(AHandle, 0);
        end;
      end;

    imDontCare:
      ;
  else
    if not ImeIsCjkLayout then
      Exit;
    var LLang := PRIMARYLANGID(LOWORD(NativeUInt(GetKeyboardLayout(0))));
    if LLang = LANG_JAPANESE then
      ApplyJapanese(AHandle, AMode)
    else
    if AMode in [imClose, imSAlpha, imAlpha] then
      { a Chinese one stays open: closed, its Shift key would not bring Chinese back }
      SetMode(AHandle, LLang = LANG_CHINESE, IME_CMODE_NATIVE, 0)
    else
      SetMode(AHandle, True, 0, IME_CMODE_NATIVE);
  end;
end;

procedure ImeRestore(AHandle: HWND; var ASavedContext: HIMC);
begin
  AHandle := ImeWindow(AHandle);
  if (AHandle = 0) or (ASavedContext = 0) then
  begin
    Exit;
  end;

  ImmAssociateContext(AHandle, ASavedContext);
  ASavedContext := 0;
end;

procedure ImeSetCompositionPos(AHandle: HWND; const ACaret: TPoint;
  ALineHeight: Integer; const AClient: TRect);
begin
  ImeSetCompositionPos(AHandle, ACaret, ACaret, ALineHeight, AClient);
end;

procedure ImeSetCompositionPos(AHandle: HWND; const ACaret, ATarget: TPoint;
  ALineHeight: Integer; const AClient: TRect);
begin
  { a control without a window: its places as the drawing window's pixels }
  var LCaret := ACaret;
  var LTarget := ATarget;
  var LLineEnd := Point(ATarget.X, ATarget.Y + ALineHeight);
  var LArea := AClient;
  var LWindow := KeyWindowOf(AHandle, LCaret);
  KeyWindowOf(AHandle, LTarget);
  KeyWindowOf(AHandle, LLineEnd);
  KeyWindowOf(AHandle, LArea.TopLeft);
  KeyWindowOf(AHandle, LArea.BottomRight);
  if LWindow = 0 then
    Exit;

  var LImc := ImmGetContext(LWindow);
  if LImc = 0 then
    Exit;
  try
    var LForm: TCompositionForm;
    LForm.dwStyle := CFS_POINT;
    LForm.ptCurrentPos := LCaret;
    LForm.rcArea := LArea;
    ImmSetCompositionWindow(LImc, @LForm);

    { the line is kept free: the list goes under or over it }
    var LCand: TCandidateForm;
    LCand.dwIndex := 0;
    LCand.dwStyle := CFS_EXCLUDE;
    LCand.ptCurrentPos := LTarget;
    LCand.rcArea := Rect(LTarget.X, LTarget.Y, LTarget.X + 1, LLineEnd.Y);
    ImmSetCandidateWindow(LImc, @LCand);
  finally
    ImmReleaseContext(LWindow, LImc);
  end;
end;

function ImeCursor(AHandle: HWND; ALength: Integer): Integer;
begin
  Result := ALength;
  { Korean ones say 0 for the syllable being typed }
  if ALength <= 1 then
    Exit;
  AHandle := ImeWindow(AHandle);
  var LImc := ImmGetContext(AHandle);
  if LImc = 0 then
    Exit;
  var LPlace := ImmGetCompositionStringW(LImc, GCS_CURSORPOS, nil, 0);
  ImmReleaseContext(AHandle, LImc);
  if (LPlace >= 0) and (LPlace and $FFFF <= ALength) then
    Result := LPlace and $FFFF;
end;

procedure ImeTarget(AHandle: HWND; out AStart, ALength: Integer);
begin
  AStart := 0;
  ALength := 0;
  AHandle := ImeWindow(AHandle);
  var LImc := ImmGetContext(AHandle);
  if LImc = 0 then
    Exit;
  try
    { a byte for each character }
    var LCount := ImmGetCompositionStringW(LImc, GCS_COMPATTR, nil, 0);
    if LCount <= 0 then
      Exit;
    var LParts: TArray<Byte>;
    SetLength(LParts, LCount);
    ImmGetCompositionStringW(LImc, GCS_COMPATTR, @LParts[0], LCount);
    for var I := 0 to LCount - 1 do
      if LParts[I] in [ATTR_TARGET_CONVERTED, ATTR_TARGET_NOTCONVERTED] then
      begin
        if ALength = 0 then
          AStart := I;
        ALength := I - AStart + 1;
      end;
  finally
    ImmReleaseContext(AHandle, LImc);
  end;
end;

function ImeReconverts(var AMessage: TMessage; const ALine: string; var AStart, ALength: Integer): Boolean;
const
  { a line may be a whole file: this much around the caret }
  AROUND = 200;
begin
  Result := False;
  AMessage.Result := 0;
  var LFrom := Max(0, AStart - AROUND);
  case AMessage.WParam of
    IMR_RECONVERTSTRING:
      begin
        if ALength > AROUND then
          Exit;
        var LText := Copy(ALine, LFrom + 1, 2 * AROUND);
        var LSize := SizeOf(RECONVERTSTRING) + (Length(LText) + 1) * SizeOf(Char);
        if AMessage.LParam <> 0 then
        begin
          var LGiven := PRECONVERTSTRING(AMessage.LParam);
          if LGiven^.dwSize < LSize then
            Exit;
          LGiven^.dwVersion := 0;
          LGiven^.dwStrLen := Length(LText);
          LGiven^.dwStrOffset := SizeOf(RECONVERTSTRING);
          LGiven^.dwCompStrLen := ALength;
          LGiven^.dwCompStrOffset := (AStart - LFrom) * SizeOf(Char);
          LGiven^.dwTargetStrLen := ALength;
          LGiven^.dwTargetStrOffset := LGiven^.dwCompStrOffset;
          Move(PChar(LText)^, (PByte(LGiven) + SizeOf(RECONVERTSTRING))^, (Length(LText) + 1) * SizeOf(Char));
        end;
        AMessage.Result := LSize;
      end;
    IMR_CONFIRMRECONVERTSTRING:
      if AMessage.LParam <> 0 then
      begin
        var LAsked := PRECONVERTSTRING(AMessage.LParam);
        var LAt := LFrom + Integer(LAsked^.dwCompStrOffset) div SizeOf(Char);
        if LAt + Integer(LAsked^.dwCompStrLen) > Length(ALine) then
          Exit;
        AStart := LAt;
        ALength := LAsked^.dwCompStrLen;
        AMessage.Result := 1;
        Result := True;
      end;
  end;
end;

{$REGION '조합 문자열·글꼴·확정'}

function ImeGetString(AHandle: HWND; AType: DWORD): string;
begin
  AHandle := ImeWindow(AHandle);
  Result := '';

  if AHandle = 0 then
  begin
    Exit;
  end;

  var LImc := ImmGetContext(AHandle);
  if LImc = 0 then
  begin
    { 입력기가 없는 환경 — 정상이다(유닛 remarks 참조). }
    Exit;
  end;

  try
    { 주의: 돌려주는 것은 <b>바이트 수</b>다. 실패하면 음수(IMM_ERROR_*)이므로 > 0 으로 거른다. }
    var LBytes := ImmGetCompositionStringW(LImc, AType, nil, 0);
    if LBytes <= 0 then
    begin
      Exit;
    end;

    SetLength(Result, LBytes div SizeOf(Char));
    ImmGetCompositionStringW(LImc, AType, PChar(Result), LBytes);
  finally
    ImmReleaseContext(AHandle, LImc);
  end;
end;

procedure ImeSetCompositionFont(AHandle: HWND; const AFamily: string;
  AHeightPx: Integer; ABold, AItalic: Boolean);
begin
  AHandle := ImeWindow(AHandle);
  if AHandle = 0 then
  begin
    Exit;
  end;

  var LImc := ImmGetContext(AHandle);
  if LImc = 0 then
  begin
    Exit;
  end;

  try
    { 주의: 비우고 새로 채우지 않고 <b>지금 것을 읽어 고친다</b> — 문자셋·출력 정밀도처럼
      우리가 뜻을 모르는 필드를 0 으로 밀면 입력기가 엉뚱한 글꼴로 떨어진다. }
    var LFont: TLogFontW;
    if not ImmGetCompositionFontW(LImc, @LFont) then
    begin
      Exit;
    end;

    if AHeightPx > 0 then
    begin
      LFont.lfHeight := AHeightPx;
      LFont.lfWidth := 0;   { 0 = 높이에 맞춰 알아서 }
    end;

    if ABold then
    begin
      LFont.lfWeight := FW_BOLD;
    end
    else
    begin
      LFont.lfWeight := FW_NORMAL;
    end;

    LFont.lfItalic := Byte(Ord(AItalic));

    if AFamily <> '' then
    begin
      StrPLCopy(LFont.lfFaceName, AFamily, Length(LFont.lfFaceName) - 1);
    end;

    ImmSetCompositionFontW(LImc, @LFont);
  finally
    ImmReleaseContext(AHandle, LImc);
  end;
end;

/// <summary>조합에 알림 한 건을 보낸다. 취소·확정의 공통부.</summary>
procedure NotifyComposition(AHandle: HWND; AIndex: DWORD);
begin
  AHandle := ImeWindow(AHandle);
  if AHandle = 0 then
  begin
    Exit;
  end;

  var LImc := ImmGetContext(AHandle);
  if LImc = 0 then
  begin
    Exit;
  end;

  try
    ImmNotifyIME(LImc, NI_COMPOSITIONSTR, AIndex, 0);
  finally
    ImmReleaseContext(AHandle, LImc);
  end;
end;

procedure ImeCancel(AHandle: HWND);
begin
  NotifyComposition(AHandle, CPS_CANCEL);
end;

procedure ImeComplete(AHandle: HWND);
begin
  NotifyComposition(AHandle, CPS_COMPLETE);
end;

{$ENDREGION}

end.
