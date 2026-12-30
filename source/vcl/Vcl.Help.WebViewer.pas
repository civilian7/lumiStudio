/// <summary>
///   Viewer that draws the body of snippet help (<c>THelpMode</c>) with WebView2
///   (<c>TMarkdownViewer</c>). Swap it in with <see cref="THelpWebViewer.Install"/>.
/// </summary>
/// <remarks>
///   <para>Warning: why a separate unit: <c>Vcl.Help</c> is in <c>FBControls</c>, while
///   <c>Vcl.MarkdownViewer</c> and <c>Vcl.Edge</c> are in <c>FBControls.Widgets</c>.
///   Widgets <c>requires</c> Controls, so <c>Vcl.Help</c> using the viewer directly would make a
///   circular dependency. So it is mounted on the <c>THelpMode.OnShow</c> hook.</para>
///   <para>Warning: the default is not changed — without calling it, the basic D2D viewer stays. Without the
///   WebView2 runtime, <see cref="Install"/> returns <c>False</c> and the basic viewer also remains.</para>
/// </remarks>
unit Vcl.Help.WebViewer;

interface

{$REGION 'uses'}
uses
  System.Types,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.MarkdownViewer;
{$ENDREGION}

type
  /// <summary>Help body popup (WebView2). Do not create it directly; use <see cref="THelpWebViewer"/>.</summary>
  THelpWebPopup = class(TWinForm)
  private
    FViewer: TMarkdownViewer;
    procedure ViewerLinkClick(ASender: TObject; const AHref, AKind: string; ACtrl: Boolean);
  protected
    procedure CreateParams(var AParams: TCreateParams); override;
  public
    /// <summary>Creates a borderless always-on-top window and places a WebView2 Markdown viewer in it.</summary>
    constructor CreatePopup; reintroduce;
    /// <summary>Puts in the body and shows it near the given screen coordinates.</summary>
    procedure ShowAt(const AText: string; const AScreenPos: TPoint);
    /// <summary>Whether the viewer has finished its first render.</summary>
    function IsReady: Boolean;
  end;

  /// <summary>WebView2 help viewer.</summary>
  THelpWebViewer = class
  strict private
    class var FInstalled: Boolean;
    class var FPopup: THelpWebPopup;
    class destructor Destroy;
    class function  EnsurePopup: THelpWebPopup; static;
    class procedure ShowHelp(AControl: TControl; const AText: string; const AScreenPos: TPoint); static;
  public
    /// <summary>
    ///   Swaps the snippet help viewer for the WebView2 one.
    /// </summary>
    /// <returns>
    ///   <c>True</c> if swapped. <c>False</c> without the WebView2 runtime, and then
    ///   the previous viewer stays.
    /// </returns>
    /// <remarks>
    ///   Call once at app startup. Calling twice is safe.
    ///   <para>Warning: also call <see cref="Warmup"/> afterwards — otherwise
    ///   the first Ctrl+F1 appears noticeably late.</para>
    /// </remarks>
    class function Install: Boolean; static;

    /// <summary>
    ///   Creates the popup and WebView2 controller in advance.
    /// </summary>
    /// <remarks>
    ///   Warning: WebView2 takes time per process to prepare the environment and to create the controller. Without
    ///   warming up, that cost is paid at the moment the user presses Ctrl+F1.
    ///   <para>Call it in idle right after startup. From the second time on only the content is swapped, so it is fast.</para>
    /// </remarks>
    class procedure Warmup; static;

    /// <summary>Whether the WebView2 viewer is installed now.</summary>
    class property IsInstalled: Boolean read FInstalled;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Winapi.Windows,
  Vcl.Help,
  Vcl.Help.Doc,
  Vcl.Manual,
  Vcl.Themes,
  Vcl.Edge;
{$ENDREGION}

const
  { 96DPI 기준 논리값. 쓸 때 대상 모니터 배율로 올린다. }
  HELPWV_WIDTH     = 420;
  HELPWV_MAX_H     = 320;
  HELPWV_BORDER    = 1;
  HELPWV_OFFSET_X  = 12;
  HELPWV_OFFSET_Y  = 18;


{$REGION 'THelpWebPopup'}
constructor THelpWebPopup.CreatePopup;
begin
  inherited CreateNew(nil);

  { 주의: 배율은 여기서 맞추지 않는다 — 대상 모니터를 알기 전에 맞추면 주 모니터 배율이
    입혀지고, 다른 모니터로 옮겨질 때 WM_DPICHANGED 가 또 한 번 입혀 1.5 x 1.5 가 된다.
    ShowAt 이 대상 모니터를 안 뒤에 ScaleForPPI 를 부른다(기본 표시기와 같은 규칙). }

  BorderStyle := bsNone;
  FormStyle := fsStayOnTop;
  Position := poDesigned;

  { 주의: dmDesktop 이 아니면 좌표를 빼앗긴다 — SetVisible 이 Visible := True 에서 무조건
    SetWindowToMonitor 를 부르고, 기본값 dmActiveForm 은 팝업을 활성 폼의 모니터로 옮긴다. }
  DefaultMonitor := dmDesktop;

  FViewer := TMarkdownViewer.Create(Self);
  FViewer.Parent := Self;   // 주의: Parent 를 가장 먼저 — 그 전에 SetBounds 를 건드리면 EInvalidOperation
  FViewer.Align := alClient;
  FViewer.AlignWithMargins := True;
  FViewer.OutlineVisible := False;
  FViewer.OnLinkClick := ViewerLinkClick;
end;

procedure THelpWebPopup.CreateParams(var AParams: TCreateParams);
begin
  inherited;

  { 주의: 활성화하지 않는다 — 편집칸에 커서를 둔 채 Ctrl+F1 으로 열어도 그 칸이 포커스를
    잃으면 안 된다. 알트탭·작업표시줄에도 나타나지 않는다. }
  AParams.ExStyle := AParams.ExStyle or WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE;
end;

function THelpWebPopup.IsReady: Boolean;
begin
  Result := Assigned(FViewer) and FViewer.Ready;
end;

{ %XX 를 UTF-8 바이트로 모아 글로 되돌린다. 「+」 는 그대로 둔다(주소의 경로 부분이라 빈칸이 아니다). }
function HelpPercentDecode(const AText: string): string;
begin
  var LBytes: TBytes;
  SetLength(LBytes, 0);
  var I := 1;
  Result := '';
  while I <= Length(AText) do
  begin
    var LValue: Integer;
    if (AText[I] = '%') and (I + 2 <= Length(AText)) and TryStrToInt('$' + Copy(AText, I + 1, 2), LValue) then
    begin
      LBytes := LBytes + [Byte(LValue)];
      Inc(I, 3);
      Continue;
    end;

    if Length(LBytes) > 0 then
    begin
      Result := Result + TEncoding.UTF8.GetString(LBytes);
      SetLength(LBytes, 0);
    end;

    Result := Result + AText[I];
    Inc(I);
  end;

  if Length(LBytes) > 0 then
  begin
    Result := Result + TEncoding.UTF8.GetString(LBytes);
  end;
end;

{ 「자세히 →」 링크. scmanual:03-내보내기#pdf 를 설명서 창으로 보낸다. }
procedure THelpWebPopup.ViewerLinkClick(ASender: TObject; const AHref, AKind: string; ACtrl: Boolean);
begin
  if not AHref.StartsWith(HELP_MANUAL_SCHEME, True) then
  begin
    Exit;
  end;

  { 주의: 마크다운 렌더러가 주소의 한글·빈칸을 퍼센트로 바꿔 내보낸다 — 풀지 않으면 「03-%EB%82%B4…」 를 찾다가 절을
    못 찾는다. }
  var LAnchor := HelpPercentDecode(Copy(AHref, Length(HELP_MANUAL_SCHEME) + 1, MaxInt));

  { 주의: 여기서 팝업을 해제하지 않는다 — 지금 이 코드는 팝업 안의 뷰어가 부른 콜백이라,
    되감기며 해제된 객체에 쓰게 된다(UAF). 닫기는 THelpMode 에 맡기고(숨기기만 한다),
    설명서는 그 뒤에 연다. }
  THelpMode.CloseWindow;
  TManual.Show(LAnchor);
end;

procedure THelpWebPopup.ShowAt(const AText: string; const AScreenPos: TPoint);
begin
  { 테두리 색 — 띄울 때마다 지금 테마의 것(이 창은 숨겨 두고 다시 쓴다) }
  Color := Theme('border');

  var LMon := Screen.MonitorFromPoint(AScreenPos);

  var LPPI := 96;
  if Assigned(LMon) then
  begin
    LPPI := LMon.PixelsPerInch;
  end;

  ScaleForPPI(LPPI);

  var LBorder := Max(1, MulDiv(HELPWV_BORDER, LPPI, 96));
  FViewer.Margins.SetBounds(LBorder, LBorder, LBorder, LBorder);

  var LWidth := MulDiv(HELPWV_WIDTH, LPPI, 96);
  var LHeight := MulDiv(HELPWV_MAX_H, LPPI, 96);

  { 주의: 기본 표시기처럼 '본문 높이에 맞춰 줄이기'를 하지 않는다 — WebView2 는 렌더가
    비동기라 띄우기 전에 높이를 물을 수 없다. 대신 <b>스크롤이 산다</b>(Vcl.Help 의
    메시지 훅이 팝업 안 휠을 통과시킨다). 기본 표시기는 그 반대라, 상한을 넘는 본문의
    뒷부분을 영영 못 읽는 문제가 주석에 적혀 있다. }
  if Assigned(LMon) then
  begin
    LHeight := Min(LHeight, LMon.WorkareaRect.Height - 2 * MulDiv(HELPWV_OFFSET_Y, LPPI, 96));
  end;

  var LRect := Rect(0, 0, LWidth, LHeight);
  OffsetRect(LRect, AScreenPos.X + MulDiv(HELPWV_OFFSET_X, LPPI, 96),
    AScreenPos.Y + MulDiv(HELPWV_OFFSET_Y, LPPI, 96));

  { 작업 영역 안으로 되돌린다 — 오른쪽·아래 가장자리에서 클릭하면 창이 화면을 넘는다. }
  if Assigned(LMon) then
  begin
    var LWork := LMon.WorkareaRect;

    if LRect.Right > LWork.Right then
    begin
      OffsetRect(LRect, LWork.Right - LRect.Right, 0);
    end;

    if LRect.Bottom > LWork.Bottom then
    begin
      OffsetRect(LRect, 0, LWork.Bottom - LRect.Bottom);
    end;

    if LRect.Left < LWork.Left then
    begin
      OffsetRect(LRect, LWork.Left - LRect.Left, 0);
    end;

    if LRect.Top < LWork.Top then
    begin
      OffsetRect(LRect, 0, LWork.Top - LRect.Top);
    end;
  end;

  { 주의: <b>자리는 <c>SetWindowPos</c> 가 마지막에 확정한다.</b>
    <c>SetBounds</c> → <c>Visible := True</c> 순서로는 <b>자리가 먹지 않는다</b> —
    VCL 의 <c>SetVisible</c> 이 보이게 하면서 제 나름의 배치를 다시 걸기 때문이다.
    그러면 예열이 화면 밖(-32000)에 둔 자리가 그대로 남아, 팝업은 「떠 있는데」
    화면에는 아무것도 없다.
    주의: <c>Visible := True</c> 는 창이 뜬 <b>뒤</b>에 둔다 — 먼저 두면 <c>Show</c> 처럼 창을 띄우며 활성화해
    포커스를 가져간다. }
  Winapi.Windows.SetWindowPos(Handle, HWND_TOPMOST,
    LRect.Left, LRect.Top, LRect.Width, LRect.Height,
    SWP_NOACTIVATE or SWP_SHOWWINDOW);
  Visible := True;

  { 주의: <b>본문은 <u>창이 보인 뒤에</u> 넣는다.</b> 숨어 있는 동안 넣으면 WebView2 가
    그것을 그리지 않고 <b>빈 화면</b>으로 남는다 — 팝업은 제자리에 뜨는데 안이 비어 있다.
    순서가 거꾸로면 실행마다 나왔다 안 나왔다 해 「간헐적」으로 보인다.
    주의: 크기를 먼저 잡는 것도 이 때문이다 — 폭이 정해진 뒤에 넣어야 워드랩이 한 번에 맞는다. }
  FViewer.Markdown := AText;
end;
{$ENDREGION}

{$REGION 'THelpWebViewer'}
class destructor THelpWebViewer.Destroy;
begin
  { 주의: THelpMode 가 이 창을 가리키고 있을 수 있다 — 먼저 떼어 낸다. 안 떼면
    나중에 CloseWindow 가 해제된 창을 숨기려 한다. }
  THelpMode.CloseWindow;
  FreeAndNil(FPopup);
end;

class function THelpWebViewer.EnsurePopup: THelpWebPopup;
begin
  if not Assigned(FPopup) then
  begin
    FPopup := THelpWebPopup.CreatePopup;
  end;

  Result := FPopup;
end;

class procedure THelpWebViewer.ShowHelp(AControl: TControl; const AText: string;
  const AScreenPos: TPoint);
begin
  var LPopup := EnsurePopup;

  { 주의: AOwned := False — 닫을 때 해제하지 않고 숨기기만 한다. 해제하면 Ctrl+F1 마다
    WebView2 컨트롤러를 다시 만들어 246ms 를 문다(설계 §8.1.1). }
  THelpMode.AttachWindow(LPopup, False);

  LPopup.ShowAt(AText, AScreenPos);
end;

class function THelpWebViewer.Install: Boolean;
begin
  if FInstalled then
  begin
    Exit(True);
  end;

  { 주의: 런타임이 없으면 갈아 끼우지 않는다 — 갈아 끼우면 도움말이 아예 안 뜬다.
    종전 D2D 표시기는 의존이 없어 어디서나 뜬다. }
  if not TWebView.IsRuntimeInstalled then
  begin
    Exit(False);
  end;

  THelpMode.OnShow := ShowHelp;
  FInstalled := True;

  Result := True;
end;

class procedure THelpWebViewer.Warmup;
begin
  if not FInstalled then
  begin
    Exit;
  end;

  var LPopup := EnsurePopup;

  { 화면 밖에서 한 번 띄워 컨트롤러를 만들고 첫 렌더를 끝낸다. 사용자에게는 보이지 않는다. }
  LPopup.SetBounds(-32000, -32000, 420, 320);
  LPopup.FViewer.Markdown := '&nbsp;';
  Winapi.Windows.ShowWindow(LPopup.Handle, SW_SHOWNOACTIVATE);
  LPopup.Visible := True;
  LPopup.Hide;
end;
{$ENDREGION}

end.
