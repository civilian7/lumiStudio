unit Vcl.TextEditor.SQL.Editor;

{$REGION 'uses'}
interface

uses
  System.Classes,
  System.SysUtils,
  System.StrUtils,
  System.Generics.Collections,
  System.UITypes,
  Winapi.Windows,
  Vcl.WinForms,
  Vcl.Graphics,
  System.Log,
  Vcl.TextEditor,
  Vcl.TextEditor.Types,
  Vcl.TextEditor.Utils,
  Vcl.TextEditor.SQL,
  Vcl.TextEditor.CodeEditor,
  Vcl.TextEditor.SqlContext,
  Vcl.HintWindow;
{$ENDREGION}

resourcestring
  STextEditorSQLEditorUsageLoadFailed = '자동완성 사용 기록을 읽지 못했습니다: %s (%s: %s)';
  STextEditorSQLEditorInsertCountMismatch = '⚠ 값 %d개 · 열 %d개';
  STextEditorSQLEditorUnavailable = '(이 서버 버전에서 사용 불가) ';

type
  /// <summary>SQL editor operating mode.
  ///  seFull = all features (codelens, auto completion, current statement, hover, F5)
  ///  seLite = syntax highlighting and basic editing only (light uses such as a cell editor or viewer)</summary>
  TSQLEditorMode = (seFull, seLite);

  /// <summary>SQL execution callback. ASQL = text to execute, AStartLine/AEndLine = 0-based line range.</summary>
  TSQLExecuteEvent = reference to procedure(ASender: TObject; const ASQL: string; AStartLine, AEndLine: Integer);

  /// <summary>Judges whether a statement is executable (complete) SQL. If True, the "[▶ 실행]" (Run) codelens is shown.
  ///   The host implements it with SQL parser validation. If unassigned, it is shown on every statement (previous
  ///   behavior).</summary>
  TSQLCanExecuteEvent = reference to function(const ASQL: string): Boolean;

  /// <summary>One place to attach a codelens button: a statement or a <c>-- @directive argument</c> line.</summary>
  TSQLCodeLensSite = record
    /// <summary>Line the button attaches to (from 0).</summary>
    Line: Integer;
    /// <summary>Empty string for a statement. Otherwise the name of <c>-- @name</c> (lowercase: <c>block</c>, <c>ai</c>
///   …).</summary>
    Directive: string;
    /// <summary>Text after the directive (leading and trailing blanks removed).</summary>
    Argument: string;
    /// <summary>For a statement, its text. For <c>block</c>, the block body (from the line after the directive to the
///   last line).</summary>
    Text: string;
    /// <summary>First and last line (from 0) of the statement or block body. Other directives: the directive line
///   itself.</summary>
    StartLine: Integer;
    EndLine: Integer;
  end;

  /// <summary>Adds one codelens button: the caption and what to do when pressed.</summary>
  TSQLCodeLensAddProc = reference to procedure(const ACaption: string; const AAction: TProc);

  /// <summary>The host adds codelens buttons per place (the editor itself only adds "[▶ 실행]" (Run) for
///   statements).</summary>
  TSQLCodeLensEvent = reference to procedure(ASender: TObject; const ASite: TSQLCodeLensSite;
    const AAdd: TSQLCodeLensAddProc);

  /// <summary>Asks the host whether an auto completion function candidate can be used on the server now
///   connected.</summary>
  TSQLFunctionAvailableFunc = reference to function(const AName: string): Boolean;

  /// <summary>Usage record of one auto completion candidate: combines frequency and recency into one value.</summary>
  TSQLCompletionUsage = record
    /// <summary>Score at time <c>Seq</c>. Adds 1 each time it is picked, and decays by half-life as other candidates are
///   picked.</summary>
    Score: Double;
    /// <summary>Turn it was last picked.</summary>
    Seq: Integer;
  end;

  /// <summary>One selection: document line (from 0) and column (from 1). The start is before the end.</summary>
  TSQLSelectionStep = record
    StartPos: TTextEditorTextPosition;
    EndPos: TTextEditorTextPosition;
  end;

  /// <summary>SQL specialized editor: statement splitter, codelens, current statement, F5, statement folding,
  ///   schema-aware auto completion.</summary>
  /// <remarks>
  ///  Base TTextEditor hook overrides + own extensions:
  ///    DoLanguageRescan      → split + codelens + folding + current statement highlight
  ///    GetCompletionKeywords → SQL keyword dictionary (for ghost preview)
  ///    ExecuteCurrentUnit    → F5: the statement holding the caret → OnExecute(self, sql, start, end)
  ///    DoCaretMoved          → inherited(ghost) + current statement highlight
  ///    OnCompletionProposalExecute → fill schema-aware candidates (after . = columns, after FROM/JOIN = tables,
  ///      otherwise = keywords)
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TSQLEditor = class(TCodeEditor)
  strict private
    // Usage records of picked candidates (uppercase name → score). Shared between editors: makes it easy to pick the
// same name again after switching tabs.
    class var FUsage: TDictionary<string, TSQLCompletionUsage>;
    class var FUsageSeq: Integer;
    class constructor Create;
    class destructor Destroy;
    class procedure RecordUsage(const AKey: string); static;
    class function UsageScore(const AKey: string): Double; static;
  strict private
    // Clause where the list was last shown: a picked candidate is also recorded in that clause's usage records.
    FCompletionClause: string;
    FCurrentStatementColor: TColor;  // Current statement block background (SysNone = derived automatically from the editor background)
    FDefaultSchema: string;
    // Function parameter hint: not shown again for the same call and argument (prevents flicker).
    FSignatureHint: THintWindow;
    FSignatureKey: string;
    // Trace of selection expansion: shrinking walks it back. If the last expanded result differs from the current
// selection, start over.
    FExpandSteps: TArray<TSQLSelectionStep>;
    FExpandLast: TSQLSelectionStep;
    FStatements: TSQLStatements;
    FStatementsDirty: Boolean;       // Flag for after an edit and before reanalysis, so as not to paint with stale statement ranges
    FStatementsSource: string;       // Source FStatements was split from: stale if it differs from the current text
    // INSERT value hints: line (from 0) → column names the values of that line go into. Rebuilt on reanalysis
    // (debounce).
    FInsertHints: TDictionary<Integer, string>;
    FSchemaCache: TSQLSchemaCache;
    FCacheProvider: ISQLMetadataProvider;  // Built-in cache adapter (default)
    FMetadataProvider: ISQLMetadataProvider; // Currently active: the host can replace it
    FMode: TSQLEditorMode;
    FOnCanExecute: TSQLCanExecuteEvent;
    FOnCodeLens: TSQLCodeLensEvent;
    FOnExecute: TSQLExecuteEvent;
    FOnExecuteAll: TSQLExecuteEvent;
    FOnFunctionAvailable: TSQLFunctionAvailableFunc;
    function DeriveStatementColor: TColor;
    function IsFunctionAvailable(const AName: string): Boolean;
    procedure EnsureStatements;
    function GetDialect: TSQLDialect;
    function GetStatements: TSQLStatements;
    procedure SetCurrentStatementColor(const AValue: TColor);
    procedure SetDialect(const AValue: TSQLDialect);
    procedure SetMetadataProvider(const AValue: ISQLMetadataProvider);
    procedure SetEditorMode(const AValue: TSQLEditorMode);
    procedure ApplyMode;
    function MakeRunProc(const ASQL: string; const AStartLine, AEndLine: Integer): TProc;
    function MakeCodeLensAdd(const ALine: Integer): TSQLCodeLensAddProc;
    procedure AddDirectiveCodeLenses;
    procedure UpdateCurrentStatement;
    procedure HandleCompletionProposal(const ASender: TObject; var AParams: TCompletionProposalParams);
    // Context helpers
    function AnalyzeCaret: TSQLCaretContext;
    function CaretRegion(out AText: string; out ACaret: Integer): Boolean; overload;
    function CaretRegion(out AText: string; out ACaret, AStartLine: Integer): Boolean; overload;
    function SpansToRanges(const AText: string; const AStartLine: Integer;
      const ASpans: TArray<TSQLTextSpan>): TArray<TEditorRange>;
    function TextRegion(const AFirstLine, ALastLine: Integer; out AText: string; out ACaret: Integer): Boolean;
    function NameFolding: TSQLNameFolding;
    function CurrentSelectionStep: TSQLSelectionStep;
    function SameStep(const ALeft, ARight: TSQLSelectionStep): Boolean;
    procedure SelectStep(const AStep: TSQLSelectionStep);
    procedure HideSignatureHelp;
    procedure UpdateInsertHints;
    procedure UpdateSignatureHelp;
    function CollectTablesFromText(const AText: string): TArray<string>;
    function ColumnsOfRef(const ARef: TSQLTableRef; const ACtes: TArray<TSQLCteRef>): TArray<TSQLColumnInfo>;
    function IsLocalTable(const ATable: TSQLTableInfo): Boolean;
    function SchemaColumns(const ASchema, AName: string): TArray<TSQLColumnInfo>;
    function DialectKeywords: TArray<string>;
    function QuoteName(const AName: string): string;
    function ResolveQualifier(const AContext: TSQLCaretContext; out AColumns: TArray<TSQLColumnInfo>): Boolean;
    function SourceRefs(const AContext: TSQLCaretContext): TArray<TSQLTableRef>;
    function StatementTablesAt(const ALine, AChar: Integer): TArray<string>;
  protected
    procedure DoChange; override;
    procedure DoLanguageRescan; override;
    function DoGetLineEndText(const ALine: Integer; var AColor: TColor; var ABackColor: TColor): string; override;
    function GetCompletionKeywords: TArray<string>; override;
    procedure ExecuteCurrentUnit; override;
    procedure DoCaretMoved; override;
    procedure DoExit; override;
    function GetHoverInfo(const AWord: string): string; override;
    function SchemaHoverInfo(const AWord: string): string;
    /// <summary>Whether the host (app) is in a snippet tab stop session. If True, completion proposals exclude
    ///   keywords, functions and snippets and offer only tables and columns (inside a placeholder only identifiers
    ///   mean anything). Default False.</summary>
    function IsSnippetSessionActive: Boolean; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>Remembers the picked candidate as "recently used" and then fires the event: in the next list that name
///   comes to the front of its group.</summary>
    procedure DoCompletionProposalInserted(const AKeyword: string); override;
    /// <summary>Reads auto completion usage records from a file: once at app start. All SQL editors share the
///   records.</summary>
    /// <param name="AFileName">Record file. If missing or unreadable, starts with empty records (only the ranking
    ///   returns to default).</param>
    class procedure LoadCompletionUsage(const AFileName: string); static;
    /// <summary>Writes auto completion usage records to a file: at app exit. Drops low scores first and keeps only the
///   limit count.</summary>
    /// <param name="AFileName">Record file. The folder is created if missing.</param>
    class procedure SaveCompletionUsage(const AFileName: string); static;
    /// <summary>Split SQL statements. Even when read right after an edit, before the debounce reanalysis, it splits the
///   current text again and returns it.</summary>
    property Statements: TSQLStatements read GetStatements;
    /// <summary>Schema cache (built-in in-memory store). For simple cases fill it directly with AddTable.
    ///  Actual DB connection is replaced by MetadataProvider.</summary>
    property Schema: TSQLSchemaCache read FSchemaCache;
    /// <summary>Metadata provider: assigning nil falls back to the built-in cache (Schema).
    ///  The host can inject an ISQLMetadataProvider implementation to apply a real DB lazy/refresh policy.</summary>
    property MetadataProvider: ISQLMetadataProvider read FMetadataProvider write SetMetadataProvider;
    /// <summary>SQL dialect: will be used to select per-dialect keyword and function dictionaries. Synced with
///   Schema.Dialect.</summary>
    property Dialect: TSQLDialect read GetDialect write SetDialect;
    /// <summary>Background color of the statement block holding the caret. With SysNone (default), a subtle contrast
    ///  color is derived from the editor background luminance (dark → slightly lighter / light → slightly darker).
    ///  The host can set it directly from app theme tokens. It is laid only as the backmost background, not painted
    ///  over text (syntax highlighting).</summary>
    property CurrentStatementColor: TColor read FCurrentStatementColor write SetCurrentStatementColor default TColors.SysNone;
    /// <summary>Default schema name of the connection (<c>public</c>, <c>dbo</c>, database name). Tables whose schema is
///   this or empty
    ///  are suggested by name alone, tables of other schemas as <c>schema.table</c>. If empty, all tables are seen as
    ///  default.</summary>
    property DefaultSchema: string read FDefaultSchema write FDefaultSchema;
    /// <summary>Editor mode: seFull (default, all features) / seLite (syntax highlighting and editing only).</summary>
    property EditorMode: TSQLEditorMode read FMode write SetEditorMode default seFull;
    /// <summary>If the caret word is an alias or CTE name, returns every position of the same name within that statement
///   (rename).</summary>
    /// <param name="AName">The name found.</param>
    /// <param name="ARanges">Ranges to replace (line and column from 1, the end column not included). Front to
    ///   back.</param>
    /// <returns>True for an alias or CTE. False for DB object names such as tables and columns: this edit does not
    ///   replace them.</returns>
    function RenameRangesAtCaret(out AName: string; out ARanges: TArray<TEditorRange>): Boolean;
    /// <summary>Replaces the ranges with a new name: undone with one undo.</summary>
    procedure ApplyRename(const ARanges: TArray<TEditorRange>; const ANewName: string);
    /// <summary>Expands the selection one grammatical step: word → qualified name → list item or condition → clause →
///   parentheses → statement → all.</summary>
    /// <remarks>Remembers the selection before expanding, which <see cref="ShrinkSelection"/> walks back.</remarks>
    procedure ExpandSelection;
    /// <summary>Goes back one step to the selection before <see cref="ExpandSelection"/> expanded it. If the selection was
///   changed after expanding, nothing happens.</summary>
    procedure ShrinkSelection;
    /// <summary>If the caret is inside a subquery <c>(SELECT …)</c>, it can be pulled out into a CTE: returns a suggested
///   name.</summary>
    /// <param name="ADefaultName">The derived table alias, or <c>cte1</c> if none.</param>
    function CanExtractSubqueryToCte(out ADefaultName: string): Boolean;
    /// <summary>Pulls the subquery surrounding the caret out into a CTE of the same statement: undone with one
///   undo.</summary>
    /// <param name="AName">New CTE name.</param>
    /// <returns>True if pulled out.</returns>
    function ExtractSubqueryToCte(const AName: string): Boolean;
    /// <summary>Finds the usages of the caret word.</summary>
    /// <param name="AName">The name found.</param>
    /// <param name="ARanges">Usage ranges (line and column from 1, the end column not included). Front to
    ///   back.</param>
    /// <param name="AIsLocal">True means an alias or CTE, searched only within the statement holding the caret.
    ///   False means the whole document was searched for words of the same name (case ignored, strings and comments
    ///   excluded).</param>
    /// <param name="AQuoted">True if the name found is quoted: pass it when continuing the search in another document
    ///   with <see cref="UsageRangesOf"/>.</param>
    /// <returns>True if the caret is on a name word. False for an unquoted keyword (SELECT, WHERE …).</returns>
    function UsageRangesAtCaret(out AName: string; out ARanges: TArray<TEditorRange>;
      out AIsLocal, AQuoted: Boolean): Boolean;
    /// <summary>Positions where the given name appears in the whole document: used when finding usages in other
///   tabs.</summary>
    /// <param name="AName">Name (quotes stripped).</param>
    /// <param name="AQuoted">Whether it is a quoted name. Sameness is judged by the rule this editor dialect uses to
    ///   fold unquoted names.</param>
    /// <returns>Ranges (line and column from 1, the end column not included). Excluding inside strings and comments,
    ///   front to back.</returns>
    function UsageRangesOf(const AName: string; const AQuoted: Boolean): TArray<TEditorRange>;
    /// <summary>Text and line range of the statement holding the caret. '' / -1 output if none.</summary>
    function GetCurrentStatement(out AStartLine, AEndLine: Integer): string;
    /// <summary>Number of SQL statements in the whole text (excluding comments, blanks, DELIMITER).</summary>
    function GetStatementCount: Integer;
    /// <summary>Statement text at the index. Empty string if out of range.</summary>
    function GetStatementAt(const AIndex: Integer): string;
    /// <summary>Executes the current statement: raises OnExecute. No action if the caret is not on a statement.</summary>
    procedure Execute;
    /// <summary>Executes the whole text: raises OnExecuteAll (range = 0..last line).</summary>
    procedure ExecuteAll;
    /// <summary>Judges whether a statement is executable complete SQL (SQL parser). If True, the "[▶ 실행]" (Run) codelens
///   is shown.
    ///   If unassigned, shown on every statement. Keeps the button from appearing for incomplete input like "s".
    ///   </summary>
    property OnCanExecute: TSQLCanExecuteEvent read FOnCanExecute write FOnCanExecute;
    /// <summary>Called for each statement and <c>-- @directive</c> line: the host adds buttons such as execution plan,
///   chart and block execution.</summary>
    property OnCodeLens: TSQLCodeLensEvent read FOnCodeLens write FOnCodeLens;
    /// <summary>Called by the codelens "[▶ 실행]" (Run) and F5. The host connects it to DB execution.</summary>
    property OnExecute: TSQLExecuteEvent read FOnExecute write FOnExecute;
    /// <summary>Called on "Run all". Triggered from the ExecuteAll method or a host shortcut.</summary>
    property OnExecuteAll: TSQLExecuteEvent read FOnExecuteAll write FOnExecuteAll;
    /// <summary>Called for each auto completion function candidate: if False, that function is moved to the end of the
///   list (after keywords and snippets)
    ///   and its description is prefixed with "(이 서버 버전에서 사용 불가)". If unassigned, all functions are
    ///   considered usable.</summary>
    /// <remarks>Moved back rather than hidden: if hidden, someone who knows the name cannot tell why it is missing.
    ///   This is a hot path (called per candidate).</remarks>
    property OnFunctionAvailable: TSQLFunctionAvailableFunc read FOnFunctionAvailable write FOnFunctionAvailable;
  end;

implementation

{$REGION 'uses'}
uses
  System.Character,
  System.Generics.Defaults,
  System.IOUtils,
  System.Math,
  System.RegularExpressions,
  // 주의: 방언 사전은 각 유닛의 initialization 이 등록한다 — 어디서도 쓰지 않으면 링크되지 않아 모든 DB 가 범용 사전으로
  //   떨어졌다(SQLite 에 SUBSTRING 을 권하고 SUBSTR 은 몰랐다). 편집기가 붙이면 이 편집기를 쓰는 앱은 다 받는다.
  Vcl.TextEditor.SQL.SQLite,
  Vcl.TextEditor.SQL.MySQL,
  Vcl.TextEditor.SQL.PostgreSQL,
  Vcl.TextEditor.SQL.SQLServer,
  Vcl.TextEditor.SQL.Oracle,
  System.Lang;
{$ENDREGION}

const
  // 외래 키 조인 조건 후보의 설명 — 사용 순위 정렬이 이 무리를 따로 묶는 표식이기도 하다.
  FK_JOIN_DESCRIPTION = 'FK join';
  // 사용 점수의 반감기(다른 후보를 고른 횟수). 작으면 최근에 고른 것이, 크면 자주 고른 것이 이긴다 —
  // 30 이면 열 번 넘게 쓴 이름은 서른 번쯤 다른 것을 골라도 한 번 쓴 새 이름보다 앞에 남는다.
  USAGE_HALF_LIFE = 30;
  // 저장할 사용 기록의 상한 — 점수가 낮은 것부터 버린다.
  USAGE_MAX_ENTRIES = 4000;
  // 절별 기록의 키 — 「절|이름」. 절 안에서 고른 기록이 전체 기록보다 이만큼 더 무겁다
  // (WHERE 에서 늘 고르던 열이, SELECT 에서 자주 고른 다른 열보다 WHERE 에서 앞에 오게).
  USAGE_CLAUSE_SEPARATOR = '|';
  USAGE_CLAUSE_WEIGHT = 2.0;

type
  // 사용 순위로 다시 줄 세울 후보 하나.
  TRanked = record
    Group: Integer;
    Score: Double;
    Index: Integer;
    Item: TTextEditorCompletionProposalItem;
  end;

const
  // SQL 키워드(고스트 미리보기용 — 짧고 자주 쓰는 것). 자동완성 팝업은 더 풍부한 사전 사용 가능.
  // 주의: 타입을 `array of string` 이 아니라 <b>TArray&lt;string&gt;</b> 으로 적는다. 익명 동적 배열은
  //   Delphi 12 에서 TArray&lt;string&gt; 과 서로 다른 타입이라 대입이 E2010 으로 막힌다
  //   (13 은 통과한다 — 그래서 13에서만 빌드하면 드러나지 않는다).
  CSQLKeywords: TArray<string> = [
    'SELECT', 'FROM', 'WHERE', 'GROUP', 'ORDER', 'HAVING', 'BY',
    'INSERT', 'INTO', 'VALUES', 'UPDATE', 'DELETE',
    'JOIN', 'INNER', 'OUTER', 'LEFT', 'RIGHT', 'ON', 'AS',
    'AND', 'OR', 'NOT', 'NULL', 'IS', 'LIKE', 'BETWEEN', 'IN', 'EXISTS',
    'CREATE', 'TABLE', 'INDEX', 'VIEW', 'DROP', 'ALTER', 'ADD', 'COLUMN',
    'PRIMARY', 'KEY', 'FOREIGN', 'REFERENCES',
    'BEGIN', 'END', 'IF', 'ELSE', 'CASE', 'WHEN', 'THEN',
    'DECLARE', 'RETURN', 'PROCEDURE', 'FUNCTION', 'RETURNS',
    'DISTINCT', 'UNION', 'ALL', 'LIMIT', 'OFFSET', 'TRUE', 'FALSE'
  ];

class constructor TSQLEditor.Create;
begin
  FUsage := TDictionary<string, TSQLCompletionUsage>.Create;
  FUsageSeq := 0;
end;

class destructor TSQLEditor.Destroy;
begin
  FreeAndNil(FUsage);
end;

class function TSQLEditor.UsageScore(const AKey: string): Double;
begin
  var LUsage: TSQLCompletionUsage;
  if not FUsage.TryGetValue(AKey, LUsage) then
  begin
    Exit(0);
  end;

  Result := LUsage.Score * Power(0.5, (FUsageSeq - LUsage.Seq) / USAGE_HALF_LIFE);
end;

class procedure TSQLEditor.LoadCompletionUsage(const AFileName: string);
begin
  FUsage.Clear;
  FUsageSeq := 0;
  if not TFile.Exists(AFileName) then
  begin
    Exit;
  end;

  var LLines: TArray<string>;
  try
    LLines := TFile.ReadAllLines(AFileName, TEncoding.UTF8);
  except
    on E: Exception do
    begin
      // 순위를 돕는 기록일 뿐이다 — 못 읽으면 빈 기록으로 시작하고 다음 저장이 덮어쓴다.
      TLog.Instance.Warn(Format(STextEditorSQLEditorUsageLoadFailed, [AFileName, E.ClassName, E.Message]), 'Editor');
      Exit;
    end;
  end;

  // 한 줄 = 차례 <탭> 점수 <탭> 이름. 깨진 줄은 건너뛴다.
  for var LLine in LLines do
  begin
    var LParts := LLine.Split([#9], 3);
    var LUsage: TSQLCompletionUsage;
    if (Length(LParts) = 3) and (LParts[2] <> '') and TryStrToInt(LParts[0], LUsage.Seq) and
      TryStrToFloat(LParts[1], LUsage.Score, TFormatSettings.Invariant) then
    begin
      FUsage.AddOrSetValue(LParts[2], LUsage);
      FUsageSeq := System.Math.Max(FUsageSeq, LUsage.Seq);
    end;
  end;
end;

class procedure TSQLEditor.SaveCompletionUsage(const AFileName: string);
begin
  var LEntries := FUsage.ToArray;
  TArray.Sort<TPair<string, TSQLCompletionUsage>>(LEntries,
    TComparer<TPair<string, TSQLCompletionUsage>>.Construct(
      function(const ALeft, ARight: TPair<string, TSQLCompletionUsage>): Integer
      begin
        Result := CompareValue(UsageScore(ARight.Key), UsageScore(ALeft.Key));
      end));

  var LBuilder := TStringBuilder.Create;
  try
    for var I := 0 to System.Math.Min(High(LEntries), USAGE_MAX_ENTRIES - 1) do
    begin
      LBuilder.Append(LEntries[I].Value.Seq).Append(#9)
        .Append(FloatToStr(LEntries[I].Value.Score, TFormatSettings.Invariant)).Append(#9)
        .Append(LEntries[I].Key).Append(sLineBreak);
    end;

    TDirectory.CreateDirectory(TPath.GetDirectoryName(AFileName));
    TFile.WriteAllText(AFileName, LBuilder.ToString, TEncoding.UTF8);
  finally
    LBuilder.Free;
  end;
end;

constructor TSQLEditor.Create(AOwner: TComponent);
begin
  inherited;
  FCurrentStatementColor := TColors.SysNone; // 기본 = 에디터 배경에서 자동 파생
  FSchemaCache := TSQLSchemaCache.Create;
  FInsertHints := TDictionary<Integer, string>.Create;
  FCacheProvider := TSQLSchemaCacheProvider.Create(FSchemaCache); // ref-counted 어댑터
  FMetadataProvider := FCacheProvider; // 기본 = 내장 캐시

  // SQL 기본값
  Border.Style := bsNone;   // 임베드 호스트에서 외곽 테두리 제거
  Tabs.Options := Tabs.Options + [toTabsToSpaces];
  CodeFolding.Visible := True;
  // 2컬럼 폴딩 거터: 바깥 = --@region(글리프+세로선+└), 안쪽 = SQL 문장 폴딩(기존).
  // cfoAutoWidth 를 빼서 명시 폭(30)이 SizeOrFontChanged 의 CharHeight 로 덮어써지지 않게 한다 —
  // 줌/DPI 변경은 ChangeObjectScale → TTextEditorCodeFolding.ChangeScale(MulDiv)이 폭을 비례 스케일한다.
  CodeFolding.Options := CodeFolding.Options - [cfoAutoWidth];
  CodeFolding.Width := 30;
  CodeFolding.GuideLines.Visible := False;
  LeftMargin.MarksPanel.Visible := True;
  // 거터 좌클릭 = 빈 슬롯 자동 북마크 토글(추가/해제). 델파이 IDE 패리티 — 사용자 요구로
  // 활성화. DoToggleBookmark 가 0~9 빈 슬롯 자동 부여 + 같은 줄 재클릭 해제를 처리한다.
  LeftMargin.MarksPanel.Options := [bpoToggleBookmarkByClick];
  // Alt+끌기 = 열(사각형) 선택 — SSMS·DataGrip·VS Code 와 같은 조작. 엔진 기본값에는 빠져 있다.
  Selection.Options := Selection.Options + [soALTSetsColumnMode];

  // 자동완성 팝업 항목 채우기(. 뒤=컬럼 / FROM/JOIN 뒤=테이블 / 그 외=키워드)
  OnCompletionProposalExecute := HandleCompletionProposal;

  // 자동 트리거 — Ctrl+Space 없이도 자동 팝업(Monaco 표준 UX).
  CompletionProposal.Active := True;                                          // 완성 활성(없으면 KeyDown 트리거 가드 실패 → 팝업 미표시)
  CompletionProposal.Options := CompletionProposal.Options + [cpoAutoInvoke]; // 글자 입력 시 자동
  CompletionProposal.Trigger.Active := True;                                  // 트리거 문자 입력 후 지연 팝업
  CompletionProposal.Trigger.Chars := '.';                                    // SQL 컬럼: alias.|
end;

destructor TSQLEditor.Destroy;
begin
  FreeAndNil(FInsertHints);
  FSchemaCache.Free;
  inherited;
end;

function TSQLEditor.GetDialect: TSQLDialect;
begin
  Result := FSchemaCache.Dialect;
end;

procedure TSQLEditor.SetDialect(const AValue: TSQLDialect);
begin
  FSchemaCache.Dialect := AValue;
end;

procedure TSQLEditor.SetMetadataProvider(const AValue: ISQLMetadataProvider);
begin
  if AValue = nil then
    FMetadataProvider := FCacheProvider // 폴백: 내장 캐시
  else
    FMetadataProvider := AValue;
  Invalidate;
end;

procedure TSQLEditor.SetEditorMode(const AValue: TSQLEditorMode);
begin
  if FMode = AValue then
    Exit;

  FMode := AValue;
  ApplyMode;
end;

procedure TSQLEditor.ApplyMode;
begin
  if FMode = seFull then
  begin
    CompletionProposal.Options := CompletionProposal.Options + [cpoAutoInvoke];
    CompletionProposal.Trigger.Active := True;
    DoLanguageRescan; // codelens · 폴딩 · 현재문장 재구성
  end
  else // seLite — 부가기능 정리
  begin
    CompletionProposal.Options := CompletionProposal.Options - [cpoAutoInvoke];
    CompletionProposal.Trigger.Active := False;
    ClearD2DViewZones;          // codelens 제거
    ClearD2DActiveLineRange;    // 현재 문장 하이라이트 제거
    ClearD2DGhostText;          // 고스트 제거
    ClearD2DFoldRanges;         // 문장/@block fold 제거 — 보존 정책으로 키 입력이 더는 지워 주지 않는다
    RebuildD2DFoldCache;
  end;
  Invalidate;
end;

function TSQLEditor.DialectKeywords: TArray<string>;
begin
  // 레지스트리에서 현재 방언의 키워드 목록을 가져옴(폴백: sdGeneric → 그래도 없으면 내장)
  Result := TSQLDialectRegistry.Keywords(Dialect);
  if Length(Result) = 0 then
    Result := CSQLKeywords;
end;

function TSQLEditor.GetCompletionKeywords: TArray<string>;
begin
  // 베이스가 캐럿을 옮길 때마다 묻는 고스트 후보 — 앞에서부터 처음 맞는 것이 고스트가 된다.
  if FMode = seLite then
    Exit(nil); // Lite — 자동완성·고스트 비활성

  // 캐럿 앞 낱말이 2글자 미만이면 베이스가 어차피 지운다 — 문장을 읽지 않고 돌아간다.
  var LPosition := TextPosition;
  if (LPosition.Line < 0) or (LPosition.Line >= Lines.Count) then
    Exit(nil);

  var LLine := Lines[LPosition.Line];
  var LStart := Min(LPosition.Char, LLine.Length + 1);
  while (LStart > 1) and (LLine[LStart - 1].IsLetterOrDigit or (LLine[LStart - 1] = '_')) do
    Dec(LStart);

  if LPosition.Char - LStart < 2 then
    Exit(nil);

  // 주의: 고스트도 팝업과 같은 문맥을 따른다 — 키워드만 보면 WHERE 뒤 「co」에 열이 아니라 COLUMN 이 떴다.
  var LContext := AnalyzeCaret;
  Result := nil;
  case LContext.Place of
    scpKeyword:
      Result := DialectKeywords;
    scpTable:
      for var LTable in FMetadataProvider.GetTables('') do
        if IsLocalTable(LTable) then
          Result := Result + [LTable.TableName];
    scpColumn:
      begin
        for var LRef in SourceRefs(LContext) do
          for var LColumn in ColumnsOfRef(LRef, LContext.Ctes) do
            Result := Result + [LColumn.ColumnName];

        Result := Result + DialectKeywords;
      end;
    scpDot,
    scpInsertColumns:
      begin
        var LColumns: TArray<TSQLColumnInfo>;
        if ResolveQualifier(LContext, LColumns) then
        begin
          for var LColumn in LColumns do
            Result := Result + [LColumn.ColumnName];
        end
        else
        if LContext.Place = scpDot then
        begin
          for var LTable in FMetadataProvider.GetTables('') do
            if SameText(LTable.Schema, LContext.Qualifier) then
              Result := Result + [LTable.TableName];
        end;
      end;
  end;
end;

function TSQLEditor.MakeCodeLensAdd(const ALine: Integer): TSQLCodeLensAddProc;
begin
  // 인자로 받은 줄을 붙잡는다 — 고리 변수를 바로 붙잡으면 모든 단추가 마지막 줄을 본다.
  Result :=
    procedure(const ACaption: string; const AAction: TProc)
    begin
      AddD2DCodeLensAction(ALine, ACaption, AAction);
    end;
end;

procedure TSQLEditor.AddDirectiveCodeLenses;
begin
  if not Assigned(FOnCodeLens) then
  begin
    Exit;
  end;

  for var LIndex := 0 to Lines.Count - 1 do
  begin
    var LMatch := TRegEx.Match(Lines[LIndex], '^\s*--\s*@([A-Za-z]+)\b\s*(.*?)\s*$');
    if not LMatch.Success then
    begin
      Continue;
    end;

    var LSite := Default(TSQLCodeLensSite);
    LSite.Line := LIndex;
    LSite.Directive := LMatch.Groups[1].Value.ToLower;
    LSite.Argument := LMatch.Groups[2].Value;
    LSite.StartLine := LIndex;
    LSite.EndLine := LIndex;
    if LSite.Directive = 'endblock' then
    begin
      Continue;
    end;

    if LSite.Directive = 'block' then
    begin
      // 몸통 = 다음 줄부터 @endblock·다음 @block 앞까지(없으면 문서 끝).
      LSite.StartLine := LIndex + 1;
      LSite.EndLine := Lines.Count - 1;
      for var LNext := LIndex + 1 to Lines.Count - 1 do
      begin
        if TRegEx.IsMatch(Lines[LNext], '^\s*--\s*@(end)?block\b', [roIgnoreCase]) then
        begin
          LSite.EndLine := LNext - 1;
          Break;
        end;
      end;

      var LBuilder := TStringBuilder.Create;
      try
        for var LBody := LSite.StartLine to LSite.EndLine do
        begin
          if LBody > LSite.StartLine then
          begin
            LBuilder.Append(sLineBreak);
          end;

          LBuilder.Append(Lines[LBody]);
        end;

        LSite.Text := LBuilder.ToString;
      finally
        LBuilder.Free;
      end;
    end;

    FOnCodeLens(Self, LSite, MakeCodeLensAdd(LIndex));
  end;
end;

function TSQLEditor.MakeRunProc(const ASQL: string; const AStartLine, AEndLine: Integer): TProc;
begin
  // 클로저가 sql 텍스트·줄 범위를 값으로 캡처
  Result :=
    procedure
    begin
      // 주의: 렌즈는 만들 때의 문장 글을 담고 있다. 편집 후 재분석 전(디바운스 400ms)에 누르면
      //   고치기 전 글이 실행된다 — 그 줄의 지금 문장이 담아 둔 글과 같을 때만 실행한다.
      EnsureStatements;

      var LIndex := -1;
      for var I := 0 to High(FStatements) do
      begin
        if FStatements[I].StartLine = AStartLine then
        begin
          LIndex := I;
          Break;
        end;
      end;

      if (LIndex < 0) or (FStatements[LIndex].Text <> ASQL) then
      begin
        Exit;
      end;

      if Assigned(FOnExecute) then
        FOnExecute(Self, ASQL, AStartLine, AEndLine);
    end;
end;

procedure TSQLEditor.EnsureStatements;
begin
  // 주의: 편집 플래그로는 판정하지 않는다 — SetText·Lines 직접 대입은 DoChange 를 타지 않는다.
  var LSource := Lines.Text;
  if LSource = FStatementsSource then
  begin
    Exit;
  end;

  var LLineList := TStringList.Create;
  try
    for var LIndex := 0 to Lines.Count - 1 do
      LLineList.Add(Lines[LIndex]);
    FStatements := SplitSQLStatements(LLineList);
  finally
    LLineList.Free;
  end;

  FStatementsSource := LSource;
end;

function TSQLEditor.GetStatements: TSQLStatements;
begin
  EnsureStatements;
  Result := FStatements;
end;

function TSQLEditor.DoGetLineEndText(const ALine: Integer; var AColor: TColor; var ABackColor: TColor): string;
begin
  // 주의: 린트 글이 먼저다 — 같은 줄 끝 한 자리를 나눠 쓰므로 둘을 겹쳐 그리지 않는다. ALine 은 1부터.
  Result := inherited DoGetLineEndText(ALine, AColor, ABackColor);
  if (Result = '') and Assigned(FInsertHints) then
  begin
    FInsertHints.TryGetValue(ALine - 1, Result);
  end;
end;

procedure TSQLEditor.UpdateInsertHints;
begin
  FInsertHints.Clear;
  if (FMode = seLite) or (Lines.Count = 0) then
  begin
    Exit;
  end;

  var LText: string;
  var LCaret: Integer;
  TextRegion(0, Lines.Count - 1, LText, LCaret);
  var LTuples := SQLInsertTuples(LText);
  if Length(LTuples) = 0 then
  begin
    Exit;
  end;

  // 글 자리(1부터) → 줄(0부터).
  var LHeads: TArray<Integer>;
  SetLength(LHeads, Lines.Count);
  var LHead := 1;
  for var I := 0 to Lines.Count - 1 do
  begin
    LHeads[I] := LHead;
    Inc(LHead, Lines[I].Length + 1);
  end;

  for var LTuple in LTuples do
  begin
    // 값이 하나뿐이면 어느 열인지 헷갈릴 일이 없다.
    if Length(LTuple.ValueStarts) < 2 then
    begin
      Continue;
    end;

    var LColumns := LTuple.Columns;
    if Length(LColumns) = 0 then
    begin
      for var LColumn in SchemaColumns(LTuple.Schema, LTuple.Table) do
      begin
        LColumns := LColumns + [LColumn.ColumnName];
      end;
    end;

    if Length(LColumns) = 0 then
    begin
      Continue;
    end;

    var LLine := 0;
    for var I := 0 to High(LTuple.ValueStarts) do
    begin
      while (LLine + 1 < Length(LHeads)) and (LHeads[LLine + 1] <= LTuple.ValueStarts[I]) do
      begin
        Inc(LLine);
      end;

      // 주의: 타입을 적는다 — '?' 한 글자는 Char 로 추론돼 열 이름을 담지 못한다.
      var LName: string := '?';
      if I <= High(LColumns) then
      begin
        LName := LColumns[I];
      end;

      var LExisting: string;
      if FInsertHints.TryGetValue(LLine, LExisting) then
      begin
        FInsertHints[LLine] := LExisting + ', ' + LName;
      end
      else
      begin
        FInsertHints.Add(LLine, '← ' + LName);
      end;
    end;

    // 값과 열의 수가 다르면 마지막 값 줄에 덧붙인다 — 실행하면 그대로 오류가 난다.
    if Length(LTuple.ValueStarts) <> Length(LColumns) then
    begin
      FInsertHints[LLine] := FInsertHints[LLine] + '   ' +
        Format(STextEditorSQLEditorInsertCountMismatch, [Length(LTuple.ValueStarts), Length(LColumns)]);
    end;
  end;
end;

procedure TSQLEditor.DoLanguageRescan;
begin
  // 주의: inherited 가 린트(TCodeEditor.RunLint)를 건다 — 빠뜨리면 OnLint 를 물려도 SQL 편집기에서는
  //   검사가 한 번도 돌지 않았다(2026-10-04 실측).
  inherited;

  if FMode = seLite then
    Exit; // Lite — codelens · 폴딩 · 현재문장 비활성

  // 베이스 디바운스 타이머가 호출. SQL 문장 분할 → codelens + 폴딩 + 현재 문장 하이라이트.
  EnsureStatements;
  UpdateInsertHints;

  // codelens [▶ 실행] 재생성 — 실행 가능한(완전한) 문장에만. 호스트가 OnCanExecute 로 판정
  //   (SQL 파서 검증). 콜백 미할당이면 종전처럼 모든 문장에 표시. "s" 같은 미완성은 버튼 안 생김.
  //   주의: 일괄 갱신으로 감싼다 — 감싸지 않으면 문장마다 배치를 통째로 다시 지어 수천 문장 스크립트에서 멈춘다.
  BeginViewZoneUpdate;
  try
    ClearD2DViewZones;
    for var LStatement in FStatements do
    begin
      if (not Assigned(FOnCanExecute)) or FOnCanExecute(LStatement.Text) then
      begin
        AddD2DCodeLensAction(LStatement.StartLine, '▶ 실행',
          MakeRunProc(LStatement.Text, LStatement.StartLine, LStatement.EndLine));
      end;

      if Assigned(FOnCodeLens) then
      begin
        var LSite := Default(TSQLCodeLensSite);
        LSite.Line := LStatement.StartLine;
        LSite.Text := LStatement.Text;
        LSite.StartLine := LStatement.StartLine;
        LSite.EndLine := LStatement.EndLine;
        FOnCodeLens(Self, LSite, MakeCodeLensAdd(LStatement.StartLine));
      end;
    end;

    AddDirectiveCodeLenses;
  finally
    EndViewZoneUpdate;
  end;

  // 이전 사용자 정의 fold 제거 — 베이스가 편집 키마다 fold 를 지우지 않으므로(깜빡임 방지 보존)
  // 재구축 직전에 직접 비운다. 접힌 fold 는 RebuildD2DFoldCache 가 같은 줄에서 다시 접는다.
  ClearD2DFoldRanges;

  // 문장 단위 폴딩(다중 줄만)
  for var LStatement in FStatements do
    if LStatement.EndLine > LStatement.StartLine then
      AddD2DFoldRange(LStatement.StartLine, LStatement.EndLine);

  // -- @section "이름" — 다음 @section 앞(없으면 문서 끝)까지 접는다. 접힘 표시는 섹션 이름.
  for var LIndex := 0 to Lines.Count - 1 do
  begin
    var LSection := TRegEx.Match(Lines[LIndex], '^\s*--\s*@section\b\s*(.*?)\s*$', [roIgnoreCase]);
    if not LSection.Success then
    begin
      Continue;
    end;

    var LEnd := Lines.Count - 1;
    for var LNext := LIndex + 1 to Lines.Count - 1 do
    begin
      if TRegEx.IsMatch(Lines[LNext], '^\s*--\s*@section\b', [roIgnoreCase]) then
      begin
        LEnd := LNext - 1;
        Break;
      end;
    end;

    // 섹션 끝의 빈 줄은 접지 않는다 — 다음 섹션과 사이가 붙어 보인다.
    while (LEnd > LIndex) and (Lines[LEnd].Trim = '') do
    begin
      Dec(LEnd);
    end;

    if LEnd > LIndex then
    begin
      var LName := LSection.Groups[1].Value.DeQuotedString('"').DeQuotedString('''');
      if LName = '' then
      begin
        LName := '@section';
      end;

      AddD2DFoldRange(LIndex, LEnd, LName);
    end;
  end;

  // -- @block 이름 … -- @endblock(없으면 다음 @block 앞·문서 끝) 폴딩 — 접힘 표시는 블록 이름.
  for var LIndex := 0 to Lines.Count - 1 do
  begin
    var LBlock := TRegEx.Match(Lines[LIndex], '^\s*--\s*@block\b\s*(.*?)\s*$', [roIgnoreCase]);
    if not LBlock.Success then
    begin
      Continue;
    end;

    var LEnd := Lines.Count - 1;
    for var LNext := LIndex + 1 to Lines.Count - 1 do
    begin
      if TRegEx.IsMatch(Lines[LNext], '^\s*--\s*@endblock\b', [roIgnoreCase]) then
      begin
        LEnd := LNext;
        Break;
      end;

      if TRegEx.IsMatch(Lines[LNext], '^\s*--\s*@block\b', [roIgnoreCase]) then
      begin
        LEnd := LNext - 1;
        Break;
      end;
    end;

    if LEnd > LIndex then
    begin
      var LName := LBlock.Groups[1].Value;
      if LName = '' then
      begin
        LName := '@block';
      end;

      AddD2DFoldRange(LIndex, LEnd, LName);
    end;
  end;

  // --@region '영역이름' / --@endregion 마커 폴딩(Delphi {$REGION} 스타일).
  // 주석 시작(--) 뒤 공백 허용, 대소문자 무시, 중첩은 스택으로 짝짓기.
  // 접힘 표시 텍스트는 시작 줄 원문(D2DCollapsedFoldText)이라 영역 이름이 그대로 보인다.
  var LRegionStack: TArray<Integer> := [];
  for var LIndex := 0 to Lines.Count - 1 do
  begin
    var LTrim := Lines[LIndex].TrimLeft;
    if not LTrim.StartsWith('--') then
      Continue;

    LTrim := Copy(LTrim, 3, MaxInt).TrimLeft;

    if LTrim.StartsWith('@endregion', True) then
    begin
      if Length(LRegionStack) > 0 then
      begin
        if LIndex > LRegionStack[High(LRegionStack)] then
        begin
          // 접힘 표시 = 리전 이름만. 마커 줄에서 '@region' 뒤를 취해 따옴표를 벗긴다.
          var LStartLine := LRegionStack[High(LRegionStack)];
          var LName := Lines[LStartLine].TrimLeft;
          LName := Copy(LName, 3, MaxInt).TrimLeft;          // '--' 제거
          LName := Copy(LName, Length('@region') + 1, MaxInt).Trim;
          if (LName.Length >= 2) and CharInSet(LName[1], ['''', '"']) and (LName[LName.Length] = LName[1]) then
            LName := Copy(LName, 2, LName.Length - 2).Trim;

          if LName = '' then
            LName := 'region';

          AddD2DFoldRange(LStartLine, LIndex, LName);
        end;

        SetLength(LRegionStack, Length(LRegionStack) - 1);
      end;
    end
    else
    if LTrim.StartsWith('@region', True) then
      LRegionStack := LRegionStack + [LIndex];
  end;

  RebuildD2DFoldCache;

  FStatementsDirty := False; // 재분석 완료 — 최신 문장 범위로 하이라이트 재적용 가능
  UpdateCurrentStatement;
end;

function TSQLEditor.DeriveStatementColor: TColor;
begin
  // 에디터 배경 휘도 기준 8% 대비 블렌드 — 테마 불문 텍스트 가독성을 해치지 않는 은은한 블록 구분.
  // (구 하드코딩 밝은 크림색 $00FBF1E4 는 다크 테마에서 블록 전체가 흰색에 가까워 텍스트 판독 불가.)
  var LRGB := ColorToRGB(Colors.EditorBackground);
  var LR := LRGB and $FF;
  var LG := (LRGB shr 8) and $FF;
  var LB := (LRGB shr 16) and $FF;

  var LTarget := 255;
  if ((LR * 299) + (LG * 587) + (LB * 114)) div 1000 >= 128 then
  begin
    LTarget := 0; // 밝은 배경 → 어두운 쪽으로
  end;

  LR := LR + ((LTarget - LR) * 8) div 100;
  LG := LG + ((LTarget - LG) * 8) div 100;
  LB := LB + ((LTarget - LB) * 8) div 100;
  Result := TColor(LR or (LG shl 8) or (LB shl 16));
end;

procedure TSQLEditor.SetCurrentStatementColor(const AValue: TColor);
begin
  if FCurrentStatementColor = AValue then
  begin
    Exit;
  end;

  FCurrentStatementColor := AValue;

  if FMode = seFull then
  begin
    UpdateCurrentStatement;
  end;
end;

procedure TSQLEditor.UpdateCurrentStatement;
begin
  var LPosition := TextPosition;
  var LIndex := SQLStatementIndexAt(FStatements, LPosition.Line, LPosition.Char);

  if LIndex >= 0 then
  begin
    // 색: 호스트 지정(CurrentStatementColor) 우선, 미지정(SysNone)이면 배경에서 자동 파생.
    var LColor := FCurrentStatementColor;
    if LColor = TColors.SysNone then
    begin
      LColor := DeriveStatementColor;
    end;

    SetD2DActiveLineRange(FStatements[LIndex].StartLine, FStatements[LIndex].EndLine, LColor);
  end
  else
    ClearD2DActiveLineRange;
end;

procedure TSQLEditor.DoChange;
begin
  // 편집 직후~디바운스 재분석(DoLanguageRescan) 사이에는 FStatements 가 낡아 블록 경계가
  // 실제 문장과 어긋난다(부분만 칠해지는 증상). 낡은 범위로 칠하지 않도록 즉시 숨기고
  // 재분석 완료 시 UpdateCurrentStatement 가 다시 적용한다.
  FStatementsDirty := True;
  ClearD2DActiveLineRange;
  inherited;
  // 주의: 글자를 칠 때는 DoCaretMoved 가 오지 않는다 — 「ROUND(1, 」 의 쉼표로 인자가 넘어가는 것은 여기서 잡는다.
  UpdateSignatureHelp;
end;

procedure TSQLEditor.DoCaretMoved;
begin
  inherited; // 베이스 — 고스트 갱신(seLite 면 GetCompletionKeywords=nil 이라 자동 비활성)
  if (FMode = seFull) and not FStatementsDirty then
    UpdateCurrentStatement;

  UpdateSignatureHelp;
end;

procedure TSQLEditor.DoExit;
begin
  HideSignatureHelp;
  inherited;
end;

procedure TSQLEditor.HideSignatureHelp;
begin
  FSignatureKey := '';
  if Assigned(FSignatureHint) and FSignatureHint.HandleAllocated then
    FSignatureHint.ReleaseHandle;
end;

procedure TSQLEditor.UpdateSignatureHelp;

  function CleanHtml(const AText: string): string;
  begin
    Result := AText.Replace('<', '〈').Replace('>', '〉');
  end;

  // 'ROUND(x, digits)' 의 AIndex 번째 인자만 굵게. 인자 칸을 못 가르면(키워드 꼴 서명) 통째로 둔다.
  function Markup(const ASignature: string; const AIndex: Integer): string;
  begin
    var LOpen := ASignature.IndexOf('(');
    var LClose := ASignature.LastIndexOf(')');
    if (LOpen < 0) or (LClose <= LOpen) then
      Exit(CleanHtml(ASignature));

    var LArgs := ASignature.Substring(LOpen + 1, LClose - LOpen - 1).Split([',']);
    if (Length(LArgs) <= 1) and (AIndex > 0) then
      Exit(CleanHtml(ASignature));

    Result := CleanHtml(ASignature.Substring(0, LOpen + 1));
    for var I := 0 to High(LArgs) do
    begin
      if I > 0 then
        Result := Result + ',';
      if I = AIndex then
        Result := Result + '<b>' + CleanHtml(LArgs[I]) + '</b>'
      else
        Result := Result + CleanHtml(LArgs[I]);
    end;

    Result := Result + CleanHtml(ASignature.Substring(LClose));
  end;

begin
  if FMode = seLite then
  begin
    HideSignatureHelp;
    Exit;
  end;

  // 빠른 거르기 — 캐럿 줄과 그 위 몇 줄에 '(' 가 없으면 호출 안일 수 없다.
  var LPosition := TextPosition;
  var LHasParen := False;
  for var LIndex := System.Math.Max(0, LPosition.Line - 20) to System.Math.Min(LPosition.Line, Lines.Count - 1) do
    if Lines[LIndex].Contains('(') then
    begin
      LHasParen := True;
      Break;
    end;

  if not LHasParen then
  begin
    HideSignatureHelp;
    Exit;
  end;

  var LText: string;
  var LCaret: Integer;
  var LName: string;
  var LArgIndex: Integer;
  var LCallPos: Integer;
  if not CaretRegion(LText, LCaret) or not SQLCallAtCaret(LText, LCaret, LName, LArgIndex, LCallPos) then
  begin
    HideSignatureHelp;
    Exit;
  end;

  var LFound := False;
  var LInfo: TSQLFunctionInfo;
  for var LFn in TSQLDialectRegistry.Functions(Dialect) do
    if SameText(LFn.Name, LName) then
    begin
      LInfo := LFn;
      LFound := True;
      Break;
    end;

  if not LFound then
  begin
    HideSignatureHelp;
    Exit;
  end;

  var LKey := Format('%d|%d|%d|%s', [LPosition.Line, LCallPos, LArgIndex, LName]);
  if LKey <> FSignatureKey then
    TLog.Instance.Log('signature %s arg=%d', [LInfo.Signature, LArgIndex], llDebug, 'SQL');

  // 포커스가 없으면(다른 창이 앞) 띄우지 않는다 — 힌트 창이 남의 창 위에 남는다.
  if not Focused then
  begin
    HideSignatureHelp;
    FSignatureKey := LKey;
    Exit;
  end;

  if (LKey = FSignatureKey) and Assigned(FSignatureHint) and FSignatureHint.HandleAllocated then
    Exit;

  FSignatureKey := LKey;
  var LHtml := '<html><code>' + Markup(LInfo.Signature, LArgIndex) + '</code>';
  if LInfo.Description <> '' then
    LHtml := LHtml + '<br>' + CleanHtml(LInfo.Description);

  if not Assigned(FSignatureHint) then
    FSignatureHint := THintWindow.Create(Self);

  // 캐럿 줄 <b>위</b>에 띄운다 — 아래에는 자동완성 목록이 뜨므로 겹치지 않게.
  var LPoint := ClientToScreen(ViewPositionToPixels(ViewPosition));
  var LRect := FSignatureHint.CalcHintRect(560, LHtml, nil);
  OffsetRect(LRect, LPoint.X, LPoint.Y - LRect.Height - 4);
  FSignatureHint.ActivateHint(LRect, LHtml);
end;

function TSQLEditor.GetHoverInfo(const AWord: string): string;
begin
  // 주의: 린트 문제를 먼저 보인다 — 이 재정의가 부모를 부르지 않아, 문제가 걸린 테이블 이름 위에서는 테이블 정보만
  //   떠서 물결 밑줄의 까닭(과 빠른 수정 안내)을 볼 길이 없었다.
  var LIssues := MarkerMessagesAt(HoverTextPosition);
  Result := SchemaHoverInfo(AWord);
  // 스키마가 모르는 낱말(함수·키워드)은 호스트에 묻는다 — 부모(TCodeEditor)를 부르지 않으므로 여기서 직접.
  if (Result = '') and Assigned(OnHoverInfo) then
  begin
    OnHoverInfo(Self, HoverTextPosition, False, Result);
  end;

  if LIssues <> '' then
  begin
    if Result = '' then
      Result := '<html>' + LIssues
    else
      Result := Result.Replace('<html>', '<html>' + LIssues + '<hr>');
  end;
end;

function TSQLEditor.SchemaHoverInfo(const AWord: string): string;

  // 미니 HTML 파서가 '<' 를 태그 시작으로 해석하므로 사용자 텍스트(코멘트 등)의
  // 꺾쇠만 전각 기호로 치환해 마크업 깨짐을 방지한다.
  function CleanHtml(const AText: string): string;
  begin
    Result := AText.Replace('<', '〈').Replace('>', '〉');
  end;

  function ColumnFlags(const AColumn: TSQLColumnInfo): string;
  begin
    Result := '';
    if AColumn.IsPK then
      Result := 'PK';

    if not AColumn.Nullable then
    begin
      if Result <> '' then
        Result := Result + ' · ';
      Result := Result + 'NOT NULL';
    end;
  end;

  // 데이터 타입 → 카테고리별 식별 색(hex). THintWindow 의 <span style="color:#xxx"> 로 렌더.
  function TypeColorHex(const ADataType: string): string;
  begin
    var LT := ADataType.ToUpper;

    if LT.Contains('INT') or LT.Contains('SERIAL') then
    begin
      Result := '#569CD6';  // 정수 — 파랑
      Exit;
    end;

    if LT.Contains('CHAR') or LT.Contains('TEXT') or LT.Contains('CLOB') or LT.Contains('STRING') then
    begin
      Result := '#6AB874';  // 문자 — 초록
      Exit;
    end;

    if LT.Contains('REAL') or LT.Contains('FLOA') or LT.Contains('DOUB') or LT.Contains('DEC') or LT.Contains('NUM') or LT.Contains('MONEY') then
    begin
      Result := '#4EBCC4';  // 실수 — 청록
      Exit;
    end;

    if LT.Contains('BLOB') or LT.Contains('BINARY') or LT.Contains('BYTEA') then
    begin
      Result := '#DAA04E';  // 바이너리 — 호박
      Exit;
    end;

    if LT.Contains('DATE') or LT.Contains('TIME') then
    begin
      Result := '#C586C0';  // 날짜/시간 — 보라
      Exit;
    end;

    if LT.Contains('BOOL') then
    begin
      Result := '#D7BA7D';  // 불리언 — 노랑
      Exit;
    end;

    Result := '#9AA0A6';  // 기타 — 회색
  end;

  // 타입을 색 span 으로 감싸 정렬 폭까지 패딩(패딩 공백은 span 안이라 무해).
  function TypeMarkup(const ADataType: string; const APadTo: Integer): string;
  begin
    Result := '<span style="color:' + TypeColorHex(ADataType) + '">' +
      CleanHtml(ADataType.PadRight(APadTo)) + '</span>';
  end;

begin
  Result := '';
  if (FMode = seLite) or (AWord = '') then
    Exit;

  // SC HTML 힌트로 렌더하되, 열 정렬은 <code>(모노 폰트) + 공백 패딩으로 맞춘다.
  // (THintWindow 의 인라인 렌더러는 <b>/<i>/<code>/<br>/<hr> 지원 — <table> 은 미지원이라
  //  블록 표를 쓰면 셀이 한 줄로 이어진다. 모노 폭 정렬이 확실하고 단순하다.)
  var LSB := TStringBuilder.Create;
  try
    // 1) 테이블명 일치 → 헤더(이름+타입+코멘트) + 컬럼 정렬 목록
    var LTable: TSQLTableInfo;
    if FMetadataProvider.FindTable(AWord, LTable) then
    begin
      LSB.Append('<html><b>📋 ').Append(CleanHtml(LTable.TableName)).Append('</b>');
      if LTable.TableType <> '' then
        LSB.Append('  <i>').Append(CleanHtml(LTable.TableType)).Append('</i>');

      if LTable.Comment <> '' then
        LSB.Append('<br>').Append(CleanHtml(LTable.Comment));

      LSB.Append('<hr>');

      // 열 폭 산출 — 이름/타입/제약 각각 최대 길이로 공백 패딩(모노 폰트라 픽셀 정렬 보장)
      var LMaxName := 0;
      var LMaxType := 0;
      var LMaxFlags := 0;
      for var LColumn in LTable.Columns do
      begin
        if Length(LColumn.ColumnName) > LMaxName then
          LMaxName := Length(LColumn.ColumnName);

        if Length(LColumn.DataType) > LMaxType then
          LMaxType := Length(LColumn.DataType);

        if Length(ColumnFlags(LColumn)) > LMaxFlags then
          LMaxFlags := Length(ColumnFlags(LColumn));
      end;

      var LFirst := True;
      for var LColumn in LTable.Columns do
      begin
        if not LFirst then
          LSB.Append('<br>');
        LFirst := False;

        LSB.Append('<code><b>').Append(CleanHtml(LColumn.ColumnName.PadRight(LMaxName + 2))).Append('</b>');
        LSB.Append(TypeMarkup(LColumn.DataType, LMaxType + 2));

        if LColumn.Comment <> '' then
        begin
          LSB.Append(ColumnFlags(LColumn).PadRight(LMaxFlags + 2));
          LSB.Append(CleanHtml(LColumn.Comment));
        end
        else
          LSB.Append(ColumnFlags(LColumn));

        LSB.Append('</code>');
      end;

      Result := LSB.ToString;
      Exit;
    end;

    // 2) 컬럼명 일치 — 호버 위치가 속한 문장의 FROM/JOIN 테이블에서 우선 탐색.
    // (예: "SELECT status FROM orders" 의 status 호버 → orders.status 만 표시.
    //  DB 전체에서 같은 이름을 가진 테이블 나열은 문장 컨텍스트가 없을 때의 폴백.)
    var LContextTables := StatementTablesAt(HoverTextPosition.Line, HoverTextPosition.Char);

    var LMatchTables: TArray<TSQLTableInfo> := [];
    var LMatchColumns: TArray<TSQLColumnInfo> := [];

    // 1차: 문장 컨텍스트 테이블 내 매치
    if Length(LContextTables) > 0 then
      for var LTableInfo in FMetadataProvider.GetTables('') do
      begin
        var LInContext := False;
        for var LContextName in LContextTables do
          if SameText(LContextName, LTableInfo.TableName) then
          begin
            LInContext := True;
            Break;
          end;

        if not LInContext then
          Continue;

        for var LColumn in LTableInfo.Columns do
          if SameText(LColumn.ColumnName, AWord) then
          begin
            LMatchTables := LMatchTables + [LTableInfo];
            LMatchColumns := LMatchColumns + [LColumn];
          end;
      end;

    var LFromContext := Length(LMatchColumns) > 0;

    // 2차(폴백): 문장 컨텍스트에 없으면 DB 전체에서 탐색
    if not LFromContext then
      for var LTableInfo in FMetadataProvider.GetTables('') do
        for var LColumn in LTableInfo.Columns do
          if SameText(LColumn.ColumnName, AWord) then
          begin
            LMatchTables := LMatchTables + [LTableInfo];
            LMatchColumns := LMatchColumns + [LColumn];
          end;

    if Length(LMatchColumns) > 0 then
    begin
      // 행은 "테이블.컬럼" 정규화 표기 — 테이블명만 나열하면 컬럼 목록처럼 오독된다.
      LSB.Append('<html><b>🏷 ').Append(CleanHtml(AWord)).Append('</b>');
      if LFromContext then
        LSB.Append('  <i>현재 문장</i><hr>')
      else
        LSB.Append('  <i>열 — ').Append(IntToStr(Length(LMatchColumns))).Append('개 테이블</i><hr>');

      var LMaxQualified := 0;
      var LMaxType := 0;
      for var I := 0 to High(LMatchColumns) do
      begin
        var LQualifiedLen := Length(LMatchTables[I].TableName) + 1 + Length(LMatchColumns[I].ColumnName);
        if LQualifiedLen > LMaxQualified then
          LMaxQualified := LQualifiedLen;

        if Length(LMatchColumns[I].DataType) > LMaxType then
          LMaxType := Length(LMatchColumns[I].DataType);
      end;

      for var I := 0 to High(LMatchColumns) do
      begin
        if I > 0 then
          LSB.Append('<br>');

        // 테이블 부분만 굵게: carts.status — 어느 테이블의 컬럼인지 한눈에.
        var LQualifiedLen := Length(LMatchTables[I].TableName) + 1 + Length(LMatchColumns[I].ColumnName);
        LSB.Append('<code><b>').Append(CleanHtml(LMatchTables[I].TableName)).Append('</b>');
        LSB.Append('.').Append(CleanHtml(LMatchColumns[I].ColumnName));
        LSB.Append(StringOfChar(' ', LMaxQualified - LQualifiedLen + 2));
        LSB.Append(TypeMarkup(LMatchColumns[I].DataType, LMaxType + 2));
        LSB.Append(ColumnFlags(LMatchColumns[I]));

        if LMatchColumns[I].Comment <> '' then
          LSB.Append('  ').Append(CleanHtml(LMatchColumns[I].Comment));

        LSB.Append('</code>');
      end;

      Result := LSB.ToString;
      Exit;
    end;

    // 3) 함수명 일치 → 시그니처/카테고리/설명
    for var LFn in TSQLDialectRegistry.Functions(Dialect) do
      if SameText(LFn.Name, AWord) then
      begin
        LSB.Append('<html><b>ƒ ').Append(CleanHtml(LFn.Signature)).Append('</b>');
        if LFn.Category <> '' then
          LSB.Append('  <i>').Append(CleanHtml(LFn.Category)).Append('</i>');
        if LFn.Description <> '' then
          LSB.Append('<hr>').Append(CleanHtml(LFn.Description));

        Result := LSB.ToString;
        Exit;
      end;
  finally
    LSB.Free;
  end;
end;

// ─── 문장 API ─────────────────────────────────────────────────────────────────
function TSQLEditor.GetCurrentStatement(out AStartLine, AEndLine: Integer): string;
begin
  AStartLine := -1;
  AEndLine := -1;
  Result := '';

  // 주의: 캐시를 그대로 읽으면 편집 직후(디바운스 전) 실행이 고치기 전 문장을 돌린다 —
  //   'WHERE id = 1' 을 2 로 고치고 곧바로 F5 를 누르면 1 이 실행됐다(LumiQuery 실측).
  EnsureStatements;

  var LPosition := TextPosition;
  var LIndex := SQLStatementIndexAt(FStatements, LPosition.Line, LPosition.Char);
  if LIndex < 0 then
    Exit;

  AStartLine := FStatements[LIndex].StartLine;
  AEndLine := FStatements[LIndex].EndLine;
  Result := FStatements[LIndex].Text;
end;

function TSQLEditor.GetStatementCount: Integer;
begin
  EnsureStatements;
  Result := Length(FStatements);
end;

function TSQLEditor.GetStatementAt(const AIndex: Integer): string;
begin
  EnsureStatements;
  if (AIndex >= 0) and (AIndex < Length(FStatements)) then
    Result := FStatements[AIndex].Text
  else
    Result := '';
end;

procedure TSQLEditor.Execute;
begin
  ExecuteCurrentUnit; // F5 동등 — 베이스가 호출하는 hook
end;

procedure TSQLEditor.ExecuteAll;
begin
  if not Assigned(FOnExecuteAll) then
    Exit;

  var LEndLine := Lines.Count - 1;
  if LEndLine < 0 then
    LEndLine := 0;

  FOnExecuteAll(Self, Lines.Text, 0, LEndLine);
end;

procedure TSQLEditor.ExecuteCurrentUnit;
begin
  if FMode = seLite then
    Exit; // Lite — F5/실행 비활성

  if not Assigned(FOnExecute) then
    Exit;

  var LStart, LEnd: Integer;
  var LSQL := GetCurrentStatement(LStart, LEnd);
  if LStart >= 0 then
    FOnExecute(Self, LSQL, LStart, LEnd);
end;

// ─── 컨텍스트 인지 자동완성 ──────────────────────────────────────────────────
function TSQLEditor.AnalyzeCaret: TSQLCaretContext;
begin
  var LText: string;
  var LCaret: Integer;
  if not CaretRegion(LText, LCaret) then
    Exit(Default(TSQLCaretContext));

  Result := SQLAnalyzeCaret(LText, LCaret);
end;

function TSQLEditor.CaretRegion(out AText: string; out ACaret: Integer): Boolean;
begin
  var LStartLine: Integer;
  Result := CaretRegion(AText, ACaret, LStartLine);
end;

function TSQLEditor.CaretRegion(out AText: string; out ACaret, AStartLine: Integer): Boolean;
begin
  // 캐럿이 든 문장부터 읽는다. 문장 범위는 디바운스(400ms) 전이면 낡았을 수 있지만, 판정기가 캐럿 앞의
  // ';' 에서 문맥을 끊으므로 시작 줄이 조금 이른 것은 상관없다.
  // 주의: EnsureStatements 를 부르지 않는다 — 문서 전체를 다시 나누는 일이라 키 입력마다 하기엔 무겁다.
  AText := '';
  ACaret := 0;
  AStartLine := 0;
  var LPosition := TextPosition;
  if (LPosition.Line < 0) or (LPosition.Line >= Lines.Count) then
  begin
    Exit(False);
  end;

  var LStartLine := 0;
  for var LStatement in FStatements do
  begin
    if LStatement.StartLine <= LPosition.Line then
    begin
      LStartLine := LStatement.StartLine;
    end;
  end;

  // 캐럿 뒤는 FROM 절을 읽을 만큼만 — 판정기가 다음 ';' 에서 멈춘다.
  AStartLine := LStartLine;
  Result := TextRegion(LStartLine, System.Math.Min(Lines.Count - 1, LPosition.Line + 1000), AText, ACaret);
end;

function TSQLEditor.TextRegion(const AFirstLine, ALastLine: Integer; out AText: string; out ACaret: Integer): Boolean;
begin
  var LPosition := TextPosition;
  var LCaret := 0;
  var LBuilder := TStringBuilder.Create;
  try
    for var LIndex := AFirstLine to ALastLine do
    begin
      if LIndex = LPosition.Line then
      begin
        LCaret := LBuilder.Length + System.Math.Min(LPosition.Char, Lines[LIndex].Length + 1);
      end;

      LBuilder.Append(Lines[LIndex]);
      LBuilder.Append(#10);
    end;

    AText := LBuilder.ToString;
    ACaret := LCaret;
    Result := True;
  finally
    LBuilder.Free;
  end;
end;

function TSQLEditor.SpansToRanges(const AText: string; const AStartLine: Integer;
  const ASpans: TArray<TSQLTextSpan>): TArray<TEditorRange>;
begin
  // 구간 글의 자리(1부터, 줄은 #10 으로 이음) → 문서의 줄·칸. 구간은 AStartLine 줄의 첫 칸에서 시작한다.
  Result := nil;
  var LLine := AStartLine + 1;
  var LCol := 1;
  var LOffset := 1;
  for var LSpan in ASpans do
  begin
    while LOffset < LSpan.Start do
    begin
      if AText[LOffset] = #10 then
      begin
        Inc(LLine);
        LCol := 1;
      end
      else
      begin
        Inc(LCol);
      end;

      Inc(LOffset);
    end;

    var LRange: TEditorRange;
    LRange.StartLine := LLine;
    LRange.StartColumn := LCol;
    LRange.EndLine := LLine;
    LRange.EndColumn := LCol + LSpan.Length;
    Result := Result + [LRange];
  end;
end;

function TSQLEditor.RenameRangesAtCaret(out AName: string; out ARanges: TArray<TEditorRange>): Boolean;
begin
  AName := '';
  ARanges := nil;
  var LText: string;
  var LCaret: Integer;
  var LStartLine: Integer;
  var LSpans: TArray<TSQLTextSpan>;
  if not CaretRegion(LText, LCaret, LStartLine) or not SQLRenameSpans(LText, LCaret, AName, LSpans) then
    Exit(False);

  ARanges := SpansToRanges(LText, LStartLine, LSpans);
  Result := Length(ARanges) > 0;
end;

function TSQLEditor.CurrentSelectionStep: TSQLSelectionStep;
begin
  if SelectionAvailable then
  begin
    Result.StartPos := SelectionStartPosition;
    Result.EndPos := SelectionEndPosition;
    if (Result.EndPos.Line < Result.StartPos.Line) or
      ((Result.EndPos.Line = Result.StartPos.Line) and (Result.EndPos.Char < Result.StartPos.Char)) then
    begin
      var LSwap := Result.StartPos;
      Result.StartPos := Result.EndPos;
      Result.EndPos := LSwap;
    end;
  end
  else
  begin
    Result.StartPos := TextPosition;
    Result.EndPos := TextPosition;
  end;
end;

function TSQLEditor.SameStep(const ALeft, ARight: TSQLSelectionStep): Boolean;
begin
  Result := (ALeft.StartPos.Line = ARight.StartPos.Line) and (ALeft.StartPos.Char = ARight.StartPos.Char) and
    (ALeft.EndPos.Line = ARight.EndPos.Line) and (ALeft.EndPos.Char = ARight.EndPos.Char);
end;

procedure TSQLEditor.SelectStep(const AStep: TSQLSelectionStep);
begin
  TextPosition := AStep.EndPos;
  SelectionStartPosition := AStep.StartPos;
  SelectionEndPosition := AStep.EndPos;
end;

procedure TSQLEditor.ExpandSelection;
begin
  if Lines.Count = 0 then
  begin
    Exit;
  end;

  var LCurrent := CurrentSelectionStep;
  if (Length(FExpandSteps) > 0) and not SameStep(LCurrent, FExpandLast) then
  begin
    FExpandSteps := nil;
  end;

  // 문서 자리(줄·칸) ↔ 글 자리(1부터, 줄은 #10 하나) — TextRegion 이 짓는 글과 같은 규칙.
  var LText: string;
  var LCaret: Integer;
  TextRegion(0, Lines.Count - 1, LText, LCaret);
  var LHeads: TArray<Integer>;
  SetLength(LHeads, Lines.Count);
  var LHead := 1;
  for var I := 0 to Lines.Count - 1 do
  begin
    LHeads[I] := LHead;
    Inc(LHead, Lines[I].Length + 1);
  end;

  var LSpan := SQLExpandSelection(LText, LHeads[LCurrent.StartPos.Line] + LCurrent.StartPos.Char - 1,
    LHeads[LCurrent.EndPos.Line] + LCurrent.EndPos.Char - 1);
  if LSpan.Length = 0 then
  begin
    Exit;
  end;

  var LNext: TSQLSelectionStep;
  var LEndOffset := LSpan.Start + LSpan.Length;
  for var I := 0 to High(LHeads) do
  begin
    if LHeads[I] <= LSpan.Start then
    begin
      LNext.StartPos.Line := I;
      LNext.StartPos.Char := LSpan.Start - LHeads[I] + 1;
    end;

    if LHeads[I] <= LEndOffset then
    begin
      LNext.EndPos.Line := I;
      LNext.EndPos.Char := LEndOffset - LHeads[I] + 1;
    end;
  end;

  FExpandSteps := FExpandSteps + [LCurrent];
  FExpandLast := LNext;
  SelectStep(LNext);
end;

function TSQLEditor.CanExtractSubqueryToCte(out ADefaultName: string): Boolean;
begin
  ADefaultName := '';
  var LText: string;
  var LCaret: Integer;
  var LEdits: TArray<TSQLTextEdit>;
  Result := CaretRegion(LText, LCaret) and SQLSubqueryToCte(LText, LCaret, '', ADefaultName, LEdits);
end;

function TSQLEditor.ExtractSubqueryToCte(const AName: string): Boolean;

  // 구간 글 자리(1부터) → 문서 줄(1부터)·칸(1부터).
  procedure ToPosition(const AText: string; const AStartLine, AOffset: Integer; out ALine, AColumn: Integer);
  begin
    ALine := AStartLine + 1;
    var LHead := 1;
    for var I := 1 to AOffset - 1 do
    begin
      if AText[I] = #10 then
      begin
        Inc(ALine);
        LHead := I + 1;
      end;
    end;

    AColumn := AOffset - LHead + 1;
  end;

begin
  Result := False;
  var LText: string;
  var LCaret: Integer;
  var LStartLine: Integer;
  var LDefault: string;
  var LEdits: TArray<TSQLTextEdit>;
  if not CaretRegion(LText, LCaret, LStartLine) or
    not SQLSubqueryToCte(LText, LCaret, AName, LDefault, LEdits) or (Length(LEdits) = 0) then
  begin
    Exit;
  end;

  // 고치기는 뒤에서 앞 차례로 온다 — 그 차례대로 적용하면 앞 자리가 밀리지 않는다.
  BeginUndoBlock;
  try
    for var LEdit in LEdits do
    begin
      var LFix := Default(TEditorMarkerFix);
      ToPosition(LText, LStartLine, LEdit.Start, LFix.Range.StartLine, LFix.Range.StartColumn);
      ToPosition(LText, LStartLine, LEdit.Start + LEdit.Length, LFix.Range.EndLine, LFix.Range.EndColumn);
      LFix.NewText := LEdit.NewText;
      ApplyMarkerFix(LFix);
    end;
  finally
    EndUndoBlock;
  end;

  Result := True;
end;

procedure TSQLEditor.ShrinkSelection;
begin
  if (Length(FExpandSteps) = 0) or not SameStep(CurrentSelectionStep, FExpandLast) then
  begin
    FExpandSteps := nil;
    Exit;
  end;

  var LPrevious := FExpandSteps[High(FExpandSteps)];
  SetLength(FExpandSteps, Length(FExpandSteps) - 1);
  FExpandLast := LPrevious;
  if (LPrevious.StartPos.Line = LPrevious.EndPos.Line) and (LPrevious.StartPos.Char = LPrevious.EndPos.Char) then
  begin
    // 처음 자리는 선택 없는 캐럿이었다 — 캐럿만 옮기면 선택이 남으므로 시작=끝으로 접는다.
    TextPosition := LPrevious.StartPos;
    SelectionStartPosition := LPrevious.StartPos;
    SelectionEndPosition := LPrevious.StartPos;
    FExpandSteps := nil;
    Exit;
  end;

  SelectStep(LPrevious);
end;

function TSQLEditor.NameFolding: TSQLNameFolding;
begin
  case Dialect of
    sdPostgreSQL:
      Result := snfLower;
    sdOracle,
    sdFirebird,
    sdInterBase:
      Result := snfUpper;
  else
    Result := snfIgnoreCase;
  end;
end;

function TSQLEditor.UsageRangesOf(const AName: string; const AQuoted: Boolean): TArray<TEditorRange>;
begin
  Result := nil;
  if (AName = '') or (Lines.Count = 0) then
  begin
    Exit;
  end;

  var LText: string;
  var LCaret: Integer;
  TextRegion(0, Lines.Count - 1, LText, LCaret);
  Result := SpansToRanges(LText, 0, SQLNameSpansOf(LText, AName, AQuoted, NameFolding));
end;

function TSQLEditor.UsageRangesAtCaret(out AName: string; out ARanges: TArray<TEditorRange>;
  out AIsLocal, AQuoted: Boolean): Boolean;
begin
  AQuoted := False;
  // 별칭·CTE 는 그 문장 안에서만 뜻이 있다 — 다른 문장의 같은 글자는 다른 것이다.
  AIsLocal := RenameRangesAtCaret(AName, ARanges);
  if AIsLocal then
  begin
    Exit(True);
  end;

  AName := '';
  ARanges := nil;
  if Lines.Count = 0 then
  begin
    Exit(False);
  end;

  var LText: string;
  var LCaret: Integer;
  var LSpans: TArray<TSQLTextSpan>;
  if not TextRegion(0, Lines.Count - 1, LText, LCaret) or
    not SQLNameSpans(LText, LCaret, NameFolding, AName, AQuoted, LSpans) then
  begin
    Exit(False);
  end;

  // 키워드(SELECT·WHERE …)의 「사용처」는 문장 뼈대일 뿐 이름이 아니다 — 따옴표로 감싼 같은 글자는 이름이다.
  if not AQuoted and MatchText(AName, CSQLKeywords) then
  begin
    AName := '';
    Exit(False);
  end;

  ARanges := SpansToRanges(LText, 0, LSpans);
  Result := Length(ARanges) > 0;
end;

procedure TSQLEditor.ApplyRename(const ARanges: TArray<TEditorRange>; const ANewName: string);
begin
  // 뒤에서부터 바꾼다 — 앞을 먼저 바꾸면 같은 줄 뒤쪽 범위의 칸이 밀린다.
  BeginUndoBlock;
  try
    for var I := High(ARanges) downto 0 do
    begin
      var LFix := Default(TEditorMarkerFix);
      LFix.Range := ARanges[I];
      LFix.NewText := ANewName;
      ApplyMarkerFix(LFix);
    end;
  finally
    EndUndoBlock;
  end;
end;

function TSQLEditor.CollectTablesFromText(const AText: string): TArray<string>;
begin
  // 문장이 참조하는 실제 테이블 이름(하위 질의·CTE 제외) — 호버의 「현재 문장」 판정용.
  Result := [];
  var LCtes: TArray<TSQLCteRef>;
  for var LRef in SQLExtractTableRefs(AText, LCtes) do
  begin
    if LRef.Kind = trkTable then
    begin
      Result := Result + [LRef.Name];
    end;
  end;
end;

function TSQLEditor.ColumnsOfRef(const ARef: TSQLTableRef; const ACtes: TArray<TSQLCteRef>): TArray<TSQLColumnInfo>;

  function FromNames(const ANames: TArray<string>): TArray<TSQLColumnInfo>;
  begin
    Result := nil;
    for var LName in ANames do
    begin
      var LColumn := Default(TSQLColumnInfo);
      LColumn.ColumnName := LName;
      LColumn.Nullable := True;
      Result := Result + [LColumn];
    end;
  end;

begin
  // 하위 질의·별칭 열 목록이 있으면 그것이 그 참조의 열이다.
  if Length(ARef.Columns) > 0 then
  begin
    Exit(FromNames(ARef.Columns));
  end;

  if ARef.Kind = trkDerived then
  begin
    Exit(nil);
  end;

  // CTE 이름이 테이블보다 먼저다 — 같은 이름의 실제 테이블을 가린다(SQL 의 이름 찾기 규칙).
  for var LCte in ACtes do
  begin
    if SameText(LCte.Name, ARef.Name) then
    begin
      Exit(FromNames(LCte.Columns));
    end;
  end;

  Result := SchemaColumns(ARef.Schema, ARef.Name);
end;

function TSQLEditor.IsFunctionAvailable(const AName: string): Boolean;
begin
  Result := not Assigned(FOnFunctionAvailable) or FOnFunctionAvailable(AName);
end;

function TSQLEditor.IsLocalTable(const ATable: TSQLTableInfo): Boolean;
begin
  Result := (ATable.Schema = '') or (FDefaultSchema = '') or SameText(ATable.Schema, FDefaultSchema);
end;

function TSQLEditor.SchemaColumns(const ASchema, AName: string): TArray<TSQLColumnInfo>;
begin
  // 스키마를 적었으면 그 스키마에서만 — 같은 이름이 기본 스키마에도 있으면 FindColumns 는 그쪽을 준다.
  if (ASchema = '') or SameText(ASchema, FDefaultSchema) then
    Exit(FMetadataProvider.FindColumns(AName));

  Result := nil;
  for var LTable in FMetadataProvider.GetTables('') do
    if SameText(LTable.Schema, ASchema) and SameText(LTable.TableName, AName) then
      Exit(LTable.Columns);
end;

function TSQLEditor.QuoteName(const AName: string): string;

  function IsPlain: Boolean;
  begin
    if (AName = '') or not (AName[1].IsLetter or (AName[1] = '_')) then
      Exit(False);

    for var LChar in AName do
      if not (LChar.IsLetterOrDigit or (LChar = '_') or (LChar = '$')) then
        Exit(False);

    // 예약어는 따옴표 없이 쓸 수 없다 — 열 이름 order·user·group 따위.
    for var LWord in ['SELECT', 'FROM', 'WHERE', 'GROUP', 'ORDER', 'BY', 'HAVING', 'TABLE', 'INDEX', 'KEY',
      'PRIMARY', 'FOREIGN', 'REFERENCES', 'USER', 'JOIN', 'ON', 'AND', 'OR', 'NOT', 'NULL', 'IS', 'IN', 'AS',
      'CASE', 'WHEN', 'THEN', 'ELSE', 'END', 'INSERT', 'UPDATE', 'DELETE', 'INTO', 'VALUES', 'SET', 'CREATE',
      'DROP', 'ALTER', 'UNION', 'ALL', 'DISTINCT', 'LIMIT', 'CHECK', 'DEFAULT', 'COLUMN', 'CONSTRAINT', 'UNIQUE',
      'BETWEEN', 'LIKE', 'EXISTS', 'TO', 'DESC', 'ASC', 'LEFT', 'RIGHT', 'INNER', 'OUTER', 'FULL', 'CROSS'] do
      if SameText(LWord, AName) then
        Exit(False);

    // 주의: 대소문자를 접는 DB — PostgreSQL 은 따옴표 없는 이름을 소문자로, Oracle 은 대문자로 바꿔 찾는다.
    //   그래서 "MyTable" 처럼 섞어 만든 이름은 따옴표 없이 쓰면 「없는 테이블」이 된다.
    if (Dialect = sdPostgreSQL) and (AName <> AName.ToLower) then
      Exit(False);

    if (Dialect = sdOracle) and (AName <> AName.ToUpper) then
      Exit(False);

    Result := True;
  end;

begin
  if IsPlain then
    Exit(AName);

  case Dialect of
    sdMySQL,
    sdMariaDB:
      Result := '`' + AName.Replace('`', '``') + '`';
    sdSQLServer:
      Result := '[' + AName.Replace(']', ']]') + ']';
  else
    Result := '"' + AName.Replace('"', '""') + '"';
  end;
end;

function TSQLEditor.ResolveQualifier(const AContext: TSQLCaretContext; out AColumns: TArray<TSQLColumnInfo>): Boolean;
begin
  // 점 앞 이름 → 그 문장의 별칭 → 테이블 이름 → CTE → 스키마의 테이블 이름 순으로 찾는다.
  // 주의: 문장 안에서만 찾는다 — 옛 판정은 문서 전체에서 별칭을 찾아 다른 문장의 같은 별칭을 먼저 잡았다.
  AColumns := nil;
  var LName := AContext.Qualifier;
  if LName = '' then
    Exit(False);

  // INSERT 열 목록·a.b.(스키마.테이블.) 은 이름이 곧 테이블이다.
  if (AContext.Place = scpInsertColumns) or (AContext.QualifierSchema <> '') then
  begin
    AColumns := SchemaColumns(AContext.QualifierSchema, LName);
    Exit(Length(AColumns) > 0);
  end;

  for var LRef in AContext.Refs do
  begin
    if SameText(LRef.Alias, LName) then
    begin
      AColumns := ColumnsOfRef(LRef, AContext.Ctes);
      Exit(True);
    end;
  end;

  for var LRef in AContext.Refs do
  begin
    // 주의: 열이 없으면 이 참조가 아니다 — 「FROM public.」 을 치는 중이면 public 자체가 참조로 읽힌다(스키마 이름).
    if (LRef.Alias = '') and SameText(LRef.Name, LName) then
    begin
      AColumns := ColumnsOfRef(LRef, AContext.Ctes);
      if Length(AColumns) > 0 then
        Exit(True);
    end;
  end;

  var LDirect := Default(TSQLTableRef);
  LDirect.Name := LName;
  AColumns := ColumnsOfRef(LDirect, AContext.Ctes);
  Result := Length(AColumns) > 0;
end;

function TSQLEditor.SourceRefs(const AContext: TSQLCaretContext): TArray<TSQLTableRef>;
begin
  // 열 후보의 출처 — INSERT INTO 의 대상은 뺀다(INSERT … SELECT 의 SELECT 는 FROM 테이블의 열을 쓴다).
  Result := nil;
  for var LRef in AContext.Refs do
  begin
    if not LRef.IsInsertTarget then
    begin
      Result := Result + [LRef];
    end;
  end;
end;

function TSQLEditor.StatementTablesAt(const ALine, AChar: Integer): TArray<string>;
begin
  // 지정 텍스트 좌표(예: 호버 위치)가 속한 문장의 FROM/JOIN 테이블 수집.
  // 문장 밖이면 빈 배열 — 호출자가 전체 폴백 여부를 결정한다.
  Result := [];

  var LIndex := SQLStatementIndexAt(FStatements, ALine, AChar);
  if (LIndex >= 0) and (LIndex < Length(FStatements)) then
    Result := CollectTablesFromText(FStatements[LIndex].Text);
end;

class procedure TSQLEditor.RecordUsage(const AKey: string);
begin
  var LUsage: TSQLCompletionUsage;
  LUsage.Score := UsageScore(AKey) + 1;
  LUsage.Seq := FUsageSeq;
  FUsage.AddOrSetValue(AKey, LUsage);
end;

procedure TSQLEditor.DoCompletionProposalInserted(const AKeyword: string);
begin
  if AKeyword <> '' then
  begin
    Inc(FUsageSeq);
    var LKey := AKeyword.ToUpper;
    RecordUsage(LKey);
    if FCompletionClause <> '' then
    begin
      RecordUsage(FCompletionClause + USAGE_CLAUSE_SEPARATOR + LKey);
    end;
  end;

  inherited;
end;

function TSQLEditor.IsSnippetSessionActive: Boolean;
begin
  // 기본: 세션 없음. 호스트(앱) 서브클래스가 탭스톱 세션 중이면 override 로 True 반환.
  Result := False;
end;

procedure TSQLEditor.HandleCompletionProposal(const ASender: TObject;
  var AParams: TCompletionProposalParams);
var
  LContext: TSQLCaretContext;
  LWord: string;

  procedure AddItem(const AKeyword, ADescription: string; const AKind: TTextEditorCompletionItemKind;
    const AInsertText: string = '');
  begin
    var LItem := Default(TTextEditorCompletionProposalItem);
    LItem.Keyword := AKeyword;
    LItem.Description := ADescription;
    LItem.SnippetIndex := -1;
    LItem.Kind := AKind;
    LItem.InsertText := AInsertText;
    AParams.Items.Add(LItem);
  end;

  // 앞글자, 또는 낱말 조각의 앞('_' 뒤·대문자 경계)이 맞으면 받는다 — 팝업의 MatchWordParts 와 같은 규칙.
  function Matches(const AName: string): Boolean;
  begin
    if (LWord = '') or AName.ToUpper.StartsWith(LWord) then
      Exit(True);

    // 한 글자로는 조각을 보지 않는다 — 'A' 에 skills_and_expertise 같은 이름이 쏟아져 AND 를 가렸다.
    if LWord.Length < 2 then
      Exit(False);

    for var I := 2 to AName.Length do
      if (CharInSet(AName[I - 1], ['_', '.', ' ']) or (AName[I].IsUpper and AName[I - 1].IsLower)) and
        Copy(AName, I, LWord.Length).ToUpper.Equals(LWord) then
        Exit(True);

    Result := False;
  end;

  function QualifierOf(const ARef: TSQLTableRef): string;
  begin
    Result := ARef.Alias;
    if Result = '' then
      Result := ARef.Name;
  end;

  // 테이블 AFrom 의 외래 키 중 ATo 를 가리키는 것 — 참조 열을 비워 둔 외래 키(REFERENCES t)는 ATo 의 기본 키로 본다.
  function ForeignKeys(const AFrom, ATo: string; out APairs: TArray<TPair<string, string>>): Boolean;
  begin
    APairs := nil;
    for var LColumn in FMetadataProvider.FindColumns(AFrom) do
    begin
      if not SameText(LColumn.FKTable, ATo) then
        Continue;

      var LTarget := LColumn.FKColumn;
      if LTarget = '' then
        for var LPk in FMetadataProvider.FindColumns(ATo) do
          if LPk.IsPK then
          begin
            LTarget := LPk.ColumnName;
            Break;
          end;

      if LTarget <> '' then
        APairs := APairs + [TPair<string, string>.Create(LColumn.ColumnName, LTarget)];
    end;

    Result := Length(APairs) > 0;
  end;

  // JOIN t2 ON | — 방금 붙인 테이블과 앞 테이블들을 잇는 외래 키 조건을 통째로 권한다.
  procedure AddJoinConditions;
  begin
    var LBefore: TArray<TSQLTableRef> := nil;
    for var LRef in SourceRefs(LContext) do
      if (LRef.Kind = trkTable) and (LRef.Pos < LContext.JoinOnPos) then
        LBefore := LBefore + [LRef];

    if Length(LBefore) < 2 then
      Exit;

    var LJoined := LBefore[High(LBefore)];
    for var I := 0 to High(LBefore) - 1 do
    begin
      var LOther := LBefore[I];
      var LPairs: TArray<TPair<string, string>>;

      if ForeignKeys(LJoined.Name, LOther.Name, LPairs) then
        for var LPair in LPairs do
        begin
          var LCondition := QuoteName(QualifierOf(LJoined)) + '.' + QuoteName(LPair.Key) + ' = ' +
            QuoteName(QualifierOf(LOther)) + '.' + QuoteName(LPair.Value);
          if Matches(LCondition) then
            AddItem(LCondition, FK_JOIN_DESCRIPTION, cikColumn);
        end;

      if ForeignKeys(LOther.Name, LJoined.Name, LPairs) then
        for var LPair in LPairs do
        begin
          var LCondition := QuoteName(QualifierOf(LJoined)) + '.' + QuoteName(LPair.Value) + ' = ' +
            QuoteName(QualifierOf(LOther)) + '.' + QuoteName(LPair.Key);
          if Matches(LCondition) then
            AddItem(LCondition, FK_JOIN_DESCRIPTION, cikColumn);
        end;
    end;
  end;

  // 자주·최근 고른 이름을 같은 무리(종류) 안에서 앞으로 — 무리의 차례(열 → 함수 → 키워드)는 그대로 둔다.
  procedure ReorderByUsage;
  begin
    if (FUsage.Count = 0) or (AParams.Items.Count < 2) then
      Exit;

    var LGroups := TDictionary<string, Integer>.Create;
    try
      var LRanked: TArray<TRanked>;
      SetLength(LRanked, AParams.Items.Count);
      for var I := 0 to AParams.Items.Count - 1 do
      begin
        var LItem := AParams.Items[I];
        // 외래 키 조인 조건은 열과 같은 종류지만 따로 묶는다 — 자주 고른 열이 그 위로 올라가지 않게.
        var LGroup := IntToStr(Ord(LItem.Kind));
        if LItem.Description = FK_JOIN_DESCRIPTION then
          LGroup := LGroup + 'fk';
        // 주의: 서버 버전에서 쓸 수 없는 함수도 따로 묶는다 — 함수 무리에 섞이면 사용 점수로 키워드·스니펫보다 앞에 선다.
        if LItem.Description.StartsWith(STextEditorSQLEditorUnavailable) then
          LGroup := LGroup + 'na';
        if not LGroups.ContainsKey(LGroup) then
          LGroups.Add(LGroup, LGroups.Count);

        LRanked[I].Group := LGroups[LGroup];
        var LKey := LItem.Keyword.ToUpper;
        LRanked[I].Score := UsageScore(LKey);
        if FCompletionClause <> '' then
          LRanked[I].Score := LRanked[I].Score +
            USAGE_CLAUSE_WEIGHT * UsageScore(FCompletionClause + USAGE_CLAUSE_SEPARATOR + LKey);
        LRanked[I].Index := I;
        LRanked[I].Item := LItem;
      end;

      // 무리 → 점수 높은 것 → 원래 차례(같으면 안정).
      TArray.Sort<TRanked>(LRanked, TComparer<TRanked>.Construct(
        function(const ALeft, ARight: TRanked): Integer
        begin
          Result := ALeft.Group - ARight.Group;
          if Result = 0 then
            Result := CompareValue(ARight.Score, ALeft.Score);
          if Result = 0 then
            Result := ALeft.Index - ARight.Index;
        end));

      AParams.Items.Clear;
      for var LEntry in LRanked do
        AParams.Items.Add(LEntry.Item);
    finally
      LGroups.Free;
    end;
  end;

  // 이름을 넣을 글 — 따옴표를 연 채 치고 있으면 닫는 글자만 붙이고, 아니면 필요할 때 따옴표로 감싼다.
  function InsertOf(const AName: string): string;
  begin
    if LContext.QuoteOpen = '[' then
      Exit(AName + ']');

    if LContext.QuoteOpen <> #0 then
      Exit(AName + LContext.QuoteOpen);

    Result := QuoteName(AName);
    if Result = AName then
      Result := '';
  end;

  function ColumnDetail(const ATable: string; const AColumn: TSQLColumnInfo): string;
  begin
    Result := AColumn.DataType;
    if ATable <> '' then
      Result := ATable + ' · ' + Result;
    if AColumn.IsPK then
      Result := Result + ' PK';
    if AColumn.Comment <> '' then
      Result := Result + ' — ' + AColumn.Comment;
  end;

  procedure AddColumns(const AColumns: TArray<TSQLColumnInfo>; const ATable: string);
  begin
    for var LColumn in AColumns do
      if Matches(LColumn.ColumnName) then
        AddItem(LColumn.ColumnName, ColumnDetail(ATable, LColumn), cikColumn, InsertOf(LColumn.ColumnName));
  end;

  procedure AddTables;
  begin
    // CTE 가 먼저다 — 그 문장에서만 쓰는 이름이라 찾는 사람이 더 분명하다.
    for var LCte in LContext.Ctes do
      if Matches(LCte.Name) then
        AddItem(LCte.Name, 'CTE', cikTable, InsertOf(LCte.Name));

    var LTables := FMetadataProvider.GetTables('');
    TArray.Sort<TSQLTableInfo>(LTables, TComparer<TSQLTableInfo>.Construct(
      function(const ALeft, ARight: TSQLTableInfo): Integer
      begin
        Result := CompareText(ALeft.TableName, ARight.TableName);
      end));

    // JOIN 뒤면 앞 테이블과 외래 키로 이어진 테이블을 먼저 — 대개 그것을 붙이려는 것이다.
    var LRelated := TDictionary<string, string>.Create;
    try
      if LContext.AfterJoin then
        for var LRef in SourceRefs(LContext) do
        begin
          if (LRef.Kind <> trkTable) or SameText(LRef.Name, LContext.CurrentWord) then
            Continue;

          for var LTable in LTables do
          begin
            if not IsLocalTable(LTable) then
              Continue;

            var LPairs: TArray<TPair<string, string>>;
            if (ForeignKeys(LTable.TableName, LRef.Name, LPairs) or ForeignKeys(LRef.Name, LTable.TableName, LPairs)) and
              not LRelated.ContainsKey(LTable.TableName.ToUpper) then
              LRelated.Add(LTable.TableName.ToUpper, LRef.Name);
          end;
        end;

      for var LTable in LTables do
        if LRelated.ContainsKey(LTable.TableName.ToUpper) and Matches(LTable.TableName) then
          AddItem(LTable.TableName, 'FK ↔ ' + LRelated[LTable.TableName.ToUpper], cikTable, InsertOf(LTable.TableName));

      for var LTable in LTables do
      begin
        // 다른 스키마의 테이블은 「스키마.테이블」 로 — 이름만 넣으면 기본 스키마에서 찾아 없는 테이블이 된다.
        if not IsLocalTable(LTable) then
        begin
          var LQualified := LTable.Schema + '.' + LTable.TableName;
          if Matches(LQualified) and (LContext.QuoteOpen = #0) then
            AddItem(LQualified, 'Table · ' + LTable.Schema, cikTable,
              QuoteName(LTable.Schema) + '.' + QuoteName(LTable.TableName));
          Continue;
        end;

        if LRelated.ContainsKey(LTable.TableName.ToUpper) or not Matches(LTable.TableName) then
          Continue;

        var LDetail := LTable.TableType;
        if LDetail = '' then
          LDetail := 'Table';
        if LTable.Comment <> '' then
          LDetail := LDetail + ' — ' + LTable.Comment;
        AddItem(LTable.TableName, LDetail, cikTable, InsertOf(LTable.TableName));
      end;
    finally
      LRelated.Free;
    end;
  end;

  procedure AddKeywords;
  begin
    for var LKeyword in DialectKeywords do
      if Matches(LKeyword) then
        AddItem(LKeyword, 'Keyword', cikKeyword);
  end;

  // AAvailable = 이번에 넣을 무리 — 쓸 수 있는 것 먼저, 쓸 수 없는 것은 맨 끝에 따로 부른다.
  procedure AddFunctions(const AAvailable: Boolean);
  begin
    for var LFn in TSQLDialectRegistry.Functions(Dialect) do
      if Matches(LFn.Name) and (IsFunctionAvailable(LFn.Name) = AAvailable) then
      begin
        var LDetail := LFn.Signature;
        if LFn.Category <> '' then
          LDetail := '[' + LFn.Category + '] ' + LDetail;
        if LFn.Description <> '' then
          LDetail := LDetail + ' — ' + LFn.Description;
        if not AAvailable then
        begin
          LDetail := STextEditorSQLEditorUnavailable + LDetail;
        end;
        AddItem(LFn.Name, LDetail, cikFunction);
      end;
  end;

  // AWithSnippets = 키워드 자리(문장 처음·절 사이) — 키워드가 먼저다. 아니면 식 자리라 함수가 먼저다.
  procedure AddKeywordsAndFunctions(const AWithSnippets: Boolean);
  begin
    // 스니펫 탭스톱 세션 중(placeholder 안)에는 식별자만 의미가 있다.
    if IsSnippetSessionActive then
      Exit;

    if AWithSnippets then
    begin
      AddKeywords;
      AddFunctions(True);
    end
    else
    begin
      AddFunctions(True);
      AddKeywords;
    end;

    if not AWithSnippets then
    begin
      AddFunctions(False);
      Exit;
    end;

    // 스니펫(호스트가 CompletionProposal.Snippets 에 등록) — SnippetIndex 로 연결해 수락 시
    //   팝업이 OnSnippetExecute 발화(호스트가 멀티 탭스톱 처리).
    for var LSnipIdx := 0 to CompletionProposal.Snippets.Items.Count - 1 do
    begin
      var LSnip := CompletionProposal.Snippets.Item[LSnipIdx];
      if Matches(LSnip.Keyword) then
      begin
        var LSnipListItem := Default(TTextEditorCompletionProposalItem);
        LSnipListItem.Keyword := LSnip.Keyword;
        LSnipListItem.Description := LSnip.Description;
        if LSnipListItem.Description = '' then
          LSnipListItem.Description := 'Snippet';
        LSnipListItem.SnippetIndex := LSnipIdx;
        LSnipListItem.Kind := cikSnippet;
        AParams.Items.Add(LSnipListItem);
      end;
    end;

    AddFunctions(False);
  end;

  procedure AddStatementColumns;
  begin
    // 같은 이름이 둘 이상의 테이블에 있으면 별칭을 붙여 넣는다 — 이름만 넣으면 곧바로 모호한 열(SQL203)이 된다.
    var LRefs := SourceRefs(LContext);
    var LCounts := TDictionary<string, Integer>.Create;
    try
      for var LRef in LRefs do
        for var LColumn in ColumnsOfRef(LRef, LContext.Ctes) do
        begin
          var LKey := LColumn.ColumnName.ToUpper;
          var LCount := 0;
          LCounts.TryGetValue(LKey, LCount);
          LCounts.AddOrSetValue(LKey, LCount + 1);
        end;

      for var LRef in LRefs do
      begin
        var LQualifier := LRef.Alias;
        if LQualifier = '' then
          LQualifier := LRef.Name;

        var LTableLabel := LRef.Name;
        if LTableLabel = '' then
          LTableLabel := LRef.Alias;

        for var LColumn in ColumnsOfRef(LRef, LContext.Ctes) do
        begin
          if not Matches(LColumn.ColumnName) then
            Continue;

          var LInsert := InsertOf(LColumn.ColumnName);
          if (LCounts[LColumn.ColumnName.ToUpper] > 1) and (LQualifier <> '') and (LContext.QuoteOpen = #0) then
            LInsert := QuoteName(LQualifier) + '.' + QuoteName(LColumn.ColumnName);

          AddItem(LColumn.ColumnName, ColumnDetail(LTableLabel, LColumn), cikColumn, LInsert);
        end;
      end;
    finally
      LCounts.Free;
    end;
  end;

begin
  if FMode = seLite then
    Exit;

  // 컨텍스트 배타 — 에디터 기본 자동 추가(하이라이터 키워드/문서 단어/스니펫)를 모두 꺼서
  // 우리가 채운 컨텍스트 항목만 보이게 한다. 순서도 우리가 정한다(열 → 함수 → 키워드).
  AParams.Options.AddHighlighterKeywords := False;
  AParams.Options.ParseItemsFromText := False;
  AParams.Options.AddSnippets := False;
  AParams.Options.ShowDescription := True;
  AParams.Options.SortByKeyword := False;
  AParams.Options.SortByDescription := False;
  AParams.Options.MatchWordParts := True;

  LContext := AnalyzeCaret;
  FCompletionClause := LContext.Clause;
  // 주의: AParams.LastWord 로 거르지 않는다 — 베이스는 점·빈칸을 거슬러 <b>앞 낱말</b>을 돌려준다
  //   (「p.」 에서 'p', 「FROM 」 에서 'FROM'). 그대로 쓰면 p. 뒤 열이 P 로 시작하는 것만 남았다.
  LWord := LContext.CurrentWord.ToUpper;

  // 문자열·주석 안, 별칭을 짓는 자리 — Ctrl+Space 로 불러도 낼 것이 없다.
  if LContext.Place = scpNone then
  begin
    TLog.Instance.Log('completion ctx=NONE word=%s', [LContext.CurrentWord], llDebug, 'SQL');
    Exit;
  end;

  // 자동완성은 둘째 글자부터 표시(빈/짧은 입력에 팝업 남발 방지). 점 뒤 열 완성과 Ctrl+Space(Manual)는
  //   명시 호출이라 글자수와 무관하게 표시.
  //   주의: 자동 호출은 글자 키를 <b>누르는 순간</b>(KeyDown) 온다 — 그 글자는 아직 들어가기 전이라
  //     둘째 글자를 누를 때 이미 친 글자는 하나다. 「< 2」로 재면 셋째 글자에야 떴다.
  //   주의: ON 바로 뒤는 예외 — 외래 키 조인 조건은 별칭 첫 글자부터 보여야 한다(둘째 글자는 대개 '.' 이라 점 문맥으로 넘어간다).
  if (not AParams.Options.Manual) and (LContext.Place <> scpDot) and (LContext.JoinOnPos = 0) and
    (LContext.CurrentWord.Length < 1) then
    Exit;

  case LContext.Place of
    scpDot,
    scpInsertColumns:
      begin
        var LColumns: TArray<TSQLColumnInfo>;
        if ResolveQualifier(LContext, LColumns) then
        begin
          AddColumns(LColumns, '');
        end
        else
        if LContext.Place = scpDot then
        begin
          // 점 앞이 테이블이 아니면 스키마로 본다 — public. → 그 스키마의 테이블.
          for var LTable in FMetadataProvider.GetTables('') do
            if SameText(LTable.Schema, LContext.Qualifier) and Matches(LTable.TableName) then
              AddItem(LTable.TableName, 'Table', cikTable, InsertOf(LTable.TableName));
        end;
      end;
    scpTable:
      AddTables;
    scpColumn:
      begin
        // 주의: 열 자리에서도 함수·키워드를 함께 낸다 — WHERE a = 1 AN 의 AND, SELECT COU 의 COUNT 가 사라졌었다.
        if LContext.JoinOnPos > 0 then
          AddJoinConditions;

        AddStatementColumns;
        AddKeywordsAndFunctions(False);
      end;
    scpKeyword:
      AddKeywordsAndFunctions(True);
  end;

  ReorderByUsage;

  // 진단 — 앞쪽 후보 몇 개를 함께 남긴다(어느 문맥에서 무엇이 먼저 떴는지 로그만으로 확인할 수 있게).
  var LHead := '';
  for var I := 0 to System.Math.Min(AParams.Items.Count, 6) - 1 do
    LHead := LHead + AParams.Items[I].Keyword + ' | ';

  TLog.Instance.Log('completion ctx=%d word=%s qual=%s items=%d head=%s',
    [Ord(LContext.Place), LContext.CurrentWord, LContext.Qualifier, AParams.Items.Count, LHead], llDebug, 'SQL');
end;

var
  EditorResStrings: array[0..2] of TResStringItem;

initialization
  EditorResStrings[0].Res := @STextEditorSQLEditorUsageLoadFailed; EditorResStrings[0].Name := 'STextEditorSQLEditorUsageLoadFailed';
  EditorResStrings[1].Res := @STextEditorSQLEditorInsertCountMismatch; EditorResStrings[1].Name := 'STextEditorSQLEditorInsertCountMismatch';
  EditorResStrings[2].Res := @STextEditorSQLEditorUnavailable; EditorResStrings[2].Name := 'STextEditorSQLEditorUnavailable';
  RegisterLangStrings('Vcl.TextEditor.SQL.Editor', EditorResStrings);

finalization
  UnregisterLangStrings(EditorResStrings);

end.