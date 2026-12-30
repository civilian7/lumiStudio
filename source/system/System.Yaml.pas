/// <summary>
///   YAML 1.2.2 parser/writer (nested block + flow + multi-document) + a 2-level configuration file facade.
/// </summary>
/// <remarks>
///  This unit provides both ways of use:
///   1) <c>TYaml</c>: simple 'section.key = value' configuration files (2-level INI-style YAML)
///   2) <c>TYamlDoc</c>: tree of nested map/seq/scalar/null nodes + multi-document
///
///  What <c>TYamlDoc</c> supports:
///   * Block mappings (<c>key: value</c>) / sequences (<c>- item</c>) / nesting
///   * Flow style <c>{a: 1, b: [x, y]}</c> · <c>[1, 2, 3]</c>
///   * Plain/single-quoted (<c>''</c> escape)/double-quoted (<c>\n \t \r \\ \" \xNN \uNNNN</c>)
///   * Block literal <c>|</c> · folded <c>&gt;</c> · chomping <c>-</c> (strip)/none (clip)/<c>+</c> (keep)
///   * Explicit null (<c>null/Null/NULL/~/&lt;empty&gt;</c>) → <c>yknNull</c> node
///   * Explicit tags <c>!!str / !!null / !!int / !!bool / !&lt;custom&gt;</c>: recognized and preserved (they affect
///     scalar interpretation)
///   * Anchors <c>&amp;name</c> · aliases <c>*name</c> · merge key <c>&lt;&lt;: *name</c>
///   * Multi-document (<c>---</c> / <c>...</c>): <c>LoadAllDocuments</c>
///   * Comments (line + inline + <c>#</c> protected inside quotes): full-line comments are kept as the <c>Comment</c>
///     of the following key or item and come back when written again. End-of-line and end-of-file comments are
///     discarded
///
///  Not supported (rare in the specification or deliberately excluded):
///   * Complex keys (<c>?</c> indicator)
///   * All directives (<c>%YAML</c> and so on: ignored)
///   * External tag resolvers (tags are only preserved as node metadata)
/// </remarks>
unit System.Yaml;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.IOUtils;
{$ENDREGION}

resourcestring
  SYamlNestingDepthExceeded = 'YAML 중첩 깊이 초과(%d): 조작된 입력 의심';
  SYamlNodeBudgetExceeded = 'YAML 노드 예산 초과(%d): 별칭 폭탄 의심';
  SYamlReadFileFailed = 'YAML 파일 읽기 실패: %s (%s: %s)';

type
  /// <summary>Raised when the nesting depth or node count limit is exceeded during YAML parsing.</summary>
  EYamlError = class(Exception);

  /// <summary>
  ///   Node kind. null is explicit and distinct from nil.
  /// </summary>
  TYamlNodeKind = (
    yknNull,
    yknScalar,
    yknMap,
    yknSeq
  );

  /// <summary>
  ///   Scalar notation style (information for the writer and debugging).
  /// </summary>
  TYamlScalarStyle = (
    yssPlain,
    yssSingle,
    yssDouble,
    yssLiteral,
    yssFolded
  );

  TYamlNode = class;
  TYamlDoc = class;

  /// <summary>
  ///   Nested YAML node (the four kinds null/scalar/map/seq).
  /// </summary>
  TYamlNode = class
  private
    FAnchor: string;       // &name
    FComment: string;
    FKind: TYamlNodeKind;
    FMap: TObjectDictionary<string, TYamlNode>;
    FMapKeys: TStringList; // preserves insertion order
    FScalar: string;
    FScalarStyle: TYamlScalarStyle;
    FSeq: TObjectList<TYamlNode>;
    FTag: string;          // !!str, !!int, !<custom>

    function  GetKeys: TArray<string>;
    function  GetMap(const AKey: string): TYamlNode;
    function  GetSeqCount: Integer;
    function  GetSeqItem(AIndex: Integer): TYamlNode;
    procedure SetKindInternal(AKind: TYamlNodeKind);
    /// <summary>Puts numbers and Booleans in plain notation (shared by <c>SetInt</c>, <c>SetBool</c>,
/// <c>SetFloat</c>).</summary>
    procedure SetTyped(const AKey, AValue: string);
  public
    constructor Create(AKind: TYamlNodeKind = yknMap);
    destructor Destroy; override;

    /// <summary>Frees the child nodes of maps and sequences and empties the scalar value. The node kind and metadata are
/// kept.</summary>
    procedure Clear;
    /// <summary>Returns true if the node kind is the explicit <c>yknNull</c>.</summary>
    function  IsNull: Boolean; inline;

    { map operations }
    /// <summary>Returns true if the map has the given key.</summary>
    function  HasKey(const AKey: string): Boolean;
    /// <summary>Removes the given key from the map and frees its value node.</summary>
    procedure Remove(const AKey: string);
    /// <summary>Reads the text value of a scalar at the given key of the map. Gives the default if the key is missing or
/// it is not a scalar.</summary>
    function  GetStr(const AKey: string; const ADefault: string = ''): string;
    /// <summary>Reads a map scalar as <c>Integer</c>. Gives the default if there is no value, conversion fails or it is
/// out of range.</summary>
    function  GetInt(const AKey: string; ADefault: Integer = 0): Integer;
    /// <summary>Reads a map scalar, case-insensitively, as <c>true</c>, <c>yes</c>, <c>1</c> or <c>false</c>, <c>no</c>,
/// <c>0</c>, and gives the default otherwise.</summary>
    function  GetBool(const AKey: string; ADefault: Boolean = False): Boolean;
    /// <summary>Reads a map scalar as a floating-point number using <c>.</c> as the decimal point. Gives the default if
/// there is no value or conversion fails.</summary>
    function  GetFloat(const AKey: string; ADefault: Double = 0): Double;
    /// <summary>
    ///   Puts a text value. Text that would read as a number, Boolean or null (<c>'10'</c>, <c>'true'</c>) is marked
    ///   for quoted notation so that it comes back as text when read again. To put it as a number use <c>SetInt</c>,
    ///   <c>SetFloat</c> or <c>SetBool</c>.
    /// </summary>
    procedure SetStr(const AKey, AValue: string);
    /// <summary>Puts an integer at the given key of the map as a plain scalar.</summary>
    procedure SetInt(const AKey: string; AValue: Integer);
    /// <summary>Puts <c>true</c> or <c>false</c> at the given key of the map as a plain scalar.</summary>
    procedure SetBool(const AKey: string; AValue: Boolean);
    /// <summary>Puts a floating-point number using <c>.</c> as the decimal point at the given key of the map as a plain
/// scalar.</summary>
    procedure SetFloat(const AKey: string; AValue: Double);
    /// <summary>Puts an explicit null node at the given key of the map.</summary>
    procedure SetNull(const AKey: string);
    /// <summary>
    ///   Sub-map node (created if missing).
    /// </summary>
    function EnsureMap(const AKey: string): TYamlNode;
    /// <summary>
    ///   Sub-sequence node (created if missing).
    /// </summary>
    function EnsureSeq(const AKey: string): TYamlNode;
    /// <summary>
    ///   Attaches an already created node to a key (ownership transferred).
    /// </summary>
    procedure SetNode(const AKey: string; ANode: TYamlNode);

    { sequence operations }
    /// <summary>Adds a new map at the end of the sequence and returns it. Gives <c>nil</c> if it is not a
/// sequence.</summary>
    function  AddMap: TYamlNode;
    /// <summary>Adds a new sequence at the end of the sequence and returns it. Gives <c>nil</c> if it is not a
/// sequence.</summary>
    function  AddSeq: TYamlNode;
    /// <summary>Adds a scalar holding a text value at the end of the sequence and returns it. Gives <c>nil</c> if it is
/// not a sequence.</summary>
    function  AddScalar(const AValue: string): TYamlNode;
    /// <summary>Adds an explicit null node at the end of the sequence and returns it. Gives <c>nil</c> if it is not a
/// sequence.</summary>
    function  AddNull: TYamlNode;
    /// <summary>Attaches an existing node at the end of the sequence and takes over ownership.</summary>
    /// <remarks>Warning: if this node is not a sequence, nothing is done and ownership stays with the caller.</remarks>
    procedure AddNode(ANode: TYamlNode);

    /// <summary>Holds the YAML anchor name that was read.</summary>
    /// <remarks>Warning: the anchor notation is not output when the document is written again.</remarks>
    property Anchor: string read FAnchor write FAnchor;
    /// <summary>
    ///   The full-line comments before this node (a map value or sequence item): the text without <c>#</c>, one #10
    ///   per line. Filled when reading, and <c>ToString</c> writes it again before the key or item. Warning:
    ///   end-of-line comments (<c>key: v # note</c>) are not held.
    /// </summary>
    property Comment: string read FComment write FComment;
    /// <summary>Returns the number of items of the sequence. Gives 0 if it is not a sequence.</summary>
    property Count: Integer read GetSeqCount;
    /// <summary>Reads a sequence item by 0-based index. Gives <c>nil</c> if it is not a sequence or the index is out of
/// range.</summary>
    property Items[AIndex: Integer]: TYamlNode read GetSeqItem;
    /// <summary>Returns the map keys as an array in insertion order. Gives an empty array if it is not a map.</summary>
    property Keys: TArray<string> read GetKeys;
    /// <summary>Tells which kind the node is: null, scalar, map or sequence.</summary>
    property Kind: TYamlNodeKind read FKind;
    /// <summary>Reads the value node of the given key in the map. Gives <c>nil</c> if it is not a map or there is no
/// key.</summary>
    property Map[const AKey: string]: TYamlNode read GetMap;
    /// <summary>Reads or changes the text value held in a scalar. Assigning a value directly keeps the notation
/// style.</summary>
    property Scalar: string read FScalar write FScalar;
    /// <summary>Holds the notation style of a scalar. When written again, both single- and double-quoted styles are
/// output double-quoted.</summary>
    property ScalarStyle: TYamlScalarStyle read FScalarStyle write FScalarStyle;
    /// <summary>Holds the explicit YAML tag of the node.</summary>
    /// <remarks>Warning: when written again, <c>!!str</c> may be reflected in whether the scalar is quoted, but the
    /// tag itself is not output.</remarks>
    property Tag: string read FTag write FTag;
  end;

  /// <summary>
  ///   YAML document. Single or multi-document (<c>LoadAllDocuments</c>).
  /// </summary>
  TYamlDoc = class
  private
    FRoot: TYamlNode;

    procedure Emit(AOut: TStringBuilder; ANode: TYamlNode; AIndent: Integer);
    /// <summary>Turns the node's full-line comment (<c>Comment</c>, one #10 per line) into <c># …</c> lines.</summary>
    procedure EmitComment(AOut: TStringBuilder; const APad, AComment: string);
    /// <summary>One "prefix + key: value" pair: map keys and the keys of a sequence item map use the same rule.</summary>
    procedure EmitPair(AOut: TStringBuilder; const APrefix, AKey: string; AChild: TYamlNode;
      AChildIndent: Integer);
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Frees the existing root and makes an empty map the new root.</summary>
    procedure Clear;
    /// <summary>Reads one document from a UTF-8 YAML file and replaces the root.</summary>
    /// <remarks>Warning: if the file does not exist, the existing root is replaced with an empty map.</remarks>
    procedure LoadFromFile(const AFileName: string);
    /// <summary>Parses one document from the input string and replaces the root. If there is no node to parse, leaves an
/// empty map.</summary>
    procedure LoadFromString(const AContent: string);
    /// <summary>Creates the needed parent folders and saves the document as a UTF-8 YAML file.</summary>
    procedure SaveToFile(const AFileName: string);
    /// <summary>Exports as YAML text from the root. Gives an empty string if the root is an empty map or empty
/// sequence.</summary>
    function  ToString: string; reintroduce;

    /// <summary>
    ///   Parses all of an input containing several documents. The caller owns each node.
    /// </summary>
    class function LoadAllDocuments(const AContent: string): TArray<TYamlNode>; static;

    /// <summary>Returns the top-level node owned by the document.</summary>
    property Root: TYamlNode read FRoot;
  end;

  /// <summary>
  ///   2-level 'section.key = value' configuration file (YAML-style INI). Keeps the existing API.
  /// </summary>
  TYaml = class
  private
    FComments: TDictionary<string, string>;
    FData: TDictionary<string, string>;
    FSections: TStringList;

    procedure DoLoadFromFile(const AFileName: string; AClear: Boolean);
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Empties all setting values, the section list and the section comments.</summary>
    procedure Clear;
    /// <summary>Returns the number of setting values for stored section and key combinations.</summary>
    function  DataCount: Integer;
    /// <summary>Removes the key and value of the given section, and returns true if there was a value. The section
/// registration is kept.</summary>
    function  Delete(const ASection, AKey: string): Boolean;
    /// <summary>Ignoring surrounding whitespace and case, reads <c>true</c>, <c>yes</c>, <c>1</c> as true and
/// <c>false</c>, <c>no</c>, <c>0</c> as false, and gives the default otherwise.</summary>
    function  GetBool(const ASection, AKey: string; ADefault: Boolean = False): Boolean;
    /// <summary>Reads the given value as a floating-point number using <c>.</c> as the decimal point. Gives the default
/// if there is no value or conversion fails.</summary>
    function  GetFloat(const ASection, AKey: string; ADefault: Double = 0): Double;
    /// <summary>Reads the given value as an integer. Gives the default if there is no value or conversion fails.</summary>
    function  GetInt(const ASection, AKey: string; ADefault: Integer = 0): Integer;
    /// <summary>Returns the sorted array of keys with the given section prefix removed. Includes the keys of
/// subsections.</summary>
    function  GetKeys(const ASection: string): TArray<string>;
    /// <summary>Reads a section name from the section list by 0-based index.</summary>
    function  GetSection(AIndex: Integer): string;
    /// <summary>Returns the registered section names as an array in list order.</summary>
    function  GetSections: TArray<string>;
    /// <summary>Reads the text value stored at the key of the given section. Gives the default if there is no key.</summary>
    function  GetStr(const ASection, AKey: string; const ADefault: string = ''): string;
    /// <summary>Returns true if there is a setting value for the given section and key combination.</summary>
    function  Has(const ASection, AKey: string): Boolean;
    /// <summary>Empties the existing settings and reads sections and values from a UTF-8 file.</summary>
    /// <remarks>Warning: the existing settings are emptied even if the file does not exist.</remarks>
    procedure LoadFromFile(const AFileName: string);
    /// <summary>Merges the sections and values of a UTF-8 file into the existing settings. Overlapping keys are replaced
/// with the values read, and if the file does not exist things are left as they are.</summary>
    procedure MergeFromFile(const AFileName: string);
    /// <summary>Writes the registered sections that have values to a UTF-8 BOM file, sorting the keys within each
/// section.</summary>
    /// <remarks>Warning: if a dot remains in a key after removing the section prefix, it is not written under that
    /// section.</remarks>
    procedure SaveToFile(const AFileName: string);
    /// <summary>Returns the number of registered sections. Sections without values are counted too.</summary>
    function  SectionCount: Integer;
    /// <summary>Registers the section and puts a Boolean as the string <c>true</c> or <c>false</c>.</summary>
    procedure SetBool(const ASection, AKey: string; AValue: Boolean);
    /// <summary>Registers the section and puts a floating-point number as a string using <c>.</c> as the decimal
/// point.</summary>
    procedure SetFloat(const ASection, AKey: string; AValue: Double);
    /// <summary>Registers the section and puts an integer as a string.</summary>
    procedure SetInt(const ASection, AKey: string; AValue: Integer);
    /// <summary>Sets the comment to put before the section title when writing the file.</summary>
    procedure SetSectionComment(const ASection, AComment: string);
    /// <summary>Registers the section and puts a text value at the given key, or changes the existing value.</summary>
    procedure SetStr(const ASection, AKey, AValue: string);

    /// <summary>Returns the internal string dictionary that uses <c>section.key</c> as the key.</summary>
    /// <remarks>Warning: adding a value directly to the dictionary does not register it in the section list.</remarks>
    property Data: TDictionary<string, string> read FData;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Character,
  System.Utils,
  System.Log,
  System.Lang;
{$ENDREGION}

{$REGION 'low-level helpers'}

function IsBlank(const S: string): Boolean;
begin
  Result := Trim(S) = '';
end;

/// <summary>
///   온 줄 주석이면 <c>#</c> 와 그 뒤 공백 하나를 뗀 본문을 준다.
/// </summary>
function CommentBody(const ALine: string; out AText: string): Boolean;
begin
  var LTrim := Trim(ALine);
  Result := LTrim.StartsWith('#');
  AText := '';

  if Result then
  begin
    AText := Copy(LTrim, 2, MaxInt);

    if AText.StartsWith(' ') then
    begin
      AText := Copy(AText, 2, MaxInt);
    end;
  end;
end;

procedure AppendComment(var AComments: string; const AText: string);
begin
  if AComments = '' then
  begin
    AComments := AText;
  end
  else
  begin
    AComments := AComments + #10 + AText;
  end;
end;

/// <summary>
///   인용 부호 인식해 <c>#</c> 주석 제거. 더블쿼트 안 <c>\"</c> 와
///     싱글쿼트 안 <c>''</c> 이스케이프 정확히 무시. <c>#</c> 은 공백 뒤(또는 줄 시작)일 때만 주석.
/// </summary>
{ 따옴표가 인용을 여는 자리인가 — 토큰의 맨 앞(줄 처음, 또는 : - [ { , ? 뒤의 빈칸 다음)일 때만이다.
  주의: 평문 안의 따옴표는 글자다 — 아무 데서나 인용으로 보면 「name: O'Reilly  # 주석」 의 주석이 값에 붙고,
  「it's: 1」 같은 키가 콜론을 못 찾아 조용히 버려졌다. }
function QuoteOpensAt(const S: string; AIndex: Integer): Boolean;
begin
  var J := AIndex - 1;
  while (J >= 1) and ((S[J] = ' ') or (S[J] = #9)) do
    Dec(J);

  Result := (J < 1) or CharInSet(S[J], [':', '-', '[', '{', ',', '?']);
end;

{ 따옴표 밖에서 열린 채 남은 흐름 괄호([ {) 수. }
function FlowOpenCount(const S: string): Integer;
begin
  Result := 0;
  var LQuote: Char := #0;
  var I := 1;
  while I <= Length(S) do
  begin
    var C := S[I];
    if LQuote <> #0 then
    begin
      if (LQuote = '"') and (C = '\') then
        Inc(I)
      else
      if C = LQuote then
        LQuote := #0;
    end
    else
    if ((C = '"') or (C = '''')) and QuoteOpensAt(S, I) then
      LQuote := C
    else
    if CharInSet(C, ['[', '{']) then
      Inc(Result)
    else
    if CharInSet(C, [']', '}']) then
      Dec(Result);

    Inc(I);
  end;
end;

function StripComment(const S: string): string;
var
  I: Integer;
  InQuote, LEsc: Boolean;
  Q: Char;
begin
  InQuote := False;
  Q := #0;
  LEsc := False;
  I := 1;
  while I <= Length(S) do
  begin
    if InQuote then
    begin
      if LEsc then
        LEsc := False
      else
      if (Q = '"') and (S[I] = '\') and (I < Length(S)) then
        LEsc := True
      else
      if (Q = '''') and (S[I] = '''') and (I < Length(S)) and (S[I + 1] = '''') then
      begin
        // '' 이스케이프 — 쌍 통째로 건너뛰기
        Inc(I);
      end
      else
      if S[I] = Q then
        InQuote := False;
    end
    else
    begin
      if ((S[I] = '"') or (S[I] = '''')) and QuoteOpensAt(S, I) then
      begin
        InQuote := True;
        Q := S[I];
      end
      else
      if S[I] = '#' then
      begin
        // YAML 스펙: # 은 토큰 경계(이전 문자가 공백 또는 줄 시작)일 때만 주석
        if (I = 1) or (S[I - 1] = ' ') or (S[I - 1] = #9) then
        begin
          Result := TrimRight(Copy(S, 1, I - 1));
          Exit;
        end;
      end;
    end;
    Inc(I);
  end;
  Result := TrimRight(S);
end;

/// <summary>
///   인용 안에 있는 콜론을 무시하고 키-값 구분자 <c>:</c> 위치 반환(0=없음).
/// </summary>
function FindKeyColon(const S: string): Integer;
var
  I: Integer;
  InQuote, LEsc: Boolean;
  Q: Char;
begin
  Result := 0;
  InQuote := False;
  Q := #0;
  LEsc := False;
  I := 1;
  while I <= Length(S) do
  begin
    if InQuote then
    begin
      if LEsc then
        LEsc := False
      else
      if (Q = '"') and (S[I] = '\') and (I < Length(S)) then
        LEsc := True
      else
      if (Q = '''') and (S[I] = '''')
        and (I < Length(S)) and (S[I + 1] = '''') then
        Inc(I)
      else
      if S[I] = Q then
        InQuote := False;
    end
    else
    begin
      if ((S[I] = '"') or (S[I] = '''')) and QuoteOpensAt(S, I) then
      begin
        InQuote := True;
        Q := S[I];
      end
      else
      if S[I] = ':' then
      begin
        // YAML 키-값은 콜론 뒤 공백 또는 줄 끝(URL 같은 'http://x' 보호)
        if (I = Length(S)) or (S[I + 1] = ' ') then
        begin
          Result := I;
          Exit;
        end;
      end;
    end;
    Inc(I);
  end;
end;

function CountIndent(const S: string): Integer;
begin
  Result := 0;
  for var I := 1 to Length(S) do
  begin
    if S[I] = ' ' then Inc(Result)
    else
    begin
      Break;
    end;

  end;
end;

/// <summary>
///   이중쿼트 이스케이프 시퀀스 해석.
/// </summary>
function UnescapeDouble(const S: string): string;
var
  I, LCode: Integer;
  C, C2: Char;
  LHex: string;
begin
  var LSb := TStringBuilder.Create(Length(S));
  try
    I := 1;
    while I <= Length(S) do
    begin
      C := S[I];
      if (C = '\') and (I < Length(S)) then
      begin
        C2 := S[I + 1];
        case C2 of
          '0':
            LSb.Append(#0);
          'a':
            LSb.Append(#7);
          'b':
            LSb.Append(#8);
          't':
            LSb.Append(#9);
          'n':
            LSb.Append(#10);
          'v':
            LSb.Append(#11);
          'f':
            LSb.Append(#12);
          'r':
            LSb.Append(#13);
          'e':
            LSb.Append(#27);
          ' ':
            LSb.Append(' ');
          '"':
            LSb.Append('"');
          '\':
            LSb.Append('\');
          '/':
            LSb.Append('/');
          'N':
            LSb.Append(#$85);  // NEL
          '_':
            LSb.Append(#$A0);  // NBSP
          'x':
            begin
              if I + 3 <= Length(S) then
              begin
                LHex := Copy(S, I + 2, 2);
                if TryStrToInt('$' + LHex, LCode) then
                begin
                  LSb.Append(Chr(LCode));
                  Inc(I, 2);
                end
                else
                  LSb.Append(C2);
              end
              else
                // 끝에서 자릿수 부족 — 백슬래시를 통째로 삼키지 않고 리터럴 문자로 보존
                LSb.Append(C2);
            end;
          'u':
            begin
              if I + 5 <= Length(S) then
              begin
                LHex := Copy(S, I + 2, 4);
                if TryStrToInt('$' + LHex, LCode) then
                begin
                  LSb.Append(Char(LCode));
                  Inc(I, 4);
                end
                else
                  LSb.Append(C2);
              end
              else
                // 끝에서 자릿수 부족 — 리터럴 문자로 보존
                LSb.Append(C2);
            end;
          'U':
            begin
              if I + 9 <= Length(S) then
              begin
                LHex := Copy(S, I + 2, 8);
                if TryStrToInt('$' + LHex, LCode)
                   and (LCode >= 0) and (LCode <= $10FFFF)
                   and not ((LCode >= $D800) and (LCode <= $DFFF)) then
                begin
                  // BMP 범위 외 코드포인트는 서로게이트 쌍으로 정확히 방출
                  LSb.Append(Char.ConvertFromUtf32(LCode));
                  Inc(I, 8);
                end
                else
                  LSb.Append(C2);
              end
              else
                // 끝에서 자릿수 부족 — 리터럴 문자로 보존
                LSb.Append(C2);
            end;
        else
          LSb.Append(C2);
        end;
        Inc(I, 2);
      end
      else
      begin
        LSb.Append(C);
        Inc(I);
      end;
    end;
    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

/// <summary>
///   단일쿼트 이스케이프(<c>''</c> → <c>'</c>) 해석.
/// </summary>
function UnescapeSingle(const S: string): string;
begin
  var LSb := TStringBuilder.Create(Length(S));
  try
    var I := 1;
    while I <= Length(S) do
    begin
      if (S[I] = '''') and (I < Length(S)) and (S[I + 1] = '''') then
      begin
        LSb.Append('''');
        Inc(I, 2);
      end
      else
      begin
        LSb.Append(S[I]);
        Inc(I);
      end;
    end;

    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

/// <summary>
///   스칼라 표기 일치 시 잘라낸 내용+스타일 반환. 일치 안 하면 raw + plain.
/// </summary>
procedure ParseQuotedScalar(const S: string; out AValue: string; out AStyle: TYamlScalarStyle);
var
  LS: string;
  Q: Char;
begin
  LS := Trim(S);
  if Length(LS) >= 2 then
  begin
    Q := LS[1];
    if (Q = '"') and (LS[Length(LS)] = '"') then
    begin
      AValue := UnescapeDouble(Copy(LS, 2, Length(LS) - 2));
      AStyle := yssDouble;
      Exit;
    end;

    if (Q = '''') and (LS[Length(LS)] = '''') then
    begin
      AValue := UnescapeSingle(Copy(LS, 2, Length(LS) - 2));
      AStyle := yssSingle;
      Exit;
    end;
  end;

  AValue := LS;
  AStyle := yssPlain;
end;

/// <summary>
///   평문 스칼라가 명시 null 인지 확인(<c>null/Null/NULL/~/빈값</c>).
/// </summary>
function IsExplicitNull(const S: string): Boolean;
var
  LS: string;
begin
  LS := Trim(S);
  Result := (LS = '') or (LS = '~') or SameText(LS, 'null');
end;

/// <summary>
///   라이터: 인용이 필요한지 판정.
///     <c>:</c> 는 뒤에 공백/줄끝이 올 때만(URL 보호), <c>#</c> 는 앞에 공백/줄시작일 때만,
///     <c>-</c> 는 줄 시작에 단독일 때만(시퀀스 마커 오인 회피).
/// </summary>
/// <summary>
///   평문으로 두면 글이 아닌 다른 종류(참거짓·null·수)로 읽히는가.
/// </summary>
function LooksTyped(const S: string): Boolean;
var
  LDummy: Double;
begin
  if SameText(S, 'true') or SameText(S, 'false') or SameText(S, 'null') or SameText(S, 'yes') or SameText(S, 'no') or (S = '~') then
    Exit(True);

  Result := TryStrToFloat(S, LDummy);
end;

/// <summary>
///   라이터: 평문으로 두면 <b>구조가</b> 깨지는가 — 종류(수·참거짓)는 보지 않는다.
///     <c>:</c> 는 뒤에 공백/줄끝이 올 때만(URL 보호), <c>#</c> 는 앞에 공백/줄시작일 때만,
///     <c>-</c> 는 줄 시작에 단독일 때만(시퀀스 마커 오인 회피).
/// </summary>
function NeedsStructQuote(const S: string): Boolean;
var
  LFlowOrSeq: Char;
begin
  if S = '' then
    Exit(True);

  if (S[1] = ' ') or (S[Length(S)] = ' ') then
    Exit(True);

  // 줄 시작이 플로우/시퀀스/태그/앵커/별칭 지시자
  LFlowOrSeq := S[1];
  case LFlowOrSeq of
    '-', '?', ':', '#', '&', '*', '!', '|', '>', '''', '"', '%', '@', '`',
    '{', '}', '[', ']', ',':
      Exit(True);
  end;

  // 끝의 콜론은 「키:」 로 읽힌다
  if S[Length(S)] = ':' then
    Exit(True);

  // 'value: thing' 처럼 콜론+공백이 본문 중간에 있으면 키-값 충돌 위험
  for var I := 1 to Length(S) - 1 do
    if (S[I] = ':') and ((S[I + 1] = ' ') or (S[I + 1] = #9)) then
      Exit(True);

  // '... #cmt' 처럼 공백+# 도 위험
  for var I := 1 to Length(S) - 1 do
    if (S[I] = ' ') and (S[I + 1] = '#') then
      Exit(True);

  // 개행(\n \r)·탭·기타 제어문자가 있으면 인라인 평문으로 낼 수 없음 → 반드시 인용
  for var I := 1 to Length(S) do
  begin
    if (Ord(S[I]) < 32) or (Ord(S[I]) = 127) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

/// <summary>
///   더블쿼트 스칼라 본문 이스케이프: <c>\ "</c> 및 <c>\n \t \r</c>·기타 제어문자(<c>\xNN</c>).
/// </summary>
function EscapeDoubleQuoted(const S: string): string;
var
  LSb: TStringBuilder;
  LCode: Integer;
begin
  LSb := TStringBuilder.Create(Length(S) + 2);
  try
    for var I := 1 to Length(S) do
    begin
      case S[I] of
        '\':
          LSb.Append('\\');
        '"':
          LSb.Append('\"');
        #10:
          LSb.Append('\n');
        #9:
          LSb.Append('\t');
        #13:
          LSb.Append('\r');
      else
        begin
          LCode := Ord(S[I]);
          if (LCode < 32) or (LCode = 127) then
            LSb.Append('\x').Append(IntToHex(LCode, 2))
          else
            LSb.Append(S[I]);
        end;
      end;
    end;

    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

/// <summary>
///   스칼라 노드를 한 줄 표기로 낸다.
/// </summary>
/// <remarks>
///   주의: 종류는 <b>노드의 표기 스타일</b>이 말한다 — 글자 모양으로 짐작하지 않는다. 수·참거짓처럼
///   보인다고 따옴표를 씌우면 <c>limit: 10</c> 을 읽고 쓰기만 해도 <c>limit: "10"</c>(글)이 된다.
///   <list type="bullet">
///     <item>인용된 원문(<c>yssSingle</c>/<c>yssDouble</c>)은 인용해서 낸다 — <c>"2026"</c> 은 글로 남는다.</item>
///     <item>평문은 구조가 깨질 때만 인용한다 — <c>10</c>·<c>true</c> 는 평문 그대로.</item>
///     <item>평문인데 <c>!!str</c> 태그가 붙어 있으면 종류를 지키려고 인용한다(태그는 쓰지 않으므로).</item>
///   </list>
///   글로 넣는 API(<c>SetStr</c>·<c>AddScalar</c>)는 수처럼 보이는 값에 <c>yssDouble</c> 을 매겨 둔다.
/// </remarks>
function ScalarText(ANode: TYamlNode): string;
begin
  var LText := ANode.Scalar;
  var LQuote := (ANode.ScalarStyle in [yssSingle, yssDouble]) or NeedsStructQuote(LText) or
    (SameText(ANode.Tag, '!!str') and LooksTyped(LText));

  if LQuote then
  begin
    Result := '"' + EscapeDoubleQuoted(LText) + '"';
  end
  else
  begin
    Result := LText;
  end;
end;

/// <summary>
///   맵 키 표기 — 구조를 깨는 키(<c>a: b</c>·<c>#x</c>·빈 키)만 인용한다. 읽는 쪽은 인용된 키를 벗긴다.
/// </summary>
function KeyText(const AKey: string): string;
begin
  if NeedsStructQuote(AKey) then
  begin
    Result := '"' + EscapeDoubleQuoted(AKey) + '"';
  end
  else
  begin
    Result := AKey;
  end;
end;

/// <summary>
///   글로 넣는 값의 표기 — 평문이면 다른 종류로 읽힐 값만 인용으로 매긴다.
/// </summary>
function TextStyleFor(const AValue: string): TYamlScalarStyle;
begin
  if LooksTyped(AValue) then
  begin
    Result := yssDouble;
  end
  else
  begin
    Result := yssPlain;
  end;
end;

/// <summary>
///   <c>TYaml</c> 의 <b>평탄 저장소</b>(섹션/키 2단) 전용 인용 판정.
/// </summary>
/// <remarks>
///   주의: <b>일반 <see cref="NeedsQuote"/> 보다 훨씬 좁다.</b> 평탄 쪽의 읽기는
///   <c>DoLoadFromFile</c> 하나뿐이고 <b>첫 <c>:</c> 로 가른 뒤 양쪽을 <c>Trim</c></b> 한다.
///   그래서 값 안의 <c>:</c>·<c>-</c>·<c>#</c> 는 멀쩡히 돌아오지만 <b>앞뒤 공백은 잘린다</b>.
///   ☞ 정말 깨지는 것만 싼다 — 넓게 싸면 이미 깔린 <c>settings.yaml</c> 의 모양이 통째로
///     바뀌고(숫자·참거짓까지 따옴표가 붙는다) 사람이 읽기 나빠진다.
/// </remarks>
function FlatNeedsQuote(const S: string): Boolean;
begin
  { 앞뒤 공백 — 이것이 실제로 잃던 것이다. }
  if S <> S.Trim then
  begin
    Exit(True);
  end;

  { 따옴표로 시작하면 읽는 쪽이 「인용된 값」으로 보고 벗겨 낸다 — 싸서 뜻을 지킨다. }
  if (S <> '') and ((S[1] = '"') or (S[1] = '''')) then
  begin
    Exit(True);
  end;

  { 개행·탭·제어문자는 한 줄에 담을 수 없다. }
  for var I := 1 to Length(S) do
  begin
    if (Ord(S[I]) < 32) or (Ord(S[I]) = 127) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function FlatQuoteIfNeeded(const S: string): string;
begin
  if FlatNeedsQuote(S) then
    Result := '"' + EscapeDoubleQuoted(S) + '"'
  else
    Result := S;
end;

{$ENDREGION}

{$REGION 'TYamlNode'}

constructor TYamlNode.Create(AKind: TYamlNodeKind);
begin
  inherited Create;

  SetKindInternal(AKind);
end;

destructor TYamlNode.Destroy;
begin
  FMapKeys.Free;
  FMap.Free;
  FSeq.Free;
  inherited;
end;

procedure TYamlNode.SetKindInternal(AKind: TYamlNodeKind);
begin
  FKind := AKind;
  if AKind = yknMap then
  begin
    if FMap = nil then
    begin
      FMap := TObjectDictionary<string, TYamlNode>.Create([doOwnsValues]);
      FMapKeys := TStringList.Create;
      { 주의: 키 순서 목록도 대소문자를 가린다 — 값 사전(FMap)이 가리므로, 안 가리면 Remove('name') 이 순서 목록에서
        'Name' 을 지워 출력에서 엉뚱한 키가 사라지고, 출력할 때 없는 값을 읽어 죽었다. }
      FMapKeys.CaseSensitive := True;
    end;
  end
  else
  if AKind = yknSeq then
  begin
    if FSeq = nil then
      FSeq := TObjectList<TYamlNode>.Create(True);
  end;
end;

procedure TYamlNode.Clear;
begin
  if FMap <> nil then
    FMap.Clear;

  if FMapKeys <> nil then
    FMapKeys.Clear;

  if FSeq <> nil then
    FSeq.Clear;

  FScalar := '';
end;

function TYamlNode.IsNull: Boolean;
begin
  Result := FKind = yknNull;
end;

function TYamlNode.GetMap(const AKey: string): TYamlNode;
begin
  if (FMap = nil) or not FMap.TryGetValue(AKey, Result) then
    Result := nil;
end;

function TYamlNode.GetSeqItem(AIndex: Integer): TYamlNode;
begin
  if (FSeq = nil) or (AIndex < 0) or (AIndex >= FSeq.Count) then
    Result := nil
  else
    Result := FSeq[AIndex];
end;

function TYamlNode.GetSeqCount: Integer;
begin
  if FSeq = nil then
    Result := 0
  else
    Result := FSeq.Count;
end;

function TYamlNode.GetKeys: TArray<string>;
begin
  if FMapKeys = nil then
    SetLength(Result, 0)
  else
  begin
    SetLength(Result, FMapKeys.Count);
    for var I := 0 to FMapKeys.Count - 1 do
      Result[I] := FMapKeys[I];
  end;
end;

function TYamlNode.HasKey(const AKey: string): Boolean;
begin
  Result := (FMap <> nil) and FMap.ContainsKey(AKey);
end;

procedure TYamlNode.Remove(const AKey: string);
begin
  if FMap <> nil then
    FMap.Remove(AKey);

  if FMapKeys <> nil then
  begin
    var LIndex := FMapKeys.IndexOf(AKey);
    if LIndex >= 0 then
      FMapKeys.Delete(LIndex);
  end;
end;

function TYamlNode.GetStr(const AKey, ADefault: string): string;
var
  LNode: TYamlNode;
begin
  if (FMap <> nil) and FMap.TryGetValue(AKey, LNode) and (LNode.Kind = yknScalar) then
    Result := LNode.Scalar
  else
    Result := ADefault;
end;

function TYamlNode.GetInt(const AKey: string; ADefault: Integer): Integer;
var
  LValue: Int64;
begin
  // 32비트 TryStrToInt 은 '99999999999' 같은 큰 값에서 조용히 실패 → Int64 로 파싱 후 대입
  // Int64→Integer 무검사 캐스트는 절단(예: 4294967297 → 1) 되므로, Integer 범위를 벗어나면
  // 절단된 틀린 값 대신 기본값을 반환한다.
  if TryStrToInt64(GetStr(AKey, ''), LValue) and (LValue >= Low(Integer)) and (LValue <= High(Integer)) then
    Result := Integer(LValue)
  else
    Result := ADefault;
end;

function TYamlNode.GetBool(const AKey: string; ADefault: Boolean): Boolean;
var
  S: string;
begin
  S := LowerCase(GetStr(AKey, ''));
  if (S = 'true') or (S = 'yes') or (S = '1') then
    Result := True
  else
  if (S = 'false') or (S = 'no') or (S = '0') then
    Result := False
  else
    Result := ADefault;
end;

function TYamlNode.GetFloat(const AKey: string; ADefault: Double): Double;
var
  LFS: TFormatSettings;
begin
  LFS := TFormatSettings.Create;
  LFS.DecimalSeparator := '.';
  if not TryStrToFloat(GetStr(AKey, ''), Result, LFS) then
    Result := ADefault;
end;

procedure TYamlNode.SetStr(const AKey, AValue: string);
begin
  if FMap = nil then
    Exit;

  var LNode: TYamlNode;
  if FMap.TryGetValue(AKey, LNode) and (LNode.Kind = yknScalar) then
  begin
    LNode.Scalar := AValue;
    LNode.ScalarStyle := TextStyleFor(AValue);
    Exit;
  end;

  var LIsNew := not FMap.ContainsKey(AKey);
  LNode := TYamlNode.Create(yknScalar);
  LNode.Scalar := AValue;
  LNode.ScalarStyle := TextStyleFor(AValue);
  FMap.AddOrSetValue(AKey, LNode);
  if LIsNew then
    FMapKeys.Add(AKey);
end;

procedure TYamlNode.SetTyped(const AKey, AValue: string);
begin
  SetStr(AKey, AValue);

  // SetStr 는 수처럼 보이는 글을 인용으로 매긴다 — 여기는 진짜 수·참거짓이므로 평문으로 되돌린다.
  var LNode: TYamlNode;

  if Assigned(FMap) and FMap.TryGetValue(AKey, LNode) then
  begin
    LNode.ScalarStyle := yssPlain;
  end;
end;

procedure TYamlNode.SetInt(const AKey: string; AValue: Integer);
begin
  SetTyped(AKey, IntToStr(AValue));
end;

procedure TYamlNode.SetBool(const AKey: string; AValue: Boolean);
begin
  if AValue then
    SetTyped(AKey, 'true')
  else
    SetTyped(AKey, 'false');
end;

procedure TYamlNode.SetFloat(const AKey: string; AValue: Double);
begin
  var LFS := TFormatSettings.Create;
  LFS.DecimalSeparator := '.';
  SetTyped(AKey, FloatToStoredStr(AValue, LFS));
end;

procedure TYamlNode.SetNull(const AKey: string);
begin
  if FMap = nil then
    Exit;

  var LIsNew := not FMap.ContainsKey(AKey);
  var LNode := TYamlNode.Create(yknNull);
  FMap.AddOrSetValue(AKey, LNode);
  if LIsNew then
    FMapKeys.Add(AKey);
end;

function TYamlNode.EnsureMap(const AKey: string): TYamlNode;
begin
  if FMap = nil then
    Exit(nil);

  if FMap.TryGetValue(AKey, Result) and (Result.Kind = yknMap) then
    Exit;

  var LIsNew := not FMap.ContainsKey(AKey);
  Result := TYamlNode.Create(yknMap);
  FMap.AddOrSetValue(AKey, Result);
  if LIsNew then
  begin
    FMapKeys.Add(AKey);
  end;

end;

function TYamlNode.EnsureSeq(const AKey: string): TYamlNode;
begin
  if FMap = nil then
    Exit(nil);

  if FMap.TryGetValue(AKey, Result) and (Result.Kind = yknSeq) then
    Exit;

  var LIsNew := not FMap.ContainsKey(AKey);
  Result := TYamlNode.Create(yknSeq);
  FMap.AddOrSetValue(AKey, Result);
  if LIsNew then
    FMapKeys.Add(AKey);
end;

procedure TYamlNode.SetNode(const AKey: string; ANode: TYamlNode);
begin
  if FMap = nil then
    Exit;

  var LIsNew := not FMap.ContainsKey(AKey);
  FMap.AddOrSetValue(AKey, ANode);
  if LIsNew then
    FMapKeys.Add(AKey);
end;

function TYamlNode.AddMap: TYamlNode;
begin
  if FSeq = nil then
    Exit(nil);

  Result := TYamlNode.Create(yknMap);
  FSeq.Add(Result);
end;

function TYamlNode.AddSeq: TYamlNode;
begin
  if FSeq = nil then
    Exit(nil);

  Result := TYamlNode.Create(yknSeq);
  FSeq.Add(Result);
end;

function TYamlNode.AddScalar(const AValue: string): TYamlNode;
begin
  if FSeq = nil then
    Exit(nil);

  Result := TYamlNode.Create(yknScalar);
  Result.Scalar := AValue;
  Result.ScalarStyle := TextStyleFor(AValue);
  FSeq.Add(Result);
end;

function TYamlNode.AddNull: TYamlNode;
begin
  if FSeq = nil then
    Exit(nil);

  Result := TYamlNode.Create(yknNull);
  FSeq.Add(Result);
end;

procedure TYamlNode.AddNode(ANode: TYamlNode);
begin
  if FSeq <> nil then
  begin
    FSeq.Add(ANode);
  end;

end;

{$ENDREGION}

{$REGION 'TYamlParser (블록+플로우 통합 파서)'}

const
  // 재귀 파싱 깊이 상한 — 조작된 입력(깊이 폭탄)으로 인한 스택 오버플로 방지
  MAX_YAML_DEPTH = 256;
  // 파싱 세션 총 노드 생성 예산 — 별칭(*alias) 폭탄(billion-laughs)으로 인한 메모리 폭발 방지
  MAX_YAML_NODES = 500000;

type
  TAnchorMap = TDictionary<string, TYamlNode>;

  /// <summary>
  ///   한 문서의 파서 상태(앵커 테이블 공유).
  /// </summary>
  TYamlParser = class
  private
    FAnchors: TAnchorMap;        // 외부 소유(문서 단위)
    FDepth: Integer;             // 재귀 깊이(스택 오버플로 방지용 — 조작된 입력 방어)
    FGarbage: TObjectList<TYamlNode>;  // 머지로 소비된 임시 노드 — 앵커 dangling 방지
    FLines: TStringList;
    FNodeCount: Integer;         // 파싱 세션 누적 복제 노드 수(별칭 폭탄 방어)

    function  CloneNode(ASrc: TYamlNode): TYamlNode;
    procedure EnterDepth;        // 재귀 진입 시 깊이 증가 + 상한 검사
    function  ExtractPrefix(var S: string; out ATag, AAnchor: string): Boolean;
    procedure MergeMap(ATarget, ASource: TYamlNode);
    procedure PurgeAnchorsInSubtree(ANode: TYamlNode);  // 서브트리 free 전 dangling 앵커 제거
    function  ParseBlock(var AIdx: Integer; AIndent: Integer): TYamlNode;
    function  ParseFlow(const S: string; var APos: Integer): TYamlNode;
    function  ParseFlowMapping(const S: string; var APos: Integer): TYamlNode;
    function  ParseFlowSequence(const S: string; var APos: Integer): TYamlNode;
    function  ParseScalarOrAlias(const S: string): TYamlNode;
    function  ReadFlowToken(const S: string; var APos: Integer): string;
    procedure SkipFlowSpace(const S: string; var APos: Integer);
    function  TryReadBlockScalar(AIdx: Integer; ABaseIndent: Integer; AHeader: Char; AChomp: Char; out AValue: string; out ANextIdx: Integer): Boolean;
  public
    constructor Create(ALines: TStringList; AAnchors: TAnchorMap);
    destructor Destroy; override;

    function ParseDocument: TYamlNode;

    property Lines: TStringList read FLines;
  end;

constructor TYamlParser.Create(ALines: TStringList; AAnchors: TAnchorMap);
begin
  inherited Create;

  FLines := ALines;
  FAnchors := AAnchors;
  FGarbage := TObjectList<TYamlNode>.Create(True);
end;

destructor TYamlParser.Destroy;
begin
  FGarbage.Free;
  inherited;
end;

procedure TYamlParser.EnterDepth;
begin
  Inc(FDepth);
  if FDepth > MAX_YAML_DEPTH then
  begin
    raise EYamlError.Create(SRes(@SYamlNestingDepthExceeded, [MAX_YAML_DEPTH]));
  end;
end;

function TYamlParser.CloneNode(ASrc: TYamlNode): TYamlNode;
begin
  if ASrc = nil then
    Exit(nil);

  // 별칭 폭탄 방어 — 복제로 생성되는 노드 수를 세션 예산으로 제한
  Inc(FNodeCount);
  if FNodeCount > MAX_YAML_NODES then
  begin
    raise EYamlError.Create(SRes(@SYamlNodeBudgetExceeded, [MAX_YAML_NODES]));
  end;

  EnterDepth;
  try
    Result := TYamlNode.Create(ASrc.Kind);
    Result.FScalar := ASrc.FScalar;
    Result.FScalarStyle := ASrc.FScalarStyle;
    Result.FTag := ASrc.FTag;
    Result.FComment := ASrc.FComment;

    // FAnchor 는 복제 사본에 옮기지 않음(원본 식별자 유지)
    if ASrc.Kind = yknMap then
    begin
     var LChild: TYamlNode;
     for var LKey in ASrc.GetKeys do
      begin
        LChild := ASrc.Map[LKey];
        Result.FMap.AddOrSetValue(LKey, CloneNode(LChild));
        Result.FMapKeys.Add(LKey);
      end;
    end
    else
    if ASrc.Kind = yknSeq then
    begin
      for var I := 0 to ASrc.Count - 1 do
        Result.FSeq.Add(CloneNode(ASrc.Items[I]));
    end;
  finally
    Dec(FDepth);
  end;
end;

procedure TYamlParser.MergeMap(ATarget, ASource: TYamlNode);
begin
  if (ATarget = nil) or (ASource = nil) or (ATarget.Kind <> yknMap) or (ASource.Kind <> yknMap) then
    Exit;

  for var LKey in ASource.GetKeys do
  begin
    if not ATarget.HasKey(LKey) then  // target의 값이 우선
    begin
      var LChild := CloneNode(ASource.Map[LKey]);
      ATarget.SetNode(LKey, LChild);
    end;
  end;
end;

procedure TYamlParser.PurgeAnchorsInSubtree(ANode: TYamlNode);
var
  LSubtree: TDictionary<TYamlNode, Boolean>;
  LDoomedKeys: TList<string>;

  procedure Collect(ACur: TYamlNode);
  begin
    if (ACur = nil) or LSubtree.ContainsKey(ACur) then
    begin
      Exit;
    end;

    LSubtree.Add(ACur, True);
    if ACur.Kind = yknMap then
    begin
      for var LKey in ACur.GetKeys do
        Collect(ACur.Map[LKey]);
    end
    else
    if ACur.Kind = yknSeq then
    begin
      for var I := 0 to ACur.Count - 1 do
        Collect(ACur.Items[I]);
    end;
  end;

begin
  // 중복 키 덮어쓰기 등으로 ANode 서브트리가 free 되기 직전 호출.
  // 그 서브트리의 노드를 가리키는 앵커를 제거해, 이후 별칭(*name)이 freed 노드를 참조(UAF)하지 못하게 한다.
  if (ANode = nil) or (FAnchors = nil) or (FAnchors.Count = 0) then
  begin
    Exit;
  end;

  LSubtree := TDictionary<TYamlNode, Boolean>.Create;
  try
    Collect(ANode);

    LDoomedKeys := TList<string>.Create;
    try
      for var LPair in FAnchors do
      begin
        if LSubtree.ContainsKey(LPair.Value) then
          LDoomedKeys.Add(LPair.Key);
      end;

      for var LKey in LDoomedKeys do
        FAnchors.Remove(LKey);
    finally
      LDoomedKeys.Free;
    end;
  finally
    LSubtree.Free;
  end;
end;

/// <summary>
///   스칼라 또는 컨테이너 첫 토큰 앞의 <c>!tag &amp;anchor</c> 접두 추출.
///     토큰은 공백·탭·플로우 지시자(<c>,</c> <c>}</c> <c>]</c>) 만나기 전까지.
/// </summary>
function TYamlParser.ExtractPrefix(var S: string; out ATag, AAnchor: string): Boolean;

  function IsTokenBoundary(C: Char): Boolean;
  begin
    Result := CharInSet(C, [' ', #9, ',', '}', ']']);
  end;

var
  I: Integer;
  LToken: string;
  LDone: Boolean;
begin
  Result := False;
  ATag := '';
  AAnchor := '';
  LDone := False;

  while not LDone do
  begin
    S := TrimLeft(S);
    LDone := True;
    if (Length(S) >= 1) and (S[1] = '!') then
    begin
      I := 1;
      while (I <= Length(S)) and not IsTokenBoundary(S[I]) do
      begin
        Inc(I);
      end;

      LToken := Copy(S, 1, I - 1);
      ATag := LToken;
      // 경계가 공백이면 한 글자 더 소비, 플로우 지시자면 그 위치를 남김
      if (I <= Length(S)) and ((S[I] = ' ') or (S[I] = #9)) then
        S := Copy(S, I + 1, MaxInt)
      else
        S := Copy(S, I, MaxInt);

      Result := True;
      LDone := False;
    end
    else
    if (Length(S) >= 1) and (S[1] = '&') then
    begin
      I := 2;
      while (I <= Length(S)) and not IsTokenBoundary(S[I]) do
      begin
        Inc(I);
      end;

      LToken := Copy(S, 2, I - 2);
      AAnchor := LToken;
      if (I <= Length(S)) and ((S[I] = ' ') or (S[I] = #9)) then
        S := Copy(S, I + 1, MaxInt)
      else
        S := Copy(S, I, MaxInt);

      Result := True;
      LDone := False;
    end;
  end;
end;

function TYamlParser.ParseScalarOrAlias(const S: string): TYamlNode;
var
  LRaw, LTag, LAnchor, LName, LContent: string;
  LStyle: TYamlScalarStyle;
  LAliased: TYamlNode;
  LPos: Integer;
begin
  LRaw := Trim(S);

  // 별칭(*name) — 앵커 테이블에서 복제
  if (LRaw <> '') and (LRaw[1] = '*') then
  begin
    LName := Trim(Copy(LRaw, 2, MaxInt));
    if FAnchors.TryGetValue(LName, LAliased) then
    begin
      Result := CloneNode(LAliased);
      Exit;
    end;
    // 미지의 별칭 → 빈 null 로 폴백
    Result := TYamlNode.Create(yknNull);
    Exit;
  end;

  // 태그/앵커 접두
  ExtractPrefix(LRaw, LTag, LAnchor);
  // 빈/null
  if IsExplicitNull(LRaw) then
  begin
    Result := TYamlNode.Create(yknNull);
    Result.Tag := LTag;
    Result.Anchor := LAnchor;
    if LAnchor <> '' then
    begin
      FAnchors.AddOrSetValue(LAnchor, Result);
    end;

    Exit;
  end;

  // 플로우 컨테이너로 시작?
  if (LRaw <> '') and (LRaw[1] = '{') then
  begin
    LPos := 1;
    Result := ParseFlowMapping(LRaw, LPos);
    Result.Tag := LTag;
    Result.Anchor := LAnchor;
    if LAnchor <> '' then FAnchors.AddOrSetValue(LAnchor, Result);
    Exit;
  end;

  if (LRaw <> '') and (LRaw[1] = '[') then
  begin
    LPos := 1;
    Result := ParseFlowSequence(LRaw, LPos);
    Result.Tag := LTag;
    Result.Anchor := LAnchor;
    if LAnchor <> '' then FAnchors.AddOrSetValue(LAnchor, Result);
    Exit;
  end;

  // 인용 스칼라
  ParseQuotedScalar(LRaw, LContent, LStyle);
  // 태그 후처리: !!str 강제는 quote 결과를 문자열로 유지(기본 동작과 동일)
  if SameText(LTag, '!!null') then
  begin
    Result := TYamlNode.Create(yknNull);
  end
  else
  begin
    Result := TYamlNode.Create(yknScalar);
    Result.Scalar := LContent;
    Result.ScalarStyle := LStyle;
  end;

  Result.Tag := LTag;
  Result.Anchor := LAnchor;
  if LAnchor <> '' then
    FAnchors.AddOrSetValue(LAnchor, Result);
end;

procedure TYamlParser.SkipFlowSpace(const S: string; var APos: Integer);
begin
  while (APos <= Length(S)) and CharInSet(S[APos], [' ', #9, #10, #13]) do
    Inc(APos);
end;

/// <summary>
///   플로우 내 토큰(콤마/콜론/괄호 만나기 전 까지). 인용 스칼라 포함.
/// </summary>
function TYamlParser.ReadFlowToken(const S: string; var APos: Integer): string;
var
  LStart: Integer;
  Q: Char;
begin
  SkipFlowSpace(S, APos);
  if APos > Length(S) then
    Exit('');

  // 인용 스칼라
  if (S[APos] = '"') or (S[APos] = '''') then
  begin
    Q := S[APos];
    LStart := APos;
    Inc(APos);
    while APos <= Length(S) do
    begin
      if Q = '''' then
      begin
        if (S[APos] = '''') and (APos < Length(S)) and (S[APos + 1] = '''') then
          Inc(APos, 2)
        else
        if S[APos] = '''' then
        begin
          Inc(APos);
          Break;
        end
        else
          Inc(APos);
      end
      else
      begin
        if (S[APos] = '\') and (APos < Length(S)) then
          Inc(APos, 2)
        else
        if S[APos] = '"' then
        begin
          Inc(APos);
          Break;
        end
        else
          Inc(APos);
      end;
    end;
    Result := Copy(S, LStart, APos - LStart);
    Exit;
  end;

  // 평문 — 콤마/괄호, 또는 뒤가 비거나 구분자인 콜론을 만나기 전까지
  { 주의: 콜론은 뒤에 빈칸·구분자·끝이 올 때만 키의 끝이다 — 아무 콜론에서나 끊으면 [http://a.com] 이 'http' 가
    되고 나머지가 조용히 버려졌다(12:30 같은 시각도). }
  LStart := APos;
  while APos <= Length(S) do
  begin
    case S[APos] of
      ',', '{', '}', '[', ']':
        Break;
      ':':
        if (APos = Length(S)) or CharInSet(S[APos + 1], [' ', #9, ',', ']', '}']) then
          Break;
    end;
    Inc(APos);
  end;

  Result := TrimRight(Copy(S, LStart, APos - LStart));
end;

function TYamlParser.ParseFlowMapping(const S: string; var APos: Integer): TYamlNode;
var
  LKey: string;
  LVal: TYamlNode;
begin
  // 깊이 검사를 노드 생성보다 먼저 — 상한 초과 시 이 레벨 노드를 만들지 않는다.
  EnterDepth;
  Result := TYamlNode.Create(yknMap);
  try
    // 파싱 중 예외(하위 깊이초과 등) 시 이 레벨 노드를 해제해 연쇄 누수를 막는다.
    try
      // 첫 문자는 '{'
      if (APos <= Length(S)) and (S[APos] = '{') then
        Inc(APos);

      SkipFlowSpace(S, APos);
      // 빈 매핑
      if (APos <= Length(S)) and (S[APos] = '}') then
      begin
        Inc(APos);
        Exit;
      end;

      while APos <= Length(S) do
      begin
        SkipFlowSpace(S, APos);
        if (APos <= Length(S)) and (S[APos] = '}') then
        begin
          Inc(APos);
          Break;
        end;

        LKey := ReadFlowToken(S, APos);
        // 인용 키 정규화
        var LDummy: string;
        var LStyle: TYamlScalarStyle;
        ParseQuotedScalar(LKey, LDummy, LStyle);
        if LStyle <> yssPlain then
          LKey := LDummy;

        SkipFlowSpace(S, APos);
        LVal := nil;
        if (APos <= Length(S)) and (S[APos] = ':') then
        begin
          Inc(APos);
          SkipFlowSpace(S, APos);
          LVal := ParseFlow(S, APos);
        end;

        if LVal = nil then
          LVal := TYamlNode.Create(yknNull);

        // 중복 키면 SetNode(doOwnsValues)가 기존 값 노드를 free 한다.
        // free 전에 그 노드를 가리키는 앵커를 제거해, 이후 별칭이 freed 노드를 CloneNode 하는 UAF 를 막는다.
        // (블록 매핑 경로의 MaybeApplyMerge 와 동일 패턴)
        if Result.HasKey(LKey) then
        begin
          PurgeAnchorsInSubtree(Result.Map[LKey]);
        end;

        Result.SetNode(LKey, LVal);
        SkipFlowSpace(S, APos);
        if (APos <= Length(S)) and (S[APos] = ',') then
          Inc(APos)
        else
        if (APos <= Length(S)) and (S[APos] = '}') then
        begin
          Inc(APos);
          Break;
        end
        else
          Break;
      end;
    except
      FreeAndNil(Result);
      raise;
    end;
  finally
    Dec(FDepth);
  end;
end;

function TYamlParser.ParseFlowSequence(const S: string; var APos: Integer): TYamlNode;
var
  LItem: TYamlNode;
begin
  // 깊이 검사를 노드 생성보다 먼저 — 상한 초과 시 이 레벨 노드를 만들지 않는다.
  EnterDepth;
  Result := TYamlNode.Create(yknSeq);
  try
    // 파싱 중 예외(하위 깊이초과 등) 시 이 레벨 노드를 해제해 연쇄 누수를 막는다.
    try
      if (APos <= Length(S)) and (S[APos] = '[') then
        Inc(APos);

      SkipFlowSpace(S, APos);
      if (APos <= Length(S)) and (S[APos] = ']') then
      begin
        Inc(APos);
        Exit;
      end;

      while APos <= Length(S) do
      begin
        SkipFlowSpace(S, APos);
        if (APos <= Length(S)) and (S[APos] = ']') then
        begin
          Inc(APos);
          Break;
        end;

        LItem := ParseFlow(S, APos);
        if LItem = nil then
          LItem := TYamlNode.Create(yknNull);

        Result.AddNode(LItem);
        SkipFlowSpace(S, APos);
        if (APos <= Length(S)) and (S[APos] = ',') then
          Inc(APos)
        else
        if (APos <= Length(S)) and (S[APos] = ']') then
        begin
          Inc(APos);
          Break;
        end
        else
          Break;
      end;
    except
      FreeAndNil(Result);
      raise;
    end;
  finally
    Dec(FDepth);
  end;
end;

function TYamlParser.ParseFlow(const S: string; var APos: Integer): TYamlNode;
var
  LToken: string;
begin
  SkipFlowSpace(S, APos);
  if APos > Length(S) then
    Exit(TYamlNode.Create(yknNull));

  case S[APos] of
    '{':
      Result := ParseFlowMapping(S, APos);
    '[':
      Result := ParseFlowSequence(S, APos);
  else
    LToken := ReadFlowToken(S, APos);
    Result := ParseScalarOrAlias(LToken);
  end;
end;

/// <summary>
///   블록 리터럴/폴디드 스칼라 읽기. <c>AHeader</c>=<c>'|' or '&gt;'</c>,
///     <c>AChomp</c>=<c>'-' '+' or ' '</c>(clip).
/// </summary>
function TYamlParser.TryReadBlockScalar(AIdx: Integer; ABaseIndent: Integer;
  AHeader: Char; AChomp: Char; out AValue: string;
  out ANextIdx: Integer): Boolean;
var
  LLines: TList<string>;
  LContentIndent: Integer;
  LLine: string;
  LBody: string;
  I: Integer;
  J: Integer;
  LBlankRun: Integer;
begin
  AValue := '';
  LContentIndent := -1;
  LLines := TList<string>.Create;
  try
    I := AIdx;
    // 헤더 다음 줄부터 같거나 더 깊은 들여쓰기 수집
    while I < FLines.Count do
    begin
      LLine := FLines[I];
      if Trim(LLine) = '' then
      begin
        LLines.Add('');
        Inc(I);
        Continue;
      end;

      if LContentIndent < 0 then
      begin
        LContentIndent := CountIndent(LLine);
        if LContentIndent <= ABaseIndent then
        begin
          ANextIdx := I;
          Result := True;
          Exit;
        end;
      end;

      if CountIndent(LLine) < LContentIndent then
        Break;

      LLines.Add(Copy(LLine, LContentIndent + 1, MaxInt));
      Inc(I);
    end;

    ANextIdx := I;
    var LSb := TStringBuilder.Create;
    try
      if AHeader = '|' then
      begin
        for J := 0 to LLines.Count - 1 do
        begin
          LSb.Append(LLines[J]);
          LSb.Append(#10);
        end;
      end
      else
      begin
        // 폴디드: 줄들이 한 단락으로 폴드(빈 줄 사이는 단락 구분 → 단일 \n)
        J := 0;
        while J < LLines.Count do
        begin
          if LLines[J] = '' then
          begin
            LBlankRun := 0;
            while (J < LLines.Count) and (LLines[J] = '') do
            begin
              Inc(LBlankRun);
              Inc(J);
            end;

            if J < LLines.Count then
              for var K := 1 to LBlankRun do
                LSb.Append(#10);
          end
          else
          begin
            LSb.Append(LLines[J]);
            if (J < LLines.Count - 1) and (LLines[J + 1] <> '') then
              LSb.Append(' ');
            Inc(J);
          end;
        end;
        LSb.Append(#10);
      end;
      LBody := LSb.ToString;
    finally
      LSb.Free;
    end;
  finally
    LLines.Free;
  end;

  // 청핑 적용
  case AChomp of
    '-':
      begin
        // strip — 모든 끝 \n 제거
        while (Length(LBody) > 0) and (LBody[Length(LBody)] = #10) do
          SetLength(LBody, Length(LBody) - 1);
      end;
    '+':
      begin
        // keep — 그대로
      end;
  else
    // clip — 마지막 단일 \n 만 유지
    while (Length(LBody) >= 2) and (LBody[Length(LBody)] = #10) and (LBody[Length(LBody) - 1] = #10) do
      SetLength(LBody, Length(LBody) - 1);
  end;
  AValue := LBody;
  Result := True;
end;

function TYamlParser.ParseBlock(var AIdx: Integer; AIndent: Integer): TYamlNode;
var
  LLine: string;
  LStripped: string;
  LKey: string;
  LVal: string;
  LLineIndent: Integer;
  LColon: Integer;
  LIsSeq: Boolean;
  LBlockVal: string;
  LNextIdx: Integer;
  /// 다음 키·항목 앞에 둘 온 줄 주석(줄마다 #10).
  LComment: string;

  // 주석 줄의 주인 — 다음 내용 줄의 들여쓰기. 내용 줄이 없으면 -1.
  function NextContentIndent(AFrom: Integer): Integer;
  begin
    Result := -1;

    for var J := AFrom to FLines.Count - 1 do
    begin
      if not IsBlank(StripComment(FLines[J])) then
      begin
        Exit(CountIndent(FLines[J]));
      end;
    end;
  end;

  function ParseValueAtLine(const ARaw: string; ALineIdx: Integer; ABaseIndent: Integer; out ANext: Integer): TYamlNode;
  var
    LTrim, LTag, LAnchor: string;
    LChild: TYamlNode;
    LWhich: Char;
    LChomping: Char;
  begin
    ANext := ALineIdx + 1;
    LTrim := TrimLeft(ARaw);
    // 태그/앵커 접두
    ExtractPrefix(LTrim, LTag, LAnchor);

    { 주의: 흐름 표기는 여러 줄에 걸칠 수 있다(「[a,」 다음 줄 「b]」) — 괄호가 닫힐 때까지 뒷줄을 이어 붙인다.
      그러지 않으면 첫 줄만 읽어 뒤 원소가 버려지고, 뒷줄은 엉뚱한 키로 읽혔다. }
    if (LTrim <> '') and CharInSet(LTrim[1], ['[', '{']) then
    begin
      while (FlowOpenCount(LTrim) > 0) and (ANext < FLines.Count) do
      begin
        LTrim := LTrim + ' ' + Trim(StripComment(FLines[ANext]));
        Inc(ANext);
      end;
    end;
    if LTrim = '' then
    begin
      // 다음 줄에서 자식 파싱
      LChild := ParseBlock(ANext, ABaseIndent + 1);
      if LChild = nil then
        LChild := TYamlNode.Create(yknNull);

      LChild.Tag := LTag;
      LChild.Anchor := LAnchor;
      if LAnchor <> '' then
        FAnchors.AddOrSetValue(LAnchor, LChild);

      Result := LChild;
      Exit;
    end;

    // 블록 스칼라 헤더 (| 또는 >)
    if (Length(LTrim) >= 1) and ((LTrim[1] = '|') or (LTrim[1] = '>')) then
    begin
      LWhich := LTrim[1];
      LChomping := ' ';
      if Length(LTrim) >= 2 then
      begin
        if (LTrim[2] = '-') or (LTrim[2] = '+') then
          LChomping := LTrim[2];
      end;

      if TryReadBlockScalar(ALineIdx + 1, ABaseIndent, LWhich, LChomping, LBlockVal, ANext) then
      begin
        Result := TYamlNode.Create(yknScalar);
        Result.Scalar := LBlockVal;
        if LWhich = '|' then
          Result.ScalarStyle := yssLiteral
        else
          Result.ScalarStyle := yssFolded;

        Result.Tag := LTag;
        Result.Anchor := LAnchor;
        if LAnchor <> '' then
          FAnchors.AddOrSetValue(LAnchor, Result);
        Exit;
      end;
    end;

    // 플로우/인용/평문 스칼라/별칭
    LChild := ParseScalarOrAlias(LTrim);
    if LTag <> '' then
      LChild.Tag := LTag;

    if LAnchor <> '' then
    begin
      LChild.Anchor := LAnchor;
      FAnchors.AddOrSetValue(LAnchor, LChild);
    end;
    Result := LChild;
  end;

  // 주의: 키 바로 아래의 <b>들여쓰지 않은 블록 목록</b>(YAML 1.2 의 compact 표기 — `aliases:` 다음 줄 `- a`)인가.
  //   값이 빈 키는 자식을 「키보다 깊은」 줄에서만 찾았다. 그래서 같은 들여쓰기의 `- a` 를 만나면 자식은 null 이
  //   되고, 바깥 지도는 목록 줄을 받을 수 없어 그 자리에서 파싱을 멈췄다 — 오류 없이 뒤의 키가 통째로 사라졌다.
  function IsCompactSeqAt(AFrom: Integer; AKeyIndent: Integer): Boolean;
  begin
    Result := False;

    var LAt := AFrom;
    while LAt < FLines.Count do
    begin
      var LBody := StripComment(FLines[LAt]);
      if IsBlank(LBody) then
      begin
        Inc(LAt);

        Continue;
      end;

      var LTrimmed := Trim(LBody);
      Result := (CountIndent(FLines[LAt]) = AKeyIndent) and (LTrimmed.StartsWith('- ') or (LTrimmed = '-'));

      Exit;
    end;
  end;

  // 값이 빈 키의 자식 — 더 깊은 줄, 또는 키와 같은 들여쓰기의 블록 목록.
  function ParseKeyChild(var AFrom: Integer; AKeyIndent: Integer; AChildIndent: Integer): TYamlNode;
  begin
    if IsCompactSeqAt(AFrom, AKeyIndent) then
    begin
      Result := ParseBlock(AFrom, AKeyIndent);
    end
    else
    begin
      Result := ParseBlock(AFrom, AChildIndent);
    end;

    if Result = nil then
    begin
      Result := TYamlNode.Create(yknNull);
    end;
  end;

  procedure MaybeApplyMerge(AMap: TYamlNode; const AKey: string; AValueNode: TYamlNode);
  begin
    if (AKey = '<<') and (AValueNode <> nil) then
    begin
      if AValueNode.Kind = yknMap then
        MergeMap(AMap, AValueNode)
      else
      if AValueNode.Kind = yknSeq then
      begin
        for var I := 0 to AValueNode.Count - 1 do
          MergeMap(AMap, AValueNode.Items[I]);
      end;
      // 앵커 dangling 방지 — 즉시 free 하지 않고 문서 파서 수명으로 위임
      FGarbage.Add(AValueNode);
      Exit;
    end;

    // 중복 키면 SetNode(doOwnsValues)가 기존 노드를 free 한다.
    // free 전에 그 노드를 가리키는 앵커를 제거해, 이후 별칭이 freed 노드를 CloneNode 하는 UAF 를 막는다.
    if AMap.HasKey(AKey) then
    begin
      PurgeAnchorsInSubtree(AMap.Map[AKey]);
    end;

    AMap.SetNode(AKey, AValueNode);
  end;

  // 키 앞에 모인 주석을 그 값 노드에 단다(출력기가 키 앞에 다시 쓴다).
  procedure AddPair(AMap: TYamlNode; const AKey: string; AChild: TYamlNode);
  begin
    if Assigned(AChild) and (LComment <> '') then
    begin
      AChild.Comment := LComment;
    end;

    LComment := '';
    MaybeApplyMerge(AMap, AKey, AChild);
  end;

begin
  Result := nil;

  // 재귀 깊이 가드 — ParseValueAtLine→ParseBlock 의 상호 재귀로 인한 스택 오버플로 방지
  EnterDepth;
  try
  // 파싱 중 예외(깊이/노드 예산 초과 등) 시 부분 구축 노드를 해제해 누수를 막는다(flow 파서와 동일).
  try
  LComment := '';

  while AIdx < FLines.Count do
  begin
    LLine := FLines[AIdx];
    LStripped := StripComment(LLine);
    if IsBlank(LStripped) then
    begin
      var LText: string;

      if CommentBody(LLine, LText) then
      begin
        // 주의: 주석은 그 아래 내용 줄의 것이다 — 그 줄이 이 블록 밖(덜 들여쓴 줄·끝)이면 줍지 않고 바깥 블록에 남긴다.
        //   주석 자신의 들여쓰기는 YAML 에서 뜻이 없으므로 보지 않는다.
        if NextContentIndent(AIdx + 1) < AIndent then
        begin
          Exit;
        end;

        AppendComment(LComment, LText);
      end;

      Inc(AIdx);
      Continue;
    end;

    LLineIndent := CountIndent(LLine);
    if LLineIndent < AIndent then
      Exit;

    LStripped := Trim(LStripped);
    // 문서 종료 마커 — 호출자에게 회수
    if (LStripped = '---') or (LStripped = '...') then
      Exit;

    LIsSeq := LStripped.StartsWith('- ') or (LStripped = '-');
    if Result = nil then
    begin
      if LIsSeq then
        Result := TYamlNode.Create(yknSeq)
      else
        Result := TYamlNode.Create(yknMap);
    end;

    if LIsSeq and (Result.Kind = yknSeq) then
    begin
      // 항목 앞의 주석은 항목의 것 — 항목 맵 안의 키 앞 주석과 섞이지 않게 먼저 떼어 둔다.
      var LItemComment := LComment;
      LComment := '';
      var LItem: TYamlNode;
      if LStripped = '-' then
      begin
        Inc(AIdx);
        LItem := ParseBlock(AIdx, LLineIndent + 2);
        if LItem = nil then LItem := TYamlNode.Create(yknNull);
      end
      else
      begin
        var LRest := Copy(LStripped, 3, MaxInt);
        LColon := FindKeyColon(LRest);
        if LColon > 0 then
        begin
          LItem := TYamlNode.Create(yknMap);
          LKey := Trim(Copy(LRest, 1, LColon - 1));
          { 주의: 시퀀스 항목의 맵 키도 따옴표를 벗긴다 — 쓰는 쪽(KeyText)은 똑같이 따옴표를 붙이는데 여기서만 안
            벗기면 「- "a: b": x」 가 키 "a: b"(따옴표째)로 돌아왔다. }
          var LSeqKey: string;
          var LSeqStyle: TYamlScalarStyle;
          ParseQuotedScalar(LKey, LSeqKey, LSeqStyle);
          if LSeqStyle <> yssPlain then
            LKey := LSeqKey;
          LVal := Trim(Copy(LRest, LColon + 1, MaxInt));
          if LVal <> '' then
          begin
            var LChild := ParseValueAtLine(LVal, AIdx, LLineIndent + 2, LNextIdx);
            AddPair(LItem, LKey, LChild);
            AIdx := LNextIdx;
          end
          else
          begin
            Inc(AIdx);
            var LChild := ParseKeyChild(AIdx, LLineIndent + 2, LLineIndent + 4);
            AddPair(LItem, LKey, LChild);
          end;
          // 같은 들여쓰기로 이어지는 키들 흡수
          while AIdx < FLines.Count do
          begin
            LLine := FLines[AIdx];
            LStripped := StripComment(LLine);
            if IsBlank(LStripped) then
            begin
              var LText: string;

              if CommentBody(LLine, LText) then
              begin
                // 이 항목 맵의 다음 키 앞이 아니면 바깥 루프에 남긴다(다음 항목·바깥 키의 주석).
                if NextContentIndent(AIdx + 1) <> LLineIndent + 2 then
                begin
                  Break;
                end;

                AppendComment(LComment, LText);
              end;

              Inc(AIdx);
              Continue;
            end;

            var LIdnt := CountIndent(LLine);
            if LIdnt <> LLineIndent + 2 then
              Break;

            var LS := Trim(LStripped);
            if LS.StartsWith('- ') or (LS = '-') then
              Break;

            if (LS = '---') or (LS = '...') then
              Break;

            LColon := FindKeyColon(LS);
            if LColon = 0 then
              Break;

            LKey := Trim(Copy(LS, 1, LColon - 1));
            // 이어지는 키도 같다(위 주의 참조).
            var LNextKey: string;
            var LNextStyle: TYamlScalarStyle;
            ParseQuotedScalar(LKey, LNextKey, LNextStyle);
            if LNextStyle <> yssPlain then
              LKey := LNextKey;
            LVal := Trim(Copy(LS, LColon + 1, MaxInt));
            if LVal <> '' then
            begin
              var LChild := ParseValueAtLine(LVal, AIdx, LIdnt, LNextIdx);
              AddPair(LItem, LKey, LChild);
              AIdx := LNextIdx;
            end
            else
            begin
              Inc(AIdx);
              var LChild := ParseKeyChild(AIdx, LIdnt, LIdnt + 2);
              AddPair(LItem, LKey, LChild);
            end;
          end;
        end
        else
        begin
          // 스칼라 시퀀스 아이템(블록 헤더/별칭 가능)
          LItem := ParseValueAtLine(LRest, AIdx, LLineIndent, LNextIdx);
          AIdx := LNextIdx;
        end;
      end;

      if LItem <> nil then
      begin
        if LItemComment <> '' then
        begin
          LItem.Comment := LItemComment;
        end;

        Result.AddNode(LItem);
      end;
    end
    else
    if (not LIsSeq) and (Result.Kind = yknMap) then
    begin
      LColon := FindKeyColon(LStripped);
      if LColon = 0 then
      begin
        Inc(AIdx);
        Continue;
      end;
      LKey := Trim(Copy(LStripped, 1, LColon - 1));
      // 키 인용 정규화
      var LK2: string;
      var LStyle: TYamlScalarStyle;
      ParseQuotedScalar(LKey, LK2, LStyle);
      if LStyle <> yssPlain then
        LKey := LK2;

      LVal := Trim(Copy(LStripped, LColon + 1, MaxInt));
      if LVal <> '' then
      begin
        var LChild := ParseValueAtLine(LVal, AIdx, LLineIndent, LNextIdx);
        AddPair(Result, LKey, LChild);
        AIdx := LNextIdx;
      end
      else
      begin
        Inc(AIdx);
        var LChild := ParseKeyChild(AIdx, LLineIndent, LLineIndent + 2);
        AddPair(Result, LKey, LChild);
      end;
    end
    else
      Break;
  end;
  except
    FreeAndNil(Result);
    raise;
  end;
  finally
    Dec(FDepth);
  end;
end;

function TYamlParser.ParseDocument: TYamlNode;
var
  I: Integer;
begin
  I := 0;
  // 문서 머리의 주석 — `---`·디렉티브 앞에 있을 수 있어 블록 파서에 넘기지 못하고 여기서 줍는다.
  var LHead := '';
  // 첫 줄이 --- 면 건너뛰기
  while I < FLines.Count do
  begin
    var LS := Trim(StripComment(FLines[I]));
    if (LS = '') then
    begin
      var LText: string;

      if CommentBody(FLines[I], LText) then
      begin
        AppendComment(LHead, LText);
      end;

      Inc(I);
      Continue;
    end;

    if LS = '---' then
    begin
      Inc(I);
      Continue;
    end;

    if LS.StartsWith('%') then
    begin
      Inc(I);
      Continue;
    end;  // %YAML 디렉티브

    Break;
  end;

  Result := ParseBlock(I, 0);

  // 머리 주석은 첫 키(또는 첫 항목) 앞에 붙인다 — 그 자리에 다시 써진다.
  if (LHead <> '') and Assigned(Result) then
  begin
    var LFirst: TYamlNode := nil;

    if (Result.Kind = yknMap) and (Length(Result.Keys) > 0) then
    begin
      LFirst := Result.Map[Result.Keys[0]];
    end
    else
    if (Result.Kind = yknSeq) and (Result.Count > 0) then
    begin
      LFirst := Result.Items[0];
    end;

    if Assigned(LFirst) then
    begin
      if LFirst.Comment <> '' then
      begin
        LHead := LHead + #10 + LFirst.Comment;
      end;

      LFirst.Comment := LHead;
    end;
  end;
end;

{$ENDREGION}

{$REGION 'TYamlDoc'}

constructor TYamlDoc.Create;
begin
  inherited;

  FRoot := TYamlNode.Create(yknMap);
end;

destructor TYamlDoc.Destroy;
begin
  FRoot.Free;

  inherited;
end;

procedure TYamlDoc.Clear;
begin
  FRoot.Free;
  FRoot := TYamlNode.Create(yknMap);
end;

procedure TYamlDoc.LoadFromFile(const AFileName: string);
begin
  if not TFile.Exists(AFileName) then
  begin
    Clear;
    Exit;
  end;

  LoadFromString(TFile.ReadAllText(AFileName, TEncoding.UTF8));
end;

procedure TYamlDoc.LoadFromString(const AContent: string);
begin
  Clear;

  var LLines := TStringList.Create;
  var LAnchors := TAnchorMap.Create;
  try
    LLines.Text := AContent;
    var LParser := TYamlParser.Create(LLines, LAnchors);
    try
      // 파싱을 먼저 완료한 뒤 기존 루트를 교체 — ParseDocument 예외 시 FRoot 를 손상(댕글링)시키지 않는다
      var LNew := LParser.ParseDocument;
      if LNew = nil then
      begin
        LNew := TYamlNode.Create(yknMap);
      end;
      FRoot.Free;
      FRoot := LNew;
    finally
      LParser.Free;
    end;
  finally
    LAnchors.Free;
    LLines.Free;
  end;
end;

class function TYamlDoc.LoadAllDocuments(const AContent: string): TArray<TYamlNode>;
var
  LRaw, LBlock: TStringList;
  LAnchors: TAnchorMap;
  LParser: TYamlParser;
  LNodes: TList<TYamlNode>;
  LLine: string;
  LNode: TYamlNode;

  procedure FlushBlock;
  begin
    if LBlock.Count = 0 then
      Exit;

    LAnchors.Clear;
    LParser := TYamlParser.Create(LBlock, LAnchors);
    try
      LNode := LParser.ParseDocument;
      if LNode <> nil then
        LNodes.Add(LNode);
    finally
      LParser.Free;
    end;

    LBlock.Clear;
  end;

begin
  LNodes := TList<TYamlNode>.Create;
  LRaw := TStringList.Create;
  LBlock := TStringList.Create;
  LAnchors := TAnchorMap.Create;
  try
    try
      LRaw.Text := AContent;
      for var I := 0 to LRaw.Count - 1 do
      begin
        LLine := LRaw[I];
        { 주의: 문서 구분은 맨 앞 칸에 있을 때만이다 — 다듬어 비교하면 블록 스칼라 안의 들여 쓴 「---」 에서 문서가
          갈려 본문이 잘렸다. }
        if TrimRight(LLine) = '---' then
        begin
          FlushBlock;
        end
        else
        if TrimRight(LLine) = '...' then
        begin
          FlushBlock;
        end
        else
          LBlock.Add(LLine);
      end;
      FlushBlock;
      Result := LNodes.ToArray;
    except
      // 중간 문서 파싱 예외 시 이미 파싱된 앞 문서 노드들을 해제한다(Result 로 넘기지 못해 누수됨).
      for var LN in LNodes do
        LN.Free;
      raise;
    end;
  finally
    LAnchors.Free;
    LBlock.Free;
    LRaw.Free;
    LNodes.Free;
  end;
end;

procedure TYamlDoc.SaveToFile(const AFileName: string);
begin
  // 주의: ExtractFilePath 는 '/' 를 구분자로 보지 않아 '' 를 주고, ForceDirectories('') 는 EInOutError 다.
  var LDir := TPath.GetDirectoryName(AFileName.Replace('/', PathDelim));

  if LDir <> '' then
  begin
    TDirectory.CreateDirectory(LDir);
  end;

  TFile.WriteAllText(AFileName, ToString, TEncoding.UTF8);
end;

procedure TYamlDoc.Emit(AOut: TStringBuilder; ANode: TYamlNode;
  AIndent: Integer);
begin
  if ANode = nil then
    Exit;

  var LPad := StringOfChar(' ', AIndent);
  case ANode.Kind of
    yknNull:
      AOut.Append(LPad).Append('null').Append(#10);
    yknScalar:
      AOut.Append(LPad).Append(ScalarText(ANode)).Append(#10);
    yknMap:
      begin
        for var I := 0 to ANode.FMapKeys.Count - 1 do
        begin
          var LKey := ANode.FMapKeys[I];
          var LChild: TYamlNode;
          if not ANode.FMap.TryGetValue(LKey, LChild) then
            Continue;

          EmitPair(AOut, LPad, LKey, LChild, AIndent + 2);
        end;
      end;
    yknSeq:
      begin
        for var I := 0 to ANode.FSeq.Count - 1 do
        begin
          var LChild := ANode.FSeq[I];
          EmitComment(AOut, LPad, LChild.Comment);

          case LChild.Kind of
            yknNull:
              AOut.Append(LPad).Append('- null').Append(#10);
            yknScalar:
              AOut.Append(LPad).Append('- ').Append(ScalarText(LChild)).Append(#10);
            yknMap:
              begin
                var LKeys := LChild.Keys;
                if Length(LKeys) = 0 then
                begin
                  AOut.Append(LPad).Append('- {}').Append(#10);
                  Continue;
                end;

                // 첫 키는 「- 」 와 같은 줄, 나머지는 그 키 열에 맞춘다.
                for var J := 0 to High(LKeys) do
                begin
                  var LPrefix := LPad + '  ';
                  if J = 0 then
                    LPrefix := LPad + '- ';

                  EmitPair(AOut, LPrefix, LKeys[J], LChild.Map[LKeys[J]], AIndent + 4);
                end;
              end;
            yknSeq:
              begin
                if LChild.Count = 0 then
                begin
                  AOut.Append(LPad).Append('- []').Append(#10);
                  Continue;
                end;

                AOut.Append(LPad).Append('-').Append(#10);
                Emit(AOut, LChild, AIndent + 2);
              end;
          end;
        end;
      end;
  end;
end;

procedure TYamlDoc.EmitComment(AOut: TStringBuilder; const APad, AComment: string);
begin
  if AComment = '' then
  begin
    Exit;
  end;

  for var LLine in AComment.Split([#10]) do
  begin
    if LLine = '' then
    begin
      AOut.Append(APad).Append('#').Append(#10);
    end
    else
    begin
      AOut.Append(APad).Append('# ').Append(LLine).Append(#10);
    end;
  end;
end;

procedure TYamlDoc.EmitPair(AOut: TStringBuilder; const APrefix, AKey: string; AChild: TYamlNode;
  AChildIndent: Integer);
begin
  // 「- 」 접두면 주석은 키 열에 맞춘다 — 주석의 들여쓰기는 YAML 에서 뜻이 없다.
  EmitComment(AOut, StringOfChar(' ', Length(APrefix)), AChild.Comment);
  AOut.Append(APrefix).Append(KeyText(AKey)).Append(':');

  case AChild.Kind of
    yknNull:
      AOut.Append(' null').Append(#10);
    yknScalar:
      AOut.Append(' ').Append(ScalarText(AChild)).Append(#10);
    yknMap, yknSeq:
      begin
        // 주의: 빈 맵·빈 목록은 흐름 표기로 — 「key:」 만 남기면 다시 읽을 때 null 이 된다.
        if (AChild.Kind = yknMap) and (AChild.FMapKeys.Count = 0) then
        begin
          AOut.Append(' {}').Append(#10);
        end
        else
        if (AChild.Kind = yknSeq) and (AChild.Count = 0) then
        begin
          AOut.Append(' []').Append(#10);
        end
        else
        begin
          AOut.Append(#10);
          Emit(AOut, AChild, AChildIndent);
        end;
      end;
  end;
end;

function TYamlDoc.ToString: string;
begin
  var LSb := TStringBuilder.Create;
  try
    Emit(LSb, FRoot, 0);
    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

{$ENDREGION}

{$REGION 'TYaml — 2-level INI facade'}

constructor TYaml.Create;
begin
  inherited;

  FData := TDictionary<string, string>.Create;
  FComments := TDictionary<string, string>.Create;
  FSections := TStringList.Create;
  FSections.Duplicates := dupIgnore;
end;

destructor TYaml.Destroy;
begin
  FSections.Free;
  FComments.Free;
  FData.Free;

  inherited;
end;

procedure TYaml.Clear;
begin
  FData.Clear;
  FComments.Clear;
  FSections.Clear;
end;

function TYaml.DataCount: Integer;
begin
  Result := FData.Count;
end;

function TYaml.Delete(const ASection, AKey: string): Boolean;
begin
  Result := FData.ContainsKey(ASection + '.' + AKey);
  if Result then
    FData.Remove(ASection + '.' + AKey);
end;

procedure TYaml.DoLoadFromFile(const AFileName: string; AClear: Boolean);
begin
  if AClear then
    Clear;

  if not FileExists(AFileName) then
  begin
    Exit;
  end;

  var LLines := TStringList.Create;
  try
    try
      LLines.LoadFromFile(AFileName, TEncoding.UTF8);
    except
      on E: Exception do
      begin
        // 읽기 실패를 삼키면 호출자가 "빈 파일"과 "손상/읽기불가"를 구분할 수 없으므로
        // 릴리스에서도 보이도록 로깅 후 예외를 다시 던진다.
        TLog.Instance.Error(SRes(@SYamlReadFileFailed, [AFileName, E.ClassName, E.Message]), 'Yaml');
        raise;
      end;
    end;

    var LSection := '';
    for var I := 0 to LLines.Count - 1 do
    begin
      var LLine := LLines[I];
      var LTrimmed := LLine.Trim;
      if (LTrimmed = '') or LTrimmed.StartsWith('#') then
        Continue;

      if (LLine.Length > 0) and (LLine[1] <> ' ') and LTrimmed.EndsWith(':') then
      begin
        LSection := Copy(LTrimmed, 1, Length(LTrimmed) - 1);
        if FSections.IndexOf(LSection) < 0 then
          FSections.Add(LSection);

        Continue;
      end;

      if (LSection <> '') and (LLine.Length > 0) and (LLine[1] = ' ') then
      begin
        var LColonPos := Pos(':', LTrimmed);
        if LColonPos > 0 then
        begin
          var LKey := Copy(LTrimmed, 1, LColonPos - 1).Trim;
          var LVal := Copy(LTrimmed, LColonPos + 1, MaxInt).Trim;

          { 주의: <b>싸여 있으면 벗긴다</b> — <c>SaveToFile</c> 이 앞뒤 공백 있는
            값을 <c>"…"</c> 로 싸기 때문이다. 짝이 맞지 않으면 따옴표가 <b>값의 일부</b>로
            남아 다음 판에서 또 싸이고, 켤 때마다 따옴표가 하나씩 늘어난다.
            주의: <b>싸이지 않은 값은 건드리지 않는다</b> — 이미 깔린 파일이 그 모양이다. }
          if (Length(LVal) >= 2) and (LVal[1] = '"') and (LVal[Length(LVal)] = '"') then
          begin
            LVal := UnescapeDouble(Copy(LVal, 2, Length(LVal) - 2));
          end;

          FData.AddOrSetValue(LSection + '.' + LKey, LVal);
          var LDotPos := Pos('.', LKey);
          if LDotPos > 0 then
          begin
            var LSubSection := LSection + '.' + Copy(LKey, 1, LDotPos - 1);
            if FSections.IndexOf(LSubSection) < 0 then
              FSections.Add(LSubSection);
          end;
        end;
      end;
    end;
  finally
    LLines.Free;
  end;
end;

function TYaml.GetBool(const ASection, AKey: string; ADefault: Boolean): Boolean;
begin
  { 주의: TYamlNode.GetBool 과 같은 규칙으로 읽는다 — 'true' 만 참으로 보면, 설정 창(Vcl.SettingsForm)이
    '1'/'0' 으로 저장한 스위치가 다시 읽을 때 전부 「꺼짐」이 된다. 모르는 값은 기본값으로 둔다. }
  var LVal: string;
  if not FData.TryGetValue(ASection + '.' + AKey, LVal) then
  begin
    Exit(ADefault);
  end;

  LVal := LowerCase(Trim(LVal));
  if (LVal = 'true') or (LVal = 'yes') or (LVal = '1') then
  begin
    Result := True;
  end
  else
  if (LVal = 'false') or (LVal = 'no') or (LVal = '0') then
  begin
    Result := False;
  end
  else
  begin
    Result := ADefault;
  end;
end;

function TYaml.GetFloat(const ASection, AKey: string; ADefault: Double): Double;
begin
  var LVal: string;
  if FData.TryGetValue(ASection + '.' + AKey, LVal) then
  begin
    var LFS := TFormatSettings.Create;
    LFS.DecimalSeparator := '.';
    if not TryStrToFloat(LVal, Result, LFS) then
      Result := ADefault;
  end
  else
    Result := ADefault;
end;

function TYaml.GetInt(const ASection, AKey: string; ADefault: Integer): Integer;
begin
  var LVal: string;
  if FData.TryGetValue(ASection + '.' + AKey, LVal) then
  begin
    if not TryStrToInt(LVal, Result) then
    begin
      Result := ADefault;
    end;

  end
  else
    Result := ADefault;
end;

function TYaml.GetKeys(const ASection: string): TArray<string>;
begin
  var LList := TStringList.Create;
  try
    var LPrefix := ASection + '.';
    for var LFullKey in FData.Keys do
      if LFullKey.StartsWith(LPrefix) then
        LList.Add(LFullKey.Substring(Length(LPrefix)));

    LList.Sort;
    SetLength(Result, LList.Count);
    for var I := 0 to LList.Count - 1 do
      Result[I] := LList[I];
  finally
    LList.Free;
  end;
end;

function TYaml.GetSection(AIndex: Integer): string;
begin
  Result := FSections[AIndex];
end;

function TYaml.GetSections: TArray<string>;
begin
  SetLength(Result, FSections.Count);
  for var I := 0 to FSections.Count - 1 do
    Result[I] := FSections[I];
end;

function TYaml.GetStr(const ASection, AKey: string; const ADefault: string): string;
begin
  if not FData.TryGetValue(ASection + '.' + AKey, Result) then
    Result := ADefault;
end;

function TYaml.Has(const ASection, AKey: string): Boolean;
begin
  Result := FData.ContainsKey(ASection + '.' + AKey);
end;

procedure TYaml.LoadFromFile(const AFileName: string);
begin
  DoLoadFromFile(AFileName, True);
end;

procedure TYaml.MergeFromFile(const AFileName: string);
begin
  DoLoadFromFile(AFileName, False);
end;

procedure TYaml.SaveToFile(const AFileName: string);
begin
  var LDir := ExtractFilePath(AFileName);
  if (LDir <> '') and not TDirectory.Exists(LDir) then
    TDirectory.CreateDirectory(LDir);

  var LSL := TStringList.Create;
  var LKeys := TStringList.Create;
  try
    LSL.WriteBOM := True;
    for var S := 0 to FSections.Count - 1 do
    begin
      var LSection := FSections[S];
      var LPrefix := LSection + '.';
      LKeys.Clear;
      for var LPair in FData do
      begin
        if LPair.Key.StartsWith(LPrefix) then
        begin
          var LKeyOnly := Copy(LPair.Key, Length(LPrefix) + 1, MaxInt);
          if Pos('.', LKeyOnly) = 0 then
            LKeys.Add(LKeyOnly);
        end;
      end;
      LKeys.Sort;
      if LKeys.Count = 0 then
        Continue;

      if LSL.Count > 0 then
        LSL.Add('');

      var LComment: string;
      if FComments.TryGetValue(LSection, LComment) then
        LSL.Add('# ' + LComment);

      LSL.Add(LSection + ':');
      { 주의: <b>앞뒤 공백이 있는 값은 싼다</b>. 그러지 않으면 <c>DoLoadFromFile</c>
        이 <c>Trim</c> 으로 잘라 <b>조용히 다른 값</b>이 된다 — 오류도 로그도 없다.
        주의: <b>키는 싸지 않는다</b>: 이 평탄 읽기는 <b>첫 <c>:</c></b> 로 가르므로 키를 싸면
          그 규칙이 흔들린다. 값 안의 <c>:</c>·<c>-</c> 는 첫 콜론 규칙 덕에 멀쩡하다.
        주의: <b>숫자·참거짓도 싸지 않는다</b>: 이 저장소는 값을 전부 문자열로 다루므로 인용해
          봐야 읽기 좋기만 나빠지고, 이미 깔린 파일의 모양이 바뀐다. }
      for var K := 0 to LKeys.Count - 1 do
        LSL.Add('  ' + LKeys[K] + ': ' + FlatQuoteIfNeeded(FData[LPrefix + LKeys[K]]));
    end;
    LSL.SaveToFile(AFileName, TEncoding.UTF8);
  finally
    LKeys.Free;
    LSL.Free;
  end;
end;

function TYaml.SectionCount: Integer;
begin
  Result := FSections.Count;
end;

procedure TYaml.SetBool(const ASection, AKey: string; AValue: Boolean);
begin
  if AValue then
    SetStr(ASection, AKey, 'true')
  else
    SetStr(ASection, AKey, 'false');
end;

procedure TYaml.SetFloat(const ASection, AKey: string; AValue: Double);
begin
  var LFS := TFormatSettings.Create;
  LFS.DecimalSeparator := '.';
  SetStr(ASection, AKey, FloatToStoredStr(AValue, LFS));
end;

procedure TYaml.SetInt(const ASection, AKey: string; AValue: Integer);
begin
  SetStr(ASection, AKey, IntToStr(AValue));
end;

procedure TYaml.SetSectionComment(const ASection, AComment: string);
begin
  FComments.AddOrSetValue(ASection, AComment);
end;

procedure TYaml.SetStr(const ASection, AKey, AValue: string);
begin
  if FSections.IndexOf(ASection) < 0 then
    FSections.Add(ASection);

  FData.AddOrSetValue(ASection + '.' + AKey, AValue);
end;

{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  YamlResStrings: array[0..2] of TResStringItem;

initialization
  YamlResStrings[0].Res := @SYamlNestingDepthExceeded; YamlResStrings[0].Name := 'SYamlNestingDepthExceeded';
  YamlResStrings[1].Res := @SYamlNodeBudgetExceeded; YamlResStrings[1].Name := 'SYamlNodeBudgetExceeded';
  YamlResStrings[2].Res := @SYamlReadFileFailed; YamlResStrings[2].Name := 'SYamlReadFileFailed';
  RegisterLangStrings('System.Yaml', YamlResStrings);

finalization
  UnregisterLangStrings(YamlResStrings);

end.
