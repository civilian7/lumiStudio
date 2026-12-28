/// <summary>
///   입력기(IME) 모드 제어 도우미. 편집 컨트롤이 포커스를 받을 때 입력 상태를
///   <b>영문/네이티브/비활성</b> 중 하나로 맞추는 데 필요한 것만 모았습니다.
/// </summary>
/// <remarks>
///   <para><b>왜 "한글 모드" 라고 부르지 않는가.</b> Windows 의 <c>IME_CMODE_NATIVE</c> 는
///   활성 입력기의 <b>모국어 모드</b>다 — 한국어 IME 에서는 한글, 일본어에서는 히라가나,
///   중국어에서는 중문이다. 그래서 열거형에 언어를 박아 두면(<c>imHanguel</c> 류)
///   다른 로케일의 Windows 에서 뜻이 달라진다. 그래서 델파이의 <c>TImeMode</c> 를 받되
///   언어 이름이 붙은 값(<c>imHira</c>·<c>imHanguel</c> ...)과 <c>imOpen</c> 은 모두 활성 입력기의
///   <b>모국어 모드</b>로, <c>imClose</c>·<c>imSAlpha</c>·<c>imAlpha</c> 는 영문 모드로 다룬다.</para>
///
///   <para><b>IME 가 없는 환경이 정상 경로다.</b> 미국식 영문 Windows 처럼 입력기가 없으면
///   <c>ImmGetContext</c> 가 0 을 돌려준다 — 실패가 아니라 "할 일이 없다" 는 뜻이므로
///   모든 함수는 조용히 빠져나온다.</para>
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
  /// <summary>입력기 모드의 열거형 이름을 문자열로 읽을 수 있게 한다.</summary>
  TImeModeHelper = record helper for TImeMode
    /// <summary>입력기 모드의 열거형 이름을 반환한다.</summary>
    function ToString: string;
  end;

/// <summary>
///   지금 활성인 키보드 레이아웃이 <b>CJK 입력기</b>인지.
/// </summary>
/// <returns>한국어·일본어·중국어 입력기면 True.</returns>
/// <remarks>
///   주의: 네이티브 모드를 걸기 전에 반드시 물어본다. 영문 레이아웃에서 NATIVE 비트를 세우면
///   입력기가 없어 무시되거나(다행) 엉뚱한 입력기의 모국어 모드가 켜진다.
/// </remarks>
function ImeIsCjkLayout: Boolean;

/// <summary>
///   창에 입력기 모드를 적용합니다. 포커스를 받는 시점에 호출합니다.
/// </summary>
/// <param name="AHandle">대상 창 핸들. 0 이면 아무 일도 하지 않습니다.</param>
/// <param name="AMode">적용할 모드.</param>
/// <param name="ASavedContext">
///   <c>imDisable</c> 로 떼어낸 입력 컨텍스트를 보관할 변수. 복원에 필요합니다.
/// </param>
/// <remarks>
///   주의: <c>imDisable</c> 는 컨텍스트를 <b>떼어내는</b> 것이라 반드시
///   <see cref="ImeRestore"/> 로 되돌려야 한다 — 안 그러면 그 창이 다시 쓰일 때
///   입력기가 영영 죽어 있다.
/// </remarks>
procedure ImeApply(AHandle: HWND; AMode: TImeMode; var ASavedContext: HIMC);

/// <summary>
///   <see cref="ImeApply"/> 가 떼어낸 입력 컨텍스트를 되돌립니다.
///   포커스를 잃을 때·창을 없앨 때 호출합니다.
/// </summary>
procedure ImeRestore(AHandle: HWND; var ASavedContext: HIMC);

/// <summary>
///   조합창과 후보창의 위치를 캐럿 자리에 맞춥니다.
/// </summary>
/// <param name="AHandle">대상 창 핸들.</param>
/// <param name="ACaret">캐럿 좌상단(클라이언트 좌표).</param>
/// <param name="ALineHeight">한 줄 높이(픽셀).</param>
/// <param name="AClient">컨트롤 클라이언트 영역.</param>
/// <remarks>
///   주의: 조합창만 잡으면 <b>일본어·중국어에서 후보 목록이 입력 지점을 덮는다</b>.
///   후보창 위치(<c>CFS_CANDIDATEPOS</c>)와 제외 영역(<c>CFS_EXCLUDE</c>)을 함께 준다.
/// </remarks>
procedure ImeSetCompositionPos(AHandle: HWND; const ACaret: TPoint;
  ALineHeight: Integer; const AClient: TRect);

/// <summary>
///   조합 중(<c>GCS_COMPSTR</c>)이거나 확정된(<c>GCS_RESULTSTR</c>) 문자열을 읽습니다.
/// </summary>
/// <param name="AHandle">대상 창 핸들.</param>
/// <param name="AType"><c>GCS_COMPSTR</c> 또는 <c>GCS_RESULTSTR</c>.</param>
/// <returns>문자열. 조합 중이 아니거나 입력기가 없으면 빈 문자열.</returns>
/// <remarks>
///   주의: <c>ImmGetCompositionString</c> 이 돌려주는 것은 <b>글자 수가 아니라 바이트 수</b>다.
///   그대로 <c>SetLength</c> 에 넣으면 문자열이 두 배로 늘어나 뒤쪽이 쓰레기로 찬다.
/// </remarks>
function ImeGetString(AHandle: HWND; AType: DWORD): string;

/// <summary>
///   조합 중인 글자를 본문과 같은 글꼴로 보이게 합니다.
/// </summary>
/// <param name="AHandle">대상 창 핸들.</param>
/// <param name="AFamily">글꼴 가족.</param>
/// <param name="AHeightPx">글자 셀 높이(픽셀). 0 이하면 글꼴 크기는 건드리지 않습니다.</param>
/// <param name="ABold">굵게.</param>
/// <param name="AItalic">기울임.</param>
/// <remarks>
///   주의: 이것이 없으면 입력기가 조합 중인 글자를 <b>기본 UI 글꼴</b>(보통 9pt 맑은 고딕)로
///   그려, 본문 글꼴이 크거나 작은 자리에서 조합 중에만 글자 크기가 튄다.
/// </remarks>
procedure ImeSetCompositionFont(AHandle: HWND; const AFamily: string;
  AHeightPx: Integer; ABold, AItalic: Boolean);

/// <summary>
///   진행 중인 조합을 <b>취소</b>합니다(완료가 아닙니다).
/// </summary>
/// <param name="AHandle">대상 창 핸들.</param>
/// <remarks>
///   주의: 완료(<c>CPS_COMPLETE</c>)시키면 확정 문자열이 <c>WM_IME_COMPOSITION</c> 으로
///   되돌아와 <b>이미 읽어 간 텍스트 뒤에 한 글자가 더 붙는다</b>.
/// </remarks>
procedure ImeCancel(AHandle: HWND);

/// <summary>
///   진행 중인 조합을 <b>확정</b>합니다. 포커스를 잃기 직전에 부릅니다.
/// </summary>
/// <param name="AHandle">대상 창 핸들.</param>
/// <remarks>
///   주의: <b>포커스가 조합 중에 떠나면 글자가 사라진다.</b> 입력기는 창이 포커스를 잃어도
///   조합을 알아서 확정해 주지 않는다 — 조합 중이던 글자는 어디에도 들어가지 못한 채 없어진다.
///   탭으로 다음 칸에 갈 때 방금 친 글자가 증발하는 증상이 이것이다.
///
///   <para>확정 문자열은 <c>WM_IME_COMPOSITION</c>(<c>GCS_RESULTSTR</c>)으로 <b>동기로</b>
///   되돌아오므로, 이 호출이 끝난 시점에는 이미 본문에 들어가 있다.</para>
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
