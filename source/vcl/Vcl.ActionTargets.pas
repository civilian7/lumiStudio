/// <summary>
///   범용 액션(보기·이동·찾기)이 컨트롤에 일을 시키는 계약. 컨트롤은 받을 수 있는 계약만 구현하고, 액션은 컨트롤 종류를 모른다.
/// </summary>
/// <remarks>
///   <para>계약마다 메서드는 둘이다 — 「지금 할 수 있는가」와 「한다」. 명령은 열거형 하나로 받으므로, 컨트롤은 할 줄 아는
///   명령만 <c>True</c> 로 답하고 나머지는 <c>False</c> 로 두면 된다. 그러면 그 명령의 액션이 저절로 흐려진다.</para>
///   <para>주의: 열거형 값 이름은 <c>.dfm</c> 에 그대로 저장된다 — 이름을 바꾸거나 사이에 끼우지 말고 끝에 더한다.</para>
/// </remarks>
unit Vcl.ActionTargets;

interface

{$REGION 'uses'}
uses
  Vcl.WinControls;
{$ENDREGION}

type
  /// <summary>보기 명령 — 확대·축소·맞춤, 모두 펼치기·접기, 새로 고침.</summary>
  TViewCommand = (
    vwNone,
    vwZoomIn,
    vwZoomOut,
    vwZoomReset,
    vwZoomFit,
    vwExpandAll,
    vwCollapseAll,
    vwRefresh
  );

  /// <summary>이동 명령 — 처음·이전·다음·마지막(페이지·기간), 뒤로·앞으로(기록), 오늘.</summary>
  TNavigateCommand = (
    nvNone,
    nvFirst,
    nvPrior,
    nvNext,
    nvLast,
    nvBack,
    nvForward,
    nvToday
  );

  /// <summary>찾기 명령 — 찾기(입력 창 열기)·다음 찾기·이전 찾기·바꾸기·처음부터 찾기.</summary>
  TFindCommand = (
    fdNone,
    fdFind,
    fdFindNext,
    fdFindPrev,
    fdReplace,
    fdFindFirst
  );

  /// <summary>글자·문단 서식 명령 — 굵게·기울임·밑줄·취소선, 글머리표, 정렬.</summary>
  TFormatCommand = (
    fmNone,
    fmBold,
    fmItalic,
    fmUnderline,
    fmStrikeOut,
    fmBullets,
    fmAlignLeft,
    fmAlignCenter,
    fmAlignRight
  );

  /// <summary>서식 명령을 받는 컨트롤(서식이 있는 편집기·스프레드시트)의 계약.</summary>
  IFormatTarget = interface
    ['{5B7D3E19-0C4A-4E62-9F38-A1D6C2B84E70}']
    /// <summary>지금 이 명령을 할 수 있는가. 할 줄 모르는 서식은 False.</summary>
    /// <param name="ACommand">명령.</param>
    /// <returns>할 수 있으면 True.</returns>
    function  CanFormat(ACommand: TFormatCommand): Boolean;
    /// <summary>고른 곳에 이미 걸린 서식인가 — 버튼이 눌린 모양이 된다. 알 수 없으면 False.</summary>
    /// <param name="ACommand">명령.</param>
    /// <returns>걸려 있으면 True.</returns>
    function  HasFormat(ACommand: TFormatCommand): Boolean;
    /// <summary>서식을 건다. 이미 걸린 것이면 푼다.</summary>
    /// <param name="ACommand">명령.</param>
    procedure ExecuteFormat(ACommand: TFormatCommand);
  end;

  /// <summary>재생 명령 — 재생·일시 정지·재생/일시 정지 전환·정지.</summary>
  TMediaCommand = (
    mdNone,
    mdPlay,
    mdPause,
    mdPlayPause,
    mdStop
  );

  /// <summary>재생 명령을 받는 컨트롤(동영상·카메라·기록 재생)의 계약.</summary>
  IMediaTarget = interface
    ['{4D8A2E65-1C9B-4F37-A6D0-7B5E3C9A2F14}']
    /// <summary>지금 이 명령을 할 수 있는가(재생 중이면 「재생」이 False 등).</summary>
    /// <param name="ACommand">명령.</param>
    /// <returns>할 수 있으면 True.</returns>
    function  CanMedia(ACommand: TMediaCommand): Boolean;
    /// <summary>명령을 수행한다.</summary>
    /// <param name="ACommand">명령.</param>
    procedure ExecuteMedia(ACommand: TMediaCommand);
  end;

  /// <summary>내보낼 파일 형식.</summary>
  TExportFormat = (
    exNone,
    exCsv,
    exXlsx,
    exHtml,
    exPng,
    exSvg,
    exJson,
    exMarkdown
  );

  /// <summary>내용을 파일로 내보내는 컨트롤(그리드·목록·피벗·차트·이미지·ERD …)의 계약.</summary>
  /// <remarks>인쇄의 「파일로」(지면을 구운 PDF·그림)와 다르다 — 이쪽은 <b>데이터 자체</b>를 표·그림 형식으로 쓴다.</remarks>
  IExportTarget = interface
    ['{9B2D6F41-5E8A-4C73-B1F9-3A7C5D2E8F60}']
    /// <summary>이 형식으로 내보낼 수 있는가. 쓸 줄 모르는 형식·내용이 없으면 False.</summary>
    /// <param name="AFormat">형식.</param>
    /// <returns>할 수 있으면 True.</returns>
    function  CanExport(AFormat: TExportFormat): Boolean;
    /// <summary>파일로 쓴다.</summary>
    /// <param name="AFormat">형식.</param>
    /// <param name="AFileName">쓸 경로.</param>
    procedure ExportFile(AFormat: TExportFormat; const AFileName: string);
  end;

  /// <summary>내용 명령 — 지우기, 회전, 뒤집기. 보기 명령과 달리 <b>내용 자체</b>를 바꾼다.</summary>
  TContentCommand = (
    ccNone,
    ccClear,
    ccRotateLeft,
    ccRotateRight,
    ccFlipHorizontal,
    ccFlipVertical
  );

  /// <summary>내용 명령을 받는 컨트롤(이미지·로그·서명·화이트보드·주식 차트 그리기)의 계약.</summary>
  IContentTarget = interface
    ['{3F7A1C58-9D2E-4B46-8A05-6C1E4B9D7F23}']
    /// <summary>지금 이 명령을 할 수 있는가(지울 것이 없으면 「지우기」가 False 등).</summary>
    /// <param name="ACommand">명령.</param>
    /// <returns>할 수 있으면 True.</returns>
    function  CanContent(ACommand: TContentCommand): Boolean;
    /// <summary>명령을 수행한다.</summary>
    /// <param name="ACommand">명령.</param>
    procedure ExecuteContent(ACommand: TContentCommand);
  end;

  /// <summary>보기 명령을 받는 컨트롤의 계약.</summary>
  IViewTarget = interface
    ['{8A3F5C21-4B7E-4D19-9C60-1E2D7B5A3F48}']
    /// <summary>지금 이 명령을 할 수 있는가. 할 줄 모르는 명령은 False.</summary>
    /// <param name="ACommand">명령.</param>
    /// <returns>할 수 있으면 True.</returns>
    function  CanView(ACommand: TViewCommand): Boolean;
    /// <summary>명령을 수행한다.</summary>
    /// <param name="ACommand">명령.</param>
    procedure ExecuteView(ACommand: TViewCommand);
  end;

  /// <summary>이동 명령을 받는 컨트롤의 계약.</summary>
  INavigateTarget = interface
    ['{2C9E7A13-6F4B-4A58-8D21-5B3E9C7F1A06}']
    /// <summary>지금 이 명령을 할 수 있는가(첫 페이지에서는 「이전」이 False 등).</summary>
    /// <param name="ACommand">명령.</param>
    /// <returns>할 수 있으면 True.</returns>
    function  CanNavigate(ACommand: TNavigateCommand): Boolean;
    /// <summary>명령을 수행한다.</summary>
    /// <param name="ACommand">명령.</param>
    procedure ExecuteNavigate(ACommand: TNavigateCommand);
  end;

  /// <summary>찾기 명령을 받는 컨트롤의 계약.</summary>
  IFindTarget = interface
    ['{6E1B4D97-3A2C-4F85-B07E-9D4C2A6B8E31}']
    /// <summary>지금 이 명령을 할 수 있는가.</summary>
    /// <param name="ACommand">명령.</param>
    /// <returns>할 수 있으면 True.</returns>
    function  CanFind(ACommand: TFindCommand): Boolean;
    /// <summary>명령을 수행한다.</summary>
    /// <param name="ACommand">명령.</param>
    procedure ExecuteFind(ACommand: TFindCommand);
  end;

/// <summary>계약을 구현한 컨트롤을 찾는다 — 시작 컨트롤에서 부모로 거슬러 올라간다.</summary>
/// <remarks>포커스가 컨트롤 안쪽 자식(내부 편집기 등)에 있어도 그것을 품은 컨트롤을 찾는다.</remarks>
/// <param name="AControl">시작 컨트롤. nil 이면 nil.</param>
/// <param name="AIID">찾을 계약.</param>
/// <returns>찾은 컨트롤. 없으면 nil.</returns>
function FindActionTarget(AControl: TControl; const AIID: TGUID): TControl;

implementation

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

function FindActionTarget(AControl: TControl; const AIID: TGUID): TControl;
begin
  Result := AControl;
  while Assigned(Result) do
  begin
    if Supports(Result, AIID) then
    begin
      Exit;
    end;

    Result := Result.Parent;
  end;
end;

end.
