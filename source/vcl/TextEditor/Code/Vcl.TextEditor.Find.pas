{ The state and behavior of find and replace, without any screen.

  Warning: there are three kinds of screens but they do one job. The look of a find UI differs (sidebar
  frame, inline bar, dialog), but what happens inside is all the same: hold the search text and options
  and tell the editor to do "Next" and "Replace All". This class is that common denominator. Merging the looks
  into one would leave someone unable to use it, but all three use this layer.

  Warning: no new rules are made here. The editor already does all the searching
  (<c>FindNext</c>, <c>SearchAll</c>, <c>ReplaceText</c>, four engines, a dozen or so options). This class only
  collects those values and passes them on; it does not rewrite the search algorithm.

  Warning: everything is <c>virtual</c>. To change behavior, such as "in this app, search the whole file"
  or "collect the results in a list", override here; to change only the look, inherit from the dialog
  (<c>TextEditor.SCFindDialog</c>). The two are separated because usually only one of them needs changing.

  Warning: it does not own the editor. It only holds a reference, so it must not outlive the editor.
  Usually the form that has the editor creates both together and destroys both together. }
unit Vcl.TextEditor.Find;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.TextEditor.Types,   { TTextEditorSearchOptions · TTextEditorSearchEngine · TTextEditorReplaceOptions }
  Vcl.TextEditor;         { TCustomTextEditor }
{$ENDREGION}

type
  /// <summary>How the search text is to be read.</summary>
  /// <remarks>Warning: it is one-to-one with the editor's <see cref="TTextEditorSearchEngine"/>; it is
  ///   carried over as is instead of being renamed. With two sets one would have to ask which is the real one.</remarks>
  TFindEngine = (
    /// <summary>Literal text.</summary>
    sfeNormal,
    /// <summary>Expands escapes such as <c>\n</c> and <c>\t</c>.</summary>
    sfeExtended,
    /// <summary>Regular expression.</summary>
    sfeRegex,
    /// <summary><c>*</c> and <c>?</c> wildcards.</summary>
    sfeWildcard
  );

  /// <summary>Where to search.</summary>
  TFindScope = (
    /// <summary>The whole document.</summary>
    sfsDocument,
    /// <summary>Only inside the selection.</summary>
    sfsSelection
  );

  /// <summary>Reports the result of one search.</summary>
  /// <param name="ASender">The controller that reports.</param>
  /// <param name="AText">One line to show to a person ("3/12", "not found").</param>
  /// <param name="AFound">True if found.</param>
  /// <remarks>Warning: it does not show a message box. Where and how to show it is the screen's job.
  ///   A bar writes it next to the box, a dialog writes it below, a sidebar counts it in its title.</remarks>
  TFindStatusEvent = procedure(ASender: TObject; const AText: string; AFound: Boolean) of object;

  /// <summary>State and behavior of find and replace. Screens use this.</summary>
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
    /// <summary>Moves the collected values into the editor's <c>Search</c> and <c>Replace</c>.</summary>
    /// <remarks>
    ///   Warning: every operation calls this first. It is natural for a screen to turn an option on and call
    ///   <c>FindNext</c> right away; if the values were moved in several places, one missed place would give
    ///   "I ticked the checkbox but it has no effect". It is kept in one place that is always passed through.
    ///   Warning: when overriding, call <c>inherited</c> first, so that your own values go on top afterwards.
    /// </remarks>
    procedure Apply; virtual;
    /// <summary>Reports one line of status.</summary>
    procedure DoStatus(const AText: string; AFound: Boolean); virtual;
    /// <summary>The editor search options built from the current state.</summary>
    function SearchOptions: TTextEditorSearchOptions; virtual;
    /// <summary>The editor replace options built from the current state.</summary>
    /// <param name="AAll">True for Replace All.</param>
    function ReplaceOptions(AAll: Boolean): TTextEditorReplaceOptions; virtual;
  public
    /// <summary>Creates it attached to one editor.</summary>
    /// <param name="AEditor">The editor to search. If <c>nil</c>, every operation returns <c>False</c>/0.</param>
    /// <remarks>Warning: it does not own the editor (see the unit header).</remarks>
    constructor Create(AEditor: TCustomTextEditor);

    /// <summary>Goes to the next match.</summary>
    /// <returns>True if found.</returns>
    function FindNext: Boolean; virtual;
    /// <summary>Goes to the previous match.</summary>
    /// <returns>True if found.</returns>
    function FindPrevious: Boolean; virtual;
    /// <summary>If the current selection is the search text, replaces it and goes to the next.</summary>
    /// <returns>True if it replaced.</returns>
    /// <remarks>Warning: if nothing is selected it searches first, which is how a hand pressing "Replace"
    ///   for the first time works.</remarks>
    function ReplaceCurrent: Boolean; virtual;
    /// <summary>Replaces in the whole document (or the selection).</summary>
    /// <returns>The number replaced.</returns>
    function ReplaceAll: Integer; virtual;
    /// <summary>Only counts how many places match the current conditions (changes nothing).</summary>
    /// <returns>The number of matches.</returns>
    /// <remarks>Warning: used by screens that show the count each time a character is typed in the box.</remarks>
    function CountAll: Integer; virtual;
    /// <summary>Removes the highlighting of found places.</summary>
    /// <remarks>Warning: be sure to call it when closing the window. The highlighting stays inside the editor,
    ///   so if it is not removed the user has no way to remove it.</remarks>
    procedure ClearHighlight; virtual;

    /// <summary>The attached editor.</summary>
    property Editor: TCustomTextEditor read FEditor;

    /// <summary>The number of places matching the current conditions.</summary>
    /// <remarks>Warning: a screen needs these two to write "3/12". Without them the consumer has to
    ///   dig into the editor itself through <c>Editor.Search.Items.Count</c>, and the point of having a
    ///   controller leaks out there.
    ///   Warning: the value is valid only after <see cref="CountAll"/> or a find operation has run once.</remarks>
    property MatchCount: Integer read GetMatchCount;
    /// <summary>The number (from 0) of the match the cursor is on. <c>-1</c> if none is selected yet.</summary>
    property MatchIndex: Integer read GetMatchIndex;

    /// <summary>The text to find.</summary>
    property FindText: string read FFindText write FFindText;
    /// <summary>The replacement text.</summary>
    property ReplaceText: string read FReplaceText write FReplaceText;
    /// <summary>Whether case matters.</summary>
    property CaseSensitive: Boolean read FCaseSensitive write FCaseSensitive;
    /// <summary>Whether only whole words match.</summary>
    property WholeWords: Boolean read FWholeWords write FWholeWords;
    /// <summary>How the search text is read.</summary>
    property Engine: TFindEngine read FEngine write FEngine;
    /// <summary>Where to search.</summary>
    property Scope: TFindScope read FScope write FScope;
    /// <summary>Whether it wraps to the start on reaching the end. Default True.</summary>
    property WrapAround: Boolean read FWrapAround write FWrapAround;
    /// <summary>Whether it searches upward.</summary>
    /// <remarks>Warning: <see cref="FindPrevious"/> goes up regardless of this value; this one decides which
    ///   way the "Next" button goes.</remarks>
    property Backwards: Boolean read FBackwards write FBackwards;
    /// <summary>Whether all found places are painted. Default True.</summary>
    property HighlightResults: Boolean read FHighlightResults write FHighlightResults;

    /// <summary>The result of one search.</summary>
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
  RegisterLangStrings('Vcl.TextEditor.Find', FindResStrings);

finalization
  UnregisterLangStrings(FindResStrings);

end.
