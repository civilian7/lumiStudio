unit Vcl.TextEditor.Types;

{$I Vcl.TextEditor.Defines.inc}

interface

uses
  Winapi.Windows, System.Classes, System.Generics.Collections, System.SysUtils, Vcl.WinControls, Vcl.ExtCtrls, Vcl.WinForms, Vcl.Graphics,
  Vcl.Direct2D,   { TD2DCanvas — 오버레이 훅이 받는 캔버스(TTextEditorPaintEvent) }
  Vcl.TextEditor.Consts, Vcl.TextEditor.Marks;

type
  IAutoCursor = interface(IInterface)
    ['{B291F81E-29FB-453E-B3AF-51D4EC1352CF}']
    procedure BeginCursor(const ACursor: TCursor);
    procedure EndCursor;
  end;

  { Lines }
  TTextEditorLinesRange = Pointer;

  TTextEditorStringFlag = (sfHasTabs, sfHasNoTabs, sfExpandedLengthUnknown, sfEmptyLine, sfModify,
    sfLineBreakCR, sfLineBreakLF, sfLineStateNormal, sfLineStateModified);
  TTextEditorStringFlags = set of TTextEditorStringFlag;

  TTextEditorSortOption = (soAsc, soDesc, soIgnoreCase, soNatural, soRandom);
  TTextEditorSortOptions = set of TTextEditorSortOption;

  TTextEditorLineState = (lsNone, lsNormal, lsModified);
  TTextEditorLineBreak = (lbCRLF, lbLF, lbCR);

  PTextEditorStringRecord = ^TTextEditorStringRecord;
  TTextEditorStringRecord = record
    ExpandedLength: Integer;
    Flags: TTextEditorStringFlags;
    OriginalLineNumber: Integer;
    Range: TTextEditorLinesRange;
    TextLine: string;
  end;

  TTextEditorArrayOfString = array of string;
  TTextEditorArrayOfSingle = array of Single;

  TStringListChangeEvent = procedure(ASender: TObject; const AIndex: Integer; const ACount: Integer) of object;

  { Editor painting }
  TTextEditorStateFlag = (sfCaretChanged, sfLinesChanging, sfIgnoreNextChar, sfCaretVisible, sfDblClicked,
    sfWaitForDragging, sfCodeFoldingCollapseMarkClicked, sfInSelection, sfDragging);
  TTextEditorStateFlags = set of TTextEditorStateFlag;

  PTextEditorTextPosition = ^TTextEditorTextPosition;
  TTextEditorTextPosition = record
    Char: Integer;
    Line: Integer;
  end;

  PTextEditorViewPosition = ^TTextEditorViewPosition;
  TTextEditorViewPosition = record
    Column: Integer;
    Row: Integer;
  end;

  PTextEditorMultiCaretRecord = ^TTextEditorMultiCaretRecord;
  TTextEditorMultiCaretRecord = record
    ViewPosition: TTextEditorViewPosition;
    SelectionStart: TTextEditorTextPosition;
  end;

  TTextEditorEmptySpace = (esNone, esControlCharacter, esNonBreakingSpace, esSpace, esNull, esTab, esZeroWidthSpace);

  TTextEditorUnderline = (ulNone, ulDoubleUnderline, ulUnderline, ulWaveLine, ulWavyZigzag);

  TTextEditorMoveDirection = (mdNone, mdUp, mdDown, mdLeft, mdRight);
  TTextEditorProgressType = (ptNone, ptProcessing, ptLoading);

  PTextEditorQuadColor = ^TTextEditorQuadColor;
  TTextEditorQuadColor = record
  case Boolean of
    True: (Blue, Green, Red, Alpha: Byte);
    False: (Quad: Cardinal);
  end;

  { Caret }
  TTextEditorCaretStyle = (csVerticalLine, csThinVerticalLine, csHorizontalLine, csThinHorizontalLine, csHalfBlock, csBlock);

  TTextEditorCaretOption = (coRightMouseClickMove);
  TTextEditorCaretOptions = set of TTextEditorCaretOption;

  TTextEditorCaretMultiEditOption = (meoShowActiveLine, meoShowGhost);
  TTextEditorCaretMultiEditOptions = set of TTextEditorCaretMultiEditOption;

  { Replace }
  TTextEditorReplaceAction = (raCancel, raSkip, raReplace, raReplaceAll);
  TTextEditorReplaceChanges = (rcEngineUpdate);
  TTextEditorReplaceOption = (roBackwards, roCaseSensitive, roEntireScope, roPrompt, roReplaceAll, roSelectedOnly,
    roWholeWordsOnly);
  TTextEditorReplaceOptions = set of TTextEditorReplaceOption;
  TTextEditorReplaceTextAction = (rtaAddLineBreak, rtaDeleteLine, rtaReplace);

  TTextEditorReplaceTextParams = record
    AddLineBreak: Boolean;
    Backwards: Boolean;
    Char: Integer;
    DeleteLine: Boolean;
    Line: Integer;
    Prompt: Boolean;
    ReplaceAll: Boolean;
    ReplaceText: string;
    ReplaceTextAction: TTextEditorReplaceTextAction;
    SearchText: string;
  end;

  { Completion proposal }
  TCompletionProposalOptions = record
    AddHighlighterKeywords: Boolean;
    AddSnippets: Boolean;
    CodeInsight: Boolean;
    ParseItemsFromText: Boolean;
    ShowDescription: Boolean;
    SortByDescription: Boolean;
    SortByKeyword: Boolean;
    Triggered: Boolean;
    Manual: Boolean;  // Ctrl+Space 등 사용자 명시 호출. True 면 최소 글자수 게이트 우회.
    // [SC] 이번 호출에서 친 글자로 목록을 좁힐지. 들어올 때 cpoFiltered 가 담기고, 호스트가
    //   OnCompletionProposalExecute 에서 끌 수 있다.
    //   주의: 거르기는 <b>항목 Keyword 의 앞글자</b>로 한다 — 호스트가 「친 글자와 모양이 다른」
    //     항목을 낼 때(이모지: '웃' 을 쳐서 '😀' 를 낸다) 켜 두면 <b>목록이 통째로 빈다</b>.
    //     그런 자리는 호스트가 이미 제 손으로 걸렀으므로 여기서 또 거를 이유가 없다.
    Filtered: Boolean;
    // [SC] 한 줄에 <b>두 줄</b>로 그릴지 — 글리프를 크게 두고 이름/설명을 위아래로 나눈다.
    //   주의: 이모지처럼 <b>글자 자체가 그림</b>인 목록에서 쓴다: 작게 그리면 무엇인지 분간이 안 되고,
     //   이름과 검색어를 한 줄에 이으면 줄이 길어져 가로로 눈이 흐른다(사용자 제안 2026-09-10).
    TwoLine: Boolean;
    // [SC] 빈칸을 <b>거르기 글자로</b> 받는다 — Space 로 고른 것을 넣지 않는다. 이름에 빈칸이 드는 후보
    //   (문서 이름 「회의 기록」)를 고를 때 켠다. 꺼 두면(기본) 예전처럼 Space 가 확정이다.
    SpaceInWord: Boolean;
    // [SC] 거르기를 <b>앞글자</b>가 아니라 <b>들어 있음</b>으로 한다 — 「기록」을 쳐서 「회의 기록」을 찾을 때.
    MatchAnywhere: Boolean;
    // [SC] 앞글자에 더해 <b>낱말 조각의 앞</b>으로도 받는다 — 「_」 뒤·대문자 경계(customer_id 의 id, OrderDate 의 Date).
    //   주의: MatchAnywhere 와 다르다: 아무 자리나 받으면 's' 한 글자에 total_orders 가 떴다. 조각 앞만 받고,
    //     앞글자로 맞은 것을 먼저 늘어놓는다.
    MatchWordParts: Boolean;
  end;

  TTextEditorCompletionProposalOption = (cpoAddHighlighterKeywords, cpoAutoConstraints, cpoAutoInvoke, cpoCaseSensitive,
    cpoFiltered, cpoParseItemsFromText, cpoShowBorder, cpoShowShadow);
  TTextEditorCompletionProposalOptions = set of TTextEditorCompletionProposalOption;

  TTextEditorCompletionProposalKeywordCase = (kcUpperCase, kcLowerCase, kcSentenceCase);

  // 완성 항목 종류 — 팝업에서 각 행이 무엇인지(키워드/함수/테이블/컬럼/스니펫) 표시용.
  TTextEditorCompletionItemKind = (
    cikNone,
    cikKeyword,
    cikFunction,
    cikTable,
    cikColumn,
    cikSnippet,
    // [SC] 이모지·기호 — 「keyword」로 뭉뚱그리면 무엇이 들어갈지 알 수 없다.
    cikEmoji
  );

  TTextEditorCompletionProposalItem = record
    Keyword: string;
    Description: string;
    // [SC] 설명 <b>뒤</b>에 붙는 셋째 칸(검색어·형 이름 등). 비우면 그 칸이 없는 셈이다.
    //   주의: 설명에 이어 붙이지 않고 <b>칸을 나눈</b> 까닭: 한 줄로 이으면 <b>앞 글자 길이에 따라
    //     뒷글자 시작 자리가 들쭉날쭉</b>해져 눈이 훑을 기준선이 사라진다(사용자 지적 2026-09-10 —
    //     「이름의 길이에 관계없이 설명은 일정한 자리에서 시작하도록」).
    Detail: string;
    SnippetIndex: Integer;
    Kind: TTextEditorCompletionItemKind;
    // [SC] 고르면 <b>대신</b> 넣을 글. 비우면 Keyword 를 넣는다.
    //   주의: 거르기·표시는 Keyword 로 한다 — 따옴표가 필요한 이름("Order Details")을 Keyword 에 그대로 담으면
    //     따옴표 없이 친 「Ord」로 걸러지지 않는다. 보이는 이름과 넣는 글을 나눈 까닭이다.
    InsertText: string;
  end;
  TTextEditorCompletionProposalItems = TList<TTextEditorCompletionProposalItem>;

  // 스니펫 탭스톱 placeholder 입력 표시(호스트가 위치 제공 → PaintD2D 가 D2D 박스로 렌더).
  //   "여기에 입력" 가이드 — OS 캐럿이 D2D 버퍼/선택과 충돌해 안 보이는 문제를 우회한다.
  TTextEditorSnippetMark = record
    Line: Integer;     // 0-based 줄
    Char: Integer;     // 1-based 시작 열
    Len: Integer;      // placeholder 길이(문자 수)
    IsCurrent: Boolean; // 현재(편집 중) placeholder 여부 — 강조색 구분용
  end;
  TTextEditorSnippetMarks = TArray<TTextEditorSnippetMark>;

  { Editor options }
  TTextEditorOption = (eoAddHTMLCodeToClipboard, eoAutoIndent, eoDragDropEditing, eoDropFiles,
    eoLoadColors, eoLoadFontNames, eoLoadFontSizes, eoLoadFontStyles, eoShowControlCharacters,
    eoShowLineNumbersInHTMLExport, eoShowNonBreakingSpaces, eoShowNullCharacters
    {$IFDEF TEXT_EDITOR_SPELL_CHECK}, eoSpellCheck{$ENDIF}, eoShowZeroWidthSpaces, eoTrimTrailingSpaces,
    eoTrailingLineBreak);
  TTextEditorOptions = set of TTextEditorOption;

  TTextEditorOvertypeMode = (omInsert, omOverwrite);

  /// <summary>D2D 코드렌즈 인라인 액션 — 줄 위 클릭 가능한 버튼(실행/AI 질문 등, Monaco 스타일).</summary>
  TTextEditorCodeLensAction = record
    Caption: string;       // 버튼 텍스트(예: '▶ 실행', '✨ AI 질문')
    OnClick: TProc;        // 클릭 콜백
    Bounds: TRect;         // 렌더 시 계산되는 클라이언트 좌표 영역(히트테스트용)
  end;
  TTextEditorCodeLensActions = TArray<TTextEditorCodeLensAction>;

  /// <summary>코드렌즈 인라인 액션 버튼 스타일(커스터마이즈). 색이 SysNone 이면 에디터 기본색 사용.</summary>
  TTextEditorCodeLensStyle = record
    Background: TColor;       // 버튼 배경
    Border: TColor;          // 버튼 테두리
    Text: TColor;            // 캡션 색
    HoverBackground: TColor; // 호버 시 배경
    HoverText: TColor;       // 호버 시 캡션 색
    BackgroundAlpha: Single; // 배경 알파(0~1)
  end;

  /// <summary>호출자가 뷰 존 칸을 직접 그리는 콜백.</summary>
  TTextEditorViewZonePaintProc = reference to procedure(ACanvas: TD2DCanvas; const ARect: TRect);

  /// <summary>D2D view zone(가상 라인) — 지정 줄 위에 가상 높이+텍스트/액션 삽입(codelens/inlay/sticky 기반).</summary>
  // SC: 픽셀 스크롤 — 높이를 px 로 저장하지 않고 줄 수 + 96DPI 논리 px 로 둔다. 줌·DPI 가 바뀌어도 쓸 때 계산해 따라간다.
  TTextEditorViewZone = record
    Line: Integer;                       // 0 기반 텍스트 줄. 이 줄 위. Line = 줄 수면 마지막 줄 아래
    HeightLines: Integer;                // 줄 높이의 배수
    HeightPx96: Integer;                 // 추가 높이(96DPI 논리 px)
    Text: string;                        // 표시 텍스트(Actions 비어있을 때)
    Actions: TTextEditorCodeLensActions; // 클릭 가능한 액션 버튼(있으면 버튼 렌더 + 히트테스트)
    Paint: TTextEditorViewZonePaintProc; // 있으면 칸을 호출자가 그린다
  end;
  TTextEditorViewZones = TArray<TTextEditorViewZone>;

  /// <summary>[SC] 줄 숨김 범위의 그림을 누른 자리를 원문 자리로 바꾼다.</summary>
  /// <remarks>돌려주는 <c>X</c> 는 1-based 글자, <c>Y</c> 는 범위 첫 줄로부터의 줄 차(0 = 첫 줄).
  ///   <c>ARect</c> 는 그림 칸의 사각형(그리기 콜백이 받는 것과 같다).</remarks>
  TTextEditorHiddenRangeHitFunc = reference to function(const ARect: TRect; const APoint: TPoint): TPoint;

  /// <summary>[SC] 접기와 무관하게 줄을 숨기고 그 자리에 그림 칸 하나를 두는 범위 — 실시간 미리보기의 표.</summary>
  /// <remarks>주의: 캐럿이나 선택이 범위에 닿으면 편집기가 스스로 펼치고, 벗어나면 다시 숨긴다.
  ///   줄을 넣고 지우면 책갈피처럼 따라 움직인다.</remarks>
  TTextEditorHiddenRange = record
    /// <summary>숨길 첫 줄(0-based).</summary>
    FromLine: Integer;
    /// <summary>숨길 끝 줄(0-based, 포함).</summary>
    ToLine: Integer;
    /// <summary>그림 칸 높이 — 줄 높이의 배수.</summary>
    HeightLines: Integer;
    /// <summary>그림 칸에 더할 높이(96DPI 논리 px).</summary>
    HeightPx96: Integer;
    /// <summary>그림 칸을 그린다.</summary>
    Paint: TTextEditorViewZonePaintProc;
    /// <summary>그림을 누른 자리 → 원문 자리. 없으면 첫 줄 처음으로 간다.</summary>
    HitTest: TTextEditorHiddenRangeHitFunc;
  end;
  TTextEditorHiddenRanges = TArray<TTextEditorHiddenRange>;

  /// <summary>D2D 인레이 힌트 — 지정 줄 끝에 인라인 주석(타입/참조 등). 코드 컬럼은 안 밀림.</summary>
  TTextEditorInlineHint = record
    Line: Integer;  // 0-base 텍스트 줄
    Text: string;   // 줄 끝에 표시할 힌트
  end;
  TTextEditorInlineHints = TArray<TTextEditorInlineHint>;

  /// <summary>D2D 편집형 diff 라인 종류 — 줄 배경 색으로 표시(추가/삭제/수정). 정렬 gap 은 view zone.</summary>
  TTextEditorDiffKind = (dkNone, dkAdded, dkRemoved, dkModified);
  TTextEditorDiffLine = record
    Line: Integer;
    Kind: TTextEditorDiffKind;
  end;
  TTextEditorDiffLines = TArray<TTextEditorDiffLine>;

  PTextEditorSelectionMode = ^TTextEditorSelectionMode;
  TTextEditorSelectionMode = (smColumn, smNormal);

  { Scroll }
  TTextEditorScrollOption = (soAutoDisableScrollButtons, soAutoHide, soHalfPage, soHintFollows, soPastEndOfFileMarker,
    soPastEndOfLine, soShowVerticalScrollHint, soWheelClickMove);
  TTextEditorScrollOptions = set of TTextEditorScrollOption;

  TTextEditorScrollHintFormat = (shfTopLineOnly, shfTopToBottom);

  { Tabs }
  TTextEditorTabOption = (toColumns, toPreviousLineIndent, toSelectedBlockIndent, toTabsToSpaces);
  TTextEditorTabOptions = set of TTextEditorTabOption;

  { Selection }
  TTextEditorSelectionOption = (soALTSetsColumnMode, soAutoCopyToClipboard, soExpandPrefix, soExpandRealNumbers, soHighlightSimilarTerms,
    soTermsCaseSensitive, soToEndOfLine, soTripleClickRowSelect);
  TTextEditorSelectionOptions = set of TTextEditorSelectionOption;

  { Search }
  TTextEditorResultPosition = (rpBottom, rpMiddle, rpTop);
  TTextEditorSearchChanges = (scRefresh, scSearch, scEngineUpdate, scInSelectionActive, scVisible);

  TTextEditorSearchOption = (soBeepIfStringNotFound, soCaseSensitive, soEntireScope, soHighlightResults,
    soIgnoreComments, soSearchOnTyping, soShowSearchStringNotFound, soShowSearchMatchNotFound, soWholeWordsOnly,
    soWrapAround);
  TTextEditorSearchOptions = set of TTextEditorSearchOption;

  TTextEditorSearchEngine = (seNormal, seExtended, seRegularExpression, seWildcard);

  PTextEditorSearchItem = ^TTextEditorSearchItem;
  TTextEditorSearchItem = record
    BeginTextPosition: TTextEditorTextPosition;
    EndTextPosition: TTextEditorTextPosition;
  end;

  TTextEditorSearchMapAlign = (saLeft, saRight);

  { Hit test — 좌표 하나가 편집기의 <b>어느 영역</b>에 있는지. }
  /// <summary>
  ///   <see cref="TCustomTextEditor.HitTest"/> 의 답.
  /// </summary>
  /// <remarks>
  ///   주의: <b>마우스를 가로채는 쪽에 필요하다.</b> 파생이나 호스트가 클릭을 자기 뜻으로 쓰려면
  ///   「지금 누른 자리가 본문인가」를 알아야 하는데, 그 판정에 쓰이는 값(왼쪽 여백 폭·미니맵
  ///   자리·검색 지도 자리)은 전부 <c>strict private</c> 라 밖에서 다시 계산할 수 없었다.
  ///   다시 계산하게 두면 같은 규칙이 두 벌이 되어 언젠가 어긋난다.
  /// </remarks>
  TTextEditorHitTest = (
    /// 글자가 놓이는 본문 영역.
    ehtText,
    /// 줄 번호·북마크 패널·접기 표시줄(왼쪽 여백).
    ehtLeftMargin,
    /// 위쪽 눈금자.
    ehtRuler,
    /// 미니맵.
    ehtMinimap,
    /// 검색 결과 지도.
    ehtSearchMap,
    /// 스크롤바.
    ehtScrollBar
  );

  { Sync edit }
  TTextEditorSyncEditOption = (seCaseSensitive);
  TTextEditorSyncEditOptions = set of TTextEditorSyncEditOption;

  { Ruler }
  TTextEditorRulerOption = (roShowGuideLine, roShowSelection);
  TTextEditorRulerOptions = set of TTextEditorRulerOption;

  { Search map }
  TTextEditorSearchMapOption = (moShowActiveLine);
  TTextEditorSearchMapOptions = set of TTextEditorSearchMapOption;

  { Left margin }
  TTextEditorLeftMarginBookmarkPanelOption = (bpoToggleBookmarkByClick, bpoToggleMarkByClick, bpoShowBookmarkColorsPopup);
  TTextEditorLeftMarginBookmarkPanelOptions = set of TTextEditorLeftMarginBookmarkPanelOption;

  TTextEditorLeftMarginLineNumberOption = (lnoIntens, lnoLeadingZeros, lnoAfterLastLine, lnoCompareMode);
  TTextEditorLeftMarginLineNumberOptions = set of TTextEditorLeftMarginLineNumberOption;

  TTextEditorLeftMarginBorderStyle = (mbsNone, mbsMiddle, mbsRight);
  TTextEditorLeftMarginLineStateAlign = (lsLeft, lsRight);

  { Right margin }
  TTextEditorRightMarginOption = (rmoAutoLineBreak, rmoMouseMove, rmoShowMovingHint);
  TTextEditorRightMarginOptions = set of TTextEditorRightMarginOption;

  { Matching pair }
  PTextEditorMatchingPairToken = ^TTextEditorMatchingPairToken;
  TTextEditorMatchingPairToken = record
    OpenToken: string;
    CloseToken: string;
  end;

  TTextEditorMatchingTokenResult = (trCloseAndOpenTokenFound, trCloseTokenFound, trNotFound, trOpenTokenFound,
    trOpenAndCloseTokenFound);

  TTextEditorMatchingPairOption = (mpoHighlightAfterToken, mpoHighlightUnmatched, mpoUnderline, mpoUseMatchedColor);
  TTextEditorMatchingPairOptions = set of TTextEditorMatchingPairOption;

  { Highlighter }
  TTextEditorBreakType = (btUnspecified, btAny, btTerm);

  TTextEditorRangeType = (ttUnspecified, ttAddress, ttAssemblerComment, ttAssemblerReservedWord, ttAttribute,
    ttBlockComment, ttCharacter, ttDirective, ttHexNumber, ttHighlightedBlock, ttHighlightedBlockSymbol, ttLineComment,
    ttMailtoLink, ttMethod, ttMethodName, ttNumber, ttReservedWord, ttString, ttSymbol, ttWebLink);

  TTextEditorKeyCharType = (ctFoldOpen, ctFoldClose, ctSkipOpen, ctSkipClose);

  TTextEditorHighlighterOption = (hoExecuteBeforePrepare, hoMultiHighlighter);
  TTextEditorHighlighterOptions = set of TTextEditorHighlighterOption;

  TTextEditorHighlightLineItemOption = (hlIgnoreCase, hlMultiline, hlDeleteOnHighlighterLoad);
  TTextEditorHighlightLineItemOptions = set of TTextEditorHighlightLineItemOption;
  { Special chars }
  TTextEditorSpecialCharsLineBreakStyle = (eolArrow, eolCRLF, eolEnter, eolPilcrow);

  TTextEditorSpecialCharsOption = (scoTextColor, scoMiddleColor, scoShowOnlyInSelection);
  TTextEditorSpecialCharsOptions = set of TTextEditorSpecialCharsOption;
  TTextEditorSpecialCharsStyle = (scsDot, scsSolid);

  { Minimap }
  TTextEditorMinimapOption = (moMinimapDragsScrollBar, moShowBookmarks, moShowSearchResults, moShowSelection, moShowSpecialChars,
    { AddDiagnostic 이 더한 오류·경고, 저장하지 않은 줄 }
    moShowDiagnostics, moShowModifiedLines);
  TTextEditorMinimapOptions = set of TTextEditorMinimapOption;
  TTextEditorMinimapAlign = (maLeft, maRight);
  TTextEditorMinimapIndicatorOption = (ioInvertBlending, ioShowBorder, ioUseBlending);
  TTextEditorMinimapIndicatorOptions = set of TTextEditorMinimapIndicatorOption;

  { Undo }
  TTextEditorUndoOption = (
    uoGroupUndo,
    uoUndoAfterSave
  );
  TTextEditorUndoOptions = set of TTextEditorUndoOption;

  TTextEditorChangeReason = (crInsert, crPaste, crDragDropInsert, crDelete, crLineBreak, crIndent, crUnindent, crCaret,
    crMultiCaret, crSelection, crNothing, crGroupBreak);

  { Case }
  TTextEditorCase = (cNone=-1, cUpper=0, cLower=1, cAlternating=2, cSentence=3, cTitle=4, cOriginal=5, cKeywordsUpper=6,
    cKeywordsLower=7, cKeywordsTitle=8);

  { Trim }
  TTextEditorTrimStyle = (tsBoth, tsLeft, tsRight);

  { Coding }
  TTextEditorCoding = (eASCIIDecimal, eBase32, eBase64, eBase85, eBase91, eBase128, eBase256, eBase1024,
    eBase4096, eBase64WithLineBreaks, eBinary, eHex, eHexWithoutSpaces, eHTML, eOctal, eRotate5, eRotate13, eRotate18,
    eRotate47, eURL, eNone);

  { Word wrap }
  TTextEditorWordWrapWidth = (wwwPage, wwwRightMargin);

  { Code folding }
  TTextEditorCodeFoldingGuideLineStyle = (lsDash, lsDot, lsSolid);
  TTextEditorCodeFoldingMarkStyle = (msCircle, msSquare, msTriangle);
  TTextEditorCodeFoldingHintIndicatorMarkStyle = (imsThreeDots, imsTriangle);
  TTextEditorCodeFoldingChanges = (fcRefresh, fcVisible);
  TTextEditorCodeFoldingHintIndicatorOption = (hioShowBorder, hioShowMark);
  TTextEditorCodeFoldingHintIndicatorOptions = set of TTextEditorCodeFoldingHintIndicatorOption;

  TTextEditorCodeFoldingOption = (cfoAutoPadding, cfoAutoWidth, cfoFoldMultilineComments, cfoHighlightFoldingLine,
    cfoHighlightMatchingPair, cfoShowCollapsedLine, cfoShowTreeLine, cfoShowCollapseMarkAtTheEnd, cfoExpandByHintClick);
  TTextEditorCodeFoldingOptions = set of TTextEditorCodeFoldingOption;

  TTextEditorCodeFoldingGuideLineOption = (cfgHideAtFirstColumn, cfgHideOverText, cgfHideInActiveRow, cfgHighlightIndentGuides);
  TTextEditorCodeFoldingGuideLineOptions = set of TTextEditorCodeFoldingGuideLineOption;

  TTextEditorCodeFoldingHintIndicatorPadding = class(TPadding)
  protected
    class procedure InitDefaults(Margins: TMargins); override;
  published
    property Left default 0;
    property Top default 1;
    property Right default 0;
    property Bottom default 1;
  end;

  { Completion proposal }
  TCompletionProposalParams = record
    Items: TTextEditorCompletionProposalItems;
    LastWord: string;
    Options: TCompletionProposalOptions;
    PreviousCharAtCursor: string;
  end;

  { Snippets }
  TTextEditorSnippetExecuteWith = (seListOnly = -1, seEnter = 0, seSpace = 1);

  { Partial load }
  TTextEditorPartialLoadFrom = (plfHead, plfTail);

  { Print }
  TTextEditorFrameType = (ftLine, ftBox, ftShaded);
  TTextEditorFrameTypes = set of TTextEditorFrameType;
  TTextEditorUnitSystem = (usMM, usCm, usInch, muThousandthsOfInches);
  TTextEditorPrintStatus = (psBegin, psNewPage, psEnd);
  TTextEditorPrintStatusEvent = procedure(ASender: TObject; const AStatus: TTextEditorPrintStatus; const APageNumber: Integer; var AAbort: Boolean) of object;
  TTextEditorPrintLineEvent = procedure(ASender: TObject; const ALineNumber: Integer; const APageNumber: Integer) of object;

  TTextEditorWrapPosition = class
  public
    Index: Integer;
  end;

  { Events }
  TOnCompletionProposalExecute = procedure(const ASender: TObject; var AParams: TCompletionProposalParams) of object;
  /// <summary>완성 후보를 <b>실제로 넣은 뒤</b> 발생합니다.</summary>
  /// <remarks>
  ///   주의: <b>「방금 무엇을 골랐는가」를 알 길이 이것뿐이다.</b> 넣는 일은 팝업이 스스로 하므로
  ///   호스트는 후보를 <b>내주기만</b> 하고 결과를 보지 못했다 — 「최근 쓴 것」 같은 것을
  ///   기록하려면 이 자리가 필요하다(사용자 요청 2026-09-10: 이모지 최근 5개 우선 표시).
  /// </remarks>
  TOnCompletionProposalInserted = procedure(const ASender: TObject; const AKeyword: string) of object;

  // [SC] 완성 팝업에서 스니펫 수락 시 발화. 호스트가 멀티 탭스톱 세션으로 직접 처리하면
  //   AHandled := True 로 설정 → 팝업의 네이티브 단일-삽입(본문/Position/Selection)을 스킵한다.
  TTextEditorSnippetExecuteEvent = procedure(const ASender: TObject; const ASnippetBody: string;
    const AKeyword: string; var AHandled: Boolean) of object;

  TTextEditorAdditionalKeywordsEvent = procedure(const ASender: TObject; const AHighlighterName: string; const AKeyword: TStrings) of object;
  TTextEditorBookmarkDeletedEvent = procedure(const ASender: TObject; const ABookmark: TTextEditorMark) of object;
  TTextEditorBookmarkPlacedEvent = procedure(const ASender: TObject; const AIndex: Integer; const AImageIndex: Integer; const ATextPosition: TTextEditorTextPosition) of object;
  TTextEditorCaretChangedEvent = procedure(const ASender: TObject; const X, Y: Integer; const AOffset: Integer) of object;
  TTextEditorCodeFoldingChangeEvent = procedure(const AEvent: TTextEditorCodeFoldingChanges) of object;
  TTexteditorChangeScaleEvent = procedure(const ASender: TObject; const AMultiplier, ADivider: Integer; const AIsDpiChange: Boolean) of object;
  TTextEditorContextHelpEvent = procedure(const ASender: TObject; const AWord: string) of object;
  TTextEditorCreateHighlighterStreamEvent = procedure(const ASender: TObject; const AName: string; var AStream: TStream) of object;
  TTextEditorCustomLineColorsEvent = procedure(const ASender: TObject; const ALine: Integer; var AUseColors: Boolean; var AForeground: TColor; var ABackground: TColor) of object;
  TTextEditorCustomTokenAttributeEvent = procedure(const ASender: TObject; const AText: string; const ALine: Integer; const AChar: Integer; var AForegroundColor: TColor; var ABackgroundColor: TColor; var AStyles: TFontStyles; var AUnderline: TTextEditorUnderline; var AUnderlineColor: TColor) of object;
  /// <summary>
  ///   그 줄에서 <b>감출</b> 글자 범위를 돌려준다(Vim 의 conceal). 감춘 글자는 폭 0 이 되어
  ///   화면에서 사라지지만 <b>글은 그대로다</b> — 저장·검색·합성에는 다 들어 있다.
  ///   AHidden 의 각 항목은 <c>X = 1-based 시작 자리</c> · <c>Y = 글자 수</c>.
  /// </summary>
  /// <remarks>
  ///   주의: 드러낼 줄(기본은 캐럿 줄, <c>ConcealReveal</c> 참조)에는 <b>불리지 않는다</b> — 그 줄은 늘 펼쳐 보인다(그래야 편집이 안전하다).
  ///   주의: 탭이 있는 줄에서도 불리지 않는다(자리 계산 기준이 글자가 아니라 셀이라 어긋난다).
  /// </remarks>
  TTextEditorConcealEvent = procedure(const ASender: TObject; const ALine: Integer; const ALineText: string; var AHidden: TArray<TPoint>) of object;
  /// <summary>[SC] conceal 구간 자리에 글자 대신 놓는 <b>그림 물체</b> — 실시간 미리보기의 문장 속 수식.</summary>
  /// <remarks>주의: 인터페이스인 까닭: 구간 레코드를 칸마다 채우는 기존 코드에서도 <b>nil 로 시작</b>한다(정수 칸이면 쓰레기값).
  ///   주의: 폭은 호스트가 정한다 — 행보다 크면 그리기 사각형(행 높이) 안에 스스로 줄여 넣는다.</remarks>
  ITextEditorConcealObject = interface
    ['{6B1E2C4A-8F3D-4B7E-9A51-2D7C0E4F8B13}']
    /// <summary>차지할 폭(96DPI 논리 px).</summary>
    function  Width96: Integer;
    /// <summary>그린다. <c>ARect</c> 는 물체가 차지한 폭 × 행 높이다.</summary>
    procedure Paint(ACanvas: TD2DCanvas; const ARect: TRect);
  end;

  { [SC] conceal 확장 — 감추기에 더해 <b>대체 글자</b>를 그린다(목록 기호 → •, 할 일 상자 → ☐).
    주의: 폭은 대체 글의 폭이다. 원문은 그대로라 저장·검색·복사에는 원문이 들어간다. }
  /// <summary>감추거나 바꿔 그릴 글자 구간 하나.</summary>
  TTextEditorConcealSpan = record
    /// <summary>1-based 시작 자리(<see cref="TTextEditorConcealEvent"/> 의 X 와 같은 셈).</summary>
    Start: Integer;
    /// <summary>글자 수.</summary>
    Length: Integer;
    /// <summary>빈 문자열이면 감추기만 한다. 아니면 Start 자리에 이 글을 대신 그린다.</summary>
    Replacement: string;
    /// <summary>Replacement 의 색. <c>TColors.SysNone</c> 이면 본문 글자색.</summary>
    Color: TColor;
    /// <summary>있으면 <c>Replacement</c> 대신 이 물체가 Start 자리에서 제 폭을 차지하고 스스로 그린다.</summary>
    InlineObject: ITextEditorConcealObject;
  end;
  TTextEditorConcealSpans = TArray<TTextEditorConcealSpan>;
  /// <summary><see cref="TTextEditorConcealEvent"/> 의 확장판 — 대체 글자를 줄 수 있다.</summary>
  /// <remarks>
  ///   주의: <c>OnConcealEx</c> 와 <c>OnConceal</c> 이 둘 다 걸려 있으면 <c>OnConcealEx</c> 만 부른다.
  ///   주의: 구간은 겹치지 않게 준다. 차례는 코어가 시작 자리로 바로잡는다.
  ///   주의: 드러낸 줄(<c>ConcealReveal</c>)과 탭이 있는 줄에는 불리지 않는다. 단 <c>crHost</c> 면 드러낼 줄에도 불린다.
  /// </remarks>
  TTextEditorConcealExEvent = procedure(const ASender: TObject; const ALine: Integer; const ALineText: string;
    var ASpans: TTextEditorConcealSpans) of object;
  /// <summary>[SC] conceal 을 걸지 않고 원문으로 펼쳐 둘 줄.</summary>
  TTextEditorConcealReveal = (
    /// <summary>캐럿이 있는 줄만(기본). Vim 의 concealcursor 와 같다.</summary>
    crCaretLine,
    /// <summary>캐럿 줄 + 선택이 걸친 줄 전부 — 끌어 선택하는 동안 글자가 흔들리지 않는다.</summary>
    crSelectionLines,
    /// <summary>편집기는 펼치지 않는다 — 캐럿 줄·선택 줄에서도 <c>OnConcealEx</c> 를 부르고, 무엇을 드러낼지는
    ///   훅이 <c>TextPosition</c>·선택을 보고 정한다(구문 단위 드러내기).</summary>
    /// <remarks>주의: 훅은 캐럿·선택에 <b>닿은 구간을 빼야</b> 한다 — 안 빼면 캐럿이 숨은 글자 안에 선다.
    ///   캐럿 줄·선택 줄의 답은 캐시하지 않고, 캐럿·선택이 움직이면 다시 그린다.</remarks>
    crHost
  );
  /// <summary>[SC] 하이라이터 토큰과 무관한 구간 하나의 색·스타일·바탕.</summary>
  TTextEditorLineSpan = record
    /// <summary>1-based 시작 자리(conceal 과 같은 셈).</summary>
    Start: Integer;
    /// <summary>글자 수.</summary>
    Length: Integer;
    /// <summary>글자색. <c>TColors.SysNone</c> 이면 그 자리의 하이라이터 색을 그대로 둔다.</summary>
    Color: TColor;
    /// <summary>더할 스타일 — 하이라이터 스타일과 합쳐진다.</summary>
    Style: TFontStyles;
    /// <summary>뺄 스타일 — 하이라이터가 준 것을 이 구간에서 걷는다(<c>Style</c> 보다 먼저). 예: 강조 정의가 인용을
    ///   기울여도 실시간 미리보기는 GFM 처럼 바로 세운다.</summary>
    /// <remarks>주의: 지역 레코드는 0 으로 초기화되지 않는다 — 구간을 만들 때 이 필드도 반드시 채운다.</remarks>
    RemoveStyle: TFontStyles;
    /// <summary>바탕. <c>TColors.SysNone</c> 이면 없다. 있으면 토큰 배경과 같은 둥근 칩으로 그린다.</summary>
    Background: TColor;
  end;
  TTextEditorLineSpans = TArray<TTextEditorLineSpan>;
  /// <summary>[SC] 줄을 그리기 직전에 구간 스타일을 묻는다. 접힌 머리 줄(요약 글)에는 묻지 않는다.</summary>
  /// <remarks>주의: 캐럿 줄(펼친 줄)에도 묻는다 — 펼친 줄에서도 굵은 글은 굵게 보인다. 그리기마다 불리므로 가볍게 답한다.</remarks>
  TTextEditorLineSpansEvent = procedure(const ASender: TObject; const ALine: Integer; const ALineText: string;
    var ASpans: TTextEditorLineSpans) of object;
  /// <summary>[SC] 줄의 글자 배율을 묻는다(실시간 미리보기의 제목 크기). <c>AScale</c> 은 1 로 들어온다.</summary>
  /// <remarks>
  ///   주의: 그 줄의 행 높이·글자 크기·글자 폭이 모두 이 배율을 따른다. 줄 바꿈 행은 줄의 배율을 물려받는다.
  ///   주의: 배율은 <b>줄 글과 문서 구조</b>로만 정한다 — 캐럿·선택에 따라 바꾸면 캐럿이 움직일 때마다 아래 줄이 통째로
  ///     위아래로 흔들린다.
  ///   주의: 편집기는 답을 줄마다 들고 있다가 그 줄이 고쳐지면 다시 묻는다. 줄 글은 그대로인데 답이 바뀌면(울타리 블록이
  ///     열리고 닫힘, 밑줄식 제목) <c>LineScalesChanged</c> 를 부른다. 문서 전체를 다시 물을 때가 있으므로 가볍게 답한다.
  ///   주의: 0.5 ~ 4 로 자른다. 걸지 않으면 모든 줄이 1 이고 그리기·배치는 균일 행 그대로다. <c>ALine</c> 은 0-based.
  /// </remarks>
  TTextEditorLineScaleEvent = procedure(const ASender: TObject; const ALine: Integer; const ALineText: string;
    var AScale: Single) of object;
  /// <summary>[SC] 본문 줄 덧그리기의 층.</summary>
  TTextEditorLinePaintLayer = (
    /// <summary>줄 바탕 — 줄 배경색(<c>OnCustomLineColors</c>) 바로 뒤, <b>선택 영역보다 먼저</b>. 코드 블록 상자처럼
    ///   선택이 그 위에 보여야 하는 바탕을 그린다.</summary>
    lplBackground,
    /// <summary>배경 장식·글자보다 먼저(글자 뒤). 선택 영역 뒤에 그린다.</summary>
    lplBehindText,
    /// <summary>글자를 다 그린 뒤(글자 위).</summary>
    lplAboveText
  );
  /// <summary>[SC] 본문 한 행에 덧그린다 — 인용 막대·가로줄처럼 글자가 아닌 그림.</summary>
  /// <remarks>
  ///   주의: <c>ARowRect.Left</c> 는 <b>줄 원점</b>이다(줄 바꿈의 이어지는 행도 가로 이동 전). 줄에 붙은 그림이
  ///   행마다 같은 X 에 서게 하려는 것이다. <c>AOffsets</c> 도 줄 기준이다(앞 i 글자의 누적 폭, 감춤·대체 반영).
  ///   주의: <c>AConcealed</c> 는 이 줄에 conceal 이 걸렸는가 — 펼친 줄(캐럿·선택)에서는 거짓이다.
  ///   주의: 접힌 머리 줄(요약 글)에는 불리지 않는다. <c>ALine</c> 은 0-based.
  /// </remarks>
  TTextEditorLineOverlayEvent = procedure(const ASender: TObject; const ACanvas: TD2DCanvas; const ALine: Integer;
    const ALayer: TTextEditorLinePaintLayer; const ARowRect: TRect; const AOffsets: TArray<Integer>;
    const AConcealed: Boolean; const AIsFirstRow: Boolean; const AIsLastRow: Boolean) of object;
  /// <summary>[SC] 줄 하나의 글자를 오른쪽으로 들여 그릴 폭(픽셀)을 묻는다 — 코드 블록 상자의 안쪽 여백.</summary>
  /// <remarks>
  ///   주의: 글은 그대로다 — 그리기·캐럿·마우스 히트테스트·선택이 모두 이 폭만큼 함께 옮겨 간다. <c>ALine</c> 은 0-based.
  ///   주의: 그릴 때마다·캐럿을 잴 때마다 불리므로 가볍게 답한다. 답이 바뀌면 다시 그리기만 하면 된다(캐시하지 않는다).
  ///   주의: 줄 바꿈 폭은 줄이지 않는다 — 줄 바꿈이 켜져 있으면 긴 줄의 행 끝이 이 폭만큼 오른쪽으로 넘칠 수 있다.
  /// </remarks>
  TTextEditorLineInsetEvent = procedure(const ASender: TObject; const ALine: Integer; var AInsetPx: Integer) of object;
  TTextEditorDropFilesEvent = procedure(const ASender: TObject; const APos: TPoint; const AFiles: TStrings) of object;
  TTextEditorHighlighterPrepare = procedure of object;
  TTextEditorKeyPressWEvent = procedure(const ASender: TObject; var AKey: Char) of object;
  TTextEditorLinkClickEvent = procedure(const ASender: TObject; const ALink: string) of object;
  TTextEditorLoadFromStreamEvent = procedure(const ASender: TObject; const AStream: TStream; const AEncoding: System.SysUtils.TEncoding) of object;
  TTextEditorLoadingProgressEvent = procedure(const ASender: TObject; var ACancelled: Boolean) of object;
  { 주의: <b>GDI <c>TCanvas</c> 를 받던 페인트 훅 셋을 지웠다</b>(2026-09-15):
    <c>TTextEditorLinePaintEvent</c> · <c>TTextEditorMarkPanelLinePaintEvent</c> ·
    <c>TTextEditorMarkPanelPaintEvent</c>. 넷(<c>OnAfterLinePaint</c>·<c>OnMarkPanelLinePaint</c>·
    <c>OnBefore/AfterMarkPanelPaint</c>)이 <c>published</c> 라 디자이너에 보이고 꽂을 수 있었는데,
    본문이 D2D 로 옮겨 가면서 <b>쏘는 자리가 하나도 남지 않았다</b>(실측: 호출 0회).
    주의: <b>남겨 두는 편이 나빴다</b> — 「꽂아도 아무 일이 없는」 훅은 쓰는 사람이 제 코드를
      한참 의심하게 만든다. 거터에 표식을 얹으려던 작업이 실제로 여기서 막혔다.
    주의: 대신 쓸 것: 본문 위 오버레이는 <see cref="TTextEditorPaintEvent"/>(D2D), 거터 한 줄은
      <c>TCustomTextEditor.DoPaintLineGutter</c>(protected virtual). }  TTextEditorMouseCursorEvent = procedure(const ASender: TObject; const ALineCharPos: TTextEditorTextPosition; var ACursor: TCursor) of object;
  /// <summary>본문을 다 그린 <b>뒤</b> 그 위에 덧그릴 기회(오버레이 훅).</summary>
  /// <remarks>
  ///   주의: <b>캔버스가 <c>TD2DCanvas</c> 다</b> — 예전에는 GDI <c>TCanvas</c> 였다. 본문은 D2D 로
  ///   그리는데 훅만 GDI 를 받으면 <b>서로 다른 표면</b>에 그리게 되어, 덧그린 것이 다음 프레임에
  ///   지워지거나 글꼴·안티에일리어싱이 본문과 달라 보인다.
  ///   <para>주의: 좌표는 클라이언트 기준이고, 프레임은 편집기가 열고 닫는다 — 훅에서
  ///   <c>BeginDraw</c>/<c>EndDraw</c> 를 부르지 않는다.</para>
  /// </remarks>
  TTextEditorPaintEvent = procedure(const ASender: TObject; const AD2D: TD2DCanvas) of object;
  TTextEditorReplaceChangeEvent = procedure(const AEvent: TTextEditorReplaceChanges) of object;
  TTextEditorReplaceSearchCountEvent = procedure(const ASender: TObject; const ACount: Integer; const APageIndex: Integer) of object;
  TTextEditorReplaceTextEvent = procedure(const ASender: TObject; const AParams: TTextEditorReplaceTextParams; var AAction: TTextEditorReplaceAction) of object;
  TTextEditorSaveToFileEvent = procedure(const ASender: TObject; const AFilename: string; var AEncoding: TEncoding; var ACancel: Boolean) of object;
  TTextEditorScrollEvent = procedure(const ASender: TObject; const AScrollBar: TScrollBarKind) of object;
  TTextEditorSearchChangeEvent = procedure(const AEvent: TTextEditorSearchChanges) of object;

  { Defaults options }
  TTextEditorDefaultOptions = record
  const
    CodeFolding = [cfoAutoPadding, cfoAutoWidth, cfoHighlightMatchingPair, cfoShowTreeLine, cfoExpandByHintClick];
    CodeFoldingGuideLines = [cfgHideOverText];
    CodeFoldingHint = [hioShowBorder, hioShowMark];
    CompletionProposal = [cpoAutoConstraints, cpoAddHighlighterKeywords, cpoFiltered, cpoParseItemsFromText, cpoShowBorder, cpoShowShadow];
    HighlightLine = [hlIgnoreCase, hlDeleteOnHighlighterLoad];
    MultiEdit = [meoShowActiveLine, meoShowGhost];
  end;

  TTextEditorTimer = class(TTimer)
  public
    procedure Restart;
  end;

  { Highlighter color elements }
  TElement = record
  const
    AssemblerComment = 'AssemblerComment';
    AssemblerReservedWord = 'AssemblerReservedWord';
    Attribute = 'Attribute';
    Character = 'Character';
    Comment = 'Comment';
    CommentTagBang = 'CommentTagBang';         // --! 주석 태그(경고·중요)
    CommentTagQuestion = 'CommentTagQuestion'; // --? 주석 태그(질문·검토)
    CommentTagStar = 'CommentTagStar';         // --* 주석 태그(강조)
    CommentTagTodo = 'CommentTagTodo';         // --TODO 주석 태그(할 일)
    Directive = 'Directive';
    Editor = 'Editor';
    HexNumber = 'HexNumber';
    HighlightedBlock = 'HighlightedBlock';
    HighlightedBlockSymbol = 'HighlightedBlockSymbol';
    LogicalOperator = 'LogicalOperator';
    Method = 'Method';
    MethodItalic = 'MethodItalic';
    NameOfMethod = 'MethodName';
    Number = 'Number';
    ReservedWord = 'ReservedWord';
    StringOfCharacters = 'String';
    Symbol = 'Symbol';
    Value = 'Value';
    WebLink = 'WebLink';
  end;

  function SearchEngineAsText(const ASearchEngine: TTextEditorSearchEngine): string;
  function TextAsSearchEngine(const ASearchEngineName: string): TTextEditorSearchEngine;
  function CompletionProposalItemFound(const AItems: TTextEditorCompletionProposalItems; const AItem: TTextEditorCompletionProposalItem): Boolean;

implementation

function SearchEngineAsText(const ASearchEngine: TTextEditorSearchEngine): string;
begin
  case ASearchEngine of
    seNormal:
      Result := TSearchEngine.Normal;
    seExtended:
      Result := TSearchEngine.Extended;
    seRegularExpression:
      Result := TSearchEngine.RegularExpression;
    seWildcard:
      Result := TSearchEngine.Wildcard;
  end;
end;

function TextAsSearchEngine(const ASearchEngineName: string): TTextEditorSearchEngine;
begin
  if ASearchEngineName = TSearchEngine.Extended then
    Result := seExtended
  else
  if ASearchEngineName = TSearchEngine.RegularExpression then
    Result := seRegularExpression
  else
  if ASearchEngineName = TSearchEngine.Wildcard then
    Result := seWildcard
  else
    Result := seNormal;
end;

function CompletionProposalItemFound(const AItems: TTextEditorCompletionProposalItems; const AItem: TTextEditorCompletionProposalItem): Boolean;
var
  LItem: TTextEditorCompletionProposalItem;
begin
  Result := True;

  for var LIndex := 0 to AItems.Count - 1 do
  begin
    LItem := AItems[LIndex];

    if LItem.Keyword.Trim = AItem.Keyword.Trim then
      if LItem.Description.Trim = AItem.Description.Trim then
        Exit;
  end;

  Result := False;
end;

{ TTextEditorCodeFoldingHintIndicatorPadding }

class procedure TTextEditorCodeFoldingHintIndicatorPadding.InitDefaults(Margins: TMargins);
begin
  with Margins do
  begin
    Left := 0;
    Right := 0;
    Top := 1;
    Bottom := 1;
  end;
end;

{ TTextEditorTimer }

procedure TTextEditorTimer.Restart;
begin
  Enabled := False;
  Enabled := True;
end;

end.
