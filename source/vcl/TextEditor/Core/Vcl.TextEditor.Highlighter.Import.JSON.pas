unit Vcl.TextEditor.Highlighter.Import.JSON;

interface

uses
  System.Classes, System.SysUtils, Vcl.TextEditor, Vcl.TextEditor.CodeFolding.Regions, Vcl.TextEditor.Highlighter, Vcl.TextEditor.Highlighter.Attributes,
  Vcl.TextEditor.Highlighter.Colors, Vcl.TextEditor.Highlighter.Rules, System.Json, Vcl.TextEditor.JsonHelper, Vcl.TextEditor.SkipRegions;

type
  TTextEditorHighlighterImportJSON = class(TObject)
  strict private
    FDeferIncludes: Boolean;
    FEmbeddedLanguages: TArray<TTextEditorEmbeddedLanguage>;
    FHighlighter: TTextEditorHighlighter;
    { How many levels of included files are being read now. If definitions include each other it goes on forever: cut
  off by depth. }
    FIncludeDepth: Integer;
    FLoadingDeferred: Boolean;
    procedure ImportAttributes(const AHighlighterAttribute: TTextEditorHighlighterAttribute; const AAttributesObject: TJSONObject;
      const AElementPrefix: string);
    procedure ImportCodeFolding(const ACodeFoldingObject: TJSONObject);
    procedure ImportCodeFoldingFoldRegion(const ACodeFoldingRegion: TTextEditorCodeFoldingRegion; const ACodeFoldingObject: TJSONObject);
    procedure ImportCodeFoldingSkipRegion(const ACodeFoldingRegion: TTextEditorCodeFoldingRegion; const ACodeFoldingObject: TJSONObject);
    procedure ImportCodeFoldingVoidElements(const ACodeFoldingObject: TJSONObject);
    procedure ImportColorTheme(const AThemeObject: TJSONObject);
    procedure ImportCompletionProposal(const ACompletionProposalObject: TJSONObject);
    procedure ImportEditorProperties(const AEditorObject: TJSONObject);
    { the languages a multi-line string of the definition can hold }
    procedure ImportEmbeddedLanguages(const ALanguages: TJSONArray);
    procedure ImportHighlighter(const AJSONObject: TJSONObject);
    procedure ImportHighlightLine(const AHighlightLineObject: TJSONObject);
    procedure ImportKeyList(const AKeyList: TTextEditorKeyList; const AKeyListObject: TJSONObject; const AElementPrefix: string);
    procedure ImportMatchingPair(const AMatchingPairObject: TJSONObject);
    procedure ImportRange(const ARange: TTextEditorRange; const ARangeObject: TJSONObject; const AParentRange: TTextEditorRange = nil;
      const ASkipBeforeSubRules: Boolean = False; const AElementPrefix: string = '');
    procedure ImportRangeFile(const ARange: TTextEditorRange; const AParentRange: TTextEditorRange; const AFileName: string;
      const AIncludeRange: string; const AElementPrefix: string);
    procedure ImportSample(const AHighlighterObject: TJSONObject);
    procedure ImportSet(const ASet: TTextEditorSet; const ASetObject: TJSONObject; const AElementPrefix: string);
  public
    constructor Create(const AHighlighter: TTextEditorHighlighter); overload;
    /// <summary>Reads now the include definition hung on the range and attaches it to that range.</summary>
    /// <param name="ARange">The range being opened for the first time.</param>
    /// <remarks>
    ///   <para>Includes inside the definition that was read are read right away (not deferred again).</para>
    ///   <para>Warning: the comment markers of an included definition are not registered: the targets of
    ///   comment toggling and spell checking must not change with which code blocks are open.</para>
    ///   <para>Only attaches the rules. Preparing and coloring are done by the caller
    ///   (<c>TTextEditorHighlighter.LoadDeferredIncludes</c>).</para>
    /// </remarks>
    procedure ImportDeferredIncludes(const ARange: TTextEditorRange);
    procedure ImportFromStream(const AStream: TStream);
    procedure ImportColorsFromStream(const AStream: TStream);
  end;

  EJSONImportException = class(Exception);

implementation

uses
  System.TypInfo, System.UITypes, Winapi.Windows, Vcl.Graphics, Vcl.TextEditor.Consts, Vcl.TextEditor.Highlighter.Token,
  Vcl.TextEditor.HighlightLine, Vcl.TextEditor.Language, Vcl.TextEditor.Types;

function StrToFontStyle(const AString: string): TFontStyles;
begin
  Result := [];

  if Pos(TFontStyleNames.Bold, AString) > 0 then
    Include(Result, fsBold);

  if Pos(TFontStyleNames.Italic, AString) > 0 then
    Include(Result, fsItalic);

  if Pos(TFontStyleNames.Underline, AString) > 0 then
    Include(Result, fsUnderline);

  if Pos(TFontStyleNames.StrikeOut, AString) > 0 then
    Include(Result, fsStrikeOut);
end;

function StrToBreakType(const AString: string): TTextEditorBreakType;
begin
  if AString = TBreakType.Any then
    Result := btAny
  else
  if (AString = TBreakType.Term) or AString.IsEmpty then
    Result := btTerm
  else
    Result := btUnspecified;
end;

function StrToRegionType(const AString: string): TTextEditorSkipRegionItemType;
begin
  if AString = TRegionType.SingleLine then
    Result := ritSingleLineComment
  else
  if AString = TRegionType.MultiLine then
    Result := ritMultiLineComment
  else
  if AString = TRegionType.SingleLineString then
    Result := ritSingleLineString
  else
    Result := ritMultiLineString;
end;

function StrToRangeType(const AString: string): TTextEditorRangeType;
var
  LIndex: Integer;
begin
  LIndex := GetEnumValue(TypeInfo(TTextEditorRangeType), 'tt' + AString);

  if LIndex = -1 then
  begin
    Result := ttUnspecified;
  end
  else
  begin
    Result := TTextEditorRangeType(LIndex);
  end;
end;

{ TTextEditorHighlighterImportJSON }

constructor TTextEditorHighlighterImportJSON.Create(const AHighlighter: TTextEditorHighlighter);
begin
  inherited Create;

  FHighlighter := AHighlighter;
end;

procedure TTextEditorHighlighterImportJSON.ImportSample(const AHighlighterObject: TJSONObject);
var
  LHighlighter: TTextEditorHighlighter;
  LSampleArray: TJSONArray;
begin
  if Assigned(AHighlighterObject) and Assigned(FHighlighter.Editor) then
  begin
    LHighlighter := TCustomTextEditor(FHighlighter.Editor).Highlighter;
    LSampleArray := AHighlighterObject.A['Sample'];

    LHighlighter.Sample := '';

    for var LIndex := 0 to LSampleArray.Count - 1 do
      LHighlighter.Sample := LHighlighter.Sample + LSampleArray.S[LIndex];
  end;
end;

procedure TTextEditorHighlighterImportJSON.ImportEditorProperties(const AEditorObject: TJSONObject);
var
  LEditor: TCustomTextEditor;
begin
  if Assigned(AEditorObject) and Assigned(FHighlighter.Editor) then
  begin
    LEditor := FHighlighter.Editor as TCustomTextEditor;

    LEditor.URIOpener := StrToBoolDef(AEditorObject['URIOpener'].Value, False);

    with LEditor.CodeFolding do
    begin
      Outlining := StrToBoolDef(AEditorObject['Outlining'].Value, False);
      TextFolding.Active := LEditor.CodeFolding.Outlining or StrToBoolDef(AEditorObject['TextFolding'].Value, False);
    end;
  end;
end;

{ 스크롤바 색을 배경에서 파생한다.

  밝은 배경이면 어둡게, 어두운 배경이면 밝게 섮는다 — 어느 테마에서든 대비가 서게 한다.
  AAmount 는 0~1 로, 클수록 배경에서 멀어진다. }
function TextEditorScrollBarShade(const ABackground: TColor; const AAmount: Single): TColor;
var
  LRgb: Longint;
  LR: Integer;
  LG: Integer;
  LB: Integer;
  LTarget: Integer;
begin
  LRgb := ColorToRGB(ABackground);
  LR := GetRValue(LRgb);
  LG := GetGValue(LRgb);
  LB := GetBValue(LRgb);

  { 사람이 느끼는 밝기 — 단순 평균이 아니라 가중치를 쓴다. }
  if (LR * 299 + LG * 587 + LB * 114) div 1000 >= 128 then
  begin
    LTarget := 0;
  end
  else
  begin
    LTarget := 255;
  end;

  LR := LR + Round((LTarget - LR) * AAmount);
  LG := LG + Round((LTarget - LG) * AAmount);
  LB := LB + Round((LTarget - LB) * AAmount);

  Result := TColor(RGB(LR, LG, LB));
end;

procedure TTextEditorHighlighterImportJSON.ImportColorTheme(const AThemeObject: TJSONObject);
var
  LEditor: TCustomTextEditor;
  LColorsObject: TJSONObject;
  LFontsObject: TJSONObject;
  LFontSizesObject: TJSONObject;
  LStylesArray: TJSONArray;
  LJSONDataValue: PJSONDataValue;
  LElementName: string;
  LFontStyle: TFontStyles;
begin
  if Assigned(AThemeObject) and Assigned(FHighlighter.Editor) then
  begin
    LEditor := FHighlighter.Editor as TCustomTextEditor;

    if (csDesigning in LEditor.ComponentState) or (eoLoadColors in LEditor.Options) then
    begin
      LColorsObject := AThemeObject['Colors'].ObjectValue;

      if Assigned(LColorsObject) then
      with LEditor.Colors do
      begin
        ActiveLineBackground := LColorsObject['ActiveLineBackground'].ToColor;
        ActiveLineBackgroundUnfocused := LColorsObject['ActiveLineBackgroundUnfocused'].ToColor;
        ActiveLineForeground := LColorsObject['ActiveLineForeground'].ToColor;
        ActiveLineForegroundUnfocused := LColorsObject['ActiveLineForegroundUnfocused'].ToColor;
        CaretMultiEditBackground := LColorsObject['CaretMultiEditBackground'].ToColor;
        CaretMultiEditForeground := LColorsObject['CaretMultiEditForeground'].ToColor;
        CodeFoldingActiveLineBackground := LColorsObject['CodeFoldingActiveLineBackground'].ToColor;
        CodeFoldingActiveLineBackgroundUnfocused := LColorsObject['CodeFoldingActiveLineBackgroundUnfocused'].ToColor;
        CodeFoldingBackground := LColorsObject['CodeFoldingBackground'].ToColor;
        CodeFoldingCollapsedLine := LColorsObject['CodeFoldingCollapsedLine'].ToColor;
        CodeFoldingFoldingLine := LColorsObject['CodeFoldingFoldingLine'].ToColor;
        CodeFoldingFoldingLineHighlight := LColorsObject['CodeFoldingFoldingLineHighlight'].ToColor;
        CodeFoldingHintBackground := LColorsObject['CodeFoldingHintBackground'].ToColor;
        CodeFoldingHintBorder := LColorsObject['CodeFoldingHintBorder'].ToColor;
        CodeFoldingHintIndicatorBackground := LColorsObject['CodeFoldingHintIndicatorBackground'].ToColor;
        CodeFoldingHintIndicatorBorder := LColorsObject['CodeFoldingHintIndicatorBorder'].ToColor;
        CodeFoldingHintIndicatorMark := LColorsObject['CodeFoldingHintIndicatorMark'].ToColor;
        CodeFoldingHintText := LColorsObject['CodeFoldingHintText'].ToColor;
        CodeFoldingIndent := LColorsObject['CodeFoldingIndent'].ToColor;
        CodeFoldingIndentHighlight := LColorsObject['CodeFoldingIndentHighlight'].ToColor;
        CompletionProposalBackground := LColorsObject['CompletionProposalBackground'].ToColor;
        CompletionProposalBorder := LColorsObject['CompletionProposalBorder'].ToColor;
        CompletionProposalForeground := LColorsObject['CompletionProposalForeground'].ToColor;
        CompletionProposalSelectedBackground := LColorsObject['CompletionProposalSelectedBackground'].ToColor;
        CompletionProposalSelectedText := LColorsObject['CompletionProposalSelectedText'].ToColor;
        EditorAssemblerCommentBackground := LColorsObject['EditorAssemblerCommentBackground'].ToColor;
        EditorAssemblerCommentForeground := LColorsObject['EditorAssemblerCommentForeground'].ToColor;
        EditorAssemblerReservedWordBackground := LColorsObject['EditorAssemblerReservedWordBackground'].ToColor;
        EditorAssemblerReservedWordForeground := LColorsObject['EditorAssemblerReservedWordForeground'].ToColor;
        EditorAttributeBackground := LColorsObject['EditorAttributeBackground'].ToColor;
        EditorAttributeForeground := LColorsObject['EditorAttributeForeground'].ToColor;
        EditorBackground := LColorsObject['EditorBackground'].ToColor;
        EditorCharacterBackground := LColorsObject['EditorCharacterBackground'].ToColor;
        EditorCharacterForeground := LColorsObject['EditorCharacterForeground'].ToColor;
        EditorCommentBackground := LColorsObject['EditorCommentBackground'].ToColor;
        EditorCommentForeground := LColorsObject['EditorCommentForeground'].ToColor;
        EditorCommentTagQuestionBackground := LColorsObject['EditorCommentTagQuestionBackground'].ToColor;
        EditorCommentTagQuestionForeground := LColorsObject['EditorCommentTagQuestionForeground'].ToColor;
        EditorCommentTagBangBackground := LColorsObject['EditorCommentTagBangBackground'].ToColor;
        EditorCommentTagBangForeground := LColorsObject['EditorCommentTagBangForeground'].ToColor;
        EditorCommentTagStarBackground := LColorsObject['EditorCommentTagStarBackground'].ToColor;
        EditorCommentTagStarForeground := LColorsObject['EditorCommentTagStarForeground'].ToColor;
        EditorCommentTagTodoBackground := LColorsObject['EditorCommentTagTodoBackground'].ToColor;
        EditorCommentTagTodoForeground := LColorsObject['EditorCommentTagTodoForeground'].ToColor;
        EditorDirectiveBackground := LColorsObject['EditorDirectiveBackground'].ToColor;
        EditorDirectiveForeground := LColorsObject['EditorDirectiveForeground'].ToColor;
        EditorForeground := LColorsObject['EditorForeground'].ToColor;
        EditorHexNumberBackground := LColorsObject['EditorHexNumberBackground'].ToColor;
        EditorHexNumberForeground := LColorsObject['EditorHexNumberForeground'].ToColor;
        EditorHighlightedBlockBackground := LColorsObject['EditorHighlightedBlockBackground'].ToColor;
        EditorHighlightedBlockForeground := LColorsObject['EditorHighlightedBlockForeground'].ToColor;
        EditorHighlightedBlockSymbolBackground := LColorsObject['EditorHighlightedBlockSymbolBackground'].ToColor;
        EditorHighlightedBlockSymbolForeground := LColorsObject['EditorHighlightedBlockSymbolForeground'].ToColor;
        EditorLogicalOperatorBackground := LColorsObject['EditorLogicalOperatorBackground'].ToColor;
        EditorLogicalOperatorForeground := LColorsObject['EditorLogicalOperatorForeground'].ToColor;
        EditorMethodBackground := LColorsObject['EditorMethodBackground'].ToColor;
        EditorMethodForeground := LColorsObject['EditorMethodForeground'].ToColor;
        EditorMethodItalicBackground := LColorsObject['EditorMethodItalicBackground'].ToColor;
        EditorMethodItalicForeground := LColorsObject['EditorMethodItalicForeground'].ToColor;
        EditorMethodNameBackground := LColorsObject['EditorMethodNameBackground'].ToColor;
        EditorMethodNameForeground := LColorsObject['EditorMethodNameForeground'].ToColor;
        EditorNumberBackground := LColorsObject['EditorNumberBackground'].ToColor;
        EditorNumberForeground := LColorsObject['EditorNumberForeground'].ToColor;
        EditorReservedWordBackground := LColorsObject['EditorReservedWordBackground'].ToColor;
        EditorReservedWordForeground := LColorsObject['EditorReservedWordForeground'].ToColor;
        EditorStringBackground := LColorsObject['EditorStringBackground'].ToColor;
        EditorStringForeground := LColorsObject['EditorStringForeground'].ToColor;
        EditorSymbolBackground := LColorsObject['EditorSymbolBackground'].ToColor;
        EditorSymbolForeground := LColorsObject['EditorSymbolForeground'].ToColor;
        EditorValueBackground := LColorsObject['EditorValueBackground'].ToColor;
        EditorValueForeground := LColorsObject['EditorValueForeground'].ToColor;
        EditorWebLinkBackground := LColorsObject['EditorWebLinkBackground'].ToColor;
        EditorWebLinkForeground := LColorsObject['EditorWebLinkForeground'].ToColor;
        LeftMarginActiveLineBackground := LColorsObject['LeftMarginActiveLineBackground'].ToColor;
        LeftMarginActiveLineBackgroundUnfocused := LColorsObject['LeftMarginActiveLineBackgroundUnfocused'].ToColor;
        LeftMarginActiveLineNumber := LColorsObject['LeftMarginActiveLineNumber'].ToColor;
        LeftMarginBackground := LColorsObject['LeftMarginBackground'].ToColor;
        LeftMarginBookmarkPanelBackground := LColorsObject['LeftMarginBookmarkPanelBackground'].ToColor;
        LeftMarginBorder := LColorsObject['LeftMarginBorder'].ToColor;
        LeftMarginLineNumberLine := LColorsObject['LeftMarginLineNumberLine'].ToColor;
        LeftMarginLineNumbers := LColorsObject['LeftMarginLineNumbers'].ToColor;
        LeftMarginLineStateModified := LColorsObject['LeftMarginLineStateModified'].ToColor;
        LeftMarginLineStateNormal := LColorsObject['LeftMarginLineStateNormal'].ToColor;
        MatchingPairMatched := LColorsObject['MatchingPairMatched'].ToColor;
        MatchingPairUnderline := LColorsObject['MatchingPairUnderline'].ToColor;
        MatchingPairUnmatched := LColorsObject['MatchingPairUnmatched'].ToColor;
        MinimapBackground := LColorsObject['MinimapBackground'].ToColor;
        MinimapBookmark := LColorsObject['MinimapBookmark'].ToColor;
        MinimapVisibleRows := LColorsObject['MinimapVisibleRows'].ToColor;
        RightMargin := LColorsObject['RightMargin'].ToColor;
        RightMovingEdge := LColorsObject['RightMovingEdge'].ToColor;
        RulerBackground := LColorsObject['RulerBackground'].ToColor;
        RulerBorder := LColorsObject['RulerBorder'].ToColor;
        RulerLines := LColorsObject['RulerLines'].ToColor;
        RulerMovingEdge := LColorsObject['RulerMovingEdge'].ToColor;
        RulerNumbers := LColorsObject['RulerNumbers'].ToColor;
        RulerSelection := LColorsObject['RulerSelection'].ToColor;
        SearchHighlighterBackground := LColorsObject['SearchHighlighterBackground'].ToColor;
        SearchHighlighterBorder := LColorsObject['SearchHighlighterBorder'].ToColor;
        SearchHighlighterForeground := LColorsObject['SearchHighlighterForeground'].ToColor;
        SearchInSelectionBackground := LColorsObject['SearchInSelectionBackground'].ToColor;
        SearchMapActiveLine := LColorsObject['SearchMapActiveLine'].ToColor;
        SearchMapBackground := LColorsObject['SearchMapBackground'].ToColor;
        SearchMapForeground := LColorsObject['SearchMapForeground'].ToColor;
        SelectionBackground := LColorsObject['SelectionBackground'].ToColor;
        SelectionBackgroundUnfocused := LColorsObject['SelectionBackgroundUnfocused'].ToColor;
        SelectionForeground := LColorsObject['SelectionForeground'].ToColor;
        SelectionForegroundUnfocused := LColorsObject['SelectionForegroundUnfocused'].ToColor;
        SyncEditBackground := LColorsObject['SyncEditBackground'].ToColor;
        SyncEditEditBorder := LColorsObject['SyncEditEditBorder'].ToColor;
        SyncEditWordBorder := LColorsObject['SyncEditWordBorder'].ToColor;
        WordWrapIndicatorArrow := LColorsObject['WordWrapIndicatorArrow'].ToColor;
        WordWrapIndicatorLines := LColorsObject['WordWrapIndicatorLines'].ToColor;

        { 주의: 스크롤바 색 — 테마가 지정했으면 그것을, 안 했으면 <b>편집기 배경에서 파생</b>한다.
          따로 두지 않으면 기본값(검은색 계열)이 그대로 남아, 밝은 테마에서 스크롤바만
          <b>검게</b> 그려졌다. 지금 있는 테마 24개 중 스크롤바 색을 적은 것은 하나도 없다. }
        if LColorsObject.Contains('ScrollBarTrack') then
        begin
          ScrollBarTrack := LColorsObject['ScrollBarTrack'].ToColor;
        end
        else
        begin
          ScrollBarTrack := TextEditorScrollBarShade(EditorBackground, 0.06);
        end;

        if LColorsObject.Contains('ScrollBarThumb') then
        begin
          ScrollBarThumb := LColorsObject['ScrollBarThumb'].ToColor;
        end
        else
        begin
          ScrollBarThumb := TextEditorScrollBarShade(EditorBackground, 0.28);
        end;

        if LColorsObject.Contains('ScrollBarThumbHot') then
        begin
          ScrollBarThumbHot := LColorsObject['ScrollBarThumbHot'].ToColor;
        end
        else
        begin
          ScrollBarThumbHot := TextEditorScrollBarShade(EditorBackground, 0.40);
        end;

        if LColorsObject.Contains('ScrollBarThumbDrag') then
        begin
          ScrollBarThumbDrag := LColorsObject['ScrollBarThumbDrag'].ToColor;
        end
        else
        begin
          ScrollBarThumbDrag := TextEditorScrollBarShade(EditorBackground, 0.52);
        end;
      end;

      LEditor.UpdateColors;
    end;

    if (csDesigning in LEditor.ComponentState) or (eoLoadFontNames in LEditor.Options) then
    begin
      LFontsObject := AThemeObject['Fonts'].ObjectValue;

      if Assigned(LFontsObject) then
      with LEditor.Fonts do
      begin
        CodeFoldingHint.Name := LFontsObject['CodeFoldingHint'].ToStr(CodeFoldingHint.Name);
        CompletionProposal.Name := LFontsObject['CompletionProposal'].ToStr(CompletionProposal.Name);
        LineNumbers.Name := LFontsObject['LineNumbers'].ToStr(LineNumbers.Name);
        Minimap.Name := LFontsObject['Minimap'].ToStr(Minimap.Name);
        Ruler.Name := LFontsObject['Ruler'].ToStr(Ruler.Name);
        Text.Name := LFontsObject['Text'].ToStr(Text.Name);
      end;
    end;

    if (csDesigning in LEditor.ComponentState) or (eoLoadFontSizes in LEditor.Options) then
    begin
      LFontSizesObject := AThemeObject['FontSizes'].ObjectValue;

      if Assigned(LFontSizesObject) then
      with LEditor.Fonts do
      begin
        CodeFoldingHint.Size := LFontSizesObject['CodeFoldingHint'].ToInt(CodeFoldingHint.Size);
        CompletionProposal.Size := LFontSizesObject['CompletionProposal'].ToInt(CompletionProposal.Size);
        LineNumbers.Size := LFontSizesObject['LineNumbers'].ToInt(LineNumbers.Size);
        Minimap.Size := LFontSizesObject['Minimap'].ToInt(Minimap.Size);
        Ruler.Size := LFontSizesObject['Ruler'].ToInt(Ruler.Size);
        Text.Size := LFontSizesObject['Text'].ToInt(Text.Size);
      end;
    end;

    if (csDesigning in LEditor.ComponentState) or (eoLoadFontStyles in LEditor.Options) then
    begin
      LStylesArray := AThemeObject['Styles'].ArrayValue;

      with LEditor.FontStyles do
      begin
        Clear;

        for var LIndex := 0 to LStylesArray.Count - 1 do
        begin
          LJSONDataValue := LStylesArray.Items[LIndex];
          LElementName := LJSONDataValue.ObjectValue['Name'].Value;
          LFontStyle := StrToFontStyle(LJSONDataValue.ObjectValue['Style'].Value);

          if LElementName = TElement.MethodItalic then
            MethodItalic := LFontStyle
          else
          if LElementName = TElement.ReservedWord then
            ReservedWord := LFontStyle
          else
          if LElementName = TElement.AssemblerReservedWord then
            AssemblerReservedWord := LFontStyle
          else
          if LElementName = TElement.Value then
            Value := LFontStyle
          else
          if LElementName = TElement.Comment then
            Comment := LFontStyle
          else
          if LElementName = TElement.Method then
            Method := LFontStyle
          else
          if LElementName = TElement.AssemblerComment then
            AssemblerComment := LFontStyle
          else
          if LElementName = TElement.LogicalOperator then
            LogicalOperator := LFontStyle
          else
          if LElementName = TElement.Directive then
            Directive := LFontStyle
          else
          if LElementName = TElement.Attribute then
            Attribute := LFontStyle
          else
          if LElementName = TElement.Character then
            Character := LFontStyle
          else
          if LElementName = TElement.HexNumber then
            HexNumber := LFontStyle
          else
          if LElementName = TElement.HighlightedBlock then
            HighlightedBlock := LFontStyle
          else
          if LElementName = TElement.HighlightedBlockSymbol then
            HighlightedBlockSymbol := LFontStyle
          else
          if LElementName = TElement.NameOfMethod then
            NameOfMethod := LFontStyle
          else
          if LElementName = TElement.Number then
            Number := LFontStyle
          else
          if LElementName = TElement.StringOfCharacters then
            StringOfCharacters := LFontStyle
          else
          if LElementName = TElement.Symbol then
            Symbol := LFontStyle
          else
          if LElementName = TElement.WebLink then
            WebLink := LFontStyle
          else
          if LElementName = TElement.Editor then
            Editor := LFontStyle;
        end;
      end;
    end;
  end;
end;

procedure TTextEditorHighlighterImportJSON.ImportAttributes(const AHighlighterAttribute: TTextEditorHighlighterAttribute;
  const AAttributesObject: TJSONObject; const AElementPrefix: string);
begin
  if Assigned(AAttributesObject) then
  with AHighlighterAttribute do
  begin
    Element := AElementPrefix + AAttributesObject['Element'].Value;
    ParentForeground := StrToBoolDef(AAttributesObject['ParentForeground'].Value, False);
    ParentBackground := StrToBoolDef(AAttributesObject['ParentBackground'].Value, False);

    if AAttributesObject.Contains('EscapeChar') then
      EscapeChar := AAttributesObject['EscapeChar'].Value[1];
  end;
end;

procedure TTextEditorHighlighterImportJSON.ImportKeyList(const AKeyList: TTextEditorKeyList; const AKeyListObject: TJSONObject;
  const AElementPrefix: string);
var
  LWordArray: TJSONArray;
begin
  if Assigned(AKeyListObject) then
  begin
    AKeyList.TokenType := StrToRangeType(AKeyListObject['Type'].Value);

    LWordArray := AKeyListObject.A['Words'];

    for var LIndex := 0 to LWordArray.Count - 1 do
      AKeyList.KeyList.Add(LWordArray.S[LIndex]);

    ImportAttributes(AKeyList.Attribute, AKeyListObject['Attributes'].ObjectValue, AElementPrefix);
  end;
end;

procedure TTextEditorHighlighterImportJSON.ImportSet(const ASet: TTextEditorSet; const ASetObject: TJSONObject;
  const AElementPrefix: string);
begin
  if Assigned(ASetObject) then
  begin
    ASet.CharSet := ASetObject['Symbols'].ToSet;
    ImportAttributes(ASet.Attribute, ASetObject['Attributes'].ObjectValue, AElementPrefix);
  end;
end;

procedure TTextEditorHighlighterImportJSON.ImportRange(const ARange: TTextEditorRange; const ARangeObject: TJSONObject;
  const AParentRange: TTextEditorRange = nil; const ASkipBeforeSubRules: Boolean = False;
  const AElementPrefix: string = ''); { Recursive method }
var
  LName: string;
  LElementPrefix: string;
  LTokenRangeObject: TJSONObject;
  LSubRulesObject: TJSONObject;
  LArrayValue: TJSONArray;
  LPropertiesObject: TJSONObject;
  LOpenToken, LCloseToken: string;
  LNewRange: TTextEditorRange;
  LNewKeyList: TTextEditorKeyList;
  LNewSet: TTextEditorSet;
begin
  if Assigned(ARangeObject) then
  begin
    LName := ARangeObject['File'].Value;

    if (hoMultiHighlighter in FHighlighter.Options) and not LName.IsEmpty then
    begin
      LElementPrefix := ARangeObject['ElementPrefix'].Value;

      { 주의: <b>품은 범위가 열릴 때까지 미룬다</b>(DeferIncludes, 2026-10-07). 마크다운 정의는 코드 블록
        언어 34개를 포함해, 한 번에 다 읽으면 정의 읽기의 대부분이 <b>문서에 없는 언어</b>에 들었다.
        주의: MainRules 에 바로 붙은 포함은 미루지 않는다 — MainRules 는 「열리는」 일이 없어 읽을 때가 오지 않는다. }
      if FDeferIncludes and not FLoadingDeferred and Assigned(AParentRange) and
        (AParentRange <> FHighlighter.MainRules) then
      begin
        var LInclude: TTextEditorDeferredInclude;
        LInclude.ElementPrefix := LElementPrefix;
        LInclude.FileName := LName;
        LInclude.IncludeRange := ARangeObject['IncludeRange'].Value;
        LInclude.Target := ARange;
        AParentRange.AddDeferredInclude(LInclude);
      end
      else
      begin
        ImportRangeFile(ARange, AParentRange, LName, ARangeObject['IncludeRange'].Value, LElementPrefix);
      end;
    end
    else
    begin
      if not ASkipBeforeSubRules then
      begin
        ARange.Clear;
        ARange.CaseSensitive := ARangeObject.B['CaseSensitive'];
        ImportAttributes(ARange.Attribute, ARangeObject['Attributes'].ObjectValue, AElementPrefix);

        if not ARangeObject['AllowedCharacters'].Value.IsEmpty then
          ARange.AllowedCharacters := ARangeObject['AllowedCharacters'].ToSet;

        if not ARangeObject['Delimiters'].Value.IsEmpty then
          ARange.Delimiters := ARangeObject['Delimiters'].ToSet;

        ARange.TokenType := StrToRangeType(ARangeObject['Type'].Value);

        LPropertiesObject := ARangeObject['Properties'].ObjectValue;

        if Assigned(LPropertiesObject) then
        begin
          with ARange do
          begin
            CloseOnAnyTerm := LPropertiesObject.B['CloseOnAnyTerm'];
            CloseOnEndOfLine := LPropertiesObject.B['CloseOnEndOfLine'];
            CloseOnTerm := LPropertiesObject.B['CloseOnTerm'];
            CloseParent := LPropertiesObject.B['CloseParent'];
            CloseRequired := LPropertiesObject.B['CloseRequired'];
            HereDocument := LPropertiesObject.B['HereDocument'];
            NotAfter := LPropertiesObject['NotAfter'].Value;
            OpenBeginningOfLine := LPropertiesObject.B['OpenBeginningOfLine'];
            OpenEndOfLine := LPropertiesObject.B['OpenEndOfLine'];
            SampleComment := LPropertiesObject.B['SampleComment'];
            SampleParameter := LPropertiesObject.B['SampleParameter'];
            SkipWhitespace := LPropertiesObject.B['SkipWhitespace'];
            SkipWhitespaceOnce := LPropertiesObject.B['SkipWhitespaceOnce'];
            UseDelimitersForText := LPropertiesObject.B['UseDelimitersForText'];
          end;

          if LPropertiesObject.B['Embedded'] then
          begin
            ARange.EmbeddedLanguages := FEmbeddedLanguages;
          end;

          LArrayValue := LPropertiesObject['AlternativeClose'].ArrayValue;

          if LArrayValue.Count > 0 then
          begin
            ARange.AlternativeCloseArrayCount := LArrayValue.Count;

            for var LIndex := 0 to ARange.AlternativeCloseArrayCount - 1 do
              ARange.AlternativeCloseArray[LIndex] := LArrayValue.Items[LIndex].Value;
          end;
        end;

        with ARange do
        begin
          OpenToken.Clear;
          OpenToken.BreakType := btUnspecified;
          CloseToken.Clear;
          CloseToken.BreakType := btUnspecified;
        end;

        LTokenRangeObject := ARangeObject['TokenRange'].ObjectValue;

        if Assigned(LTokenRangeObject) then
        begin
          LOpenToken := LTokenRangeObject['Open'].Value;
          LCloseToken := LTokenRangeObject['Close'].Value;

          ARange.AddTokenRange(LOpenToken, StrToBreakType(LTokenRangeObject['OpenBreakType'].Value), LCloseToken,
            StrToBreakType(LTokenRangeObject['CloseBreakType'].Value));

          { 주의: 주석 태그(--! --? --TODO --* · //! …)는 강조용 범위일 뿐 토글 기호가 아니다.
            목록에 넣으면 DoLineComment 가 기호를 순환해 주석이 풀리지 않고
            '--!' → '--?' → … 로 바뀌기만 한다(LumiQuery 실측). }
          { 주의: 미뤄 읽는 포함의 주석은 등록하지 않는다 — 문서에 어떤 코드 블록이 있느냐에 따라
            주석 토글 기호가 달라지면 안 된다(ImportDeferredIncludes 참조). }
          { nor one inside a string: it is another language's (the -- of SQL), and toggling a comment turned // into -- }
          if not FLoadingDeferred and not (Assigned(AParentRange) and (AParentRange.TokenType = ttString)) then
          begin
            case ARange.TokenType of
              ttLineComment:
                if not ARangeObject['Attributes'].ObjectValue['Element'].Value.StartsWith('CommentTag') then
                  FHighlighter.Comments.AddLineComment(LOpenToken);
              ttBlockComment: FHighlighter.Comments.AddBlockComment(LOpenToken, LCloseToken);
            end;
          end;
        end;
      end;
      { Sub rules }
      LSubRulesObject := ARangeObject['SubRules'].ObjectValue;

      if Assigned(LSubRulesObject) then
      for var LIndex := 0 to LSubRulesObject.Count - 1 do
      begin
        LName := LSubRulesObject.Names[LIndex];

        { 주의: <b>이름을 가린 <u>뒤에</u> 꺼낸다.</b> 예전에는 이름을 보기 전에 <c>ArrayValue</c> 를
          먼저 꺼냈는데, 그러면 배열이 아닌 키가 하나라도 있을 때 <c>TypeCastError</c> 가 나
          <b>강조 정의 전체가 로드에 실패</b>한다. 편집기는 아무 말 없이 기본색(어두운 배경)으로
          떨어져 <b>본문이 통째로 검게</b> 보인다 — 원인이 색 설정이나 테마로 보여 엉뚱한 데를
          뒤지게 된다(실측 2026-09-08: <c>SubRules</c> 에 주석 한 줄을 적었다가 겪었다).
          주의: 모르는 키는 그냥 지나간다 — 데이터 파일에 주석을 다는 것이 로드를 깨뜨릴 이유가 없다. }
        if LName = 'Range' then
        begin
          LArrayValue := LSubRulesObject.Items[LIndex].ArrayValue;

          if Assigned(LArrayValue) then
          for var LIndex2 := 0 to LArrayValue.Count - 1 do
          begin
            LNewRange := TTextEditorRange.Create;
            { 주의: <b>접두어를 넘긴다</b>(2026-09-19). 예전에는 빠져 있어서, 포함한 정의(MultiHighlighter)의
              <b>범위 규칙</b> — 주석·문자열 — 만 접두어 없이 부모의 요소 이름을 썼다. 마크다운 안의
              코드 블록에서 문자열이 마크다운의 <c>String</c>(취소선) 색으로, 주석이 마크다운의
              <c>Comment</c> 색으로 칠해졌다. 키워드(KeyList)는 접두어를 받고 있어 반쪽만 맞았다. }
            ImportRange(LNewRange, LArrayValue.Values[LIndex2], ARange, False, AElementPrefix); { ARange is for the MainRules include }
            ARange.AddRange(LNewRange);
          end;
        end
        else
        if LName = 'KeyList' then
        begin
          LArrayValue := LSubRulesObject.Items[LIndex].ArrayValue;

          if Assigned(LArrayValue) then
          for var LIndex2 := 0 to LArrayValue.Count - 1 do
          begin
            LNewKeyList := TTextEditorKeyList.Create;
            ImportKeyList(LNewKeyList, LArrayValue.Values[LIndex2], AElementPrefix);
            ARange.AddKeyList(LNewKeyList);
          end;
        end
        else
        if LName = 'Set' then
        begin
          LArrayValue := LSubRulesObject.Items[LIndex].ArrayValue;

          if Assigned(LArrayValue) then
          for var LIndex2 := 0 to LArrayValue.Count - 1 do
          begin
            LNewSet := TTextEditorSet.Create;
            ImportSet(LNewSet, LArrayValue.Values[LIndex2], AElementPrefix);
            ARange.AddSet(LNewSet);
          end;
        end;
      end;
    end;
  end;
end;

const
  // 포함 파일을 따라 들어가는 깊이의 상한.
  MAX_INCLUDE_DEPTH = 16;

procedure TTextEditorHighlighterImportJSON.ImportRangeFile(const ARange: TTextEditorRange; const AParentRange: TTextEditorRange;
  const AFileName: string; const AIncludeRange: string; const AElementPrefix: string);
var
  LEditor: TCustomTextEditor;
  LFileStream: TStream;
  LJSONObject: TJSONObject;
  LTokenRangeObject: TJSONObject;
  LSubRulesObject: TJSONObject;
  LJSONSubRulesObject: TJSONObject;
  LArrayValue: TJSONArray;
begin
  { 주의: 정의 파일이 서로를(또는 자신을) 포함하면 이 함수가 끝없이 자신을 부르다 스택이 넘친다.
    정상인 정의는 두세 겹을 넘지 않으므로, 그보다 훨씬 깊으면 순환으로 보고 그 포함을 건너뛴다. }
  if FIncludeDepth >= MAX_INCLUDE_DEPTH then
  begin
    Exit;
  end;

  LEditor := FHighlighter.Editor as TCustomTextEditor;
  LFileStream := LEditor.CreateHighlighterStream(AFileName);

  Inc(FIncludeDepth);
  try
  if Assigned(LFileStream) then
  try
    LJSONObject := TJSONObject.ParseFromStream(LFileStream) as TJSONObject;

    if Assigned(LJSONObject) then
    try
      LTokenRangeObject := LJSONObject['Highlighter']['MainRules'].ObjectValue;

      { You can include MainRules... }
      if (AIncludeRange = INCLUDE_ALL_RULES) or (LTokenRangeObject['Name'].Value = AIncludeRange) then
        ImportRange(AParentRange, LTokenRangeObject, nil, True, AElementPrefix)
      else
      { or SubRules... }
      begin
        LSubRulesObject := LTokenRangeObject['SubRules'].ObjectValue;

        if Assigned(LSubRulesObject) then
        for var LIndex := 0 to LSubRulesObject.Count - 1 do
        begin
          if LSubRulesObject.Names[LIndex] = 'Range' then
          begin
            LArrayValue := LSubRulesObject.Items[LIndex].ArrayValue;

            for var LIndex2 := 0 to LArrayValue.Count - 1 do
            begin
              LJSONSubRulesObject := LArrayValue.Values[LIndex2];

              if LJSONSubRulesObject.S['Name'] = AIncludeRange then
              begin
                ImportRange(ARange, LJSONSubRulesObject, nil, False, AElementPrefix);
                Break;
              end;
            end;
          end;
        end;
      end;
    finally
      LJSONObject.Free;
    end;
  finally
    LFileStream.Free;
  end;
  finally
    Dec(FIncludeDepth);
  end;
end;

procedure TTextEditorHighlighterImportJSON.ImportEmbeddedLanguages(const ALanguages: TJSONArray);

  function Texts(const AArray: TJSONArray): TArray<string>;
  begin
    Result := nil;

    if Assigned(AArray) then
    begin
      for var I := 0 to AArray.Count - 1 do
        Result := Result + [AArray.Items[I].Value];
    end;
  end;

begin
  FEmbeddedLanguages := nil;

  if not Assigned(ALanguages) then
    Exit;

  for var I := 0 to ALanguages.Count - 1 do
  begin
    var LObject := ALanguages.Items[I].ObjectValue;
    var LLanguage: TTextEditorEmbeddedLanguage;
    LLanguage.FileName := LObject['File'].Value;
    LLanguage.Matches := LObject['Matches'].Value;
    LLanguage.StartsWith := Texts(LObject['StartsWith'].ArrayValue);
    LLanguage.Tags := Texts(LObject['Tags'].ArrayValue);
    FEmbeddedLanguages := FEmbeddedLanguages + [LLanguage];
  end;
end;

procedure TTextEditorHighlighterImportJSON.ImportDeferredIncludes(const ARange: TTextEditorRange);
begin
  var LIncludes := ARange.TakeDeferredIncludes;

  FLoadingDeferred := True;
  try
    for var LInclude in LIncludes do
    begin
      var LFirstNew := ARange.RangeCount;
      ImportRangeFile(LInclude.Target, ARange, LInclude.FileName, LInclude.IncludeRange, LInclude.ElementPrefix);
      ARange.PlaceIncludedRanges(LInclude.Target, LFirstNew);
    end;
  finally
    FLoadingDeferred := False;
  end;
end;

procedure TTextEditorHighlighterImportJSON.ImportCompletionProposal(const ACompletionProposalObject: TJSONObject);
var
  LSkipRegionArray: TJSONArray;
  LJSONDataValue: PJSONDataValue;
  LName: string;
  LEditor: TCustomTextEditor;
  LFileStream: TStream;
  LJSONObject: TJSONObject;
  LSkipRegionItem: TTextEditorSkipRegionItem;
begin
  if not Assigned(ACompletionProposalObject) then
    Exit;

  LSkipRegionArray := ACompletionProposalObject['SkipRegion'].ArrayValue;

  for var LIndex := 0 to LSkipRegionArray.Count - 1 do
  begin
    LJSONDataValue := LSkipRegionArray.Items[LIndex];

    if hoMultiHighlighter in FHighlighter.Options then
    begin
      LName := LJSONDataValue.ObjectValue['File'].Value;

      if not LName.IsEmpty then
      begin
        LEditor := FHighlighter.Editor as TCustomTextEditor;
        LFileStream := LEditor.CreateHighlighterStream(LName);

        if Assigned(LFileStream) then
        try
          LJSONObject := TJSONObject.ParseFromStream(LFileStream) as TJSONObject;

          if Assigned(LJSONObject) then
          try
            if LJSONObject.Contains('CompletionProposal') then
              ImportCompletionProposal(LJSONObject['CompletionProposal'].ObjectValue);
          finally
            LJSONObject.Free;
          end;
        finally
          LFileStream.Free;
        end;
      end;

      if FHighlighter.CompletionProposalSkipRegions.Contains(LJSONDataValue.ObjectValue['OpenToken'].Value,
        LJSONDataValue.ObjectValue['CloseToken'].Value) then
        Continue;
    end;

    LSkipRegionItem := FHighlighter.CompletionProposalSkipRegions.Add(LJSONDataValue.ObjectValue['OpenToken'].Value,
      LJSONDataValue.ObjectValue['CloseToken'].Value);
    LSkipRegionItem.RegionType := StrToRegionType(LJSONDataValue.ObjectValue['RegionType'].Value);
    LSkipRegionItem.SkipEmptyChars := LJSONDataValue.ObjectValue.B['SkipEmptyChars'];
  end;
end;

procedure TTextEditorHighlighterImportJSON.ImportCodeFoldingVoidElements(const ACodeFoldingObject: TJSONObject);
var
  LVoidElementArray: TJSONArray;
  LJSONDataValue: PJSONDataValue;
begin
  if ACodeFoldingObject.Contains('VoidElements') then
  begin
    FHighlighter.CreateCodeFoldingVoidElements;
    FHighlighter.CodeFoldingVoidElements.BeginUpdate;
    try
      LVoidElementArray := ACodeFoldingObject['VoidElements'].ArrayValue;

      for var LIndex := 0 to LVoidElementArray.Count - 1 do
      begin
        LJSONDataValue := LVoidElementArray.Items[LIndex];

        if FHighlighter.CodeFoldingVoidElements.IndexOf(LJSONDataValue.Value) = -1 then
          FHighlighter.CodeFoldingVoidElements.Add(LJSONDataValue.Value);
      end;
    finally
      FHighlighter.CodeFoldingVoidElements.EndUpdate;
    end;
  end;
end;

procedure TTextEditorHighlighterImportJSON.ImportCodeFoldingSkipRegion(const ACodeFoldingRegion: TTextEditorCodeFoldingRegion;
  const ACodeFoldingObject: TJSONObject);
var
  LOpenToken, LCloseToken: string;
  LSkipRegionArray: TJSONArray;
  LJSONDataValue: PJSONDataValue;
  LName: string;
  LEditor: TCustomTextEditor;
  LFileStream: TStream;
  LJSONObject: TJSONObject;
  LSkipRegionType: TTextEditorSkipRegionItemType;
  LRegionItem: TTextEditorCodeFoldingRegionItem;
  LSkipRegionItem: TTextEditorSkipRegionItem;
begin
  if ACodeFoldingObject.Contains('SkipRegion') then
  begin
    LSkipRegionArray := ACodeFoldingObject['SkipRegion'].ArrayValue;

    for var LIndex := 0 to LSkipRegionArray.Count - 1 do
    begin
      LJSONDataValue := LSkipRegionArray.Items[LIndex];

      LOpenToken := LJSONDataValue.ObjectValue['OpenToken'].Value;
      LCloseToken := LJSONDataValue.ObjectValue['CloseToken'].Value;

      if hoMultiHighlighter in FHighlighter.Options then
      begin
        LName := LJSONDataValue.ObjectValue['File'].Value;

        if not LName.IsEmpty then
        begin
          LEditor := FHighlighter.Editor as TCustomTextEditor;
          LFileStream := LEditor.CreateHighlighterStream(LName);

          if Assigned(LFileStream) then
          try
            LJSONObject := TJSONObject.ParseFromStream(LFileStream) as TJSONObject;

            if Assigned(LJSONObject) then
            try
              if LJSONObject.Contains('CodeFolding') then
                ImportCodeFoldingSkipRegion(ACodeFoldingRegion, LJSONObject['CodeFolding']['Ranges'].ArrayValue.Items[0].ObjectValue);
            finally
              LJSONObject.Free;
            end
          finally
            LFileStream.Free;
          end;
        end;

        if ACodeFoldingRegion.SkipRegions.Contains(LOpenToken, LCloseToken) then
          Continue;
      end;

      LSkipRegionType := StrToRegionType(LJSONDataValue.ObjectValue['RegionType'].Value);

      if (LSkipRegionType = ritMultiLineComment) and (cfoFoldMultilineComments in TCustomTextEditor(FHighlighter.Editor).CodeFolding.Options) then
      begin
        LRegionItem := ACodeFoldingRegion.Add(LOpenToken, LCloseToken);

        LRegionItem.NoSubs := True;
        FHighlighter.AddKeyChar(ctFoldOpen, LOpenToken[1]);

        if not LCloseToken.IsEmpty then
          FHighlighter.AddKeyChar(ctFoldClose, LCloseToken[1]);
      end
      else
      begin
        LSkipRegionItem := ACodeFoldingRegion.SkipRegions.Add(LOpenToken, LCloseToken);

        with LSkipRegionItem do
        begin
          RegionType := LSkipRegionType;
          SkipEmptyChars := LJSONDataValue.ObjectValue.B['SkipEmptyChars'];
          NotAfter := LJSONDataValue.ObjectValue['NotAfter'].Value;
          SkipIfNextCharIsNot := TControlCharacters.Null;

          if LJSONDataValue.ObjectValue.Contains('NextCharIsNot') then
            SkipIfNextCharIsNot := LJSONDataValue.ObjectValue['NextCharIsNot'].Value[1];
        end;

        if not LOpenToken.IsEmpty then
          FHighlighter.AddKeyChar(ctSkipOpen, LOpenToken[1]);

        if not LCloseToken.IsEmpty then
          FHighlighter.AddKeyChar(ctSkipClose, LCloseToken[1]);
      end;
    end;
  end;
end;

procedure TTextEditorHighlighterImportJSON.ImportCodeFoldingFoldRegion(const ACodeFoldingRegion: TTextEditorCodeFoldingRegion;
  const ACodeFoldingObject: TJSONObject);
var
  LOpenToken, LCloseToken, LAlternativeCloseToken: string;
  LFoldRegionArray: TJSONArray;
  LJSONDataValue: PJSONDataValue;
  LName: string;
  LEditor: TCustomTextEditor;
  LFileStream: TStream;
  LJSONObject: TJSONObject;
  LRegionItem: TTextEditorCodeFoldingRegionItem;
  LMemberObject: TJSONObject;
  LSkipIfFoundAfterOpenTokenArray: TJSONArray;
begin
  if ACodeFoldingObject.Contains('FoldRegion') then
  begin
    FHighlighter.IsSharedCloseFound := False;

    LFoldRegionArray := ACodeFoldingObject['FoldRegion'].ArrayValue;

    for var LIndex := 0 to LFoldRegionArray.Count - 1 do
    begin
      LJSONDataValue := LFoldRegionArray.Items[LIndex];
      LOpenToken := LJSONDataValue.ObjectValue['OpenToken'].Value;
      LCloseToken := LJSONDataValue.ObjectValue['CloseToken'].Value;
      LAlternativeCloseToken := LJSONDataValue.ObjectValue['AlternativeCloseToken'].Value;

      if hoMultiHighlighter in FHighlighter.Options then
      begin
        LName := LJSONDataValue.ObjectValue['File'].Value;

        if not LName.IsEmpty then
        begin
          LEditor := FHighlighter.Editor as TCustomTextEditor;
          LFileStream := LEditor.CreateHighlighterStream(LName);

          if Assigned(LFileStream) then
          try
            LJSONObject := TJSONObject.ParseFromStream(LFileStream) as TJSONObject;

            if Assigned(LJSONObject) then
            try
              if LJSONObject.Contains('CodeFolding') then
                ImportCodeFoldingFoldRegion(ACodeFoldingRegion, LJSONObject['CodeFolding']['Ranges'].ArrayValue.Items[0].ObjectValue);
            finally
              LJSONObject.Free;
            end
          finally
            LFileStream.Free;
          end;
        end;

        if ACodeFoldingRegion.Contains(LOpenToken) then
          Continue;
      end;

      LRegionItem := ACodeFoldingRegion.Add(LOpenToken, LCloseToken, LAlternativeCloseToken);
      LMemberObject := LJSONDataValue.ObjectValue['Properties'].ObjectValue;

      if Assigned(LMemberObject) then
      with LRegionItem do
      begin
        { Options }
        SingleInstance := LMemberObject.B['SingleInstance'];
        OpenTokenBeginningOfLine := LMemberObject.B['OpenTokenBeginningOfLine'];
        CloseTokenBeginningOfLine := LMemberObject.B['CloseTokenBeginningOfLine'];
        SharedClose := LMemberObject.B['SharedClose'];

        if SharedClose then
          FHighlighter.IsSharedCloseFound := True;

        After := LMemberObject['After'].Value;
        NextCharIsNot := LMemberObject['NextCharIsNot'].Value;
        OpenIsClose := LMemberObject.B['OpenIsClose'];
        OpenTokenCanBeFollowedBy := LMemberObject['OpenTokenCanBeFollowedBy'].Value;
        TokenEndIsPreviousLine := LMemberObject.B['TokenEndIsPreviousLine'];
        NoSubs := LMemberObject.B['NoSubs'];
        BeginWithBreakChar := LMemberObject.B['BeginWithBreakChar'];
        LSkipIfFoundAfterOpenTokenArray := LMemberObject['SkipIfFoundAfterOpenToken'].ArrayValue;

        if LSkipIfFoundAfterOpenTokenArray.Count > 0 then
        begin
          SkipIfFoundAfterOpenTokenArrayCount := LSkipIfFoundAfterOpenTokenArray.Count;

          for var LIndex2 := 0 to SkipIfFoundAfterOpenTokenArrayCount - 1 do
            SkipIfFoundAfterOpenTokenArray[LIndex2] := LSkipIfFoundAfterOpenTokenArray.Items[LIndex2].Value;
        end;

        if LMemberObject.Contains('BreakCharFollows') then
          BreakCharFollows := LMemberObject.B['BreakCharFollows'];

        BreakIfNotFoundBeforeNextRegion := LMemberObject['BreakIfNotFoundBeforeNextRegion'].Value;
        OpenTokenEnd := LMemberObject['OpenTokenEnd'].Value;
        ShowGuideLine := StrToBoolDef(LMemberObject['ShowGuideLine'].Value, True);
        OpenTokenBreaksLine := LMemberObject.B['OpenTokenBreaksLine'];
        RemoveRange := LMemberObject.B['RemoveRange'];
        CheckIfThenOneLiner := LMemberObject.B['CheckIfThenOneLiner'];
      end;

      if not LOpenToken.IsEmpty then
        FHighlighter.AddKeyChar(ctFoldOpen, LOpenToken[1]);

      if not LRegionItem.BreakIfNotFoundBeforeNextRegion.IsEmpty then
        FHighlighter.AddKeyChar(ctFoldOpen, LRegionItem.BreakIfNotFoundBeforeNextRegion[1]);

      if not LCloseToken.IsEmpty then
        FHighlighter.AddKeyChar(ctFoldClose, LCloseToken[1]);
    end;
  end;
end;

procedure TTextEditorHighlighterImportJSON.ImportCodeFolding(const ACodeFoldingObject: TJSONObject);
var
  LArray: TJSONArray;
  LCount: Integer;
  LHideGuideLineAtFirstColumn: Boolean;
  LVisible: Boolean;
  LRangeCount: Integer;
  LEscapeChar: Char;
  LStringEscapeChar: Char;
  LCodeFoldingObject, LObject: TJSONObject;
  LRegionIndex: Integer;
  LCodeFoldingRegion: TTextEditorCodeFoldingRegion;
  LEditor: TCustomTextEditor;
begin
  if not Assigned(ACodeFoldingObject) then
    Exit;

  LArray := ACodeFoldingObject['Ranges'].ArrayValue;
  LCount := LArray.Count;
  LHideGuideLineAtFirstColumn := False;
  LVisible := True;

  if LCount > 0 then
  begin
    LRangeCount := 0;
    LEscapeChar := TControlCharacters.Null;
    LStringEscapeChar := TControlCharacters.Null;

    for var LIndex := 0 to LCount - 1 do
    begin
      LCodeFoldingObject := LArray.Items[LIndex].ObjectValue;

      if LCodeFoldingObject.Contains('Options') then
      begin
        LObject := LCodeFoldingObject['Options'].ObjectValue;

        if LObject.Contains('BythonPreprocessor') then
        begin
          FHighlighter.BythonPreprocessor := LObject.B['BythonPreprocessor'];
          LVisible := FHighlighter.BythonPreprocessor;
        end;

        if LObject.Contains('EscapeChar') then
          LEscapeChar := LObject['EscapeChar'].Value[1];

        if LObject.Contains('StringEscapeChar') then
          LStringEscapeChar := LObject['StringEscapeChar'].Value[1];

        if LObject.Contains('FoldTags') and LObject.B['FoldTags'] then
          FHighlighter.FoldTags := True;

        if LObject.Contains('FoldCommentRuns') then
          FHighlighter.FoldCommentRuns := LObject['FoldCommentRuns'].Value;

        if LObject.Contains('FoldSections') then
        begin
          var LSections: TArray<string> := nil;
          var LSectionArray := LObject['FoldSections'].ArrayValue;

          for var LSectionIndex := 0 to LSectionArray.Count - 1 do
            LSections := LSections + [LowerCase(LSectionArray.Items[LSectionIndex].Value)];

          FHighlighter.FoldSections := LSections;
        end;

        if LObject.Contains('MatchingPairHighlight') and not LObject.B['MatchingPairHighlight'] then
          FHighlighter.MatchingPairHighlight := False;

        if LObject.Contains('HideGuideLineAtFirstColumn') and LObject.B['HideGuideLineAtFirstColumn'] then
          LHideGuideLineAtFirstColumn := True;
      end;

      if LCodeFoldingObject.Contains('FoldRegion') or LCodeFoldingObject.Contains('SkipRegion') then
        Inc(LRangeCount);
    end;

    FHighlighter.CodeFoldingRangeCount := LRangeCount;

    LRegionIndex := 0;

    for var LIndex := 0 to LCount - 1 do
    begin
      LCodeFoldingObject := LArray.Items[LIndex].ObjectValue;

      ImportCodeFoldingVoidElements(LCodeFoldingObject);

      if LCodeFoldingObject.Contains('FoldRegion') or LCodeFoldingObject.Contains('SkipRegion') then
      begin
        LCodeFoldingRegion := TTextEditorCodeFoldingRegion.Create(TTextEditorCodeFoldingRegionItem);
        LCodeFoldingRegion.EscapeChar := LEscapeChar;
        LCodeFoldingRegion.StringEscapeChar := LStringEscapeChar;
        FHighlighter.CodeFoldingRegions[LRegionIndex] := LCodeFoldingRegion;
        Inc(LRegionIndex);

        ImportCodeFoldingSkipRegion(LCodeFoldingRegion, LCodeFoldingObject);
        ImportCodeFoldingFoldRegion(LCodeFoldingRegion, LCodeFoldingObject);
      end;
    end;
  end;

  LEditor := FHighlighter.Editor as TCustomTextEditor;

  LEditor.CodeFolding.Visible := LVisible and (LCount > 0);
  LEditor.CodeFolding.GuideLines.SetOption(cfgHideAtFirstColumn, LHideGuideLineAtFirstColumn);
end;

procedure TTextEditorHighlighterImportJSON.ImportMatchingPair(const AMatchingPairObject: TJSONObject);
var
  LArray: TJSONArray;
  LJSONDataValue: PJSONDataValue;
  LName: string;
  LEditor: TCustomTextEditor;
  LFileStream: TStream;
  LJSONObject: TJSONObject;
  LTokenMatch: PTextEditorMatchingPairToken;
begin
  if not Assigned(AMatchingPairObject) then
    Exit;

  LArray := AMatchingPairObject['Pairs'].ArrayValue;

  for var LIndex := 0 to LArray.Count - 1 do
  begin
    LJSONDataValue := LArray.Items[LIndex];

    if hoMultiHighlighter in FHighlighter.Options then
    begin
      LName := LJSONDataValue.ObjectValue['File'].Value;

      if not LName.IsEmpty then
      begin
        LEditor := FHighlighter.Editor as TCustomTextEditor;
        LFileStream := LEditor.CreateHighlighterStream(LName);

        if Assigned(LFileStream) then
        try
          LJSONObject := TJSONObject.ParseFromStream(LFileStream) as TJSONObject;

          if Assigned(LJSONObject) then
          try
            if LJSONObject.Contains('MatchingPair') then
              ImportMatchingPair(LJSONObject['MatchingPair'].ObjectValue);
          finally
            LJSONObject.Free;
          end
        finally
          LFileStream.Free;
        end;
      end;
    end;

    New(LTokenMatch);

    LTokenMatch.OpenToken := LJSONDataValue.ObjectValue['OpenToken'].Value;
    LTokenMatch.CloseToken := LJSONDataValue.ObjectValue['CloseToken'].Value;

    FHighlighter.MatchingPairs.Add(LTokenMatch);
  end;
end;

procedure TTextEditorHighlighterImportJSON.ImportHighlighter(const AJSONObject: TJSONObject);
var
  LHighlighterObject: TJSONObject;
begin
  FHighlighter.Clear;

  LHighlighterObject := AJSONObject['Highlighter'];

  FHighlighter.SetOption(hoMultiHighlighter, LHighlighterObject.B['MultiHighlighter']);
  FDeferIncludes := LHighlighterObject.B['DeferIncludes'];
  ImportEmbeddedLanguages(LHighlighterObject['EmbeddedLanguages'].ArrayValue);
  FHighlighter.ExcludedWordBreakCharacters := LHighlighterObject.Values['ExcludedWordBreakCharacters'].ToSet;
  if LHighlighterObject.B['YAML'] then
  begin
    FHighlighter.BeforePrepare := FHighlighter.PrepareYAMLHighlighter;
  end
  else
  begin
    FHighlighter.BeforePrepare := nil;
  end;

  ImportSample(LHighlighterObject);
  ImportEditorProperties(LHighlighterObject['Editor'].ObjectValue);
  ImportRange(FHighlighter.MainRules, LHighlighterObject['MainRules'].ObjectValue);
  ImportCodeFolding(AJSONObject['CodeFolding'].ObjectValue);
  ImportMatchingPair(AJSONObject['MatchingPair'].ObjectValue);
  ImportCompletionProposal(AJSONObject['CompletionProposal'].ObjectValue);

  FHighlighter.Colors.AddElements;

  ImportHighlightLine(AJSONObject['HighlightLine'].ObjectValue);
end;

procedure TTextEditorHighlighterImportJSON.ImportHighlightLine(const AHighlightLineObject: TJSONObject);
var
  LArray: TJSONArray;
  LJSONDataValue: PJSONDataValue;
  LName: string;
  LEditor: TCustomTextEditor;
  LFileStream: TStream;
  LJSONObject: TJSONObject;
  LItem: TTextEditorHighlightLineItem;
  LElement: string;
begin
  if not Assigned(AHighlightLineObject) then
    Exit;

  LArray := AHighlightLineObject['Items'].ArrayValue;

  for var LIndex := 0 to LArray.Count - 1 do
  begin
    LJSONDataValue := LArray.Items[LIndex];

    if hoMultiHighlighter in FHighlighter.Options then
    begin
      LName := LJSONDataValue.ObjectValue['File'].Value;

      if not LName.IsEmpty then
      begin
        LEditor := FHighlighter.Editor as TCustomTextEditor;
        LFileStream := LEditor.CreateHighlighterStream(LName);

        if Assigned(LFileStream) then
        try
          LJSONObject := TJSONObject.ParseFromStream(LFileStream) as TJSONObject;

          if Assigned(LJSONObject) then
          try
            if LJSONObject.Contains('HighlightLine') then
              ImportMatchingPair(LJSONObject['HighlightLine'].ObjectValue);
          finally
            LJSONObject.Free;
          end
        finally
          LFileStream.Free;
        end;
      end;
    end;

    LEditor := FHighlighter.Editor as TCustomTextEditor;

    LEditor.HighlightLine.Active := True;

    LItem := LEditor.HighlightLine.Items.Add;

    LItem.Imported := True;
    LItem.Background := LJSONDataValue.ObjectValue['BackgroundColor'].ToColor;
    LItem.Foreground := LJSONDataValue.ObjectValue['ForegroundColor'].ToColor;

    { Currently only Method and MethodName elements supported for Makefile highlighter.
      Add more element support, if needed. }
    LElement := LJSONDataValue.ObjectValue['Element'].Value;

    if not LElement.IsEmpty then
    begin
      if LElement = TElement.Method then
      begin
        LItem.Background := LEditor.Colors.EditorMethodBackground;
        LItem.Foreground := LEditor.Colors.EditorMethodForeground;
      end
      else
      if LElement = TElement.NameOfMethod then
      begin
        LItem.Background := LEditor.Colors.EditorMethodNameBackground;
        LItem.Foreground := LEditor.Colors.EditorMethodNameForeground;
      end;
    end;

    if LJSONDataValue.ObjectValue.B['IgnoreCase'] then
      LItem.Options := LItem.Options + [hlIgnoreCase];

    if LJSONDataValue.ObjectValue.B['Multiline'] then
      LItem.Options := LItem.Options + [hlMultiline];

    LItem.Pattern := LJSONDataValue.ObjectValue['Pattern'].Value;
  end;
end;

procedure TTextEditorHighlighterImportJSON.ImportFromStream(const AStream: TStream);
var
  LJSONObject: TJSONObject;
begin
  try
    LJSONObject := TJSONObject.ParseFromStream(AStream) as TJSONObject;

    if Assigned(LJSONObject) then
    try
      ImportHighlighter(LJSONObject);
    finally
      LJSONObject.Free;
    end;
  except
    on E: EJSONParserException do
      raise EJSONImportException.Create(Format(STextEditorErrorInHighlighterParse, [E.LineNum, E.Column, E.Message]));
    on E: Exception do
      raise EJSONImportException.Create(Format(STextEditorErrorInHighlighterImport, [E.Message]));
  end;
end;

procedure TTextEditorHighlighterImportJSON.ImportColorsFromStream(const AStream: TStream);
var
  LJSONObject: TJSONObject;
begin
  try
    LJSONObject := TJSONObject.ParseFromStream(AStream) as TJSONObject;

    if Assigned(LJSONObject) then
    try
      ImportColorTheme(LJSONObject['Theme']);
    finally
      LJSONObject.Free;
    end;
  except
    on E: EJSONParserException do
      raise EJSONImportException.Create(Format(STextEditorErrorInHighlighterParse, [E.LineNum, E.Column, E.Message]));
    on E: Exception do
      raise EJSONImportException.Create(Format(STextEditorErrorInHighlighterImport, [E.Message]));
  end;
end;

end.


