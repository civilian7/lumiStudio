unit Vcl.TextEditor.Language;

{$I Vcl.TextEditor.Defines.inc}

interface

resourcestring
  { TextEditor }
  STextEditorCannotOpenClipboard = 'Cannot open clipboard:';
  STextEditorHighlighterLoadFromFile = 'Load highlighter from file';
  STextEditorOutOfResources = 'Out of system resources';
  STextEditorRightMarginPosition = 'Position: %d';
  STextEditorScrollInfo = '%d - %d';
  STextEditorScrollInfoTopLine = 'Top line: %d';
  STextEditorSearchEngineNotAssigned = 'Search engine has not been assigned';
  STextEditorSearchMatchNotFound = 'Search match not found.%sRestart search from the beginning of the file?';
  STextEditorSearchStringNotFound = 'Search string ''%s'' not found';
  STextEditorThemeLoadFromFile = 'Load theme from file';
  STextEditorThemeSaveToFile = 'Save theme to file';
  { TextEditor.CompletionProposal }
  STextEditorKeyword = 'Keyword';
  STextEditorSnippet = 'Snippet';
  STextEditorText = 'Text';
  { Vcl.TextEditor.CompletionProposal.Snippet }
  STextEditorCompletionProposalSnippetItemUnnamed = '(unnamed)';
  { TextEditor.HighlightLine }
  STextEditorHighlightLineItemUnnamed = '(unnamed)';
  { TextEditor.KeyCommands }
  STextEditorDuplicateShortcut = 'Shortcut already exists';
  { TextEditor.MacroRecorder }
  STextEditorCannotPause = 'Can only pause when recording';
  STextEditorCannotPlay = 'Cannot playback macro; already playing or recording';
  STextEditorCannotRecord = 'Cannot record macro; already recording or playing';
  STextEditorCannotResume = 'Can only resume when paused';
  STextEditorMacroNameUnnamed = 'unnamed';
  STextEditorShortcutAlreadyExists = 'Shortcut already exists';
  { TextEditor.Lines }
{$IFDEF TEXTEDITOR_RANGE_CHECKS}
  STextEditorListIndexOutOfBounds = 'Invalid list index %d';
{$ENDIF}
  STextEditorInvalidCapacity = 'List capacity cannot be smaller than count';
  { Vcl.TextEditor.Highlighter.Import.JSON }
  STextEditorErrorInHighlighterImport = 'Error in highlighter import: %s';
  STextEditorErrorInHighlighterParse = 'JSON parse error on line %d column %d: %s';
  { TextEditor.Search }
  STextEditorPatternIsEmpty = 'Pattern is empty';
  { TextEditor.PaintHelper }
  STextEditorValueMustBeSpecified = 'SetBaseFont: ''Value'' must be specified.';
{$IFDEF TEXT_EDITOR_SPELL_CHECK}
  { Spell check }
  STextEditorContainsInvalidChars = 'Invalid word: ''%s'' contains characters that cannot be represented in the loaded dictionary''s codepage';
  STextEditorHunspellHandleNeeded = 'Operation requires a dictionary to be loaded first';
  STextEditorSpellCheckEngineCantInitialize = 'Can''t initialize spell check engine.';
  STextEditorSpellCheckEngineCantLoadLibrary = 'Can''t load spell check dynamic link library (DLL).' + sLineBreak + sLineBreak +
    'Check the DLL version - 32-bit application can''t work with 64-bit version and vice versa.';
{$ENDIF}
  { JSON parser }
  STextEditorInvalidJSONPath = 'Invalid JSON path "%s"';
  STextEditorJSONPathContainsNullValue = 'JSON path contains null value ("%s")';
  STextEditorJSONPathIndexError = 'JSON path index out of bounds (%d) "%s"';
  STextEditorTypeCastError = 'Cannot cast %s into %s';
  STextEditorUnsupportedFileEncoding = 'File encoding is not supported';
  { Bookmark colors }
  STextEditorBookmarkBlue = 'Blue';
  STextEditorBookmarkGreen = 'Green';
  STextEditorBookmarkPurple = 'Purple';
  STextEditorBookmarkRed = 'Red';
  STextEditorBookmarkYellow = 'Yellow';

implementation

uses
  System.Lang;

var
  LanguageResStrings: array[0..22] of TResStringItem;

initialization
  LanguageResStrings[0].Res := @STextEditorCannotOpenClipboard; LanguageResStrings[0].Name := 'STextEditorCannotOpenClipboard';
  LanguageResStrings[1].Res := @STextEditorHighlighterLoadFromFile; LanguageResStrings[1].Name := 'STextEditorHighlighterLoadFromFile';
  LanguageResStrings[2].Res := @STextEditorOutOfResources; LanguageResStrings[2].Name := 'STextEditorOutOfResources';
  LanguageResStrings[3].Res := @STextEditorRightMarginPosition; LanguageResStrings[3].Name := 'STextEditorRightMarginPosition';
  LanguageResStrings[4].Res := @STextEditorScrollInfo; LanguageResStrings[4].Name := 'STextEditorScrollInfo';
  LanguageResStrings[5].Res := @STextEditorScrollInfoTopLine; LanguageResStrings[5].Name := 'STextEditorScrollInfoTopLine';
  LanguageResStrings[6].Res := @STextEditorSearchEngineNotAssigned; LanguageResStrings[6].Name := 'STextEditorSearchEngineNotAssigned';
  LanguageResStrings[7].Res := @STextEditorSearchMatchNotFound; LanguageResStrings[7].Name := 'STextEditorSearchMatchNotFound';
  LanguageResStrings[8].Res := @STextEditorSearchStringNotFound; LanguageResStrings[8].Name := 'STextEditorSearchStringNotFound';
  LanguageResStrings[9].Res := @STextEditorThemeLoadFromFile; LanguageResStrings[9].Name := 'STextEditorThemeLoadFromFile';
  LanguageResStrings[10].Res := @STextEditorThemeSaveToFile; LanguageResStrings[10].Name := 'STextEditorThemeSaveToFile';
  LanguageResStrings[11].Res := @STextEditorKeyword; LanguageResStrings[11].Name := 'STextEditorKeyword';
  LanguageResStrings[12].Res := @STextEditorSnippet; LanguageResStrings[12].Name := 'STextEditorSnippet';
  LanguageResStrings[13].Res := @STextEditorText; LanguageResStrings[13].Name := 'STextEditorText';
  LanguageResStrings[14].Res := @STextEditorCompletionProposalSnippetItemUnnamed; LanguageResStrings[14].Name := 'STextEditorCompletionProposalSnippetItemUnnamed';
  LanguageResStrings[15].Res := @STextEditorHighlightLineItemUnnamed; LanguageResStrings[15].Name := 'STextEditorHighlightLineItemUnnamed';
  LanguageResStrings[16].Res := @STextEditorDuplicateShortcut; LanguageResStrings[16].Name := 'STextEditorDuplicateShortcut';
  LanguageResStrings[17].Res := @STextEditorCannotPause; LanguageResStrings[17].Name := 'STextEditorCannotPause';
  LanguageResStrings[18].Res := @STextEditorCannotPlay; LanguageResStrings[18].Name := 'STextEditorCannotPlay';
  LanguageResStrings[19].Res := @STextEditorCannotRecord; LanguageResStrings[19].Name := 'STextEditorCannotRecord';
  LanguageResStrings[20].Res := @STextEditorCannotResume; LanguageResStrings[20].Name := 'STextEditorCannotResume';
  LanguageResStrings[21].Res := @STextEditorMacroNameUnnamed; LanguageResStrings[21].Name := 'STextEditorMacroNameUnnamed';
  LanguageResStrings[22].Res := @STextEditorShortcutAlreadyExists; LanguageResStrings[22].Name := 'STextEditorShortcutAlreadyExists';
  SCRegisterResStrings('Vcl.TextEditor.Language', LanguageResStrings);

finalization
  SCUnregisterResStrings(LanguageResStrings);

end.
