{ 찾기·바꾸기의 <b>상태와 동작</b> — 화면이 없다.

  주의: <b>화면이 셋인데 하는 일은 하나다.</b> 저장소를 훑어 보니 찾기 UI 가 다섯 벌 있고
  (LumiMD 사이드바 프레임 27KB · LumiSource 인라인 막대 17KB · LumiSource 대화상자 ·
  SCStock 대화상자 · SCReport 대화상자) 모양은 셋으로 갈리는데, <b>안에서 하는 일은
  전부 같다</b> — 찾을 말과 옵션을 들고 있다가 편집기에게 「다음」·「모두 바꾸기」를 시킨다.
  그 공통분모가 이 클래스다. 모양을 하나로 뭉치면 누군가는 못 쓰지만, 이 층은 셋 다 쓴다.

  주의: <b>규칙을 여기 새로 만들지 않는다.</b> 찾는 일은 편집기가 이미 다 한다
  (<c>FindNext</c>·<c>SearchAll</c>·<c>ReplaceText</c>, 엔진 넷, 옵션 열 몇 개). 이 클래스는
  <b>그 값을 모아 두었다가 옮겨 주는</b> 것뿐이다 — 검색 알고리즘을 다시 쓰는 것이 아니다.

  주의: <b>전부 <c>virtual</c> 이다.</b> 「이 앱에서는 파일 전체를 뒤진다」·「결과를 목록에 쌓는다」
  처럼 동작을 바꾸려면 여기를 덮고, <b>모양</b>만 바꾸려면 대화상자를 상속한다
  (<c>TextEditor.SCFindDialog</c>). 둘을 가른 까닭은 대개 <b>한쪽만</b> 바꾸고 싶어서다.

  주의: <b>편집기를 소유하지 않는다.</b> 참조만 들고 있으므로 편집기보다 오래 살면 안 된다 —
  보통은 그 편집기를 가진 폼이 함께 만들고 함께 버린다. }
unit Vcl.TextEditor.Find;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.TextEditor.Types,   { TTextEditorSearchOptions · TTextEditorSearchEngine · TTextEditorReplaceOptions }
  Vcl.TextEditor;         { TCustomTextEditor }
{$ENDREGION}

type
  /// <summary>찾을 말을 어떻게 읽을 것인가.</summary>
  /// <remarks>주의: 편집기의 <see cref="TTextEditorSearchEngine"/> 과 <b>일대일</b>이다 — 이름을 새로
  ///   짓는 대신 그대로 옮긴다. 두 벌이 되면 어느 쪽이 진짜인지 묻게 된다.</remarks>
  TFindEngine = (
    /// <summary>글자 그대로.</summary>
    sfeNormal,
    /// <summary><c>\n</c>·<c>\t</c> 같은 이스케이프를 푼다.</summary>
    sfeExtended,
    /// <summary>정규식.</summary>
    sfeRegex,
    /// <summary><c>*</c>·<c>?</c> 와일드카드.</summary>
    sfeWildcard
  );

  /// <summary>어디를 뒤지는가.</summary>
  TFindScope = (
    /// <summary>문서 전체.</summary>
    sfsDocument,
    /// <summary>고른 자리 안에서만.</summary>
    sfsSelection
  );

  /// <summary>한 번 찾고 난 결과를 알린다.</summary>
  /// <param name="ASender">알린 컨트롤러.</param>
  /// <param name="AText">사람에게 보일 한 줄(「3/12」·「찾지 못했습니다」).</param>
  /// <param name="AFound">찾았으면 True.</param>
  /// <remarks>주의: <b>메시지 상자를 띄우지 않는다</b> — 어디에 어떻게 보일지는 화면의 일이다.
  ///   막대는 칸 옆에 적고, 대화상자는 아래에 적고, 사이드바는 제목에 센다.</remarks>
  TFindStatusEvent = procedure(ASender: TObject; const AText: string; AFound: Boolean) of object;

  /// <summary>찾기·바꾸기의 상태와 동작. 화면은 이것을 쓴다.</summary>
  TEditorFindController = class(TObject)
  private
    FBackwards: Boolean;
    FCaseSensitive: Boolean;
    FEditor: TCustomTextEditor;
    FEngine: TFindEngine;
    FFindText: string;
    FHighlightResults: Boolean;
    FReplaceText: string;
    FScope: TFindScope;
    FWholeWords: Boolean;
    FWrapAround: Boolean;

    FOnStatus: TFindStatusEvent;
    function GetMatchCount: Integer;
    function GetMatchIndex: Integer;
  protected
    /// <summary>모아 둔 값을 편집기의 <c>Search</c>·<c>Replace</c> 로 옮긴다.</summary>
    /// <remarks>
    ///   주의: <b>모든 동작이 이것부터 부른다.</b> 옵션을 켜 두고 바로 <c>FindNext</c> 를 부르는
    ///   것이 화면 쪽의 자연스러운 손버릇인데, 옮기는 자리가 여러 곳이면 <b>한 곳을 빠뜨려</b>
    ///   「체크박스를 눌렀는데 안 먹는다」가 된다. 한 곳에 모아 두고 늘 지난다.
    ///   주의: 덮어쓸 때는 <c>inherited</c> 를 먼저 부른다 — 뒤에 제 값을 얹으라는 뜻이다.
    /// </remarks>
    procedure Apply; virtual;
    /// <summary>상태 한 줄을 알린다.</summary>
    procedure DoStatus(const AText: string; AFound: Boolean); virtual;
    /// <summary>지금 상태로 만든 편집기 검색 옵션.</summary>
    function SearchOptions: TTextEditorSearchOptions; virtual;
    /// <summary>지금 상태로 만든 편집기 바꾸기 옵션.</summary>
    /// <param name="AAll">모두 바꾸기면 True.</param>
    function ReplaceOptions(AAll: Boolean): TTextEditorReplaceOptions; virtual;
  public
    /// <summary>편집기 하나에 붙여 만든다.</summary>
    /// <param name="AEditor">찾을 편집기. <c>nil</c> 이면 모든 동작이 <c>False</c>/0 을 낸다.</param>
    /// <remarks>주의: 편집기를 <b>소유하지 않는다</b>(유닛 머리말).</remarks>
    constructor Create(AEditor: TCustomTextEditor);

    /// <summary>다음 자리로.</summary>
    /// <returns>찾았으면 True.</returns>
    function FindNext: Boolean; virtual;
    /// <summary>이전 자리로.</summary>
    /// <returns>찾았으면 True.</returns>
    function FindPrevious: Boolean; virtual;
    /// <summary>지금 고른 자리가 찾는 말이면 바꾸고 다음으로 간다.</summary>
    /// <returns>바꿨으면 True.</returns>
    /// <remarks>주의: <b>고른 것이 없으면 먼저 찾는다</b> — 「바꾸기」를 처음 누르는 손이 그렇게 움직인다.</remarks>
    function ReplaceCurrent: Boolean; virtual;
    /// <summary>문서(또는 고른 자리) 전체를 바꾼다.</summary>
    /// <returns>바꾼 개수.</returns>
    function ReplaceAll: Integer; virtual;
    /// <summary>지금 조건으로 몇 군데가 걸리는지만 센다(고치지 않는다).</summary>
    /// <returns>걸린 개수.</returns>
    /// <remarks>주의: 칸에 글자를 칠 때마다 「n개」를 보여 주는 화면이 쓴다.</remarks>
    function CountAll: Integer; virtual;
    /// <summary>찾은 자리 강조를 지운다.</summary>
    /// <remarks>주의: <b>창을 닫을 때 반드시 부른다.</b> 강조는 편집기 안에 남으므로, 지우지 않으면
    ///   사용자가 그것을 지울 길이 없다.</remarks>
    procedure ClearHighlight; virtual;

    /// <summary>붙어 있는 편집기.</summary>
    property Editor: TCustomTextEditor read FEditor;

    /// <summary>지금 조건으로 걸린 자리의 수.</summary>
    /// <remarks>주의: <b>화면이 「3/12」를 적으려면 이 둘이 있어야 한다.</b> 없으면 쓰는 쪽이
    ///   <c>Editor.Search.Items.Count</c> 로 <b>편집기 속을 직접 뒤진다</b> — 컨트롤러를 둔
    ///   뜻이 거기서 새어 나간다(실측: LumiSource 가 그러고 있었다).
    ///   주의: <see cref="CountAll"/> 이나 찾기 동작을 한 번 지난 뒤라야 값이 선다.</remarks>
    property MatchCount: Integer read GetMatchCount;
    /// <summary>지금 커서가 걸린 자리의 번호(0부터). 아직 고르지 않았으면 <c>-1</c>.</summary>
    property MatchIndex: Integer read GetMatchIndex;

    /// <summary>찾을 말.</summary>
    property FindText: string read FFindText write FFindText;
    /// <summary>바꿀 말.</summary>
    property ReplaceText: string read FReplaceText write FReplaceText;
    /// <summary>대소문자를 가리는가.</summary>
    property CaseSensitive: Boolean read FCaseSensitive write FCaseSensitive;
    /// <summary>낱말 단위로만 맞추는가.</summary>
    property WholeWords: Boolean read FWholeWords write FWholeWords;
    /// <summary>찾을 말을 어떻게 읽는가.</summary>
    property Engine: TFindEngine read FEngine write FEngine;
    /// <summary>어디를 뒤지는가.</summary>
    property Scope: TFindScope read FScope write FScope;
    /// <summary>끝에 닿으면 처음으로 돌아가는가. 기본 True.</summary>
    property WrapAround: Boolean read FWrapAround write FWrapAround;
    /// <summary>위쪽으로 찾는가.</summary>
    /// <remarks>주의: <see cref="FindPrevious"/> 는 이 값과 <b>무관하게</b> 위로 간다 — 이쪽은
    ///   「다음」 단추가 어느 쪽인지를 정한다.</remarks>
    property Backwards: Boolean read FBackwards write FBackwards;
    /// <summary>찾은 자리를 전부 칠하는가. 기본 True.</summary>
    property HighlightResults: Boolean read FHighlightResults write FHighlightResults;

    /// <summary>한 번 찾고 난 결과.</summary>
    property OnStatus: TFindStatusEvent read FOnStatus write FOnStatus;
  end;

resourcestring
  STextEditorFindNotFoundFormat = '「%s」를 찾지 못했습니다.';
  STextEditorFindReplacedCountFormat = '%d 군데를 바꿨습니다.';

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Lang;
{$ENDREGION}

const
  { 편집기 엔진과 일대일 — 차례를 바꾸면 조용히 다른 엔진이 된다. }
  ENGINE_MAP: array[TFindEngine] of TTextEditorSearchEngine = (
    seNormal, seExtended, seRegularExpression, seWildcard
  );

{$REGION 'TEditorFindController'}

constructor TEditorFindController.Create(AEditor: TCustomTextEditor);
begin
  inherited Create;

  FEditor := AEditor;

  { 주의: 기본값은 <b>가장 놀라지 않는 쪽</b>이다 — 대소문자를 가리지 않고, 끝에서 돌아가고,
    찾은 것을 칠한다. 이것이 메모장부터 VS Code 까지의 공통 기본값이다. }
  FWrapAround := True;
  FHighlightResults := True;
end;

procedure TEditorFindController.Apply;
begin
  if not Assigned(FEditor) then
  begin
    Exit;
  end;

  FEditor.Search.Engine := ENGINE_MAP[FEngine];
  FEditor.Search.Options := SearchOptions;

  { 주의: <b><c>Search.SearchText</c> 에 대입하지 않는다 — 그 세터는 <u>커서를 파일 맨 앞으로
    옮긴다</u>.</b> 세터가 곧바로 <c>Execute</c> 를 부르고, 편집기가 그 알림(<c>scSearch</c>)을
    받으면 <c>TextPosition := GetBOFPosition</c> 한 뒤 <c>FindNext</c> 를 돈다
    (<c>Vcl.TextEditor.pas</c> 의 그 분기). 찾기 칸에 글자를 칠 때마다 화면이 맨 위로 튄다.
    주의: <c>SearchString</c> 은 <b>부작용 없는 필드</b>이고, 자리 모으기는 <c>SearchAll</c> 이
      커서를 건드리지 않고 한다. <c>FindNext</c> 는 그렇게 채워진 <c>Search.Items</c> 를
      지금 커서에서부터 훑는다.
    주의: <b>LumiSource 가 먼저 알고 있던 함정</b>이다(그쪽 <c>RunFind</c> 의 주석). 베이스로
      옮기면서 여기로 가져왔다. }
  FEditor.SearchString := FFindText;

  FEditor.Replace.Engine := ENGINE_MAP[FEngine];

  { 주의: <b>고른 자리 안에서만</b> 은 검색 쪽에도 알려야 한다 — 바꾸기 옵션만 세우면
    「다음 찾기」가 선택 밖으로 나간다. }
  FEditor.Search.InSelection.Active := FScope = sfsSelection;

  { 주의: <b>자리를 여기서 모은다</b> — 강조는 <c>Search.Items</c> 만 보고 그리고,
    <c>FindNext</c> 도 그 목록을 훑는다. <c>SearchAll</c> 은 커서를 건드리지 않는다.
    주의: <b>예외를 삼킨다 — 덜 쳐진 정규식이 <u>정상 경로</u>다.</b> 찾기 칸에 <c>(</c> 한 글자만
      쳐도 엔진이 예외를 낸다. 막지 않으면 <b>글자를 치는 도중에 오류 창이 뜬다</b>. }
  if FFindText = '' then
  begin
    FEditor.Search.ClearItems;

    Exit;
  end;

  try
    FEditor.SearchAll(FFindText);
  except
    on E: Exception do
    begin
      FEditor.Search.ClearItems;
    end;
  end;
end;

function TEditorFindController.SearchOptions: TTextEditorSearchOptions;
begin
  Result := [];

  if FCaseSensitive then
  begin
    Include(Result, soCaseSensitive);
  end;

  if FWholeWords then
  begin
    Include(Result, soWholeWordsOnly);
  end;

  if FWrapAround then
  begin
    Include(Result, soWrapAround);
  end;

  if FHighlightResults then
  begin
    Include(Result, soHighlightResults);
  end;

  { 주의: <c>soShowSearchStringNotFound</c> 를 켜지 않는다 — 켜면 편집기가 <b>메시지 상자</b>를
    띄운다(<c>DoSearchStringNotFoundDialog</c>). 못 찾았다는 것은 <see cref="OnStatus"/> 로
    알리고, 어떻게 보일지는 화면이 정한다. 찾기 창을 띄워 놓고 한 글자씩 고치는 동안
    창이 계속 튀어나오면 쓸 수 없다. }
end;

function TEditorFindController.ReplaceOptions(AAll: Boolean): TTextEditorReplaceOptions;
begin
  Result := [];

  if FCaseSensitive then
  begin
    Include(Result, roCaseSensitive);
  end;

  if FWholeWords then
  begin
    Include(Result, roWholeWordsOnly);
  end;

  if FScope = sfsSelection then
  begin
    Include(Result, roSelectedOnly);
  end
  else
  begin
    Include(Result, roEntireScope);
  end;

  if AAll then
  begin
    Include(Result, roReplaceAll);
  end;

  { 주의: <c>roPrompt</c> 는 켜지 않는다 — 하나씩 물어보는 흐름은 <see cref="ReplaceCurrent"/> 가
    맡는다. 켜 두면 「모두 바꾸기」가 개수만큼 창을 띄운다. }
end;

procedure TEditorFindController.DoStatus(const AText: string; AFound: Boolean);
begin
  if Assigned(FOnStatus) then
  begin
    FOnStatus(Self, AText, AFound);
  end;
end;

function TEditorFindController.FindNext: Boolean;
begin
  Result := False;

  if not Assigned(FEditor) or (FFindText = '') then
  begin
    Exit;
  end;

  Apply;

  if FBackwards then
  begin
    Result := FEditor.FindPrevious(False)
  end
  else
  begin
    Result := FEditor.FindNext(False);
  end;

  if Result then
  begin
    DoStatus(FEditor.SearchStatus, True);
  end
  else
  begin
    DoStatus(SRes(@STextEditorFindNotFoundFormat, [FFindText]), False);
  end;
end;

function TEditorFindController.FindPrevious: Boolean;
begin
  Result := False;

  if not Assigned(FEditor) or (FFindText = '') then
  begin
    Exit;
  end;

  Apply;

  Result := FEditor.FindPrevious(False);

  if Result then
  begin
    DoStatus(FEditor.SearchStatus, True);
  end
  else
  begin
    DoStatus(SRes(@STextEditorFindNotFoundFormat, [FFindText]), False);
  end;
end;

function TEditorFindController.ReplaceCurrent: Boolean;
begin
  Result := False;

  if not Assigned(FEditor) or (FFindText = '') then
  begin
    Exit;
  end;

  Apply;

  { 주의: <b>고른 것이 찾는 말일 때만 바꾼다.</b> 아니면 먼저 찾아 준다 — 창을 열자마자
    「바꾸기」를 누르는 손이 그렇게 움직이고, 그때 엉뚱한 자리를 바꾸면 되돌리기 전에는
    무엇이 바뀌었는지도 모른다. }
  var LSelected := FEditor.SelectionAvailable and
    SameText(FEditor.SelectedText, FFindText) and
    (FCaseSensitive = (FEditor.SelectedText = FFindText));

  if not LSelected then
  begin
    Result := FindNext;

    Exit;
  end;

  FEditor.Replace.Options := ReplaceOptions(False);
  Result := FEditor.ReplaceSelectedText(FReplaceText, FFindText);

  if Result then
  begin
    FindNext;
  end;
end;

function TEditorFindController.ReplaceAll: Integer;
begin
  Result := 0;

  if not Assigned(FEditor) or (FFindText = '') then
  begin
    Exit;
  end;

  Apply;

  FEditor.Replace.Options := ReplaceOptions(True);

  Result := FEditor.ReplaceText(FFindText, FReplaceText, True);

  if Result > 0 then
  begin
    DoStatus(SRes(@STextEditorFindReplacedCountFormat, [Result]), True);
  end
  else
  begin
    DoStatus(SRes(@STextEditorFindNotFoundFormat, [FFindText]), False);
  end;
end;

function TEditorFindController.CountAll: Integer;
begin
  Result := 0;

  if not Assigned(FEditor) or (FFindText = '') then
  begin
    Exit;
  end;

  { <c>Apply</c> 가 이미 <c>Search.Items</c> 를 채웠다 — 세기만 한다. }
  Apply;

  Result := FEditor.Search.Items.Count;
end;

function TEditorFindController.GetMatchCount: Integer;
begin
  Result := 0;

  if Assigned(FEditor) and Assigned(FEditor.Search.Items) then
  begin
    Result := FEditor.Search.Items.Count;
  end;
end;

function TEditorFindController.GetMatchIndex: Integer;
begin
  Result := -1;

  if Assigned(FEditor) then
  begin
    Result := FEditor.Search.ItemIndex;
  end;
end;

procedure TEditorFindController.ClearHighlight;
begin
  if not Assigned(FEditor) then
  begin
    Exit;
  end;

  { 주의: <c>Search.SearchText := ''</c> 로 지우지 않는다 — 그 세터는 <c>Execute</c> 를 거쳐
    커서를 옮길 수 있다(<see cref="Apply"/> 의 설명). 목록만 비우면 강조는 사라진다. }
  FEditor.SearchString := '';
  FEditor.Search.ClearItems;
  FEditor.Invalidate;
end;

{$ENDREGION}

var
  FindResStrings: array[0..1] of TResStringItem;

initialization
  FindResStrings[0].Res := @STextEditorFindNotFoundFormat; FindResStrings[0].Name := 'STextEditorFindNotFoundFormat';
  FindResStrings[1].Res := @STextEditorFindReplacedCountFormat; FindResStrings[1].Name := 'STextEditorFindReplacedCountFormat';
  SCRegisterResStrings('Vcl.TextEditor.Find', FindResStrings);

finalization
  SCUnregisterResStrings(FindResStrings);

end.
