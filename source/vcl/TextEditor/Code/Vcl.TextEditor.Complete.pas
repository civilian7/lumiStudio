{ 자동 완성의 <b>계약</b> — 편집기와 후보 공급자 사이에 놓인다.

  주의: <b>여기에는 후보가 하나도 없다.</b> 마크다운의 「이모지 이름」도, SQL 의 「테이블 이름」도
  이 유닛이 알 바가 아니다. 정하는 것은 <b>주고받는 모양</b>뿐이라, 편집기가 늘 때 후보가
  딸려 오지 않고 후보가 늘 때 편집기를 고치지 않는다. <c>TextEditor.SCLint</c> 와 같은 꼴이다.

  주의: <b>베이스는 <c>TCodeEditor.OnComplete</c>(익명 프로시저) 하나다.</b> 이 유닛은 그 위에
  얹는 <b>편의 계층</b>이고, 값을 하는 곳이 셋이다:

  <b>하나 — 자리를 한 번만 푼다.</b> 「캐럿 <u>앞</u>에 무엇이 적혀 있나」는 모든 완성이 가장
  먼저 묻는 것인데, 지금까지는 소비자마다 <c>TextPosition</c> 과 <c>Lines</c> 로 손수 잘라
  냈다(마크다운 편집기도, SQL 편집기도 각자 한 벌씩). 같은 계산이 두 벌이면 언젠가 갈린다 —
  한쪽만 <c>Char - 1</c> 을 <c>Char</c> 로 적는 식이다.

  <b>둘 — 세 가지 함정을 한 자리에 가둔다.</b> <c>AddSnippets</c>·<c>ParseItemsFromText</c>·
  <c>AddHighlighterKeywords</c> 는 <b>전부 기본이 켬</b>이다. 소비자가 자리를 가려 후보 서른
  개를 짜 놓아도 그 뒤에 <b>조각 전부·강조 키워드 전부·문서 안의 모든 낱말</b>이 덧붙어,
  정작 찾는 것이 수백 줄 속에 묻힌다(실측: 긴 문서에서 울타리 언어 이름 서른여덟 개가
  본문 낱말에 파묻혔다). 공급자가 「내가 맡는다」고 답하면 이 셋은 <b>여기서</b> 꺼진다.

  <b>셋 — 여럿을 줄 세운다.</b> 이벤트 슬롯은 하나뿐이라 「이모지 담당」과 「제목 담당」을
  따로 둘 수 없었다. 공급자는 <b>차례대로</b> 묻고, 처음으로 맡겠다는 것에서 멈춘다.

  주의: <b>메인 스레드에서 <u>동기</u>로 불린다</b> — 팝업이 이 호출 직후 목록을 그린다. 린트와
  다른 점이 여기다(그쪽은 워커다). 오래 걸리는 후보는 공급자가 스스로 캐시를 들고 있어야
  한다. 여기서 파일을 훑거나 망을 타면 <b>글자가 밀린다</b>. }
unit Vcl.TextEditor.Complete;

interface

{$REGION 'uses'}
uses
  Vcl.TextEditor.Types,          { TCompletionProposalParams · TTextEditorCompletionItemKind }
  Vcl.TextEditor.CodeEditor;   { TCodeEditor · TCompleteProc }
{$ENDREGION}

type
  /// <summary>완성이 불린 <b>자리</b> — 캐럿 둘레를 한 번만 풀어 넘긴다.</summary>
  /// <remarks>주의: 줄·칸은 <b>1부터</b> 센다(마커·린트와 같은 셈). 편집기 내부는 0 기준이지만
  ///   그 경계는 <see cref="CompletionContextOf"/> 한 곳에서만 넘는다.</remarks>
  TCompletionContext = record
    /// <summary>캐럿이 있는 줄(1부터).</summary>
    Line: Integer;
    /// <summary>캐럿이 있는 칸(1부터).</summary>
    Column: Integer;
    /// <summary>그 줄 <b>전체</b>.</summary>
    LineText: string;
    /// <summary>캐럿 <b>앞</b>에 적힌 것.</summary>
    /// <remarks>
    ///   주의: <b>자리 판정은 거의 언제나 이것 하나로 한다.</b> 줄 전체를 보면 <b>이미 적어 둔
    ///   뒷글</b>이 판정을 흐린다 — <c>```py|thon</c> 에서 캐럿 뒤의 <c>thon</c> 까지 세면
    ///   사용자가 무엇을 치는 중인지 알 수 없다.
    /// </remarks>
    TextBefore: string;
    /// <summary>편집기가 판정한 캐럿 앞 낱말.</summary>
    /// <remarks>주의: <b>낱말 경계는 강조 정의가 정한다</b> — 마크다운은 <c>`</c> 를 경계에서 빼
    ///   두어서 <c>```</c> 까지 한 낱말이 된다. 그래서 이 값만 믿고 자리를 가르지 않는다.</remarks>
    LastWord: string;
    /// <summary>캐럿 바로 앞 글자. 줄 첫 칸이면 <c>#0</c>.</summary>
    /// <remarks>
    ///   주의: <b>코어의 <c>PreviousCharAtCursor</c> 를 그대로 쓰지 않는다 — 그것은 한 칸 더
    ///   앞이다.</b> <c>GetPreviousCharAtCursor</c> 가 <c>LineText[Char - 1]</c> 을 읽는데
    ///   <c>Char</c> 는 <b>0 기준</b>이라 <c>LineText[Char]</c> 가 바로 앞 글자다(실측
    ///   2026-09-15: <c>'second line:'</c> 끝에서 <c>':'</c> 대신 <c>'e'</c> 가 나왔다).
    ///   코어를 고치지 않은 까닭은 그 값을 <b>읽는 곳이 한 군데도 없어</b>(담기기만 한다)
    ///   고치면 아무것도 나아지지 않고 옛 동작에 기댄 바깥 코드만 깨질 수 있어서다.
    ///   여기서는 <see cref="TextBefore"/> 의 마지막 글자를 쓴다 — 둘이 <b>같은 출처</b>라야
    ///   「앞 글자가 <c>:</c> 인가」와 「앞 글이 <c>:</c> 로 끝나는가」가 엇갈리지 않는다.
    /// </remarks>
    PrevChar: Char;
    /// <summary><c>TriggerChars</c> 로 <b>저절로</b> 떴는가.</summary>
    Triggered: Boolean;
    /// <summary>Ctrl+Space 로 <b>사람이</b> 불렀는가.</summary>
    /// <remarks>주의: 갈라 두는 까닭: 저절로 뜬 목록은 방해가 되면 안 되므로 좁게 내고, 사람이
    ///   부른 목록은 <b>없는 것보다 많은 편이 낫다</b>.</remarks>
    Manual: Boolean;
  end;

  /// <summary>후보 하나.</summary>
  TCompletionItem = record
    /// <summary>고르면 <b>실제로 들어갈 글자</b>.</summary>
    /// <remarks>주의: 목록에 보이는 글자와 같다 — 팝업은 이 값을 그대로 쓴다(둘을 가를 길이 없다).</remarks>
    Text: string;
    /// <summary>둘째 칸 — 무엇인지 한 줄로.</summary>
    Description: string;
    /// <summary>셋째 칸(검색어·형 이름 등). 비우면 그 칸이 없는 셈이다.</summary>
    /// <remarks>주의: 설명에 이어 붙이지 않는다 — 한 줄로 이으면 이름 길이에 따라 뒷글 시작 자리가
    ///   들쭉날쭉해져 눈이 훑을 기준선이 사라진다.</remarks>
    Detail: string;
    /// <summary>갈래 — 팝업이 줄마다 색 표를 찍는다.</summary>
    Kind: TTextEditorCompletionItemKind;
    /// <summary>조각글 본문의 자리. 조각이 아니면 <c>-1</c>.</summary>
    SnippetIndex: Integer;
  end;

  /// <summary>공급자가 짓는 후보 목록 — 항목과 <b>표시 방식</b>이 함께 담긴다.</summary>
  /// <remarks>
  ///   주의: <b>비어 있는 값이 곧 안전한 값이다.</b> 세 스위치가 모두 <c>False</c> 일 때가
  ///   「목록도 차례도 내가 다 지었으니 건드리지 마라」를 뜻한다 — 공급자가 아무것도
  ///   적지 않아도 그 뜻이 되고, 옵션을 <b>몰라서</b> 생기는 사고가 없다.
  ///   (<c>TMdFindResultKind</c> 의 <c>frkHit</c> 가 0번이라야 하는 것과 같은 설계다.)
  /// </remarks>
  TCompletionList = record
  private
    FItems: TArray<TCompletionItem>;
    function GetCount: Integer;
  public
    /// <summary>팝업에게 <b>이름순으로 다시 늘어놓으라</b>고 할 것인가. 기본 <c>False</c>.</summary>
    /// <remarks>
    ///   주의: 기본이 <c>False</c> 인 까닭: 공급자가 차례를 정했다면 그 차례에 <b>뜻이 있다</b>
    ///   (최근 쓴 것을 앞에, 문서에 놓인 차례대로). 켜 두면 애써 앞세운 것이 알파벳 자리로
    ///   흩어져 <b>아무 뜻이 없어진다</b>.
    /// </remarks>
    SortByText: Boolean;
    /// <summary>편집기가 <b>친 글자의 앞글자</b>로 목록을 좁힐 것인가. 기본 <c>False</c>.</summary>
    /// <remarks>
    ///   주의: <b>켜면 목록이 통째로 비는 자리가 있다.</b> 거르기는 <c>Text</c> 의 앞글자로
    ///   하는데, 「친 글자와 모양이 다른」 후보를 낼 때(<c>웃</c> 을 쳐서 <c>😀</c> 를 낸다)
    ///   하나도 안 걸리고, 항목이 0 이면 팝업은 <b>뜨자마자 스스로 닫힌다</b> — 화면에는
    ///   「아무 일도 안 일어남」으로 보인다. 좁히기는 공급자가 제 손으로 하는 편이 낫다.
    /// </remarks>
    Filter: Boolean;
    /// <summary>한 줄을 <b>두 줄</b>로 크게 그릴 것인가. 기본 <c>False</c>.</summary>
    /// <remarks>주의: 이모지처럼 <b>글자 자체가 그림</b>인 목록에서 쓴다 — 본문 크기로는 분간이 안 된다.</remarks>
    TwoLine: Boolean;
    /// <summary>후보를 하나 담는다.</summary>
    /// <param name="AText">고르면 들어갈 글자(목록에 보이는 것과 같다).</param>
    /// <param name="ADescription">둘째 칸 설명.</param>
    /// <param name="AKind">갈래 — 팝업의 색 표.</param>
    /// <param name="ADetail">셋째 칸. 비우면 그 칸이 없다.</param>
    /// <param name="ASnippetIndex">조각글 자리. 조각이 아니면 <c>-1</c>.</param>
    procedure Add(const AText, ADescription: string;
      const AKind: TTextEditorCompletionItemKind = cikKeyword;
      const ADetail: string = ''; const ASnippetIndex: Integer = -1);
    /// <summary>담긴 후보 수.</summary>
    property Count: Integer read GetCount;
    /// <summary>담긴 후보들.</summary>
    property Items: TArray<TCompletionItem> read FItems;
  end;

  /// <summary>한 편집기의 완성 후보 공급자.</summary>
  ICompletionProvider = interface
    ['{5F1A9C42-3E87-4B60-9D15-8A2C7E4B0F63}']
    /// <summary>이 공급자의 이름(로그·설정에 쓴다).</summary>
    function Name: string;
    /// <summary>이 자리에서 낼 후보를 짓는다.</summary>
    /// <param name="AEditor">부른 편집기 — 문서·조각글 목록이 필요할 때 읽는다.</param>
    /// <param name="AContext">캐럿 둘레(<see cref="TCompletionContext"/>).</param>
    /// <param name="AList">여기에 후보를 담는다.</param>
    /// <returns>
    ///   <b>이 자리를 맡았으면</b> True — 뒤의 공급자는 묻지 않고, 편집기가 덧붙이는 조각·
    ///   키워드·본문 낱말도 <b>전부 꺼진다</b>. 자기 자리가 아니면 False 를 내고 물러난다.
    /// </returns>
    /// <remarks>
    ///   주의: <b>후보가 없어도 True 를 낼 수 있다</b> — 「이 자리에서는 아무것도 내지 않는다」가
    ///   뜻 있는 답이기 때문이다(울타리 줄에서 언어 완성을 꺼 둔 경우). 그때 팝업은 뜨자마자
    ///   닫히고, False 였다면 대신 <b>문서 안의 온갖 낱말</b>이 쏟아진다.
    ///   <para>주의: <b>메인 스레드·동기</b>다 — 파일을 훑거나 망을 타면 글자가 밀린다(유닛 머리말).</para>
    /// </remarks>
    function Propose(AEditor: TCodeEditor; const AContext: TCompletionContext;
      var AList: TCompletionList): Boolean;
  end;

/// <summary>완성이 불린 자리를 푼다 — 줄·칸·캐럿 앞 글자.</summary>
/// <param name="AEditor">부른 편집기.</param>
/// <param name="AParams">팝업이 넘겨준 값(낱말·앞 글자·호출 경로).</param>
/// <returns>채워진 <see cref="TCompletionContext"/>.</returns>
/// <remarks>주의: <b>0 기준 ↔ 1 기준의 경계가 여기 한 줄뿐이다</b> — 이 계산을 소비자마다 두면
///   언젠가 한쪽이 한 칸 어긋난다(유닛 머리말).</remarks>
function CompletionContextOf(AEditor: TCodeEditor;
  const AParams: TCompletionProposalParams): TCompletionContext;

/// <summary>공급자들을 편집기에 물린다(빈 배열이면 뗀다).</summary>
/// <param name="AEditor">물릴 편집기.</param>
/// <param name="AProviders">차례대로 묻는다 — <b>앞에 둔 것이 먼저</b>다.</param>
/// <remarks>
///   주의: <b>편집기는 이 함수를 모른다</b> — 아는 쪽이 늘 이쪽이라야 유닛이 순환하지 않는다.
///   주의: <b>인터페이스를 클로저가 잡는다</b> — 참조 카운트가 올라가므로 부르는 쪽이 지역
///     변수로 만든 공급자를 놓아도 살아 있다.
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
