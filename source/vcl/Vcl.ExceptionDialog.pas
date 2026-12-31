/// <summary>
///   Exception dialog. Below the exception class and message it shows the call stack and system information in one
///   place, and offers copying to the clipboard and (if a collection URL is set) sending.
/// </summary>
/// <remarks>
///   Warning: sending and system information are received through hooks (<c>GCrashCanUploadProc</c>,
///   <c>GCrashUploadPreviewProc</c> and <c>GCrashUploadNowProc</c> in <c>System.CrashReport</c>). This unit belongs
///   to <c>FBControls.Widgets</c> and uploading is in <c>FBCrash</c>, so referencing it directly would make the
///   control package depend on the crash package - dragging it into apps that do not use crash reports.
/// </remarks>
unit Vcl.ExceptionDialog;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  Vcl.WinControls,
  Vcl.Clipbrd,
  Vcl.WinForms,
  Winapi.Windows,
  Vcl.Buttons,
  Vcl.Labels,
  Vcl.DialogFooter,
  Vcl.Forms,
  Vcl.Memo,
  Vcl.Panel;
{$ENDREGION}

type
  /// <summary>
  ///   Screen part that shows the exception content. If there is a viewer that can draw HTML it is used, otherwise
  ///   the dialog substitutes a plain text memo.
  /// </summary>
  IExceptionView = interface
    ['{6A1D9C42-3E7B-4B18-9F52-2C5A7E0B41D3}']
    /// <summary>The actual control used for placement and parenting.</summary>
    function  Control: TWinControl;
    /// <summary>Fills the content with HTML.</summary>
    procedure SetHtml(const AHtml: string);
    /// <summary>Adds a style sheet. Call it before <see cref="SetHtml"/>.</summary>
    /// <remarks>
    ///   Warning: the viewer has already put in the theme color rules, and this is appended after them - so it can
    ///   redefine theme rules if needed.
    /// </remarks>
    procedure SetCss(const ACss: string);
    /// <summary>
    ///   Height (px) the content takes at the current width. <c>0</c> if unknown.
    /// </summary>
    /// <remarks>
    ///   Warning: used to fit the window size to the content. With a fixed height a short error leaves the bottom
    ///   blank and a long error scrolls - neither reads well.
    ///   Warning: ask after <c>SetHtml</c> to get a value (before that there is no layout).
    /// </remarks>
    function  ContentHeight: Integer;
  end;

  /// <summary>Factory that creates the exception screen part. <c>AOwner</c> owns its lifetime.</summary>
  TExceptionViewFactory = function(AOwner: TComponent): IExceptionView;

  /// <summary>
  ///   Dialog that shows exception information
  /// </summary>
  TExceptionDialog = class(TDialog)
  strict private
    class var FUseVEHStackFallback: Boolean;
  private
    FBtnSend: TButton;
    FExceptionClass: string;
    FExceptionMessage: string;
    FFooter: TDialogFooter;
    FFullStackTrace: string;
    FLblMessage: TLabel;
    FMemoStack: TMemo;
    FStackTrace: string;

    FView: IExceptionView;

    /// <summary>
    ///   Lays out system information ("[section]" lines and "label<TAB>value" lines) as plain text, padding after the
    ///   labels with filler characters so that values start at one column in each section.
    /// </summary>
    /// <param name="AText">System information source given by the provider.</param>
    /// <param name="AStartOf">The position where a character following the given string starts.</param>
    /// <param name="AFiller">Filler character (space or tab).</param>
    /// <param name="AMinFill">Minimum number of filler characters between label and value.</param>
    /// <remarks>
    ///   Warning: do not pad by character count - Korean takes two cells, and in fonts without Korean glyphs such as
    ///   Consolas a fallback font draws them, so it is not even two cells.
    ///   So positions are measured to pad.
    /// </remarks>
    function  AlignInfo(const AText: string; const AStartOf: TFunc<string, Double>;
      AFiller: Char; AMinFill: Integer): string;
    /// <summary>The body that "Copy" gives - the report body with the aligned system information appended.</summary>
    function  BuildCopyText: string;
    /// <summary>One document to show on screen (plain text) - joins the call stack and system information.</summary>
    function  BuildDocument: string;
    /// <summary>The same content as HTML. The error title and description are included in this document too.</summary>
    function  BuildHtml: string;
    /// <summary>Style sheet to put on the document. Colors are taken from the theme.</summary>
    function  BuildCss: string;
    /// <summary>Marks up one call stack line split into number, symbol and location.</summary>
    function  FrameHtml(const ALine: string): string;
    function  HtmlEscape(const AText: string): string;
    /// <summary>Body used for copying and sending - must be the same as what is visible on screen.</summary>
    function  BuildReportText: string;
    procedure BuildFooter(AContentBottom: Integer);
    /// <summary>
    ///   Keeps only the app's own frames in the call stack. Framework and RTL frames are folded.
    /// </summary>
    /// <remarks>
    ///   Warning: the cause is almost always in app code. The path of pressing a button (<c>Vcl.Buttons</c>,
    ///   <c>Vcl.WinControls</c>) and the raise machinery (<c>System.@InternalRaiseAtExcept</c>) are attached
    ///   identically to every exception and push out the lines you actually need to see.
    ///   Warning: the innermost frame is kept. If the error happened inside a component, that line is the answer.
    ///   Warning: it is folding, not discarding - "Copy" gives the unfolded original.
    /// </remarks>
    function  FilterAppFrames(const AStack: string): string;
    procedure SendClick(ASender: TObject);
  protected
    procedure CreateControls; override;
  public
    /// <summary>Creates the dialog from the exception class and message and the call stacks for display and for
/// copying.</summary>
    constructor CreateFor(const AExClass, AExMessage, AStackTrace,
      AFullStackTrace: string); reintroduce;

    /// <summary>
    ///   Shows the exception dialog.
    /// </summary>
    /// <param name="AExClass">
    ///   Exception class name
    /// </param>
    /// <param name="AExMessage">
    ///   Exception message
    /// </param>
    /// <param name="AStackTrace">
    ///   Call stack - for display (filtered)
    /// </param>
    /// <param name="AFullStackTrace">
    ///   Call stack - for copying (full, optional)
    /// </param>
    /// <returns>
    ///   mrOk=continue, mrAbort=terminate
    /// </returns>
    class function ShowException(const AExClass, AExMessage, AStackTrace: string; const AFullStackTrace: string = ''): TModalResult; static;

    /// <summary>
    ///   Decides whether to fill in with the stack captured by the VEH when the call stack passed by the exception
    ///   router is empty. When on, the screen gets the VEH stack filtered to app frames, "Copy" gets the full VEH
    ///   stack, and the full stack is also left in the log (<c>EXC</c> tag). Default <c>False</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>E.StackTrace</c> comes empty for frames without symbols and for OS exceptions (AV and so on).
    ///   Then the window has not a single stack line and the cause cannot be pinpointed even when reported.
    ///   Warning: why it is not on by default: the VEH stack is that of the "last caught exception". In an app that
    ///   has not installed the VEH, or on a path where the VEH did not see this exception, the stack of an unrelated
    ///   exception may show - turn it on only in apps that installed the VEH of <c>TCrashReport</c>.
    ///   Warning: applies only to the default callback registered by the initialization of
    ///   <c>Vcl.ExceptionDialog</c>. If the app overwrites <c>ExceptionDialogProc</c> with its own function, this
    ///   value is not used.
    /// </remarks>
    class property UseVEHStackFallback: Boolean read FUseVEHStackFallback write FUseVEHStackFallback;
  end;

var
  /// <summary>
  ///   HTML viewer factory. If registered, the exception dialog draws the content as HTML.
  ///   If not registered it substitutes a plain text memo.
  /// </summary>
  /// <remarks>
  ///   Warning: why a hook: the HTML viewer (<c>THtmlDocumentViewer</c>) is in <c>FBHtml</c>, and that package
  ///   already <c>requires</c> <c>FBControls.Widgets</c> (where this unit lives) - referencing it the other way here
  ///   would be a cycle. So only the contract is here and <c>Vcl.ExceptionDialog.Html</c> (FBHtml) registers.
  ///   Warning: it must work without it. This is a window that shows errors, so if drawing it required a native DLL
  ///   (<c>lumihtml.dll</c>), it could fail exactly when needed. So HTML is only a better display, not a
  ///   requirement.
  /// </remarks>
  ExceptionViewFactory: TExceptionViewFactory = nil;

implementation

{$REGION 'uses'}
uses
  Vcl.Color,
  System.CrashReport,
  Vcl.Direct2D,
  System.Lang,
  System.Log,
  Vcl.Themes,
  Vcl.ControlEvents;
{$ENDREGION}

const
  { 주의: 시스템 정보가 <b>표</b>라 폭을 좁게 둔다 — 표가 라벨/값 두 열로 자리를 잡아 주므로
    넓힐 이유가 없다. 콜스택 한 줄이 접히면 스크롤바로 보면 된다(내용을 다 보이려고
    창을 키우는 것보다, 창은 단정하고 스크롤을 두는 편이 낫다).
    주의: <b>더 좁힐 수 없는 바닥은 푸터가 정한다</b>. 단추 넷이 한 폭
    (가장 넓은 「프로그램 종료」 = 113)으로 서므로 <c>4×113 + 3×12(간격) + 2×14(여백) = 516</c>
    이 필요하다. 이보다 좁히면 <c>TDialogFooter</c> 의 넘침 방어가 걸려 <b>단추 글자가
    줄어든다</b> — 본문이 아니라 단추가 먼저 무너지는 것이라 눈에 잘 띄지 않는다. }
  DLG_WIDTH = 540;
  { 본문 뷰의 높이 한계. 내용이 짧으면 줄이고 길면 스크롤한다. }
  VIEW_MIN_HEIGHT = 140;
  VIEW_MAX_HEIGHT = 400;
  STACK_LINE_HEIGHT = 15;
  MARGIN = 16;
  { 평문 메모의 글자 크기(pt). 시스템 정보 정렬이 이 글꼴로 폭을 재므로 둘이 같아야 한다. }
  MEMO_FONT_SIZE = 9;

{ 고정폭 문맥에서 차지하는 칸 수 — 동아시아 전각 문자는 두 칸. 복사한 글을 붙여 넣는 곳
  (편집기·메신저의 고정폭 글꼴)은 이 관례를 따른다. }
function DisplayCells(const AText: string): Double;
begin
  Result := 0;
  for var LCh in AText do
  begin
    var LCode := Ord(LCh);
    if ((LCode >= $1100) and (LCode <= $115F)) or
       ((LCode >= $2E80) and (LCode <= $A4CF)) or
       ((LCode >= $AC00) and (LCode <= $D7A3)) or
       ((LCode >= $F900) and (LCode <= $FAFF)) or
       ((LCode >= $FE30) and (LCode <= $FE4F)) or
       ((LCode >= $FF00) and (LCode <= $FF60)) or
       ((LCode >= $FFE0) and (LCode <= $FFE6)) then
    begin
      Result := Result + 2;
    end
    else
    begin
      Result := Result + 1;
    end;
  end;
end;

{$REGION 'TExceptionDialog'}
function TExceptionDialog.AlignInfo(const AText: string; const AStartOf: TFunc<string, Double>;
  AFiller: Char; AMinFill: Integer): string;
begin
  var LLines := AText.Split([sLineBreak]);
  var LSb := TStringBuilder.Create;
  try
    var LStart := 0;
    while LStart <= High(LLines) do
    begin
      { 한 구역 = 이 줄부터 다음 「[구역]」 줄 앞까지. 열은 구역마다 따로 잡는다 — 긴 라벨
        하나가 다른 구역까지 값을 밀어내지 않게. }
      var LEnd := LStart + 1;
      while (LEnd <= High(LLines)) and not LLines[LEnd].TrimLeft.StartsWith('[') do
      begin
        Inc(LEnd);
      end;

      { 값이 시작할 열 = 가장 넓은 라벨에 최소 채움을 붙였을 때의 위치. }
      var LColumn := 0.0;
      for var I := LStart to LEnd - 1 do
      begin
        var LTab := LLines[I].IndexOf(#9);
        if LTab >= 0 then
        begin
          var LPos := AStartOf(LLines[I].Substring(0, LTab) + StringOfChar(AFiller, AMinFill));
          if LPos > LColumn then
          begin
            LColumn := LPos;
          end;
        end;
      end;

      for var I := LStart to LEnd - 1 do
      begin
        if I > 0 then
        begin
          LSb.Append(sLineBreak);
        end;

        var LLine := LLines[I];
        var LTab := LLine.IndexOf(#9);
        if LTab < 0 then
        begin
          LSb.Append(LLine);

          Continue;
        end;

        { 채움 글자를 하나씩 늘려 열에 닿을 때까지. 64 는 잘못 잰 값이 루프를 붙잡지
          않게 하는 상한일 뿐이다. }
        var LLabel := LLine.Substring(0, LTab);
        var LFill := AMinFill;
        while (LFill < 64) and (AStartOf(LLabel + StringOfChar(AFiller, LFill)) < LColumn - 0.5) do
        begin
          Inc(LFill);
        end;

        LSb.Append(LLabel).Append(AFiller, LFill).Append(LLine.Substring(LTab + 1));
      end;

      LStart := LEnd;
    end;

    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

function TExceptionDialog.BuildCopyText: string;
begin
  Result := BuildReportText;

  if not Assigned(GCrashUploadPreviewProc) then
  begin
    Exit;
  end;

  var LInfo := GCrashUploadPreviewProc();
  if LInfo = '' then
  begin
    Exit;
  end;

  { 붙여 넣는 곳의 글꼴은 알 수 없으므로 고정폭 칸 수(한글 두 칸)로 맞춘다. }
  Result := Result + sLineBreak + sLineBreak +
    SLangDef('exception.sysinfo.plain', '시스템 정보') + sLineBreak +
    AlignInfo(LInfo,
      function(APrefix: string): Double
      begin
        Result := DisplayCells(APrefix);
      end,
      ' ', 2);
end;

function TExceptionDialog.BuildReportText: string;
begin
  Result := FExceptionClass + ': ' + FExceptionMessage;

  var LStack := FFullStackTrace;
  if LStack = '' then
  begin
    LStack := FStackTrace;
  end;

  if LStack <> '' then
  begin
    Result := Result + sLineBreak + sLineBreak + 'Call Stack:' + sLineBreak + LStack;
  end;
end;

function TExceptionDialog.FilterAppFrames(const AStack: string): string;
const
  { 프레임워크·RTL 유닛의 이름 앞머리. 주의: <c>SC</c> 는 이 저장소의 컴포넌트 규약이다
    (Vcl.Buttons·Vcl.Forms·Vcl.Grid …). 앱 유닛이 우연히 이 앞머리를 쓰면 접히지만,
    「복사」가 원본을 주므로 잃는 것은 없다. }
  FRAMEWORK_PREFIXES: array[0..7] of string = (
    'System.', 'Vcl.', 'Winapi.', 'Data.', 'Xml.', 'Soap.', 'Web.', 'Vcl.TextEditor.'
  );

  function IsFrameworkFrame(const ALine: string): Boolean;
  begin
    { ' [ 3] Unit.Method [Unit:12]' 에서 심볼 부분만 본다. }
    var LPos := ALine.IndexOf(']');
    if LPos < 0 then
    begin
      Exit(False);
    end;

    var LSym := ALine.Substring(LPos + 1).TrimLeft;

    for var LPrefix in FRAMEWORK_PREFIXES do
    begin
      if LSym.StartsWith(LPrefix) then
      begin
        Exit(True);
      end;
    end;

    { SC 컴포넌트 — 'SC' + 대문자로 시작하는 유닛(Vcl.Buttons·Vcl.Forms …). }
    Result := (LSym.Length > 2) and LSym.StartsWith('SC') and
              CharInSet(LSym[Low(string) + 2], ['A'..'Z']);
  end;

  { 주의: <c>raise</c> 를 실행하는 RTL 기계(<c>System.@InternalRaiseAtExcept</c> 등). Delphi
    예외에서는 <b>언제나</b> 가장 안쪽에 붙는데, 어느 예외에나 똑같이 나오므로 알려 주는
    것이 없다 — 진짜 raise 지점은 그 <b>다음</b> 프레임이다. }
  function IsRaiseMachinery(const ALine: string): Boolean;
  begin
    var LPos := ALine.IndexOf(']');
    if LPos < 0 then
    begin
      Exit(False);
    end;

    var LSym := ALine.Substring(LPos + 1).TrimLeft;
    Result := LSym.StartsWith('System.@') and LSym.Contains('Raise');
  end;

begin
  var LLines := AStack.Split([sLineBreak]);
  var LSb := TStringBuilder.Create;
  try
    var LKept := 0;
    for var I := 0 to High(LLines) do
    begin
      { 주의: 가장 안쪽 프레임은 원칙적으로 남긴다 — 컴포넌트 안에서 난 오류는 그 줄이 답이다.
        <b>단 raise 기계만은 예외</b>다. 그것은 답이 아니라 답을 가리는 줄이다. }
      if (I > 0) and IsFrameworkFrame(LLines[I]) then
      begin
        Continue;
      end;

      if (I = 0) and IsRaiseMachinery(LLines[I]) then
      begin
        Continue;
      end;

      if LKept > 0 then
      begin
        LSb.AppendLine;
      end;

      { 주의: <b>보이는 순서대로 번호를 다시 붙인다.</b> 원본 번호를 그대로 두면 접힌 자리에서
        <c>[0] → [4]</c> 처럼 건너뛰어, 읽는 사람이 「내가 뭘 놓쳤나」를 먼저 생각하게 된다 —
        접었다는 사실보다 <b>호출 순서</b>가 알고 싶은 것이다.
        (원본 번호가 필요하면 「복사」가 접지 않은 원본을 그대로 준다.) }
      var LLine := LLines[I];
      var LClose := LLine.IndexOf(']');
      if (LClose > 0) and (LLine.TrimLeft.StartsWith('[')) then
      begin
        LLine := Format(' [%2d]', [LKept]) + LLine.Substring(LClose + 1);
      end;

      LSb.Append(LLine);
      Inc(LKept);
    end;

    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

function TExceptionDialog.HtmlEscape(const AText: string): string;
begin
  { 주의: 순서가 중요하다 — & 를 먼저 바꾸지 않으면 뒤에 넣은 &lt; 의 & 까지 다시 치환된다. }
  Result := AText.Replace('&', '&amp;', [rfReplaceAll])
                 .Replace('<', '&lt;', [rfReplaceAll])
                 .Replace('>', '&gt;', [rfReplaceAll]);
end;

function TExceptionDialog.BuildCss: string;
begin
  { 주의: 색을 박지 않고 <b>테마에서</b> 끌어온다 — 다크 테마에서 글자가 배경에 묻히지 않게.
    뷰어가 이미 body 색·배경과 <c>pre</c> 배경을 넣어 두므로 여기서는 <b>겹치는 것만</b>
    다시 정하고 나머지는 물려받는다. }
  var LDim := TColorToWebHex(Theme('text.secondary'));
  var LBorder := TColorToWebHex(Theme('border'));

  Result :=
    'body { font-family: "Segoe UI", sans-serif; font-size: 9pt; margin: 0; }' +
    { 예외 클래스 — 유일하게 테마 밖의 색을 쓴다(오류를 뜻하는 붉은 계열). }
    '.exc { font-size: 11pt; font-weight: bold; color: #c0392b; }' +
    '.msg { margin-top: 4px; }' +
    '.sec { margin-top: 14px; margin-bottom: 4px; font-weight: bold; }' +
    { 콜스택 — 한 덩어리 상자로 묶고 줄마다 고정폭. }
    '.stack { font-family: Consolas, monospace; font-size: 9pt;' +
    ' border: 1px solid ' + LBorder + '; padding: 6px 10px; }' +
    '.frame { white-space: nowrap; }' +
    { 번호와 위치는 흐리게 — 눈이 <b>함수 이름</b>을 먼저 잡게 한다. }
    '.idx { color: ' + LDim + '; }' +
    '.loc { color: ' + LDim + '; }' +
    { 시스템 정보 표. }
    'table.info { border-collapse: collapse; }' +
    '.info td { padding: 1px 0; }' +
    '.info .k { padding-left: 14px; padding-right: 18px; color: ' + LDim + '; white-space: nowrap; }' +
    '.info .h td { padding-top: 10px; font-weight: bold; }';
end;

function TExceptionDialog.FrameHtml(const ALine: string): string;
begin
  var LText := ALine.TrimRight;
  if LText.Trim = '' then
  begin
    Exit('');
  end;

  { ' [ 3] Unit.Method [Unit:123]' — 번호 · 심볼 · 위치로 가른다. 형태가 다르면
    통째로 심볼로 둔다(억지로 가르다 글자를 잃는 것보다 낫다). }
  var LIdx := '';
  var LRest := LText;
  var LClose := LText.IndexOf(']');
  if (LClose > 0) and (LText.TrimLeft.StartsWith('[')) then
  begin
    LIdx := LText.Substring(0, LClose + 1).Trim;
    LRest := LText.Substring(LClose + 1).Trim;
  end;

  var LLoc := '';
  if LRest.EndsWith(']') then
  begin
    var LOpen := LRest.LastIndexOf('[');
    if LOpen > 0 then
    begin
      LLoc := LRest.Substring(LOpen);
      LRest := LRest.Substring(0, LOpen).TrimRight;
    end;
  end;

  Result := '<div class="frame">';
  if LIdx <> '' then
  begin
    Result := Result + '<span class="idx">' + HtmlEscape(LIdx) + '</span> ';
  end;

  Result := Result + HtmlEscape(LRest);
  if LLoc <> '' then
  begin
    Result := Result + ' <span class="loc">' + HtmlEscape(LLoc) + '</span>';
  end;

  Result := Result + '</div>';
end;

function TExceptionDialog.BuildHtml: string;

  function Pre(const AText: string): string;
  begin
    Result := '<pre>' + HtmlEscape(AText) + '</pre>';
  end;

  { 시스템 정보를 <b>표</b>로. 공급자는 「[구역]」 줄과 「라벨<TAB>값」 줄만 준다
    (SCCrashUpload.BuildSystemText) — 자리 맞춤은 여기서 표가 한다. }
  function InfoTable(const AText: string): string;
  begin
    var LSb := TStringBuilder.Create;
    try
      LSb.Append('<table class="info" cellspacing="0" cellpadding="0">');

      for var LLine in AText.Split([sLineBreak]) do
      begin
        var LTrim := LLine.Trim;
        if LTrim = '' then
        begin
          Continue;
        end;

        if LTrim.StartsWith('[') then
        begin
          LSb.Append('<tr class="h"><td colspan="2">' +
            HtmlEscape(LTrim.Trim(['[', ']'])) + '</td></tr>');

          Continue;
        end;

        var LTab := LTrim.IndexOf(#9);
        if LTab < 0 then
        begin
          LSb.Append('<tr><td colspan="2">' + HtmlEscape(LTrim) + '</td></tr>');

          Continue;
        end;

        LSb.Append('<tr><td class="k">' + HtmlEscape(LTrim.Substring(0, LTab)) +
          '</td><td class="v">' + HtmlEscape(LTrim.Substring(LTab + 1)) + '</td></tr>');
      end;

      LSb.Append('</table>');
      Result := LSb.ToString;
    finally
      LSb.Free;
    end;
  end;

begin
  var LStack := FStackTrace;
  if LStack = '' then
  begin
    LStack := SLangDef('exception.nostack', '(콜스택 정보가 없습니다)');
  end
  else
  begin
    LStack := FilterAppFrames(LStack);
  end;

  { 주의: 오류 제목·설명도 여기서 만든다 — 라벨로 따로 두면 글꼴·줄바꿈·여백이 본문과 갈리고,
    메시지가 길어질 때 높이를 손으로 재야 한다. 한 문서로 두면 뷰어가 알아서 흘린다. }
  var LSb := TStringBuilder.Create;
  try
    { 주의: 모양은 전부 스타일시트(BuildCss)에 있다 — 여기는 <b>무엇인지</b>만 적는다.
      인라인 style 을 섞어 두면 색 하나 바꾸려 해도 문자열 사이를 뒤져야 한다. }
    LSb.Append('<html><body>');

    LSb.Append('<div class="exc">' + HtmlEscape(FExceptionClass) + '</div>');
    LSb.Append('<div class="msg">' + HtmlEscape(FExceptionMessage) + '</div>');

    LSb.Append('<div class="sec">' +
      HtmlEscape(SLangDef('exception.callstack', '콜스택')) + '</div>');

    LSb.Append('<div class="stack">');
    for var LLine in LStack.Split([sLineBreak]) do
    begin
      LSb.Append(FrameHtml(LLine));
    end;

    LSb.Append('</div>');

    { 주의: 시스템 정보는 <b>보낼 곳이 있든 없든</b> 보인다 — 보내기 위한 것만이 아니라,
      사용자가 화면을 갈무리하거나 옮겨 적어 전할 때도 필요하기 때문이다.
      제목만 상황에 맞춘다(보낼 곳이 있으면 「함께 보낼」을 붙여 <b>무엇이 나가는지</b>를
      분명히 한다). }
    if Assigned(GCrashUploadPreviewProc) then
    begin
      var LInfo := GCrashUploadPreviewProc();
      if LInfo <> '' then
      begin
        var LTitle := SLangDef('exception.sysinfo.plain', '시스템 정보');
        if Assigned(GCrashCanUploadProc) and GCrashCanUploadProc() then
        begin
          LTitle := SLangDef('exception.sysinfo', '함께 보낼 시스템 정보');
        end;

        LSb.Append('<div class="sec">' + HtmlEscape(LTitle) + '</div>');
        LSb.Append(InfoTable(LInfo));
      end;
    end;

    LSb.Append('</body></html>');
    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

function TExceptionDialog.BuildDocument: string;
var
  LD2D: TD2DCanvas;
begin
  var LStack := FStackTrace;
  if LStack = '' then
  begin
    LStack := SLangDef('exception.nostack', '(콜스택 정보가 없습니다)');
  end
  else
  begin
    LStack := FilterAppFrames(LStack);
  end;

  Result := SLangDef('exception.callstack', '콜스택') + sLineBreak + LStack;

  { 평문 표시(HTML 뷰어가 없을 때)에도 같은 내용을 붙인다. }
  if Assigned(GCrashUploadPreviewProc) then
  begin
    var LInfo := GCrashUploadPreviewProc();
    if LInfo <> '' then
    begin
      { 주의: 메모가 실제로 그릴 글꼴·배율로 잰다 — 그래야 대체 글꼴이 그리는 한글 폭까지 맞는다. }
      LD2D := TD2DCanvas.Create;
      try
        LD2D.PPI := CurrentPPI;
        LD2D.SetFont(SLang('system.font.mono'), MEMO_FONT_SIZE);

        { 주의: 공백이 아니라 <b>탭</b>으로 채운다. 대체 글꼴이 그리는 한글(12px)과 공백(6.6px)은
          어떻게 섞어도 같은 자리에 닿지 않아 반 칸씩 어긋난다. 탭은 줄 머리에서 잰 고정
          멈춤으로 뛰므로 라벨 폭과 상관없이 같은 픽셀에 선다 — 메모도 줄을 같은 D2D
          DrawText 로 그리므로 여기서 잰 멈춤이 화면과 같다.
          뒤에 'x' 를 붙여 재는 것은 끝 공백을 폭에서 빼는 배치 엔진이 있어서다. }
        LInfo := AlignInfo(LInfo,
          function(APrefix: string): Double
          begin
            Result := LD2D.TextWidth(APrefix + 'x') - LD2D.TextWidth('x');
          end,
          #9, 1);
      finally
        LD2D.Free;
      end;

      Result := Result + sLineBreak + sLineBreak +
        SLangDef('exception.sysinfo', '함께 보낼 시스템 정보') + sLineBreak + LInfo;
    end;
  end;
end;

procedure TExceptionDialog.SendClick(ASender: TObject);
begin
  if not Assigned(GCrashUploadNowProc) then
  begin
    Exit;
  end;

  FBtnSend.Enabled := False;
  if GCrashUploadNowProc(BuildReportText) then
  begin
    FBtnSend.Caption := SLangDef('exception.sent', '보냈습니다');
  end
  else
  begin
    { 주의: 실패를 <b>성공처럼 보이게 두지 않는다</b>. 오프라인이거나 동의가 없으면 큐에 남아
      다음 실행에서 나가므로, 그 사실을 그대로 적는다. }
    FBtnSend.Caption := SLangDef('exception.send.queued', '나중에 보냄');
  end;
end;

constructor TExceptionDialog.CreateFor(const AExClass, AExMessage, AStackTrace,
  AFullStackTrace: string);
begin
  inherited CreateNew(Application);

  { 주의: 핸들을 먼저 확보한다 — 아래 CreateControls 가 핸들이 필요한 호출을 한다. }
  HandleNeeded;

  FExceptionClass := AExClass;
  FExceptionMessage := AExMessage;
  FStackTrace := AStackTrace;
  FFullStackTrace := AFullStackTrace;
end;

procedure TExceptionDialog.CreateControls;
begin
  ClientWidth := Sc(DLG_WIDTH);
  SetTitle(SLangDef('exception.title', '오류가 발생했습니다'));

  var LContent := ContentPanel;
  LContent.Padding.SetBounds(0, 0, 0, 0);
  ContentPadding := 0;

  var LContentWidth := LContent.ClientWidth;
  var LInnerWidth := LContentWidth - Sc(MARGIN) * 2;
  var LY := Sc(MARGIN);

  { 주의: HTML 뷰어가 등록돼 있으면 <b>오류 제목·설명까지 한 문서로</b> 그린다 — 라벨을 따로 두면
    글꼴·줄바꿈·여백이 본문과 갈리고, 메시지가 길어질 때 높이를 손으로 재야 한다. }
  if Assigned(ExceptionViewFactory) then
  begin
    FView := ExceptionViewFactory(Self);
  end;

  if FView <> nil then
  begin
    var LCtl := FView.Control;
    LCtl.Parent := LContent;

    { 먼저 최대 높이로 배치해 <b>그 폭에서</b> 흘려 본 뒤, 실제 내용 높이로 줄인다.
      주의: 폭이 정해져야 줄바꿈이 정해지고, 줄바꿈이 정해져야 높이가 나온다 — 순서를 바꿀 수 없다. }
    LCtl.SetBounds(Sc(MARGIN), LY, LInnerWidth, Sc(VIEW_MAX_HEIGHT));
    { 주의: 스타일시트를 <b>먼저</b> 얹는다 — 나중에 주면 문서를 한 번 더 파싱한다. }
    FView.SetCss(BuildCss);
    FView.SetHtml(BuildHtml);

    var LViewH := FView.ContentHeight + Sc(8);   { 아래 한 줄이 잘려 보이지 않게 조금 더 }
    if LViewH < Sc(VIEW_MIN_HEIGHT) then
    begin
      LViewH := Sc(VIEW_MIN_HEIGHT);
    end;

    if LViewH > Sc(VIEW_MAX_HEIGHT) then
    begin
      LViewH := Sc(VIEW_MAX_HEIGHT);
    end;

    LCtl.Height := LViewH;

    Inc(LY, LViewH);

    BuildFooter(LY);
    Exit;
  end;

  { 아이콘 + 예외 클래스 }
  var LLblClass := TLabel.Create(Self);
  LLblClass.Parent := LContent;
  LLblClass.SetBounds(Sc(MARGIN), LY, LInnerWidth, Sc(20));
  LLblClass.Caption := FExceptionClass;
  LLblClass.Font.Style := [TFontStyle.fsBold];
  LLblClass.Font.Size := 10;
  LLblClass.Font.Color := $4444FF; { 빨간 계열 }

  Inc(LY, Sc(24));

  { 예외 메시지 }
  FLblMessage := TLabel.Create(Self);
  FLblMessage.Parent := LContent;
  FLblMessage.Caption := FExceptionMessage;
  FLblMessage.AutoSize := False;
  FLblMessage.WordWrap := True;

  { 메시지 높이 동적 계산 }
  { 렌더(TLabel, D2D DirectWrite)와 동일 엔진으로 높이 측정. TLabel 좌측 4px 패딩 반영. }
  var LMsgHeight: Integer;
  var LD2D := TD2DCanvas.Create;
  LD2D.PPI := CurrentPPI;   { 주의: 재는 배율과 그리는 배율을 맞춘다 — 갈리면 상자가 글자보다 작게 잡힌다 }
  try
    LD2D.SetFont(FLblMessage.Font.Name, FLblMessage.Font.Size);
    LMsgHeight := LD2D.TextHeightForWidth(FExceptionMessage, LInnerWidth - Sc(4));
  finally
    LD2D.Free;
  end;

  if LMsgHeight < Sc(20) then
    LMsgHeight := Sc(20);
  if LMsgHeight > Sc(120) then
    LMsgHeight := Sc(120);
  FLblMessage.SetBounds(Sc(MARGIN), LY, LInnerWidth, LMsgHeight);
  Inc(LY, LMsgHeight + Sc(4));

  Inc(LY, Sc(8));

  { 주의: <b>한 곳에 모아 보인다.</b> 콜스택과 「보낼 내용」을 탭으로 가르지 않는다 —
    사람이 보고할 때 필요한 것은 <b>둘을 함께</b>이고, 탭은 한쪽을 늘 감춰 두어 다른 쪽을
    봤는지 알 수 없게 만든다. 위에서 아래로 콜스택 → 시스템 정보 순으로 잇는다. }
  var LDoc := BuildDocument;

  { 내용 줄 수로 높이를 잡되 아래위 한계를 둔다 — 고정값은 짧은 스택 아래를 비워 놓는다. }
  var LLineCount := Length(LDoc.Split([sLineBreak]));
  if LLineCount < 1 then
  begin
    LLineCount := 1;
  end;

  var LViewHeight := Sc(STACK_LINE_HEIGHT) * LLineCount + Sc(MARGIN);
  if LViewHeight < Sc(VIEW_MIN_HEIGHT) then
  begin
    LViewHeight := Sc(VIEW_MIN_HEIGHT);
  end;

  if LViewHeight > Sc(VIEW_MAX_HEIGHT) then
  begin
    LViewHeight := Sc(VIEW_MAX_HEIGHT);
  end;

  FMemoStack := TMemo.Create(Self);
  FMemoStack.Parent := LContent;
  FMemoStack.SetBounds(Sc(MARGIN), LY, LInnerWidth, LViewHeight);
  FMemoStack.ReadOnly := True;
  FMemoStack.ScrollBars := TScrollStyle.ssBoth;
  FMemoStack.WordWrap := False;
  FMemoStack.Font.Name := SLang('system.font.mono');
  FMemoStack.Font.Size := MEMO_FONT_SIZE;
  FMemoStack.Text := LDoc;

  Inc(LY, LViewHeight);

  BuildFooter(LY);
end;

procedure TExceptionDialog.BuildFooter(AContentBottom: Integer);
begin
  var LContent := ContentPanel;

  { 하단 버튼 }
  FFooter := TDialogFooter.Create(LContent, [dbSave, dbOK, dbClose]);
  { 주의: 이 창은 ContentPadding 을 0 으로 두고 본문 안쪽에서 제 여백을 넣는다 — 푸터가 본문 여백을 잴 수 없어
    그대로 두면 단추가 본문과 어긋난다. 본문 여백(16)에 맞춰 명시한다. }
  FFooter.SideMargin := 16;
  FFooter.OnClick := MapEvent(FFooter, procedure(ABtn: TDialogButton)
    begin
      case ABtn of
        dbSave:
        begin
          { 클립보드에 전체 정보 복사 — 필터링 안 된 전체 스택 포함 }
          Clipboard.AsText := BuildCopyText;
          if FFooter.BtnSave <> nil then
          begin
            FFooter.BtnSave.Caption := SLangDef('common.copied', '복사됨');
            FFooter.BtnSave.Enabled := False;
          end;
        end;
        dbOK: ModalResult := mrOk;       { 계속 실행 }
        dbClose: ModalResult := mrAbort; { 프로그램 종료 — 호출측이 Halt 한다 }
      end;
    end);

  { 주의: 버튼 캡션은 <b>무엇이 일어나는지</b>를 적는다.
    「종료」만으로는 <b>다이얼로그를 닫는다</b>는 뜻인지 <b>앱이 죽는다</b>는
    뜻인지 알 수 없다 — 실제로는 후자다(반환값 mrAbort 를 받은 System.CrashReport 가 Halt(1)
    한다). 이름이 결과를 말하게 한다. }
  if FFooter.BtnSave <> nil then
    FFooter.BtnSave.Caption := SLangDef('common.copy', '복사');
  if FFooter.BtnOK <> nil then
    FFooter.BtnOK.Caption := SLangDef('exception.continue', '계속 실행');
  if FFooter.BtnClose <> nil then
    FFooter.BtnClose.Caption := SLangDef('exception.terminate', '프로그램 종료');

  { 주의: <b>기본 단추는 「계속 실행」이다.</b> 푸터의 기본 규칙은 「부정 쪽(취소·닫기)을
    기본으로」인데 — 물음창에서 Enter 한 번에 지우기가 실행되지 않게 하려는 것이다 —
    <b>이 창에서는 그 규칙이 거꾸로 작동한다</b>. 여기서 '닫기'에 해당하는 단추는
    <c>mrAbort</c> 이고, 그것을 받은 <c>System.CrashReport</c> 가 <c>Halt(1)</c> 로
    <b>앱을 죽인다</b>. 오류 창이 뜬 줄도 모르고 Enter 를 눌러 프로그램이 꺼지는 것이야말로
    그 규칙이 막으려던 사고다. 그래서 푸터 주석이 안내하는 대로 여기서 <b>명시</b>한다. }
  if FFooter.BtnClose <> nil then
  begin
    FFooter.BtnClose.Default := False;
  end;

  if FFooter.BtnOK <> nil then
  begin
    FFooter.BtnOK.Default := True;
    var LForm := Vcl.WinForms.GetParentForm(Self);
    if Assigned(LForm) then
    begin
      { 주의: Default 만으로는 모자란다 — Enter 는 기본 단추로 가지만 <b>스페이스</b>는 포커스가
        있는 단추를 누른다(푸터 주석의 실측). 포커스도 함께 옮긴다. }
      LForm.ActiveControl := FFooter.BtnOK;
    end;
  end;

  { 주의: 「자세히」 단추는 두지 않는다 — 접히는 것이 프레임워크·RTL 프레임뿐이라 펼쳐도
    보고에 쓸 것이 없다. 전체 스택이 필요하면 「복사」가 <b>접지 않은 원본</b>을 준다. }

  { 보낼 곳이 지정된 앱에서만 전송 단추를 왼쪽에 붙인다(복사 옆 — 창을 닫는 단추와 떨어뜨린다). }
  if Assigned(GCrashCanUploadProc) and GCrashCanUploadProc() then
  begin
    FBtnSend := FFooter.AddLeftButton(SLangDef('exception.send', '보고 보내기'), SendClick);
  end;

  { 다이얼로그 높이 — 캡션 + 본문 + 아래 여백 + 단추 줄. }
  var LCaptionTotal := CaptionBarHeight + 2;
  ClientHeight := LCaptionTotal + AContentBottom + Sc(MARGIN) + FFooter.Height;

  { 주의: <b>계산을 믿지 말고 <u>재서 맞춘다</u>.</b> 푸터는 바닥에 붙으므로 그 자리는
    <c>ClientHeight</c> 가 정하는데, 캡션 높이·테두리 계산이 조금이라도 어긋나면 그 차이가
    <b>본문과 단추 줄 사이에만</b> 쌓인다(위 여백 16 인데 아래가 42 처럼). 한 번 배치한 뒤 실제 틈을 재서 그만큼 창을 줄이면, 캡션 계산이
    어떻든 위아래가 같아진다. }
  var LGap := FFooter.Top - AContentBottom;
  if LGap <> Sc(MARGIN) then
  begin
    ClientHeight := ClientHeight - (LGap - Sc(MARGIN));
  end;
end;

class function TExceptionDialog.ShowException(const AExClass, AExMessage, AStackTrace: string; const AFullStackTrace: string): TModalResult;
begin
  var LForm := TExceptionDialog.CreateFor(AExClass, AExMessage, AStackTrace,
    AFullStackTrace);
  try
    Result := LForm.ShowModal;
  finally
    LForm.Free;
  end;
end;

{$ENDREGION}

{$REGION 'Standalone'}

{ System.CrashReport 의 예외 다이얼로그 콜백 — core 가 비주얼 유닛을 직접 의존하지 않도록 역전 등록 }
function CrashExceptionDialog(const AExClass, AExMessage, AStackTrace: string): Integer;
begin
  var LStack := AStackTrace;
  var LFullStack := '';

  if (LStack = '') and TExceptionDialog.UseVEHStackFallback then
  begin
    LStack := TCrashReport.GetLastVEHStackTrace(True);
    LFullStack := TCrashReport.GetLastVEHStackTrace(False);

    // 라우터는 E.StackTrace 만 로그에 남기므로, 채워 넣은 스택은 여기서 따로 남겨야 로그에 남는다.
    if LFullStack <> '' then
    begin
      TLog.Instance.Error('StackTrace: ' + LFullStack, 'EXC');
    end;
  end;

  Result := TExceptionDialog.ShowException(AExClass, AExMessage, LStack, LFullStack);
end;

{$ENDREGION}

initialization
  System.CrashReport.ExceptionDialogProc := CrashExceptionDialog;

end.
