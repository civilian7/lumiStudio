{ The <b>contract</b> of auto completion: it sits between the editor and candidate providers.

  Warning: <b>there is not a single candidate here.</b> Neither the markdown "emoji names" nor the SQL "table names" are
  this unit's business. All it decides is the <b>shape of the exchange</b>, so candidates do not come along when editors
  increase, and editors are not modified when candidates increase. The same pattern as <c>TextEditor.SCLint</c>.

  Warning: <b>the base is one <c>TCodeEditor.OnComplete</c> (anonymous procedure).</b> This unit is a <b>convenience
  layer</b> on top of it, and it earns its keep in three places:

  <b>One: it resolves the position only once.</b> "What is written <u>before</u> the caret" is what every completion asks
  first, and until now each consumer cut it out by hand with <c>TextPosition</c> and <c>Lines</c> (the markdown editor and
  the SQL editor each had their own copy). Two copies of the same computation diverge someday, such as one writing
  <c>Char</c> instead of <c>Char - 1</c>.

  <b>Two: it confines three traps in one place.</b> <c>AddSnippets</c>, <c>ParseItemsFromText</c> and
  <c>AddHighlighterKeywords</c> are <b>all on by default</b>. Even when a consumer builds thirty candidates according to
  the position, <b>all snippets, all highlight keywords and all words in the document</b> are appended after them, and
  what you want is buried among hundreds of lines (in a long document, fence language names got buried in body words).
  When a provider answers "I take it", these three are turned off <b>here</b>.

  <b>Three: it lines up several.</b> There is only one event slot, so an "emoji handler" and a "title handler" could not
  be kept separately. Providers are asked <b>in order</b>, and it stops at the first that takes it.

  Warning: <b>called <u>synchronously</u> on the main thread</b>: the popup draws the list right after this call. This is
  where it differs from lint (that runs on a worker). For slow candidates, the provider must keep its own cache. Scanning
  files or going over the network here <b>makes typing lag</b>. }
unit Vcl.TextEditor.Complete;

interface

{$REGION 'uses'}
uses
  Vcl.TextEditor.Types,          { TCompletionProposalParams · TTextEditorCompletionItemKind }
  Vcl.TextEditor.CodeEditor;   { TCodeEditor · TCompleteProc }
{$ENDREGION}

type
  /// <summary><b>Position</b> where completion was called: the surroundings of the caret are resolved once and passed
/// on.</summary>
  /// <remarks>Warning: lines and columns count <b>from 1</b> (the same count as markers and lint). Inside the editor it
  ///   is 0-based, but that boundary is crossed only in one place, <see cref="CompletionContextOf"/>.</remarks>
  TCompletionContext = record
    /// <summary>Line of the caret (from 1).</summary>
    Line: Integer;
    /// <summary>Column of the caret (from 1).</summary>
    Column: Integer;
    /// <summary>That line in <b>full</b>.</summary>
    LineText: string;
    /// <summary>What is written <b>before</b> the caret.</summary>
    /// <remarks>
    ///   Warning: <b>position judgment is almost always done with this alone.</b> Looking at the whole line, <b>text
    ///   already written after</b> blurs the judgment: in <c>```py|thon</c>, counting the <c>thon</c> after the caret
    ///   makes it impossible to know what the user is typing.
    /// </remarks>
    TextBefore: string;
    /// <summary>Word before the caret as the editor judged it.</summary>
    /// <remarks>Warning: <b>word boundaries are decided by the highlight definition</b>: markdown leaves <c>`</c> out of
    ///   the boundaries, so <c>```</c> is all one word. So do not split positions trusting only this value.</remarks>
    LastWord: string;
    /// <summary>The character right before the caret. <c>#0</c> at the first column of a line.</summary>
    /// <remarks>
    ///   Warning: <b>does not use the core's <c>PreviousCharAtCursor</c> as is: that one is one column further
    ///   back.</b> <c>GetPreviousCharAtCursor</c> reads <c>LineText[Char - 1]</c>, but <c>Char</c> is <b>0-based</b>, so
    ///   <c>LineText[Char]</c> is the character right before (at the end of <c>'second line:'</c> it gave <c>'e'</c>
    ///   instead of <c>':'</c>).
    ///   The core was not fixed because <b>nothing reads</b> that value (it is only stored), so fixing it would improve
    ///   nothing and could only break outside code relying on the old behavior.
    ///   Here the last character of <see cref="TextBefore"/> is used: the two must have the <b>same source</b> so that
    ///   "is the previous character <c>:</c>" and "does the previous text end with <c>:</c>" do not disagree.
    /// </remarks>
    PrevChar: Char;
    /// <summary>Whether it popped up <b>by itself</b> through <c>TriggerChars</c>.</summary>
    Triggered: Boolean;
    /// <summary>Whether <b>a person</b> called it with Ctrl+Space.</summary>
    /// <remarks>Warning: the reason they are kept apart: a list that popped up by itself must not get in the way, so it
    ///   is kept narrow, and a list a person called is <b>better with more than with nothing</b>.</remarks>
    Manual: Boolean;
  end;

  /// <summary>One candidate.</summary>
  TCompletionItem = record
    /// <summary>The <b>text actually inserted</b> when chosen.</summary>
    /// <remarks>Warning: the same as the text shown in the list: the popup uses this value as is (there is no way to
    /// separate the two).</remarks>
    Text: string;
    /// <summary>Second column: in one line, what it is.</summary>
    Description: string;
    /// <summary>Third column (search term, type name and so on). If empty, that column does not exist.</summary>
    /// <remarks>Warning: do not append it to the description: joined into one line, the start of the trailing text
    ///   varies with the name length, and the baseline for the eye to scan disappears.</remarks>
    Detail: string;
    /// <summary>Category: the popup puts a color tag on each line.</summary>
    Kind: TTextEditorCompletionItemKind;
    /// <summary>Place of the snippet body. <c>-1</c> if not a snippet.</summary>
    SnippetIndex: Integer;
  end;

  /// <summary>Candidate list the provider builds: holds the items and the <b>display style</b> together.</summary>
  /// <remarks>
  ///   Warning: <b>the empty value is the safe value.</b> All three switches <c>False</c> means "I made the list and the
  ///   order; do not touch": it means that even if the provider writes nothing, and there are no accidents from <b>not
  ///   knowing</b> the options. (The same design as <c>frkHit</c> of <c>TMdFindResultKind</c> having to be number 0.)
  /// </remarks>
  TCompletionList = record
  private
    FItems: TArray<TCompletionItem>;
    function GetCount: Integer;
  public
    /// <summary>Whether to tell the popup to <b>re-sort by name</b>. Default <c>False</c>.</summary>
    /// <remarks>
    ///   Warning: the reason the default is <c>False</c>: if the provider set the order, the order <b>has meaning</b>
    ///   (recently used first, in the order placed in the document). Turning it on scatters what was carefully put first
    ///   into alphabetical places and it <b>means nothing</b>.
    /// </remarks>
    SortByText: Boolean;
    /// <summary>Whether the editor narrows the list by the <b>leading characters typed</b>. Default <c>False</c>.</summary>
    /// <remarks>
    ///   Warning: <b>turning it on can empty the whole list.</b> Filtering is by the leading characters of <c>Text</c>,
    ///   so when offering candidates "shaped differently from the typed text" (typing '웃' to offer <c>😀</c>), none
    ///   match, and with 0 items the popup <b>closes itself as soon as it opens</b>: on screen it looks like "nothing
    ///   happens". It is better for the provider to narrow by itself.
    /// </remarks>
    Filter: Boolean;
    /// <summary>Whether to draw one item large as <b>two lines</b>. Default <c>False</c>.</summary>
    /// <remarks>Warning: used in lists where the <b>character itself is a picture</b>, such as emoji: they are
    /// indistinguishable at body size.</remarks>
    TwoLine: Boolean;
    /// <summary>Adds one candidate.</summary>
    /// <param name="AText">The text inserted when picked (same as what the list shows).</param>
    /// <param name="ADescription">Text of the second column.</param>
    /// <param name="AKind">Kind: the color mark in the popup.</param>
    /// <param name="ADetail">Third column. When empty there is no such column.</param>
    /// <param name="ASnippetIndex">Snippet position. <c>-1</c> if it is not a snippet.</param>
    procedure Add(const AText, ADescription: string;
      const AKind: TTextEditorCompletionItemKind = cikKeyword;
      const ADetail: string = ''; const ASnippetIndex: Integer = -1);
    /// <summary>The number of candidates held.</summary>
    property Count: Integer read GetCount;
    /// <summary>The candidates held.</summary>
    property Items: TArray<TCompletionItem> read FItems;
  end;

  /// <summary>A completion candidate provider of one editor.</summary>
  ICompletionProvider = interface
    ['{5F1A9C42-3E87-4B60-9D15-8A2C7E4B0F63}']
    /// <summary>The name of this provider (used in logs and settings).</summary>
    function Name: string;
    /// <summary>Builds the candidates to offer at this position.</summary>
    /// <param name="AEditor">The calling editor; read it when the document or the snippet list is needed.</param>
    /// <param name="AContext">Surroundings of the caret (<see cref="TCompletionContext"/>).</param>
    /// <param name="AList">Add the candidates here.</param>
    /// <returns>
    ///   True if this position is yours: later providers are not asked, and the snippets,
    ///   keywords and words of the text that the editor appends are all turned off. If it is not your
    ///   position, return False and step back.
    /// </returns>
    /// <remarks>
    ///   Warning: True may be returned even with no candidates, because "offer nothing at this position"
    ///   is a meaningful answer (when language completion is turned off on a fence line). The popup then closes
    ///   as soon as it opens; had it been False, every word in the document would pour out instead.
    ///   <para>Warning: it runs on the main thread, synchronously: scanning files or going over the network
    ///   makes typing lag (see the unit header).</para>
    /// </remarks>
    function Propose(AEditor: TCodeEditor; const AContext: TCompletionContext;
      var AList: TCompletionList): Boolean;
  end;

/// <summary>Works out where completion was invoked: line, column, text before the caret.</summary>
/// <param name="AEditor">The calling editor.</param>
/// <param name="AParams">Values passed by the popup (word, preceding text, invocation path).</param>
/// <returns>The filled <see cref="TCompletionContext"/>.</returns>
/// <remarks>Warning: the only boundary between 0-based and 1-based is this one place. If each consumer
///   does this calculation, sooner or later one of them is off by one (see the unit header).</remarks>
function CompletionContextOf(AEditor: TCodeEditor;
  const AParams: TCompletionProposalParams): TCompletionContext;

/// <summary>Attaches providers to the editor (an empty array detaches them).</summary>
/// <param name="AEditor">The editor to attach to.</param>
/// <param name="AProviders">Asked in order: the one placed first goes first.</param>
/// <remarks>
///   Warning: the editor does not know this function. The side that knows must always be this one, so
///     that the units do not become circular.
///   Warning: the closure captures the interfaces. The reference count goes up, so a provider stays alive
///     even after the caller releases the local variable it was created in.
/// </remarks>
procedure AttachCompletion(AEditor: TCodeEditor;
  const AProviders: array of ICompletionProvider);

implementation

{$REGION 'uses'}
uses
  System.Math;   { Max — 캐럿 앞을 자를 때 음수 길이를 막는다 }
{$ENDREGION}

{$REGION 'TCompletionList'}

procedure TCompletionList.Add(const AText, ADescription: string;
  const AKind: TTextEditorCompletionItemKind; const ADetail: string;
  const ASnippetIndex: Integer);
begin
  var LItem: TCompletionItem;

  LItem.Text := AText;
  LItem.Description := ADescription;
  LItem.Detail := ADetail;
  LItem.Kind := AKind;
  LItem.SnippetIndex := ASnippetIndex;

  FItems := FItems + [LItem];
end;

function TCompletionList.GetCount: Integer;
begin
  Result := Length(FItems);
end;

{$ENDREGION}

function CompletionContextOf(AEditor: TCodeEditor;
  const AParams: TCompletionProposalParams): TCompletionContext;
begin
  Result := Default(TCompletionContext);

  Result.LastWord := AParams.LastWord;
  Result.Triggered := AParams.Options.Triggered;
  Result.Manual := AParams.Options.Manual;

  if not Assigned(AEditor) then
  begin
    Exit;
  end;

  var LPos := AEditor.TextPosition;

  { 주의: <c>TextPosition</c> 은 <b>0 기준</b>이다(줄도 칸도). 바깥으로 내보내는 값은 1 기준이라야
    마커·린트·상태표시줄과 같은 수가 된다. }
  Result.Line := LPos.Line + 1;
  Result.Column := LPos.Char + 1;

  if (LPos.Line < 0) or (LPos.Line >= AEditor.Lines.Count) then
  begin
    Exit;
  end;

  Result.LineText := AEditor.Lines[LPos.Line];

  { 주의: <c>Char</c> 가 0 기준이므로 <b>그 값이 곧 앞글자 수</b>다. 여기에 1 을 더하거나 빼는
    실수가 이 계산을 소비자마다 두면 반드시 생긴다 — 그래서 한 곳에 모았다.
    주의: <c>Max</c> 로 가둔다: 빈 줄에서 <c>Char</c> 가 0 이면 <c>Copy</c> 의 길이가 0 이라야 한다. }
  Result.TextBefore := Copy(Result.LineText, 1, Max(0, LPos.Char));

  if Result.TextBefore <> '' then
  begin
    Result.PrevChar := Result.TextBefore[Length(Result.TextBefore)];
  end;
end;

procedure AttachCompletion(AEditor: TCodeEditor;
  const AProviders: array of ICompletionProvider);
begin
  if not Assigned(AEditor) then
  begin
    Exit;
  end;

  if Length(AProviders) = 0 then
  begin
    AEditor.OnComplete := nil;

    Exit;
  end;

  { 주의: 열린 배열은 <b>호출이 끝나면 사라진다</b> — 클로저가 잡을 수 있게 제 배열로 베낀다. }
  var LList: TArray<ICompletionProvider>;

  SetLength(LList, Length(AProviders));

  for var I := 0 to High(AProviders) do
  begin
    LList[I] := AProviders[I];
  end;

  AEditor.OnComplete :=
    procedure(var AParams: TCompletionProposalParams)
    begin
      var LContext := CompletionContextOf(AEditor, AParams);
      var LResult := Default(TCompletionList);
      var LHandled := False;

      for var LProvider in LList do
      begin
        if LProvider.Propose(AEditor, LContext, LResult) then
        begin
          LHandled := True;

          Break;
        end;

        { 주의: 맡지 않은 공급자가 담아 둔 것은 <b>버린다</b> — 반쯤 채운 목록이 다음 공급자의
          목록에 섞이면 어디서 온 후보인지 아무도 알 수 없다. }
        LResult := Default(TCompletionList);
      end;

      if not LHandled then
      begin
        { 아무도 맡지 않았다 — 편집기의 기본 동작(조각·키워드·본문 낱말)을 그대로 둔다. }
        Exit;
      end;

      { 주의: <b>덧붙이기 셋을 여기서 끈다</b>(유닛 머리말의 「둘」). 공급자가 맡았다는 것은
        <b>목록을 온전히 지었다</b>는 뜻이고, 그 뒤에 수백 개가 따라붙으면 지은 뜻이 없다. }
      AParams.Options.AddSnippets := False;
      AParams.Options.ParseItemsFromText := False;
      AParams.Options.AddHighlighterKeywords := False;

      AParams.Options.SortByKeyword := LResult.SortByText;
      AParams.Options.Filtered := LResult.Filter;
      AParams.Options.TwoLine := LResult.TwoLine;

      { 주의: 둘째·셋째 칸은 팝업이 <c>ShowDescription</c> 일 때만 그린다 — 편집기가 그 값을 조각글이
        있을 때만 켜므로, 여기서 세우지 않으면 공급자가 담은 설명이 <b>조용히 사라진다</b>
        (LumiIss 실측 2026-10-06: 함수 원형이 안 보였다). }
      for var LItem in LResult.Items do
      begin
        // 두 줄 배치는 설명을 제 자리에 따로 그린다 — 칸 폭 계산이 섞이지 않게 건드리지 않는다
        if not LResult.TwoLine and ((LItem.Description <> '') or (LItem.Detail <> '')) then
        begin
          AParams.Options.ShowDescription := True;

          Break;
        end;
      end;

      for var LItem in LResult.Items do
      begin
        var LNew := Default(TTextEditorCompletionProposalItem);

        LNew.Keyword := LItem.Text;
        LNew.Description := LItem.Description;
        LNew.Detail := LItem.Detail;
        LNew.Kind := LItem.Kind;
        LNew.SnippetIndex := LItem.SnippetIndex;

        AParams.Items.Add(LNew);
      end;
    end;
end;

end.
