{ TextEditor.SCKeymaps: the dictionary of editor keyboard layouts (keymaps) and their application.

  Warning: the keymaps are in <c>Keymaps\*.json</c>. Hard-coding them would mean rebuilding the
  package to move a single key, and a person could not look over "what is different in this IDE". The reason
  is the same as for the highlighting definitions (<c>Highlighters\*.json</c>) and the symbol dictionary
  (<c>Symbols\Symbols.json</c>).

  Warning: what the hands remember is not changed. The editor keys are what users have been pressing for
  ten years, so forcing "the layout we chose" would alone be a reason not to use this editor. So three well-known
  ones are carried over as they are: Borland (WordStar), Visual Studio and JetBrains.

  Warning: a preset file writes <u>only the differences</u> (<c>inherit</c>). Four copies of ninety-odd
  lines could not be compared by a person, and three copies would quietly fall behind when the default is fixed.
  Writing only "what is different in this IDE" makes the file itself the description of that IDE.

  Warning: this unit knows no screen. It gives only the list and the application. The editing window
  (TextEditor.SCKeymapDialog) and the app's settings screen read the same list from here.

  Warning: it does not save the user's changes by itself. A component that knew a particular app's settings
  store could not be used outside that app (the same principle as TextEditor.SCSymbols). The app reads
  <see cref="EditorKeymapOverrideText"/>, puts it into its own settings, and gives it back on the next launch. }
unit Vcl.TextEditor.Keymaps;

{$I Vcl.TextEditor.Defines.inc}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,            { TShiftState }
  Vcl.TextEditor.KeyCommands;
{$ENDREGION}

type
  /// <summary>One selectable keymap.</summary>
  TEditorKeymapInfo = record
    /// <summary>Identifier: the value kept in settings (e.g. <c>visualstudio</c>).</summary>
    Name: string;
    /// <summary>Name shown on the settings screen.</summary>
    DisplayName: string;
    /// <summary>One-line description. An empty string if there is none.</summary>
    Description: string;
    /// <summary>Full path of the file that was read.</summary>
    FileName: string;
  end;

  TEditorKeymapInfos = TArray<TEditorKeymapInfo>;

  /// <summary>One command that a key can be assigned to.</summary>
  TEditorCommandInfo = record
    /// <summary>The <c>TKeyCommands</c> value.</summary>
    Id: Integer;
    /// <summary>Short name used in JSON and settings (e.g. <c>DeleteLine</c>).</summary>
    Name: string;
    /// <summary>Name shown to a person.</summary>
    Caption: string;
    /// <summary>Group name (movement, selection, editing …).</summary>
    Category: string;
  end;

  TEditorCommandInfos = TArray<TEditorCommandInfo>;

  /// <summary>One key held by the app (shell), passed to the clash check.</summary>
  /// <remarks>
  ///   Warning: the editor does not know keys outside the editor. The menu's "Save Ctrl+S" is caught by
  ///   the form, so it is not in the key table, and when the user changes the keymap only that spot keeps the
  ///   old promise. The app has to hand over its own list for the two layers to be compared.
  /// </remarks>
  TEditorHostKey = record
    /// <summary>Virtual key code.</summary>
    Key: Word;
    /// <summary>Modifier keys.</summary>
    Shift: TShiftState;
    /// <summary>App command name shown to a person ("저장", "찾기").</summary>
    Caption: string;
    /// <summary>Whether the app intercepts it, that is, does not pass it to the editor.</summary>
    /// <remarks>Warning: this value decides the kind of accident: if intercepted, the editor command
    ///   dies; if passed on, the text written in the menu becomes a lie
    ///   (<see cref="TEditorClashKind"/>).</remarks>
    Grabs: Boolean;
    /// <summary>If this app command simply mirrors that editor command, its value. Otherwise 0.</summary>
    /// <remarks>
    ///   Warning: without this field the check is buried in false alarms. "Undo Ctrl+Z" is both in the menu
    ///   and in the editor table, and since the two are the same thing the overlap is normal. If the app
    ///   does not say so, even the default keymap raises half a dozen or more alarms, and then no one looks at
    ///   this list.
    /// </remarks>
    Mirrors: TTextEditorCommand;
  end;

  TEditorHostKeys = TArray<TEditorHostKey>;

  /// <summary>What happens on a clash.</summary>
  TEditorClashKind = (
    /// <summary>The app intercepts it and the editor command dies.</summary>
    /// <remarks>Warning: the worst case. If "Save" takes <c>Ctrl+S</c> (cursor left) of the Borland keymap, the
    ///   diamond at the core of that keymap collapses entirely.</remarks>
    eckShadowed,
    /// <summary>The app passes it on, but the text written in the menu becomes a lie.</summary>
    /// <remarks>Warning: the menu says "Redo Ctrl+Y" but the editor deletes a line. It cannot be known before
    ///   pressing, and pressing makes text disappear.</remarks>
    eckMislabeled
  );

  /// <summary>One clash between an app key and the editor keymap.</summary>
  TEditorKeyClash = record
    /// <summary>What happens.</summary>
    Kind: TEditorClashKind;
    /// <summary>The clashing key (<c>Ctrl+S</c>).</summary>
    Text: string;
    /// <summary>Name on the app side.</summary>
    HostCaption: string;
    /// <summary>Name on the editor side. An empty string if it is not in the dictionary.</summary>
    EditorCaption: string;
    /// <summary>Command value on the editor side. <c>-1</c> for the first stroke of a two-stroke chord.</summary>
    /// <remarks>Warning: the <c>Ctrl+K</c> of <c>Ctrl+K, Ctrl+C</c> is not a command by itself, but if the app
    ///   intercepts it all the two-stroke chords die, so it is reported as well.</remarks>
    EditorCommand: Integer;
  end;

  TEditorKeyClashes = TArray<TEditorKeyClash>;

{$REGION '키맵 파일'}
/// <summary>Folder to look for keymap files in. If empty, the next read searches the default places
///   again.</summary>
/// <remarks>The default order is (1) <c>&lt;exe&gt;\Keymaps</c>, (2) <c>&lt;exe&gt;\..\..\Keymaps</c>.</remarks>
function  EditorKeymapDir: string;

procedure EditorKeymapSetDir(const AValue: string);

/// <summary>All keymaps read. If there are no files, only one built-in default comes out.</summary>
/// <remarks>
///   Warning: the list is never left empty. If the selection box of the settings screen were completely
///   empty, the user would read it as a broken feature. If no file is found, the default keymap held in code is
///   given as <c>default</c>.
/// </remarks>
function  EditorKeymapList: TEditorKeymapInfos;

/// <summary>Whether there is a keymap with that name.</summary>
function  EditorKeymapExists(const AName: string): Boolean;

/// <summary>Applies a keymap to a key table as a whole (existing entries are removed).</summary>
/// <param name="AKeyCommands">The target. If <c>nil</c>, nothing happens.</param>
/// <param name="AName">Keymap name. If unknown or empty, <c>default</c>.</param>
/// <param name="AApplyOverrides">Whether to put the user's changes (<see cref="EditorKeymapSetOverride"/>) on top
///   at the end.</param>
/// <returns>True if the name was found and applied as is. False if it fell back to the built-in default.</returns>
function  EditorKeymapApply(AKeyCommands: TTextEditorKeyCommands; const AName: string;
  AApplyOverrides: Boolean = True): Boolean;

/// <summary>Checks whether the app's keys clash with the currently applied keymap.</summary>
/// <param name="AKeyCommands">The currently applied key table. If <c>nil</c>, an empty array.</param>
/// <param name="AHostKeys">The keys the app catches or has written in menus.</param>
/// <returns>The clashes. An empty array if there are none.</returns>
/// <remarks>
///   Warning: ask <u>right after</u> changing the keymap. An app's shortcut table is usually assigned by
///   hand after looking over the default keymap once, and there was no clash then. The moment the user
///   picks another keymap that survey goes stale, and there is no signal at all.
///   <para>Warning: it does not block, it <u>reports</u>. A clash is something the user can live with
///   (just do not use that key), and what to give up is not for the app to decide. The library says only
///   "if you pick this keymap, these seventeen will not work".</para>
///   <para>Warning: the first stroke of a two-stroke chord counts too: if the app intercepts <c>Ctrl+K</c>,
///   <c>Ctrl+K, Ctrl+C</c> dies entirely (<see cref="TTextEditorKeyCommands.IsBound"/>).</para>
/// </remarks>
function  EditorKeymapClashes(AKeyCommands: TTextEditorKeyCommands;
  const AHostKeys: TEditorHostKeys): TEditorKeyClashes;

/// <summary>How many app keys would clash if this keymap were picked.</summary>
/// <param name="AKeymapName">Name of the keymap to measure.</param>
/// <param name="AHostKeys">The keys held by the app.</param>
/// <returns>The number of clashes. 0 means it is safe.</returns>
/// <remarks>
///   Warning: it must be possible to ask <u>before</u> picking. For a settings screen to show
///   "Borland: clashes with 17", that keymap has to be measured without actually applying it; applying it
///   would put an unpicked keymap on the open editors. So a temporary table is created inside, used and discarded.
///   <para>Warning: the caller need not know <c>TTextEditorKeyCommands</c>. A settings screen that <c>uses</c>
///   the editor's key table would take on more than it needs to know.</para>
/// </remarks>
function  EditorKeymapClashCount(const AKeymapName: string;
  const AHostKeys: TEditorHostKeys): Integer;
{$ENDREGION}

{$REGION '명령 사전'}
/// <summary>All commands that keys can be assigned to (ordered by group, then name).</summary>
function  EditorCommandCatalog: TEditorCommandInfos;

/// <summary>Finds a command value by short name. <c>-1</c> if there is none.</summary>
function  EditorCommandId(const AName: string): Integer;

/// <summary>Short name of a command value. An empty string if it is not in the dictionary.</summary>
function  EditorCommandName(AId: Integer): string;

/// <summary>Human-readable name of a command value. An empty string if it is not in the dictionary.</summary>
function  EditorCommandCaption(AId: Integer): string;
{$ENDREGION}

{$REGION '단축키 글자'}
/// <summary>Parses shortcut text into a key and modifiers.</summary>
/// <remarks>
///   Warning: the RTL's <c>TextToShortCut</c> is not used. It reads <c>Ctrl</c> and <c>Shift</c> from
///   locale resource strings, so on German Windows only <c>Strg+</c> works. A data file that is
///   interpreted differently depending on the Windows language of the reader is not a data file.
///   <para>Warning: two-stroke chords are separated by comma and space, as in <c>'Ctrl+K, Ctrl+C'</c>. If
///   only the first stroke is present, <paramref name="ASecondKey"/> comes back as 0.</para>
/// </remarks>
/// <param name="AText">E.g. <c>Ctrl+Shift+L</c>, <c>Alt+Up</c>, <c>Ctrl+K, Ctrl+C</c>.</param>
/// <returns>True if parsed. False for an unknown key name, and the output values are then meaningless.</returns>
function  EditorParseShortcut(const AText: string; out AKey: Word; out AShift: TShiftState;
  out ASecondKey: Word; out ASecondShift: TShiftState): Boolean;

/// <summary>Turns a key and modifiers into text that <see cref="EditorParseShortcut"/> can read back.</summary>
/// <remarks>An empty string if the key is 0.</remarks>
function  EditorShortcutText(AKey: Word; AShift: TShiftState;
  ASecondKey: Word = 0; ASecondShift: TShiftState = []): string;
{$ENDREGION}

{$REGION '사용자 재정의'}
const
  /// <summary>Override value meaning "detach the shortcut". Different from removing the override
  ///   (empty text).</summary>
  /// <remarks>
  ///   Warning: removing and detaching are different things. Removing brings back the key the keymap gave;
  ///   this value leaves that key absent. Treating both as one value would leave no way to choose
  ///   "no shortcut".
  ///   Warning: it is kept the same as the wording used by <c>TCommandManager.SetUserShortcut</c>.
  /// </remarks>
  KEYMAP_NONE = 'none';

/// <summary>Changes the key of one command to what the user chose.</summary>
/// <remarks>
///   Warning: the file is the <u>default</u> and this is a <u>cover</u> over it. Editing the file would lose
///   what the default was, making "reset to default" impossible.
///   <para>Warning: clashes are not blocked. Blocking them would stop a swap "A to B, B to A" at the
///   intermediate step. On a clash the one found first runs, and the editing window reports it in red.</para>
/// </remarks>
/// <param name="AId">Command value.</param>
/// <param name="AText">
///   New shortcut text. If empty, the override is removed (back to the keymap's default).
///   Warning: "no shortcut" is <c>'none'</c>, which differs from removing. Removing brings back the key the
///   keymap gave; <c>'none'</c> leaves that key detached.
/// </param>
/// <returns>True if the text was parsed. If not, nothing is changed and False is returned.</returns>
function  EditorKeymapSetOverride(AId: Integer; const AText: string): Boolean;

/// <summary>The key text the user set for that command, if any. Otherwise an empty string.</summary>
function  EditorKeymapOverride(AId: Integer): string;

/// <summary>Removes all of the user's changes.</summary>
procedure EditorKeymapClearOverrides;

/// <summary>Takes out and puts back the user's changes as one string: the path by which the app saves them
///   in its own settings.</summary>
/// <remarks>The form is <c>name=shortcut</c> entries joined by line breaks.</remarks>
function  EditorKeymapOverrideText: string;

procedure EditorKeymapSetOverrideText(const AValue: string);
{$ENDREGION}

resourcestring
  STextEditorKeymapsDisplayName = '기본';
  STextEditorKeymapsInfoDescription = '이 편집기의 기본 단축키 배치입니다.';
  { TCommandDef.Category: command group name (movement, selection, …). }
  STextEditorKeymapsCatMove = '이동';
  STextEditorKeymapsCatSelect = '선택';
  STextEditorKeymapsCatScroll = '스크롤';
  STextEditorKeymapsCatEdit = '편집';
  STextEditorKeymapsCatDelete = '삭제';
  STextEditorKeymapsCatIndent = '들여쓰기';
  STextEditorKeymapsCatClip = '클립보드';
  STextEditorKeymapsCatCase = '대소문자';
  STextEditorKeymapsCatMark = '북마크';
  STextEditorKeymapsCatFind = '찾기';
  STextEditorKeymapsCatFold = '접기';
  STextEditorKeymapsCatMode = '모드';
  { TCommandDef.Caption: command name shown to a person. Name (the settings key) is left as is. }
  STextEditorKeymapsCmdLeft = '왼쪽으로';
  STextEditorKeymapsCmdRight = '오른쪽으로';
  STextEditorKeymapsCmdUp = '위로';
  STextEditorKeymapsCmdDown = '아래로';
  STextEditorKeymapsCmdWordLeft = '한 단어 왼쪽';
  STextEditorKeymapsCmdWordRight = '한 단어 오른쪽';
  STextEditorKeymapsCmdLineBegin = '줄 처음';
  STextEditorKeymapsCmdLineEnd = '줄 끝';
  STextEditorKeymapsCmdPageUp = '한 화면 위';
  STextEditorKeymapsCmdPageDown = '한 화면 아래';
  STextEditorKeymapsCmdPageTop = '화면 맨 위';
  STextEditorKeymapsCmdPageBottom = '화면 맨 아래';
  STextEditorKeymapsCmdEditorTop = '문서 처음';
  STextEditorKeymapsCmdEditorBottom = '문서 끝';
  STextEditorKeymapsCmdGoToMatchingPair = '짝이 되는 괄호로';
  STextEditorKeymapsCmdSelectionLeft = '왼쪽으로 선택';
  STextEditorKeymapsCmdSelectionRight = '오른쪽으로 선택';
  STextEditorKeymapsCmdSelectionUp = '위로 선택';
  STextEditorKeymapsCmdSelectionDown = '아래로 선택';
  STextEditorKeymapsCmdSelectionWordLeft = '한 단어 왼쪽 선택';
  STextEditorKeymapsCmdSelectionWordRight = '한 단어 오른쪽 선택';
  STextEditorKeymapsCmdSelectionLineBegin = '줄 처음까지 선택';
  STextEditorKeymapsCmdSelectionLineEnd = '줄 끝까지 선택';
  STextEditorKeymapsCmdSelectionPageUp = '한 화면 위까지 선택';
  STextEditorKeymapsCmdSelectionPageDown = '한 화면 아래까지 선택';
  STextEditorKeymapsCmdSelectionPageTop = '화면 맨 위까지 선택';
  STextEditorKeymapsCmdSelectionPageBottom = '화면 맨 아래까지 선택';
  STextEditorKeymapsCmdSelectionEditorTop = '문서 처음까지 선택';
  STextEditorKeymapsCmdSelectionEditorBottom = '문서 끝까지 선택';
  STextEditorKeymapsCmdSelectionWord = '단어 선택';
  STextEditorKeymapsCmdSelectAll = '모두 선택';
  STextEditorKeymapsCmdScrollUp = '한 줄 위로 스크롤';
  STextEditorKeymapsCmdScrollDown = '한 줄 아래로 스크롤';
  STextEditorKeymapsCmdScrollLeft = '왼쪽으로 스크롤';
  STextEditorKeymapsCmdScrollRight = '오른쪽으로 스크롤';
  STextEditorKeymapsCmdToggleMode = '끼워넣기/덮어쓰기 뒤집기';
  STextEditorKeymapsCmdInsertMode = '끼워넣기 모드';
  STextEditorKeymapsCmdOverwriteMode = '덮어쓰기 모드';
  STextEditorKeymapsCmdBackspace = '앞 글자 지우기';
  STextEditorKeymapsCmdDeleteChar = '뒤 글자 지우기';
  STextEditorKeymapsCmdDeleteWord = '단어 지우기';
  STextEditorKeymapsCmdDeleteWordBackward = '앞 단어 지우기';
  STextEditorKeymapsCmdDeleteWordForward = '뒤 단어 지우기';
  STextEditorKeymapsCmdDeleteBeginningOfLine = '줄 처음까지 지우기';
  STextEditorKeymapsCmdDeleteEndOfLine = '줄 끝까지 지우기';
  STextEditorKeymapsCmdDeleteLine = '줄 지우기';
  STextEditorKeymapsCmdDeleteWhitespaceBackward = '앞쪽 공백 지우기';
  STextEditorKeymapsCmdDeleteWhitespaceForward = '뒤쪽 공백 지우기';
  STextEditorKeymapsCmdClear = '모두 지우기';
  STextEditorKeymapsCmdLineBreak = '줄 바꾸기';
  STextEditorKeymapsCmdInsertLine = '빈 줄 삽입';
  STextEditorKeymapsCmdMoveLinesUp = '줄 위로 이동';
  STextEditorKeymapsCmdMoveLinesDown = '줄 아래로 이동';
  STextEditorKeymapsCmdLineComment = '줄 주석 뒤집기';
  STextEditorKeymapsCmdBlockComment = '블록 주석 뒤집기';
  STextEditorKeymapsCmdTab = '탭';
  STextEditorKeymapsCmdShiftTab = '거꾸로 탭';
  STextEditorKeymapsCmdBlockIndent = '블록 들여쓰기';
  STextEditorKeymapsCmdBlockUnindent = '블록 내어쓰기';
  STextEditorKeymapsCmdUndo = '되돌리기';
  STextEditorKeymapsCmdRedo = '다시 실행';
  STextEditorKeymapsCmdCut = '잘라내기';
  STextEditorKeymapsCmdCopy = '복사';
  STextEditorKeymapsCmdPaste = '붙여넣기';
  STextEditorKeymapsCmdUpperCase = '대문자로';
  STextEditorKeymapsCmdLowerCase = '소문자로';
  STextEditorKeymapsCmdAlternatingCase = '대소문자 뒤집기';
  STextEditorKeymapsCmdSentenceCase = '문장 첫 글자만 대문자';
  STextEditorKeymapsCmdTitleCase = '단어 첫 글자를 대문자';
  STextEditorKeymapsCmdUpperCaseBlock = '블록을 대문자로';
  STextEditorKeymapsCmdLowerCaseBlock = '블록을 소문자로';
  STextEditorKeymapsCmdAlternatingCaseBlock = '블록 대소문자 뒤집기';
  STextEditorKeymapsCmdToggleBookmark = '북마크 뒤집기';
  STextEditorKeymapsCmdGoToNextBookmark = '다음 북마크';
  STextEditorKeymapsCmdGoToPreviousBookmark = '이전 북마크';
  STextEditorKeymapsCmdSearchNext = '다음 찾기';
  STextEditorKeymapsCmdSearchPrevious = '이전 찾기';
  STextEditorKeymapsCmdFoldingCollapseLine = '이 자리 접기';
  STextEditorKeymapsCmdFoldingExpandLine = '이 자리 펴기';
  STextEditorKeymapsCmdFoldingGoToNext = '다음 접힘으로';
  STextEditorKeymapsCmdFoldingGoToPrevious = '이전 접힘으로';
  STextEditorKeymapsCmdSetBookmark1 = '북마크 1 지정';
  STextEditorKeymapsCmdSetBookmark2 = '북마크 2 지정';
  STextEditorKeymapsCmdSetBookmark3 = '북마크 3 지정';
  STextEditorKeymapsCmdSetBookmark4 = '북마크 4 지정';
  STextEditorKeymapsCmdSetBookmark5 = '북마크 5 지정';
  STextEditorKeymapsCmdSetBookmark6 = '북마크 6 지정';
  STextEditorKeymapsCmdSetBookmark7 = '북마크 7 지정';
  STextEditorKeymapsCmdSetBookmark8 = '북마크 8 지정';
  STextEditorKeymapsCmdSetBookmark9 = '북마크 9 지정';
  STextEditorKeymapsCmdGoToBookmark1 = '북마크 1 로';
  STextEditorKeymapsCmdGoToBookmark2 = '북마크 2 로';
  STextEditorKeymapsCmdGoToBookmark3 = '북마크 3 로';
  STextEditorKeymapsCmdGoToBookmark4 = '북마크 4 로';
  STextEditorKeymapsCmdGoToBookmark5 = '북마크 5 로';
  STextEditorKeymapsCmdGoToBookmark6 = '북마크 6 로';
  STextEditorKeymapsCmdGoToBookmark7 = '북마크 7 로';
  STextEditorKeymapsCmdGoToBookmark8 = '북마크 8 로';
  STextEditorKeymapsCmdGoToBookmark9 = '북마크 9 로';

implementation

{$REGION 'uses'}
uses
  System.StrUtils,
  System.IOUtils,
  System.Generics.Collections,
  System.UITypes,
  System.Json,          { 프로젝트 표준 JSON — RTL 판은 한글을 \uXXXX 로 부풀린다 }
  System.JsonHelpers,   { TJsonHelper — TryParseObj·PathArr·SafeStr 은 여기 있다 }
  System.Lang;
{$ENDREGION}

type
  { 파일에서 읽은 항목 하나. 글쇠를 푼 결과까지 담아 둔다 — 얹을 때마다 다시 풀지 않는다. }
  TKeymapBinding = record
    CommandId: Integer;
    Key: Word;
    Shift: TShiftState;
    SecondKey: Word;
    SecondShift: TShiftState;
  end;

  TKeymapFile = class
  public
    Info: TEditorKeymapInfo;
    Inherits: string;
    Bindings: TArray<TKeymapBinding>;
    /// <summary>이 프리셋이 <b>글쇠를 떼어 낸</b> 명령들.</summary>
    Unbind: TArray<Integer>;
  end;

const
  KEYMAP_DIR_NAME = 'Keymaps';
  DEFAULT_KEYMAP  = 'default';

  { 사용자 재정의를 한 문자열로 이을 때 쓰는 구분자. }
  OVERRIDE_SEP = #10;

var
  GDir: string = '';
  GFiles: TObjectList<TKeymapFile> = nil;
  GReady: Boolean = False;

  { 명령 값 → 사용자가 정한 단축키 글자. }
  GOverrides: TDictionary<Integer, string> = nil;

{$REGION '명령 사전'}
type
  TCommandDef = record
    Id: Integer;
    Name: string;
    Caption: PResStringRec;
    Category: PResStringRec;
  end;

const
  { 주의: <b>이름은 <c>TKeyCommands</c> 의 필드 이름 그대로다.</b> 다른 이름을 지으면 JSON 을 읽는
    사람이 <b>두 벌</b>을 외워야 하고, 코드를 훑어 찾을 수도 없다.
    주의: <b>모든 명령을 싣지는 않는다</b> — <c>Char</c>·<c>Text</c>·<c>ImeStr</c> 처럼 <b>글쇠에
    매길 수 없는</b>(입력 자체인) 것은 빼 두었다. 목록에 있으면 사용자가 매길 수 있다고 읽는다. }
  COMMAND_DEFS: array[0..98] of TCommandDef = (
    { 이동 }
    (Id: TKeyCommands.Left;                     Name: 'Left';                     Caption: @STextEditorKeymapsCmdLeft; Category: @STextEditorKeymapsCatMove),
    (Id: TKeyCommands.Right;                    Name: 'Right';                    Caption: @STextEditorKeymapsCmdRight; Category: @STextEditorKeymapsCatMove),
    (Id: TKeyCommands.Up;                       Name: 'Up';                       Caption: @STextEditorKeymapsCmdUp; Category: @STextEditorKeymapsCatMove),
    (Id: TKeyCommands.Down;                     Name: 'Down';                     Caption: @STextEditorKeymapsCmdDown; Category: @STextEditorKeymapsCatMove),
    (Id: TKeyCommands.WordLeft;                 Name: 'WordLeft';                 Caption: @STextEditorKeymapsCmdWordLeft; Category: @STextEditorKeymapsCatMove),
    (Id: TKeyCommands.WordRight;                Name: 'WordRight';                Caption: @STextEditorKeymapsCmdWordRight; Category: @STextEditorKeymapsCatMove),
    (Id: TKeyCommands.LineBegin;                Name: 'LineBegin';                Caption: @STextEditorKeymapsCmdLineBegin; Category: @STextEditorKeymapsCatMove),
    (Id: TKeyCommands.LineEnd;                  Name: 'LineEnd';                  Caption: @STextEditorKeymapsCmdLineEnd; Category: @STextEditorKeymapsCatMove),
    (Id: TKeyCommands.PageUp;                   Name: 'PageUp';                   Caption: @STextEditorKeymapsCmdPageUp; Category: @STextEditorKeymapsCatMove),
    (Id: TKeyCommands.PageDown;                 Name: 'PageDown';                 Caption: @STextEditorKeymapsCmdPageDown; Category: @STextEditorKeymapsCatMove),
    (Id: TKeyCommands.PageTop;                  Name: 'PageTop';                  Caption: @STextEditorKeymapsCmdPageTop; Category: @STextEditorKeymapsCatMove),
    (Id: TKeyCommands.PageBottom;               Name: 'PageBottom';               Caption: @STextEditorKeymapsCmdPageBottom; Category: @STextEditorKeymapsCatMove),
    (Id: TKeyCommands.EditorTop;                Name: 'EditorTop';                Caption: @STextEditorKeymapsCmdEditorTop; Category: @STextEditorKeymapsCatMove),
    (Id: TKeyCommands.EditorBottom;             Name: 'EditorBottom';             Caption: @STextEditorKeymapsCmdEditorBottom; Category: @STextEditorKeymapsCatMove),
    (Id: TKeyCommands.GoToMatchingPair;         Name: 'GoToMatchingPair';         Caption: @STextEditorKeymapsCmdGoToMatchingPair; Category: @STextEditorKeymapsCatMove),
    { 선택 }
    (Id: TKeyCommands.SelectionLeft;            Name: 'SelectionLeft';            Caption: @STextEditorKeymapsCmdSelectionLeft; Category: @STextEditorKeymapsCatSelect),
    (Id: TKeyCommands.SelectionRight;           Name: 'SelectionRight';           Caption: @STextEditorKeymapsCmdSelectionRight; Category: @STextEditorKeymapsCatSelect),
    (Id: TKeyCommands.SelectionUp;              Name: 'SelectionUp';              Caption: @STextEditorKeymapsCmdSelectionUp; Category: @STextEditorKeymapsCatSelect),
    (Id: TKeyCommands.SelectionDown;            Name: 'SelectionDown';            Caption: @STextEditorKeymapsCmdSelectionDown; Category: @STextEditorKeymapsCatSelect),
    (Id: TKeyCommands.SelectionWordLeft;        Name: 'SelectionWordLeft';        Caption: @STextEditorKeymapsCmdSelectionWordLeft; Category: @STextEditorKeymapsCatSelect),
    (Id: TKeyCommands.SelectionWordRight;       Name: 'SelectionWordRight';       Caption: @STextEditorKeymapsCmdSelectionWordRight; Category: @STextEditorKeymapsCatSelect),
    (Id: TKeyCommands.SelectionLineBegin;       Name: 'SelectionLineBegin';       Caption: @STextEditorKeymapsCmdSelectionLineBegin; Category: @STextEditorKeymapsCatSelect),
    (Id: TKeyCommands.SelectionLineEnd;         Name: 'SelectionLineEnd';         Caption: @STextEditorKeymapsCmdSelectionLineEnd; Category: @STextEditorKeymapsCatSelect),
    (Id: TKeyCommands.SelectionPageUp;          Name: 'SelectionPageUp';          Caption: @STextEditorKeymapsCmdSelectionPageUp; Category: @STextEditorKeymapsCatSelect),
    (Id: TKeyCommands.SelectionPageDown;        Name: 'SelectionPageDown';        Caption: @STextEditorKeymapsCmdSelectionPageDown; Category: @STextEditorKeymapsCatSelect),
    (Id: TKeyCommands.SelectionPageTop;         Name: 'SelectionPageTop';         Caption: @STextEditorKeymapsCmdSelectionPageTop; Category: @STextEditorKeymapsCatSelect),
    (Id: TKeyCommands.SelectionPageBottom;      Name: 'SelectionPageBottom';      Caption: @STextEditorKeymapsCmdSelectionPageBottom; Category: @STextEditorKeymapsCatSelect),
    (Id: TKeyCommands.SelectionEditorTop;       Name: 'SelectionEditorTop';       Caption: @STextEditorKeymapsCmdSelectionEditorTop; Category: @STextEditorKeymapsCatSelect),
    (Id: TKeyCommands.SelectionEditorBottom;    Name: 'SelectionEditorBottom';    Caption: @STextEditorKeymapsCmdSelectionEditorBottom; Category: @STextEditorKeymapsCatSelect),
    (Id: TKeyCommands.SelectionWord;            Name: 'SelectionWord';            Caption: @STextEditorKeymapsCmdSelectionWord; Category: @STextEditorKeymapsCatSelect),
    (Id: TKeyCommands.SelectAll;                Name: 'SelectAll';                Caption: @STextEditorKeymapsCmdSelectAll; Category: @STextEditorKeymapsCatSelect),
    { 스크롤 }
    (Id: TKeyCommands.ScrollUp;                 Name: 'ScrollUp';                 Caption: @STextEditorKeymapsCmdScrollUp; Category: @STextEditorKeymapsCatScroll),
    (Id: TKeyCommands.ScrollDown;               Name: 'ScrollDown';               Caption: @STextEditorKeymapsCmdScrollDown; Category: @STextEditorKeymapsCatScroll),
    (Id: TKeyCommands.ScrollLeft;               Name: 'ScrollLeft';               Caption: @STextEditorKeymapsCmdScrollLeft; Category: @STextEditorKeymapsCatScroll),
    (Id: TKeyCommands.ScrollRight;              Name: 'ScrollRight';              Caption: @STextEditorKeymapsCmdScrollRight; Category: @STextEditorKeymapsCatScroll),
    { 모드 }
    (Id: TKeyCommands.ToggleMode;               Name: 'ToggleMode';               Caption: @STextEditorKeymapsCmdToggleMode; Category: @STextEditorKeymapsCatMode),
    (Id: TKeyCommands.InsertMode;               Name: 'InsertMode';               Caption: @STextEditorKeymapsCmdInsertMode; Category: @STextEditorKeymapsCatMode),
    (Id: TKeyCommands.OverwriteMode;            Name: 'OverwriteMode';            Caption: @STextEditorKeymapsCmdOverwriteMode; Category: @STextEditorKeymapsCatMode),
    { 삭제 }
    (Id: TKeyCommands.Backspace;                Name: 'Backspace';                Caption: @STextEditorKeymapsCmdBackspace; Category: @STextEditorKeymapsCatDelete),
    (Id: TKeyCommands.DeleteChar;               Name: 'DeleteChar';               Caption: @STextEditorKeymapsCmdDeleteChar; Category: @STextEditorKeymapsCatDelete),
    (Id: TKeyCommands.DeleteWord;               Name: 'DeleteWord';               Caption: @STextEditorKeymapsCmdDeleteWord; Category: @STextEditorKeymapsCatDelete),
    (Id: TKeyCommands.DeleteWordBackward;       Name: 'DeleteWordBackward';       Caption: @STextEditorKeymapsCmdDeleteWordBackward; Category: @STextEditorKeymapsCatDelete),
    (Id: TKeyCommands.DeleteWordForward;        Name: 'DeleteWordForward';        Caption: @STextEditorKeymapsCmdDeleteWordForward; Category: @STextEditorKeymapsCatDelete),
    (Id: TKeyCommands.DeleteBeginningOfLine;    Name: 'DeleteBeginningOfLine';    Caption: @STextEditorKeymapsCmdDeleteBeginningOfLine; Category: @STextEditorKeymapsCatDelete),
    (Id: TKeyCommands.DeleteEndOfLine;          Name: 'DeleteEndOfLine';          Caption: @STextEditorKeymapsCmdDeleteEndOfLine; Category: @STextEditorKeymapsCatDelete),
    (Id: TKeyCommands.DeleteLine;               Name: 'DeleteLine';               Caption: @STextEditorKeymapsCmdDeleteLine; Category: @STextEditorKeymapsCatDelete),
    (Id: TKeyCommands.DeleteWhitespaceBackward; Name: 'DeleteWhitespaceBackward'; Caption: @STextEditorKeymapsCmdDeleteWhitespaceBackward; Category: @STextEditorKeymapsCatDelete),
    (Id: TKeyCommands.DeleteWhitespaceForward;  Name: 'DeleteWhitespaceForward';  Caption: @STextEditorKeymapsCmdDeleteWhitespaceForward; Category: @STextEditorKeymapsCatDelete),
    (Id: TKeyCommands.Clear;                    Name: 'Clear';                    Caption: @STextEditorKeymapsCmdClear; Category: @STextEditorKeymapsCatDelete),
    { 편집 }
    (Id: TKeyCommands.LineBreak;                Name: 'LineBreak';                Caption: @STextEditorKeymapsCmdLineBreak; Category: @STextEditorKeymapsCatEdit),
    (Id: TKeyCommands.InsertLine;               Name: 'InsertLine';               Caption: @STextEditorKeymapsCmdInsertLine; Category: @STextEditorKeymapsCatEdit),
    (Id: TKeyCommands.MoveLinesUp;              Name: 'MoveLinesUp';              Caption: @STextEditorKeymapsCmdMoveLinesUp; Category: @STextEditorKeymapsCatEdit),
    (Id: TKeyCommands.MoveLinesDown;            Name: 'MoveLinesDown';            Caption: @STextEditorKeymapsCmdMoveLinesDown; Category: @STextEditorKeymapsCatEdit),
    (Id: TKeyCommands.LineComment;              Name: 'LineComment';              Caption: @STextEditorKeymapsCmdLineComment; Category: @STextEditorKeymapsCatEdit),
    (Id: TKeyCommands.BlockComment;             Name: 'BlockComment';             Caption: @STextEditorKeymapsCmdBlockComment; Category: @STextEditorKeymapsCatEdit),
    { 들여쓰기 }
    (Id: TKeyCommands.Tab;                      Name: 'Tab';                      Caption: @STextEditorKeymapsCmdTab; Category: @STextEditorKeymapsCatIndent),
    (Id: TKeyCommands.ShiftTab;                 Name: 'ShiftTab';                 Caption: @STextEditorKeymapsCmdShiftTab; Category: @STextEditorKeymapsCatIndent),
    (Id: TKeyCommands.BlockIndent;              Name: 'BlockIndent';              Caption: @STextEditorKeymapsCmdBlockIndent; Category: @STextEditorKeymapsCatIndent),
    (Id: TKeyCommands.BlockUnindent;            Name: 'BlockUnindent';            Caption: @STextEditorKeymapsCmdBlockUnindent; Category: @STextEditorKeymapsCatIndent),
    { 클립보드 }
    (Id: TKeyCommands.Undo;                     Name: 'Undo';                     Caption: @STextEditorKeymapsCmdUndo; Category: @STextEditorKeymapsCatClip),
    (Id: TKeyCommands.Redo;                     Name: 'Redo';                     Caption: @STextEditorKeymapsCmdRedo; Category: @STextEditorKeymapsCatClip),
    (Id: TKeyCommands.Cut;                      Name: 'Cut';                      Caption: @STextEditorKeymapsCmdCut; Category: @STextEditorKeymapsCatClip),
    (Id: TKeyCommands.Copy;                     Name: 'Copy';                     Caption: @STextEditorKeymapsCmdCopy; Category: @STextEditorKeymapsCatClip),
    (Id: TKeyCommands.Paste;                    Name: 'Paste';                    Caption: @STextEditorKeymapsCmdPaste; Category: @STextEditorKeymapsCatClip),
    { 대소문자 }
    (Id: TKeyCommands.UpperCase;                Name: 'UpperCase';                Caption: @STextEditorKeymapsCmdUpperCase; Category: @STextEditorKeymapsCatCase),
    (Id: TKeyCommands.LowerCase;                Name: 'LowerCase';                Caption: @STextEditorKeymapsCmdLowerCase; Category: @STextEditorKeymapsCatCase),
    (Id: TKeyCommands.AlternatingCase;          Name: 'AlternatingCase';          Caption: @STextEditorKeymapsCmdAlternatingCase; Category: @STextEditorKeymapsCatCase),
    (Id: TKeyCommands.SentenceCase;             Name: 'SentenceCase';             Caption: @STextEditorKeymapsCmdSentenceCase; Category: @STextEditorKeymapsCatCase),
    (Id: TKeyCommands.TitleCase;                Name: 'TitleCase';                Caption: @STextEditorKeymapsCmdTitleCase; Category: @STextEditorKeymapsCatCase),
    (Id: TKeyCommands.UpperCaseBlock;           Name: 'UpperCaseBlock';           Caption: @STextEditorKeymapsCmdUpperCaseBlock; Category: @STextEditorKeymapsCatCase),
    (Id: TKeyCommands.LowerCaseBlock;           Name: 'LowerCaseBlock';           Caption: @STextEditorKeymapsCmdLowerCaseBlock; Category: @STextEditorKeymapsCatCase),
    (Id: TKeyCommands.AlternatingCaseBlock;     Name: 'AlternatingCaseBlock';     Caption: @STextEditorKeymapsCmdAlternatingCaseBlock; Category: @STextEditorKeymapsCatCase),
    { 북마크 — 슬롯 1~9 는 <b>한 줄로</b> 낸다. 아홉을 풀어 적으면 사전이 뜻보다 길어진다. }
    (Id: TKeyCommands.ToggleBookmark;           Name: 'ToggleBookmark';           Caption: @STextEditorKeymapsCmdToggleBookmark; Category: @STextEditorKeymapsCatMark),
    (Id: TKeyCommands.GoToNextBookmark;         Name: 'GoToNextBookmark';         Caption: @STextEditorKeymapsCmdGoToNextBookmark; Category: @STextEditorKeymapsCatMark),
    (Id: TKeyCommands.GoToPreviousBookmark;     Name: 'GoToPreviousBookmark';     Caption: @STextEditorKeymapsCmdGoToPreviousBookmark; Category: @STextEditorKeymapsCatMark),
    { 찾기 }
    (Id: TKeyCommands.SearchNext;               Name: 'SearchNext';               Caption: @STextEditorKeymapsCmdSearchNext; Category: @STextEditorKeymapsCatFind),
    (Id: TKeyCommands.SearchPrevious;           Name: 'SearchPrevious';           Caption: @STextEditorKeymapsCmdSearchPrevious; Category: @STextEditorKeymapsCatFind),
    { 접기 }
    (Id: TKeyCommands.FoldingCollapseLine;      Name: 'FoldingCollapseLine';      Caption: @STextEditorKeymapsCmdFoldingCollapseLine; Category: @STextEditorKeymapsCatFold),
    (Id: TKeyCommands.FoldingExpandLine;        Name: 'FoldingExpandLine';        Caption: @STextEditorKeymapsCmdFoldingExpandLine; Category: @STextEditorKeymapsCatFold),
    (Id: TKeyCommands.FoldingGoToNext;          Name: 'FoldingGoToNext';          Caption: @STextEditorKeymapsCmdFoldingGoToNext; Category: @STextEditorKeymapsCatFold),
    (Id: TKeyCommands.FoldingGoToPrevious;      Name: 'FoldingGoToPrevious';      Caption: @STextEditorKeymapsCmdFoldingGoToPrevious; Category: @STextEditorKeymapsCatFold),
    { 주의: <b>번호 붙은 슬롯 열여덟을 <u>전부</u> 싣는다.</b> 셋만 싣고 말면 「비주얼 스튜디오로
      바꿨는데 Ctrl+4~9 는 여전히 북마크로 간다」가 된다 — 프리셋이 떼어 낼 수 없는 글쇠가
      남기 때문이다. 사전에 없는 명령은 <b>아무도 건드릴 수 없다</b>. }
    (Id: TKeyCommands.SetBookmark1;             Name: 'SetBookmark1';             Caption: @STextEditorKeymapsCmdSetBookmark1; Category: @STextEditorKeymapsCatMark),
    (Id: TKeyCommands.SetBookmark2;             Name: 'SetBookmark2';             Caption: @STextEditorKeymapsCmdSetBookmark2; Category: @STextEditorKeymapsCatMark),
    (Id: TKeyCommands.SetBookmark3;             Name: 'SetBookmark3';             Caption: @STextEditorKeymapsCmdSetBookmark3; Category: @STextEditorKeymapsCatMark),
    (Id: TKeyCommands.SetBookmark4;             Name: 'SetBookmark4';             Caption: @STextEditorKeymapsCmdSetBookmark4; Category: @STextEditorKeymapsCatMark),
    (Id: TKeyCommands.SetBookmark5;             Name: 'SetBookmark5';             Caption: @STextEditorKeymapsCmdSetBookmark5; Category: @STextEditorKeymapsCatMark),
    (Id: TKeyCommands.SetBookmark6;             Name: 'SetBookmark6';             Caption: @STextEditorKeymapsCmdSetBookmark6; Category: @STextEditorKeymapsCatMark),
    (Id: TKeyCommands.SetBookmark7;             Name: 'SetBookmark7';             Caption: @STextEditorKeymapsCmdSetBookmark7; Category: @STextEditorKeymapsCatMark),
    (Id: TKeyCommands.SetBookmark8;             Name: 'SetBookmark8';             Caption: @STextEditorKeymapsCmdSetBookmark8; Category: @STextEditorKeymapsCatMark),
    (Id: TKeyCommands.SetBookmark9;             Name: 'SetBookmark9';             Caption: @STextEditorKeymapsCmdSetBookmark9; Category: @STextEditorKeymapsCatMark),
    (Id: TKeyCommands.GoToBookmark1;            Name: 'GoToBookmark1';            Caption: @STextEditorKeymapsCmdGoToBookmark1; Category: @STextEditorKeymapsCatMark),
    (Id: TKeyCommands.GoToBookmark2;            Name: 'GoToBookmark2';            Caption: @STextEditorKeymapsCmdGoToBookmark2; Category: @STextEditorKeymapsCatMark),
    (Id: TKeyCommands.GoToBookmark3;            Name: 'GoToBookmark3';            Caption: @STextEditorKeymapsCmdGoToBookmark3; Category: @STextEditorKeymapsCatMark),
    (Id: TKeyCommands.GoToBookmark4;            Name: 'GoToBookmark4';            Caption: @STextEditorKeymapsCmdGoToBookmark4; Category: @STextEditorKeymapsCatMark),
    (Id: TKeyCommands.GoToBookmark5;            Name: 'GoToBookmark5';            Caption: @STextEditorKeymapsCmdGoToBookmark5; Category: @STextEditorKeymapsCatMark),
    (Id: TKeyCommands.GoToBookmark6;            Name: 'GoToBookmark6';            Caption: @STextEditorKeymapsCmdGoToBookmark6; Category: @STextEditorKeymapsCatMark),
    (Id: TKeyCommands.GoToBookmark7;            Name: 'GoToBookmark7';            Caption: @STextEditorKeymapsCmdGoToBookmark7; Category: @STextEditorKeymapsCatMark),
    (Id: TKeyCommands.GoToBookmark8;            Name: 'GoToBookmark8';            Caption: @STextEditorKeymapsCmdGoToBookmark8; Category: @STextEditorKeymapsCatMark),
    (Id: TKeyCommands.GoToBookmark9;            Name: 'GoToBookmark9';            Caption: @STextEditorKeymapsCmdGoToBookmark9; Category: @STextEditorKeymapsCatMark)
  );
{$ENDREGION}

{$REGION '단축키 글자'}
type
  TKeyNameDef = record
    Key: Word;
    Name: string;
  end;

const
  { 주의: <b>이름은 <c>TKeyCaptureEdit</c> 이 만드는 것과 <u>같아야</u> 한다.</b> 고치는 창이
      그 컨트롤로 글쇠를 잡아 글자를 만드는데, 여기서 다른 철자를 쓰면 <b>방금 잡은 글쇠를
      다시 못 읽는다</b> — 「고쳤는데 빈칸」이 된다.
    주의: <b>한 글쇠에 이름이 여럿이면 <u>앞의 것</u>으로 내보낸다</b>. 뒤엣것은 읽기 전용 별칭이라,
      손으로 적은 파일에 <c>PgUp</c> 이라고 써 있어도 읽힌다.
    주의: <c>Num</c> 붙은 것은 숫자판이다 — 젯브레인의 접기(<c>Ctrl+NumPad -</c>)가 그것을 쓴다. }
  KEY_NAMES: array[0..42] of TKeyNameDef = (
    (Key: vkLeft;     Name: 'Left'),
    (Key: vkRight;    Name: 'Right'),
    (Key: vkUp;       Name: 'Up'),
    (Key: vkDown;     Name: 'Down'),
    (Key: vkHome;     Name: 'Home'),
    (Key: vkEnd;      Name: 'End'),
    (Key: vkPrior;    Name: 'PageUp'),
    (Key: vkNext;     Name: 'PageDown'),
    (Key: vkPrior;    Name: 'PgUp'),
    (Key: vkNext;     Name: 'PgDn'),
    (Key: vkInsert;   Name: 'Ins'),
    (Key: vkDelete;   Name: 'Del'),
    (Key: vkBack;     Name: 'Backspace'),
    (Key: vkReturn;   Name: 'Enter'),
    (Key: vkTab;      Name: 'Tab'),
    (Key: vkEscape;   Name: 'Esc'),
    (Key: vkSpace;    Name: 'Space'),
    (Key: vkF1;       Name: 'F1'),
    (Key: vkF2;       Name: 'F2'),
    (Key: vkF3;       Name: 'F3'),
    (Key: vkF4;       Name: 'F4'),
    (Key: vkF5;       Name: 'F5'),
    (Key: vkF6;       Name: 'F6'),
    (Key: vkF7;       Name: 'F7'),
    (Key: vkF8;       Name: 'F8'),
    (Key: vkF9;       Name: 'F9'),
    (Key: vkF10;      Name: 'F10'),
    (Key: vkF11;      Name: 'F11'),
    (Key: vkF12;      Name: 'F12'),
    (Key: vkAdd;      Name: 'Num+'),
    (Key: vkSubtract; Name: 'Num-'),
    (Key: vkMultiply; Name: 'Num*'),
    (Key: vkDivide;   Name: 'Num/'),
    (Key: vkSemicolon; Name: ';'),
    (Key: vkSlash;     Name: '/'),
    (Key: vkTilde;     Name: '`'),
    (Key: vkLeftBracket;  Name: '['),
    (Key: vkBackslash;    Name: '\'),
    (Key: vkRightBracket; Name: ']'),
    (Key: vkQuote;        Name: ''''),
    (Key: vkComma;        Name: ','),
    (Key: vkPeriod;       Name: '.'),
    (Key: vkEqual;        Name: '=')
  );

  { 주의: <c>-</c> 는 <c>vkMinus</c> 다. 위 표에 넣으면 <c>Num-</c> 와 이름이 비슷해 헷갈리므로
    따로 둔다 — 실제로는 <c>ParseKeyName</c> 이 함께 본다. }

function ParseKeyName(const AName: string; out AKey: Word): Boolean;
begin
  AKey := 0;

  var LName := AName.Trim;

  if LName = '' then
  begin
    Exit(False);
  end;

  for var I := Low(KEY_NAMES) to High(KEY_NAMES) do
  begin
    if SameText(KEY_NAMES[I].Name, LName) then
    begin
      AKey := KEY_NAMES[I].Key;

      Exit(True);
    end;
  end;

  if LName = '-' then
  begin
    AKey := vkMinus;

    Exit(True);
  end;

  { 한 글자짜리 글쇠 — 영문자와 숫자. }
  if LName.Length = 1 then
  begin
    var LCh := UpCase(LName[1]);

    if CharInSet(LCh, ['A'..'Z', '0'..'9']) then
    begin
      AKey := Ord(LCh);

      Exit(True);
    end;
  end;

  Result := False;
end;

function KeyName(AKey: Word): string;
begin
  for var I := Low(KEY_NAMES) to High(KEY_NAMES) do
  begin
    if KEY_NAMES[I].Key = AKey then
    begin
      Exit(KEY_NAMES[I].Name);
    end;
  end;

  if AKey = vkMinus then
  begin
    Exit('-');
  end;

  if ((AKey >= Ord('A')) and (AKey <= Ord('Z'))) or ((AKey >= Ord('0')) and (AKey <= Ord('9'))) then
  begin
    Exit(Char(AKey));
  end;

  Result := '';
end;

{ 한 벌('Ctrl+Shift+L')을 푼다.
  주의: <b>앞에서부터 보조키 접두어를 떼어 낸다</b> — <c>'+'</c> 로 쪼개면 <c>Ctrl+=</c> 나
    <c>Ctrl+Num+</c> 에서 무너진다(빈 조각이 생긴다). }
function ParseOne(const AText: string; out AKey: Word; out AShift: TShiftState): Boolean;
begin
  AKey := 0;
  AShift := [];

  var LRest := AText.Trim;

  var LGoOn := True;

  while LGoOn and (LRest.Length > 5) do
  begin
    LGoOn := False;

    if StartsText('Ctrl+', LRest) then
    begin
      Include(AShift, ssCtrl);
      LRest := LRest.Substring(5);
      LGoOn := True;
    end
    else
    if StartsText('Shift+', LRest) then
    begin
      Include(AShift, ssShift);
      LRest := LRest.Substring(6);
      LGoOn := True;
    end
    else
    if StartsText('Alt+', LRest) then
    begin
      Include(AShift, ssAlt);
      LRest := LRest.Substring(4);
      LGoOn := True;
    end;
  end;

  { 위 반복은 남은 길이가 5 이하면 멈춘다 — 'Alt+A'(5자) 같은 짧은 것을 여기서 마저 본다. }
  if StartsText('Alt+', LRest) and (LRest.Length > 4) then
  begin
    Include(AShift, ssAlt);
    LRest := LRest.Substring(4);
  end;

  Result := ParseKeyName(LRest, AKey);
end;

function EditorParseShortcut(const AText: string; out AKey: Word; out AShift: TShiftState;
  out ASecondKey: Word; out ASecondShift: TShiftState): Boolean;
begin
  AKey := 0;
  AShift := [];
  ASecondKey := 0;
  ASecondShift := [];

  var LText := AText.Trim;

  if LText = '' then
  begin
    Exit(False);
  end;

  { 두 벌 조합 — 쉼표 <b>다음에 빈칸</b>이 오는 자리에서만 가른다. 그래야 쉼표 자체를
    글쇠로 쓰는 'Ctrl+,, Ctrl+.' 도 제대로 갈린다. }
  var LSep := LText.IndexOf(', ');

  if LSep > 0 then
  begin
    if not ParseOne(LText.Substring(0, LSep), AKey, AShift) then
    begin
      Exit(False);
    end;

    Result := ParseOne(LText.Substring(LSep + 2), ASecondKey, ASecondShift);

    Exit;
  end;

  Result := ParseOne(LText, AKey, AShift);
end;

function OneText(AKey: Word; AShift: TShiftState): string;
begin
  Result := '';

  var LName := KeyName(AKey);

  if LName = '' then
  begin
    Exit;
  end;

  { 주의: 차례를 고정한다 — Ctrl · Shift · Alt. 같은 조합이 파일마다 다른 글자로 적히면
    사람이 비교할 수 없고, 겹침 검사도 글자 비교로는 못 한다. }
  if ssCtrl in AShift then
  begin
    Result := Result + 'Ctrl+';
  end;

  if ssShift in AShift then
  begin
    Result := Result + 'Shift+';
  end;

  if ssAlt in AShift then
  begin
    Result := Result + 'Alt+';
  end;

  Result := Result + LName;
end;

function EditorShortcutText(AKey: Word; AShift: TShiftState;
  ASecondKey: Word; ASecondShift: TShiftState): string;
begin
  Result := OneText(AKey, AShift);

  if (Result <> '') and (ASecondKey <> 0) then
  begin
    var LSecond := OneText(ASecondKey, ASecondShift);

    if LSecond <> '' then
    begin
      Result := Result + ', ' + LSecond;
    end;
  end;
end;
{$ENDREGION}

{$REGION '명령 사전 조회'}
function EditorCommandCatalog: TEditorCommandInfos;
begin
  SetLength(Result, Length(COMMAND_DEFS));

  for var I := Low(COMMAND_DEFS) to High(COMMAND_DEFS) do
  begin
    Result[I].Id := COMMAND_DEFS[I].Id;
    Result[I].Name := COMMAND_DEFS[I].Name;
    Result[I].Caption := SRes(COMMAND_DEFS[I].Caption);
    Result[I].Category := SRes(COMMAND_DEFS[I].Category);
  end;
end;

function EditorCommandId(const AName: string): Integer;
begin
  for var I := Low(COMMAND_DEFS) to High(COMMAND_DEFS) do
  begin
    if SameText(COMMAND_DEFS[I].Name, AName) then
    begin
      Exit(COMMAND_DEFS[I].Id);
    end;
  end;

  Result := -1;
end;

function EditorCommandName(AId: Integer): string;
begin
  for var I := Low(COMMAND_DEFS) to High(COMMAND_DEFS) do
  begin
    if COMMAND_DEFS[I].Id = AId then
    begin
      Exit(COMMAND_DEFS[I].Name);
    end;
  end;

  Result := '';
end;

function EditorCommandCaption(AId: Integer): string;
begin
  for var I := Low(COMMAND_DEFS) to High(COMMAND_DEFS) do
  begin
    if COMMAND_DEFS[I].Id = AId then
    begin
      Exit(SRes(COMMAND_DEFS[I].Caption));
    end;
  end;

  Result := '';
end;
{$ENDREGION}

{$REGION '파일 읽기'}
function LocateDir: string;

  function Probe(const APath: string): string;
  begin
    Result := '';

    if (APath <> '') and TDirectory.Exists(APath) then
    begin
      Result := APath;
    end;
  end;

begin
  var LExeDir := ExtractFilePath(ParamStr(0));

  Result := Probe(TPath.Combine(LExeDir, KEYMAP_DIR_NAME));

  { 소스 트리에서 곧바로 돌릴 때의 자리 — 배포 전 시험에서만 쓰인다. }
  if Result = '' then
  begin
    Result := Probe(TPath.Combine(LExeDir, '..\..\' + KEYMAP_DIR_NAME));
  end;

  if Result = '' then
  begin
    { 못 찾았어도 <b>어디를 봤는지</b>는 남긴다. }
    Result := TPath.Combine(LExeDir, KEYMAP_DIR_NAME);
  end;
end;

{ 한 파일을 읽는다. 못 읽으면 nil — 자료 파일은 손으로 고치는 것이라 하나가 깨졌다고
  나머지까지 못 쓰게 하지 않는다. }
function LoadFile(const APath: string): TKeymapFile;
begin
  Result := nil;

  var LRoot := TJsonHelper.TryParseObj(TFile.ReadAllText(APath, TEncoding.UTF8));

  if not Assigned(LRoot) then
  begin
    Exit;
  end;

  try
    var LName := LRoot.Str('name', '');

    if LName = '' then
    begin
      { 이름이 없으면 파일 이름을 쓴다 — 새 프리셋을 넣는 쪽이 한 줄이라도 덜 적게 한다. }
      LName := TPath.GetFileNameWithoutExtension(APath);
    end;

    Result := TKeymapFile.Create;
    Result.Info.Name := LName;
    Result.Info.DisplayName := LRoot.Str('displayName', LName);
    Result.Info.Description := LRoot.Str('description', '');
    Result.Info.FileName := APath;
    Result.Inherits := LRoot.Str('inherit', '');

    var LList := TList<TKeymapBinding>.Create;
    var LOff := TList<Integer>.Create;
    try
      var LArr := LRoot.PathArr('bindings');

      if Assigned(LArr) then
      begin
        for var I := 0 to LArr.Count - 1 do
        begin
          var LItem := LArr.O[I];

          var LCmdId := EditorCommandId(LItem.Str('command', ''));

          if LCmdId < 0 then
          begin
            Continue;
          end;

          { 주의: <b><c>keys</c> 는 그 명령이 답하는 <u>글쇠 전부</u>다.</b> 하나만 적으면 그 하나로
            바뀌고, 배열로 적으면 그 목록이 통째로 그 명령의 글쇠가 된다.
            주의: <b>배열이 필요한 까닭</b>: 볼랜드는 <c>Ctrl+S</c> 를 왼쪽으로 쓰면서 <b>화살표도
            그대로</b> 둔다. 「바꾸기」만 있으면 그런 배치를 적을 수 없고, 「더하기」만 있으면
            거꾸로 <c>Ctrl+C</c> 를 복사에서 떼어 낼 수 없다 — 목록으로 적으면 둘 다 된다. }
          var LKeyList: TArray<string> := nil;

          var LArr2 := LItem.PathArr('keys');

          if Assigned(LArr2) then
          begin
            for var K := 0 to LArr2.Count - 1 do
            begin
              LKeyList := LKeyList + [LArr2.S[K]];
            end;
          end
          else
          begin
            LKeyList := [LItem.Str('keys', '')];
          end;

          { 주의: <b>먼저 떼어 낸다</b> — 목록이 비었으면 그것이 곧 「글쇠 없음」이고, 비지 않았어도
            <b>옛 글쇠는 목록에 없는 한 사라져야</b> 한다. }
          LOff.Add(LCmdId);

          for var LKeys in LKeyList do
          begin
            if LKeys.Trim = '' then
            begin
              Continue;
            end;

            var LBind: TKeymapBinding;
            LBind.CommandId := LCmdId;

            if not EditorParseShortcut(LKeys, LBind.Key, LBind.Shift,
              LBind.SecondKey, LBind.SecondShift) then
            begin
              Continue;
            end;

            LList.Add(LBind);
          end;
        end;
      end;

      Result.Bindings := LList.ToArray;
      Result.Unbind := LOff.ToArray;
    finally
      LOff.Free;
      LList.Free;
    end;
  finally
    LRoot.Free;
  end;
end;

{ 코드가 가진 기본 배치를 <c>default</c> 라는 이름으로 짓는다 — 파일이 없어도 목록이 비지 않게.
  주의: <b>글쇠는 여기 적지 않는다</b>: <c>TTextEditorKeyCommands.ResetDefaults</c> 가 이미 갖고 있고,
  두 벌로 두면 언젠가 갈린다. 이것은 <b>이름표</b>일 뿐이다. }
function MakeBuiltinDefault: TKeymapFile;
begin
  Result := TKeymapFile.Create;
  Result.Info.Name := DEFAULT_KEYMAP;
  Result.Info.DisplayName := SRes(@STextEditorKeymapsDisplayName);
  Result.Info.Description := SRes(@STextEditorKeymapsInfoDescription);
end;

procedure LoadAll;
begin
  if Assigned(GFiles) then
  begin
    GFiles.Clear;
  end
  else
  begin
    GFiles := TObjectList<TKeymapFile>.Create(True);
  end;

  if GDir = '' then
  begin
    GDir := LocateDir;
  end;

  if TDirectory.Exists(GDir) then
  begin
    for var LPath in TDirectory.GetFiles(GDir, '*.json') do
    begin
      var LFile := LoadFile(LPath);

      if Assigned(LFile) then
      begin
        GFiles.Add(LFile);
      end;
    end;
  end;

  { 파일에 <c>default</c> 가 없으면 내장 이름표를 세운다. }
  var LHasDefault := False;

  for var LFile in GFiles do
  begin
    if SameText(LFile.Info.Name, DEFAULT_KEYMAP) then
    begin
      LHasDefault := True;

      Break;
    end;
  end;

  if not LHasDefault then
  begin
    GFiles.Insert(0, MakeBuiltinDefault);
  end;

  GReady := True;
end;

procedure EnsureReady;
begin
  if not GReady then
  begin
    LoadAll;
  end;
end;

function FindFile(const AName: string): TKeymapFile;
begin
  EnsureReady;

  Result := nil;

  for var LFile in GFiles do
  begin
    if SameText(LFile.Info.Name, AName) then
    begin
      Exit(LFile);
    end;
  end;
end;
{$ENDREGION}

{$REGION '공개 — 키맵'}
function EditorKeymapDir: string;
begin
  if GDir = '' then
  begin
    GDir := LocateDir;
  end;

  Result := GDir;
end;

procedure EditorKeymapSetDir(const AValue: string);
begin
  GDir := AValue;
  GReady := False;
end;

function EditorKeymapList: TEditorKeymapInfos;
begin
  EnsureReady;

  SetLength(Result, GFiles.Count);

  for var I := 0 to GFiles.Count - 1 do
  begin
    Result[I] := GFiles[I].Info;
  end;
end;

function EditorKeymapExists(const AName: string): Boolean;
begin
  Result := Assigned(FindFile(AName));
end;

{ 한 프리셋의 항목을 <b>물려받은 것부터</b> 표에 얹는다. 물림이 도는 것(A→B→A)을 막으려고
  깊이를 센다 — 자료 파일이라 그런 실수가 실제로 들어온다. }
procedure ApplyFile(AKeyCommands: TTextEditorKeyCommands; AFile: TKeymapFile; ADepth: Integer);
begin
  if not Assigned(AFile) or (ADepth > 8) then
  begin
    Exit;
  end;

  if AFile.Inherits <> '' then
  begin
    ApplyFile(AKeyCommands, FindFile(AFile.Inherits), ADepth + 1);
  end;

  { 떼어 낼 것을 먼저 지운다 — 뒤에 지우면 이 프리셋이 방금 얹은 것까지 함께 날아간다. }
  for var LId in AFile.Unbind do
  begin
    var LIndex := AKeyCommands.FindCommand(LId);

    while LIndex >= 0 do
    begin
      AKeyCommands.Delete(LIndex);

      LIndex := AKeyCommands.FindCommand(LId);
    end;
  end;

  { 주의: 옛 글쇠는 위의 <c>Unbind</c> 가 이미 떼어 냈다(읽을 때 명령마다 한 번 넣어 둔다) —
    여기서 또 떼면 <b>한 명령에 글쇠 둘</b>인 항목의 뒤엣것이 앞엣것을 지운다. }
  for var LBind in AFile.Bindings do
  begin
    var LItem := AKeyCommands.NewItem;
    LItem.Command := LBind.CommandId;
    LItem.Key := LBind.Key;
    LItem.ShiftState := LBind.Shift;
    LItem.SecondaryKey := LBind.SecondKey;
    LItem.SecondaryShiftState := LBind.SecondShift;
  end;
end;

procedure ApplyOverrides(AKeyCommands: TTextEditorKeyCommands);
begin
  if not Assigned(GOverrides) or (GOverrides.Count = 0) then
  begin
    Exit;
  end;

  for var LPair in GOverrides do
  begin
    var LKey: Word := 0;
    var LShift: TShiftState := [];
    var LKey2: Word := 0;
    var LShift2: TShiftState := [];

    { <c>'none'</c> 은 <b>떼어 내라</b>는 뜻이다 — 글자를 풀지 않고 지우기만 한다. }
    var LOff := SameText(LPair.Value, KEYMAP_NONE);

    if not LOff and not EditorParseShortcut(LPair.Value, LKey, LShift, LKey2, LShift2) then
    begin
      Continue;
    end;

    var LIndex := AKeyCommands.FindCommand(LPair.Key);

    while LIndex >= 0 do
    begin
      AKeyCommands.Delete(LIndex);

      LIndex := AKeyCommands.FindCommand(LPair.Key);
    end;

    if LOff then
    begin
      Continue;
    end;

    var LItem := AKeyCommands.NewItem;
    LItem.Command := LPair.Key;
    LItem.Key := LKey;
    LItem.ShiftState := LShift;
    LItem.SecondaryKey := LKey2;
    LItem.SecondaryShiftState := LShift2;
  end;
end;

function EditorKeymapApply(AKeyCommands: TTextEditorKeyCommands; const AName: string;
  AApplyOverrides: Boolean): Boolean;
begin
  Result := False;

  if not Assigned(AKeyCommands) then
  begin
    Exit;
  end;

  var LName := AName;

  if LName = '' then
  begin
    LName := DEFAULT_KEYMAP;
  end;

  var LFile := FindFile(LName);

  Result := Assigned(LFile);

  { 주의: <b>늘 기본 배치에서 시작한다.</b> 프리셋은 <b>차이만</b> 적으므로, 표가 비어 있으면
    적지 않은 명령이 통째로 글쇠를 잃는다(방향키까지 죽는다). }
  AKeyCommands.ResetDefaults;

  ApplyFile(AKeyCommands, LFile, 0);

  if AApplyOverrides then
  begin
    ApplyOverrides(AKeyCommands);
  end;
end;

function EditorKeymapClashes(AKeyCommands: TTextEditorKeyCommands;
  const AHostKeys: TEditorHostKeys): TEditorKeyClashes;
begin
  Result := nil;

  if not Assigned(AKeyCommands) then
  begin
    Exit;
  end;

  for var LHost in AHostKeys do
  begin
    if LHost.Key = 0 then
    begin
      Continue;
    end;

    { 주의: <c>IsBound</c> 라야 한다 — <c>FindKeyCode</c> 는 <c>SecondaryKey = 0</c> 인 항목만 보므로
      <c>Ctrl+K, Ctrl+C</c> 의 <c>Ctrl+K</c> 를 「모르는 글쇠」라고 답한다(그쪽 주석 참조). }
    if not AKeyCommands.IsBound(LHost.Key, LHost.Shift) then
    begin
      Continue;
    end;

    { 한 벌짜리면 어느 명령인지까지 말할 수 있다. 두 벌의 첫 벌이면 <c>-1</c> 이다. }
    var LCommand := -1;
    var LAt := AKeyCommands.FindKeyCode(LHost.Key, LHost.Shift);

    if LAt >= 0 then
    begin
      LCommand := AKeyCommands[LAt].Command;
    end;

    { 주의: <b>같은 일이면 겹친 것이 아니다</b> — 「실행 취소 Ctrl+Z」는 메뉴에도 표에도 있는
      것이 정상이다(<see cref="TEditorHostKey.Mirrors"/>). }
    if (LCommand >= 0) and (LHost.Mirrors <> 0) and (LCommand = LHost.Mirrors) then
    begin
      Continue;
    end;

    var LClash: TEditorKeyClash;

    if LHost.Grabs then
    begin
      LClash.Kind := eckShadowed;
    end
    else
    begin
      LClash.Kind := eckMislabeled;
    end;

    LClash.Text := EditorShortcutText(LHost.Key, LHost.Shift);
    LClash.HostCaption := LHost.Caption;
    LClash.EditorCommand := LCommand;
    LClash.EditorCaption := '';

    if LCommand >= 0 then
    begin
      LClash.EditorCaption := EditorCommandCaption(LCommand);
    end;

    Result := Result + [LClash];
  end;
end;

function EditorKeymapClashCount(const AKeymapName: string;
  const AHostKeys: TEditorHostKeys): Integer;
begin
  var LProbe := TTextEditorKeyCommands.Create(nil);
  try
    EditorKeymapApply(LProbe, AKeymapName);

    Result := Length(EditorKeymapClashes(LProbe, AHostKeys));
  finally
    LProbe.Free;
  end;
end;
{$ENDREGION}

{$REGION '공개 — 사용자 재정의'}
procedure EnsureOverrides;
begin
  if not Assigned(GOverrides) then
  begin
    GOverrides := TDictionary<Integer, string>.Create;
  end;
end;

function EditorKeymapSetOverride(AId: Integer; const AText: string): Boolean;
begin
  EnsureOverrides;

  if AText.Trim = '' then
  begin
    GOverrides.Remove(AId);

    Exit(True);
  end;

  if SameText(AText.Trim, KEYMAP_NONE) then
  begin
    GOverrides.AddOrSetValue(AId, KEYMAP_NONE);

    Exit(True);
  end;

  var LKey: Word;
  var LShift: TShiftState;
  var LKey2: Word;
  var LShift2: TShiftState;

  Result := EditorParseShortcut(AText, LKey, LShift, LKey2, LShift2);

  if Result then
  begin
    { 들어온 글자를 그대로 담지 않고 <b>다시 지어</b> 담는다 — 'ctrl+l' 과 'Ctrl+L' 이
      설정 파일에 섞이면 사람이 볼 때 서로 다른 값으로 읽힌다. }
    GOverrides.AddOrSetValue(AId, EditorShortcutText(LKey, LShift, LKey2, LShift2));
  end;
end;

function EditorKeymapOverride(AId: Integer): string;
begin
  Result := '';

  if Assigned(GOverrides) then
  begin
    GOverrides.TryGetValue(AId, Result);
  end;
end;

procedure EditorKeymapClearOverrides;
begin
  if Assigned(GOverrides) then
  begin
    GOverrides.Clear;
  end;
end;

function EditorKeymapOverrideText: string;
begin
  Result := '';

  if not Assigned(GOverrides) or (GOverrides.Count = 0) then
  begin
    Exit;
  end;

  var LBuilder := TStringBuilder.Create;
  try
    for var LPair in GOverrides do
    begin
      var LName := EditorCommandName(LPair.Key);

      if LName = '' then
      begin
        Continue;
      end;

      if LBuilder.Length > 0 then
      begin
        LBuilder.Append(OVERRIDE_SEP);
      end;

      LBuilder.Append(LName).Append('=').Append(LPair.Value);
    end;

    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;
end;

procedure EditorKeymapSetOverrideText(const AValue: string);
begin
  EnsureOverrides;
  GOverrides.Clear;

  if AValue = '' then
  begin
    Exit;
  end;

  for var LLine in AValue.Split([OVERRIDE_SEP, #13]) do
  begin
    var LText := LLine.Trim;

    if LText = '' then
    begin
      Continue;
    end;

    var LEq := LText.IndexOf('=');

    if LEq <= 0 then
    begin
      Continue;
    end;

    var LId := EditorCommandId(LText.Substring(0, LEq));

    if LId < 0 then
    begin
      Continue;
    end;

    EditorKeymapSetOverride(LId, LText.Substring(LEq + 1));
  end;
end;
{$ENDREGION}

var
  KeymapsResStrings: array[0..112] of TResStringItem;

initialization
  KeymapsResStrings[0].Res := @STextEditorKeymapsDisplayName; KeymapsResStrings[0].Name := 'STextEditorKeymapsDisplayName';
  KeymapsResStrings[1].Res := @STextEditorKeymapsInfoDescription; KeymapsResStrings[1].Name := 'STextEditorKeymapsInfoDescription';
  KeymapsResStrings[2].Res := @STextEditorKeymapsCatMove; KeymapsResStrings[2].Name := 'STextEditorKeymapsCatMove';
  KeymapsResStrings[3].Res := @STextEditorKeymapsCatSelect; KeymapsResStrings[3].Name := 'STextEditorKeymapsCatSelect';
  KeymapsResStrings[4].Res := @STextEditorKeymapsCatScroll; KeymapsResStrings[4].Name := 'STextEditorKeymapsCatScroll';
  KeymapsResStrings[5].Res := @STextEditorKeymapsCatEdit; KeymapsResStrings[5].Name := 'STextEditorKeymapsCatEdit';
  KeymapsResStrings[6].Res := @STextEditorKeymapsCatDelete; KeymapsResStrings[6].Name := 'STextEditorKeymapsCatDelete';
  KeymapsResStrings[7].Res := @STextEditorKeymapsCatIndent; KeymapsResStrings[7].Name := 'STextEditorKeymapsCatIndent';
  KeymapsResStrings[8].Res := @STextEditorKeymapsCatClip; KeymapsResStrings[8].Name := 'STextEditorKeymapsCatClip';
  KeymapsResStrings[9].Res := @STextEditorKeymapsCatCase; KeymapsResStrings[9].Name := 'STextEditorKeymapsCatCase';
  KeymapsResStrings[10].Res := @STextEditorKeymapsCatMark; KeymapsResStrings[10].Name := 'STextEditorKeymapsCatMark';
  KeymapsResStrings[11].Res := @STextEditorKeymapsCatFind; KeymapsResStrings[11].Name := 'STextEditorKeymapsCatFind';
  KeymapsResStrings[12].Res := @STextEditorKeymapsCatFold; KeymapsResStrings[12].Name := 'STextEditorKeymapsCatFold';
  KeymapsResStrings[13].Res := @STextEditorKeymapsCatMode; KeymapsResStrings[13].Name := 'STextEditorKeymapsCatMode';
  KeymapsResStrings[14].Res := @STextEditorKeymapsCmdLeft; KeymapsResStrings[14].Name := 'STextEditorKeymapsCmdLeft';
  KeymapsResStrings[15].Res := @STextEditorKeymapsCmdRight; KeymapsResStrings[15].Name := 'STextEditorKeymapsCmdRight';
  KeymapsResStrings[16].Res := @STextEditorKeymapsCmdUp; KeymapsResStrings[16].Name := 'STextEditorKeymapsCmdUp';
  KeymapsResStrings[17].Res := @STextEditorKeymapsCmdDown; KeymapsResStrings[17].Name := 'STextEditorKeymapsCmdDown';
  KeymapsResStrings[18].Res := @STextEditorKeymapsCmdWordLeft; KeymapsResStrings[18].Name := 'STextEditorKeymapsCmdWordLeft';
  KeymapsResStrings[19].Res := @STextEditorKeymapsCmdWordRight; KeymapsResStrings[19].Name := 'STextEditorKeymapsCmdWordRight';
  KeymapsResStrings[20].Res := @STextEditorKeymapsCmdLineBegin; KeymapsResStrings[20].Name := 'STextEditorKeymapsCmdLineBegin';
  KeymapsResStrings[21].Res := @STextEditorKeymapsCmdLineEnd; KeymapsResStrings[21].Name := 'STextEditorKeymapsCmdLineEnd';
  KeymapsResStrings[22].Res := @STextEditorKeymapsCmdPageUp; KeymapsResStrings[22].Name := 'STextEditorKeymapsCmdPageUp';
  KeymapsResStrings[23].Res := @STextEditorKeymapsCmdPageDown; KeymapsResStrings[23].Name := 'STextEditorKeymapsCmdPageDown';
  KeymapsResStrings[24].Res := @STextEditorKeymapsCmdPageTop; KeymapsResStrings[24].Name := 'STextEditorKeymapsCmdPageTop';
  KeymapsResStrings[25].Res := @STextEditorKeymapsCmdPageBottom; KeymapsResStrings[25].Name := 'STextEditorKeymapsCmdPageBottom';
  KeymapsResStrings[26].Res := @STextEditorKeymapsCmdEditorTop; KeymapsResStrings[26].Name := 'STextEditorKeymapsCmdEditorTop';
  KeymapsResStrings[27].Res := @STextEditorKeymapsCmdEditorBottom; KeymapsResStrings[27].Name := 'STextEditorKeymapsCmdEditorBottom';
  KeymapsResStrings[28].Res := @STextEditorKeymapsCmdGoToMatchingPair; KeymapsResStrings[28].Name := 'STextEditorKeymapsCmdGoToMatchingPair';
  KeymapsResStrings[29].Res := @STextEditorKeymapsCmdSelectionLeft; KeymapsResStrings[29].Name := 'STextEditorKeymapsCmdSelectionLeft';
  KeymapsResStrings[30].Res := @STextEditorKeymapsCmdSelectionRight; KeymapsResStrings[30].Name := 'STextEditorKeymapsCmdSelectionRight';
  KeymapsResStrings[31].Res := @STextEditorKeymapsCmdSelectionUp; KeymapsResStrings[31].Name := 'STextEditorKeymapsCmdSelectionUp';
  KeymapsResStrings[32].Res := @STextEditorKeymapsCmdSelectionDown; KeymapsResStrings[32].Name := 'STextEditorKeymapsCmdSelectionDown';
  KeymapsResStrings[33].Res := @STextEditorKeymapsCmdSelectionWordLeft; KeymapsResStrings[33].Name := 'STextEditorKeymapsCmdSelectionWordLeft';
  KeymapsResStrings[34].Res := @STextEditorKeymapsCmdSelectionWordRight; KeymapsResStrings[34].Name := 'STextEditorKeymapsCmdSelectionWordRight';
  KeymapsResStrings[35].Res := @STextEditorKeymapsCmdSelectionLineBegin; KeymapsResStrings[35].Name := 'STextEditorKeymapsCmdSelectionLineBegin';
  KeymapsResStrings[36].Res := @STextEditorKeymapsCmdSelectionLineEnd; KeymapsResStrings[36].Name := 'STextEditorKeymapsCmdSelectionLineEnd';
  KeymapsResStrings[37].Res := @STextEditorKeymapsCmdSelectionPageUp; KeymapsResStrings[37].Name := 'STextEditorKeymapsCmdSelectionPageUp';
  KeymapsResStrings[38].Res := @STextEditorKeymapsCmdSelectionPageDown; KeymapsResStrings[38].Name := 'STextEditorKeymapsCmdSelectionPageDown';
  KeymapsResStrings[39].Res := @STextEditorKeymapsCmdSelectionPageTop; KeymapsResStrings[39].Name := 'STextEditorKeymapsCmdSelectionPageTop';
  KeymapsResStrings[40].Res := @STextEditorKeymapsCmdSelectionPageBottom; KeymapsResStrings[40].Name := 'STextEditorKeymapsCmdSelectionPageBottom';
  KeymapsResStrings[41].Res := @STextEditorKeymapsCmdSelectionEditorTop; KeymapsResStrings[41].Name := 'STextEditorKeymapsCmdSelectionEditorTop';
  KeymapsResStrings[42].Res := @STextEditorKeymapsCmdSelectionEditorBottom; KeymapsResStrings[42].Name := 'STextEditorKeymapsCmdSelectionEditorBottom';
  KeymapsResStrings[43].Res := @STextEditorKeymapsCmdSelectionWord; KeymapsResStrings[43].Name := 'STextEditorKeymapsCmdSelectionWord';
  KeymapsResStrings[44].Res := @STextEditorKeymapsCmdSelectAll; KeymapsResStrings[44].Name := 'STextEditorKeymapsCmdSelectAll';
  KeymapsResStrings[45].Res := @STextEditorKeymapsCmdScrollUp; KeymapsResStrings[45].Name := 'STextEditorKeymapsCmdScrollUp';
  KeymapsResStrings[46].Res := @STextEditorKeymapsCmdScrollDown; KeymapsResStrings[46].Name := 'STextEditorKeymapsCmdScrollDown';
  KeymapsResStrings[47].Res := @STextEditorKeymapsCmdScrollLeft; KeymapsResStrings[47].Name := 'STextEditorKeymapsCmdScrollLeft';
  KeymapsResStrings[48].Res := @STextEditorKeymapsCmdScrollRight; KeymapsResStrings[48].Name := 'STextEditorKeymapsCmdScrollRight';
  KeymapsResStrings[49].Res := @STextEditorKeymapsCmdToggleMode; KeymapsResStrings[49].Name := 'STextEditorKeymapsCmdToggleMode';
  KeymapsResStrings[50].Res := @STextEditorKeymapsCmdInsertMode; KeymapsResStrings[50].Name := 'STextEditorKeymapsCmdInsertMode';
  KeymapsResStrings[51].Res := @STextEditorKeymapsCmdOverwriteMode; KeymapsResStrings[51].Name := 'STextEditorKeymapsCmdOverwriteMode';
  KeymapsResStrings[52].Res := @STextEditorKeymapsCmdBackspace; KeymapsResStrings[52].Name := 'STextEditorKeymapsCmdBackspace';
  KeymapsResStrings[53].Res := @STextEditorKeymapsCmdDeleteChar; KeymapsResStrings[53].Name := 'STextEditorKeymapsCmdDeleteChar';
  KeymapsResStrings[54].Res := @STextEditorKeymapsCmdDeleteWord; KeymapsResStrings[54].Name := 'STextEditorKeymapsCmdDeleteWord';
  KeymapsResStrings[55].Res := @STextEditorKeymapsCmdDeleteWordBackward; KeymapsResStrings[55].Name := 'STextEditorKeymapsCmdDeleteWordBackward';
  KeymapsResStrings[56].Res := @STextEditorKeymapsCmdDeleteWordForward; KeymapsResStrings[56].Name := 'STextEditorKeymapsCmdDeleteWordForward';
  KeymapsResStrings[57].Res := @STextEditorKeymapsCmdDeleteBeginningOfLine; KeymapsResStrings[57].Name := 'STextEditorKeymapsCmdDeleteBeginningOfLine';
  KeymapsResStrings[58].Res := @STextEditorKeymapsCmdDeleteEndOfLine; KeymapsResStrings[58].Name := 'STextEditorKeymapsCmdDeleteEndOfLine';
  KeymapsResStrings[59].Res := @STextEditorKeymapsCmdDeleteLine; KeymapsResStrings[59].Name := 'STextEditorKeymapsCmdDeleteLine';
  KeymapsResStrings[60].Res := @STextEditorKeymapsCmdDeleteWhitespaceBackward; KeymapsResStrings[60].Name := 'STextEditorKeymapsCmdDeleteWhitespaceBackward';
  KeymapsResStrings[61].Res := @STextEditorKeymapsCmdDeleteWhitespaceForward; KeymapsResStrings[61].Name := 'STextEditorKeymapsCmdDeleteWhitespaceForward';
  KeymapsResStrings[62].Res := @STextEditorKeymapsCmdClear; KeymapsResStrings[62].Name := 'STextEditorKeymapsCmdClear';
  KeymapsResStrings[63].Res := @STextEditorKeymapsCmdLineBreak; KeymapsResStrings[63].Name := 'STextEditorKeymapsCmdLineBreak';
  KeymapsResStrings[64].Res := @STextEditorKeymapsCmdInsertLine; KeymapsResStrings[64].Name := 'STextEditorKeymapsCmdInsertLine';
  KeymapsResStrings[65].Res := @STextEditorKeymapsCmdMoveLinesUp; KeymapsResStrings[65].Name := 'STextEditorKeymapsCmdMoveLinesUp';
  KeymapsResStrings[66].Res := @STextEditorKeymapsCmdMoveLinesDown; KeymapsResStrings[66].Name := 'STextEditorKeymapsCmdMoveLinesDown';
  KeymapsResStrings[67].Res := @STextEditorKeymapsCmdLineComment; KeymapsResStrings[67].Name := 'STextEditorKeymapsCmdLineComment';
  KeymapsResStrings[68].Res := @STextEditorKeymapsCmdBlockComment; KeymapsResStrings[68].Name := 'STextEditorKeymapsCmdBlockComment';
  KeymapsResStrings[69].Res := @STextEditorKeymapsCmdTab; KeymapsResStrings[69].Name := 'STextEditorKeymapsCmdTab';
  KeymapsResStrings[70].Res := @STextEditorKeymapsCmdShiftTab; KeymapsResStrings[70].Name := 'STextEditorKeymapsCmdShiftTab';
  KeymapsResStrings[71].Res := @STextEditorKeymapsCmdBlockIndent; KeymapsResStrings[71].Name := 'STextEditorKeymapsCmdBlockIndent';
  KeymapsResStrings[72].Res := @STextEditorKeymapsCmdBlockUnindent; KeymapsResStrings[72].Name := 'STextEditorKeymapsCmdBlockUnindent';
  KeymapsResStrings[73].Res := @STextEditorKeymapsCmdUndo; KeymapsResStrings[73].Name := 'STextEditorKeymapsCmdUndo';
  KeymapsResStrings[74].Res := @STextEditorKeymapsCmdRedo; KeymapsResStrings[74].Name := 'STextEditorKeymapsCmdRedo';
  KeymapsResStrings[75].Res := @STextEditorKeymapsCmdCut; KeymapsResStrings[75].Name := 'STextEditorKeymapsCmdCut';
  KeymapsResStrings[76].Res := @STextEditorKeymapsCmdCopy; KeymapsResStrings[76].Name := 'STextEditorKeymapsCmdCopy';
  KeymapsResStrings[77].Res := @STextEditorKeymapsCmdPaste; KeymapsResStrings[77].Name := 'STextEditorKeymapsCmdPaste';
  KeymapsResStrings[78].Res := @STextEditorKeymapsCmdUpperCase; KeymapsResStrings[78].Name := 'STextEditorKeymapsCmdUpperCase';
  KeymapsResStrings[79].Res := @STextEditorKeymapsCmdLowerCase; KeymapsResStrings[79].Name := 'STextEditorKeymapsCmdLowerCase';
  KeymapsResStrings[80].Res := @STextEditorKeymapsCmdAlternatingCase; KeymapsResStrings[80].Name := 'STextEditorKeymapsCmdAlternatingCase';
  KeymapsResStrings[81].Res := @STextEditorKeymapsCmdSentenceCase; KeymapsResStrings[81].Name := 'STextEditorKeymapsCmdSentenceCase';
  KeymapsResStrings[82].Res := @STextEditorKeymapsCmdTitleCase; KeymapsResStrings[82].Name := 'STextEditorKeymapsCmdTitleCase';
  KeymapsResStrings[83].Res := @STextEditorKeymapsCmdUpperCaseBlock; KeymapsResStrings[83].Name := 'STextEditorKeymapsCmdUpperCaseBlock';
  KeymapsResStrings[84].Res := @STextEditorKeymapsCmdLowerCaseBlock; KeymapsResStrings[84].Name := 'STextEditorKeymapsCmdLowerCaseBlock';
  KeymapsResStrings[85].Res := @STextEditorKeymapsCmdAlternatingCaseBlock; KeymapsResStrings[85].Name := 'STextEditorKeymapsCmdAlternatingCaseBlock';
  KeymapsResStrings[86].Res := @STextEditorKeymapsCmdToggleBookmark; KeymapsResStrings[86].Name := 'STextEditorKeymapsCmdToggleBookmark';
  KeymapsResStrings[87].Res := @STextEditorKeymapsCmdGoToNextBookmark; KeymapsResStrings[87].Name := 'STextEditorKeymapsCmdGoToNextBookmark';
  KeymapsResStrings[88].Res := @STextEditorKeymapsCmdGoToPreviousBookmark; KeymapsResStrings[88].Name := 'STextEditorKeymapsCmdGoToPreviousBookmark';
  KeymapsResStrings[89].Res := @STextEditorKeymapsCmdSearchNext; KeymapsResStrings[89].Name := 'STextEditorKeymapsCmdSearchNext';
  KeymapsResStrings[90].Res := @STextEditorKeymapsCmdSearchPrevious; KeymapsResStrings[90].Name := 'STextEditorKeymapsCmdSearchPrevious';
  KeymapsResStrings[91].Res := @STextEditorKeymapsCmdFoldingCollapseLine; KeymapsResStrings[91].Name := 'STextEditorKeymapsCmdFoldingCollapseLine';
  KeymapsResStrings[92].Res := @STextEditorKeymapsCmdFoldingExpandLine; KeymapsResStrings[92].Name := 'STextEditorKeymapsCmdFoldingExpandLine';
  KeymapsResStrings[93].Res := @STextEditorKeymapsCmdFoldingGoToNext; KeymapsResStrings[93].Name := 'STextEditorKeymapsCmdFoldingGoToNext';
  KeymapsResStrings[94].Res := @STextEditorKeymapsCmdFoldingGoToPrevious; KeymapsResStrings[94].Name := 'STextEditorKeymapsCmdFoldingGoToPrevious';
  KeymapsResStrings[95].Res := @STextEditorKeymapsCmdSetBookmark1; KeymapsResStrings[95].Name := 'STextEditorKeymapsCmdSetBookmark1';
  KeymapsResStrings[96].Res := @STextEditorKeymapsCmdSetBookmark2; KeymapsResStrings[96].Name := 'STextEditorKeymapsCmdSetBookmark2';
  KeymapsResStrings[97].Res := @STextEditorKeymapsCmdSetBookmark3; KeymapsResStrings[97].Name := 'STextEditorKeymapsCmdSetBookmark3';
  KeymapsResStrings[98].Res := @STextEditorKeymapsCmdSetBookmark4; KeymapsResStrings[98].Name := 'STextEditorKeymapsCmdSetBookmark4';
  KeymapsResStrings[99].Res := @STextEditorKeymapsCmdSetBookmark5; KeymapsResStrings[99].Name := 'STextEditorKeymapsCmdSetBookmark5';
  KeymapsResStrings[100].Res := @STextEditorKeymapsCmdSetBookmark6; KeymapsResStrings[100].Name := 'STextEditorKeymapsCmdSetBookmark6';
  KeymapsResStrings[101].Res := @STextEditorKeymapsCmdSetBookmark7; KeymapsResStrings[101].Name := 'STextEditorKeymapsCmdSetBookmark7';
  KeymapsResStrings[102].Res := @STextEditorKeymapsCmdSetBookmark8; KeymapsResStrings[102].Name := 'STextEditorKeymapsCmdSetBookmark8';
  KeymapsResStrings[103].Res := @STextEditorKeymapsCmdSetBookmark9; KeymapsResStrings[103].Name := 'STextEditorKeymapsCmdSetBookmark9';
  KeymapsResStrings[104].Res := @STextEditorKeymapsCmdGoToBookmark1; KeymapsResStrings[104].Name := 'STextEditorKeymapsCmdGoToBookmark1';
  KeymapsResStrings[105].Res := @STextEditorKeymapsCmdGoToBookmark2; KeymapsResStrings[105].Name := 'STextEditorKeymapsCmdGoToBookmark2';
  KeymapsResStrings[106].Res := @STextEditorKeymapsCmdGoToBookmark3; KeymapsResStrings[106].Name := 'STextEditorKeymapsCmdGoToBookmark3';
  KeymapsResStrings[107].Res := @STextEditorKeymapsCmdGoToBookmark4; KeymapsResStrings[107].Name := 'STextEditorKeymapsCmdGoToBookmark4';
  KeymapsResStrings[108].Res := @STextEditorKeymapsCmdGoToBookmark5; KeymapsResStrings[108].Name := 'STextEditorKeymapsCmdGoToBookmark5';
  KeymapsResStrings[109].Res := @STextEditorKeymapsCmdGoToBookmark6; KeymapsResStrings[109].Name := 'STextEditorKeymapsCmdGoToBookmark6';
  KeymapsResStrings[110].Res := @STextEditorKeymapsCmdGoToBookmark7; KeymapsResStrings[110].Name := 'STextEditorKeymapsCmdGoToBookmark7';
  KeymapsResStrings[111].Res := @STextEditorKeymapsCmdGoToBookmark8; KeymapsResStrings[111].Name := 'STextEditorKeymapsCmdGoToBookmark8';
  KeymapsResStrings[112].Res := @STextEditorKeymapsCmdGoToBookmark9; KeymapsResStrings[112].Name := 'STextEditorKeymapsCmdGoToBookmark9';
  RegisterLangStrings('Vcl.TextEditor.Keymaps', KeymapsResStrings);

finalization
  GFiles.Free;
  GOverrides.Free;
  UnregisterLangStrings(KeymapsResStrings);

end.
