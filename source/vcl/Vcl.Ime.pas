/// <summary>
///   Input method (IME) mode control helpers. Gathers only what is needed to set the input state to one of
///   alphanumeric/native/disabled when an edit control receives focus.
/// </summary>
/// <remarks>
///   <para>Why it is not called "Hangul mode". Windows' <c>IME_CMODE_NATIVE</c> is the active input method's
///   native language mode — Hangul in a Korean IME, hiragana in Japanese, Chinese in Chinese. So hard-coding a
///   language into the enumeration (<c>imHanguel</c> and the like) changes its meaning on Windows of another locale.
///   So Delphi's <c>TImeMode</c> is accepted, but the language-named values (<c>imHira</c>, <c>imHanguel</c> ...) and
///   <c>imOpen</c> are all treated as the active input method's native mode, and <c>imClose</c>,
///   <c>imSAlpha</c>, <c>imAlpha</c> as alphanumeric mode.</para>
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
  ALineHeight: Integer; const AClient: TRect);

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

/// <summary>변환 상태의 NATIVE 비트를 켜거나 끈다.</summary>
procedure SetNativeBit(AHandle: HWND; AOn: Boolean);
begin
  AHandle := ImeWindow(AHandle);
  var LImc := ImmGetContext(AHandle);
  if LImc = 0 then
  begin
    { 입력기가 없는 환경 — 정상이다(유닛 remarks 참조). }
    Exit;
  end;

  try
    var LConv: DWORD := 0;
    var LSent: DWORD := 0;
    if not ImmGetConversionStatus(LImc, LConv, LSent) then
    begin
      Exit;
    end;

    var LNew := LConv;
    if AOn then
    begin
      LNew := LNew or IME_CMODE_NATIVE;
    end
    else
    begin
      LNew := LNew and not IME_CMODE_NATIVE;
    end;

    if LNew <> LConv then
    begin
      ImmSetConversionStatus(LImc, LNew, LSent);
    end;

    { 네이티브로 갈 때는 입력기가 열려 있어야 조합이 시작된다. }
    if AOn then
    begin
      ImmSetOpenStatus(LImc, True);
    end;
  finally
    ImmReleaseContext(AHandle, LImc);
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

    imClose, imSAlpha, imAlpha:
      begin
        SetNativeBit(AHandle, False);
      end;

    imOpen, imHira, imSKata, imKata, imChinese, imSHanguel, imHanguel:
      begin
        { 주의: CJK 입력기일 때만. 그 밖에서는 요구를 무시하는 것이 옳다. }
        if ImeIsCjkLayout then
        begin
          SetNativeBit(AHandle, True);
        end;
      end;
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

procedure SetCompositionPosAt(AHandle: HWND; const ACaret: TPoint; ALineHeight: Integer; const AClient: TRect); forward;

procedure ImeSetCompositionPos(AHandle: HWND; const ACaret: TPoint;
  ALineHeight: Integer; const AClient: TRect);
begin
  { a control without a window: the caret and its client area as the drawing window's pixels }
  var LCaretAt := ACaret;
  var LTopLeft := AClient.TopLeft;
  var LBottomRight := AClient.BottomRight;
  var LLineEnd := Point(ACaret.X, ACaret.Y + ALineHeight);
  var LWindow := KeyWindowOf(AHandle, LCaretAt);
  if LWindow <> AHandle then
  begin
    KeyWindowOf(AHandle, LTopLeft);
    KeyWindowOf(AHandle, LBottomRight);
    KeyWindowOf(AHandle, LLineEnd);
  end;
  SetCompositionPosAt(LWindow, LCaretAt, LLineEnd.Y - LCaretAt.Y, Rect(LTopLeft, LBottomRight));
end;

procedure SetCompositionPosAt(AHandle: HWND; const ACaret: TPoint; ALineHeight: Integer; const AClient: TRect);
begin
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
    { 조합창 — 캐럿 자리에서 시작한다. }
    var LForm: TCompositionForm;
    LForm.dwStyle := CFS_POINT;
    LForm.ptCurrentPos := ACaret;
    LForm.rcArea := AClient;
    ImmSetCompositionWindow(LImc, @LForm);

    { 후보창 — 캐럿이 든 줄을 제외 영역으로 줘서 목록이 글자를 덮지 않게 한다. }
    var LCand: TCandidateForm;
    LCand.dwIndex := 0;
    LCand.dwStyle := CFS_EXCLUDE;
    LCand.ptCurrentPos := ACaret;
    LCand.rcArea := Rect(ACaret.X, ACaret.Y, ACaret.X + 1, ACaret.Y + ALineHeight);
    ImmSetCandidateWindow(LImc, @LCand);
  finally
    ImmReleaseContext(AHandle, LImc);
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
