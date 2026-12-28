unit LumiLibraryApi;

{ What a library (.dll) exports, for those who call it: an import unit in Pascal, a header in C, a class in C#. Read from
  the sources - the exports clauses, the routines' headings and the types these name - so nothing has to be kept in step
  by hand (lumi header, the IDE's Project > Library Interface).

  The library is a 64-bit one: there is one calling convention, whatever the source writes. What a language cannot
  call (a string, a class, a dynamic array: they are Pascal's own) is left out of its file and told (Problems). }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Insight.Lexer,
  Insight.Outline;
{$ENDREGION}

type
  TApiLanguage = (alPascal, alC, alCSharp);
  TApiLanguages = set of TApiLanguage;

  TApiFile = record
    { without a folder }
    Name: string;
    Text: string;
  end;

  TApiSource = class
  public
    FileName: string;
    Text: string;
    Tokens: TArray<TToken>;
    Outline: TOutline;
    constructor Create(const AFileName, AText: string);
    destructor Destroy; override;
  end;

  TApiTypeKind = (atUnknown, atNamed, atPointer, atArray, atOpenArray, atUntyped, atRecord, atEnum, atRoutine);

  { a type as the source writes it }
  TApiType = class
  public
    Kind: TApiTypeKind;
    Name: string;
    Target: TApiType;
    Count: Int64;
    { why no other language has it }
    Problem: string;
    { a record's fields, a routine's parameters }
    Names: TArray<string>;
    Types: TArray<TApiType>;
    { of a routine's parameter: '', 'const', 'var', 'out', 'constref' }
    Passed: TArray<string>;
    { a routine's; nil: a procedure }
    ReturnType: TApiType;
    IsPacked: Boolean;
    { an enumeration's }
    Values: TArray<Int64>;
    Size: Integer;
  end;

  TApiRoutine = record
    { the name in the library's table, '' when only its number is there }
    ExportName: string;
    Index: Integer;
    Name: string;
    { its heading as written, up to the first semicolon }
    Heading: string;
    Convention: string;
    Shape: TApiType;
    Source: TApiSource;
  end;

  { a type of the sources the routines need, the ones it needs itself before it }
  TApiDeclaration = record
    Name: string;
    Text: string;
    Shape: TApiType;
    Source: TApiSource;
  end;

  TLibraryApi = class
  private
    FLibrary: string;
    FFileName: string;
    FMain: TApiSource;
    FSources: TObjectList<TApiSource>;
    FTypes: TObjectList<TApiType>;
    FRoutines: TArray<TApiRoutine>;
    FDeclarations: TArray<TApiDeclaration>;
    FUsedUnits: TArray<string>;
    { the constants the declarations name, NAME = value }
    FConstants: TArray<string>;
    FProblems: TArray<string>;
    function NewType(AKind: TApiTypeKind): TApiType;
    procedure Say(const AProblem: string);
    procedure ReadExports(ASource: TApiSource);
    function FindRoutine(const AName: string; out ARoutine: TApiRoutine): Boolean;
    function ReadType(ASource: TApiSource; var AAt: Integer): TApiType;
    function ReadShape(ASource: TApiSource; var AAt: Integer): TApiType;
    function ReadNumber(ASource: TApiSource; var AAt: Integer; out AValue: Int64): Boolean;
    function Declaration(const AName: string): Integer;
    procedure Declare(AType: TApiType; ASource: TApiSource);
    procedure DeclareNamed(const AName: string; ASource: TApiSource);
    { the type an alias stands for, at the end of the chain }
    function Resolved(AType: TApiType): TApiType;
    { '' or why the language cannot have it }
    function ProblemOf(AType: TApiType; ADepth: Integer = 0): string;
    function CDeclared(AType: TApiType; const AName: string): string;
    function CParameters(AShape: TApiType): string;
    function CSharpType(AType: TApiType; AInRecord: Boolean; out AAttribute: string): string;
    function CSharpParameters(AShape: TApiType; ATextAsPointer: Boolean; out AHasText: Boolean): string;
    function PascalText: string;
    function CText: string;
    function DefText: string;
    function CSharpText: string;
  public
    { AMain: the library's source; AUnits: the units of its project (their texts, as they are in the editors) }
    constructor Create(const AMainFile, AMainText: string; const AUnitFiles, AUnitTexts: TArray<string>;
      const ALibraryFile: string);
    destructor Destroy; override;
    { <Library>Import.pas; <Library>.h and .def (a linker's import library is made of it); <Library>.cs }
    function Files(ALanguages: TApiLanguages): TArray<TApiFile>;
    property Routines: TArray<TApiRoutine> read FRoutines;
    { what could not be read or is not in every file: a line each }
    property Problems: TArray<string> read FProblems;
  end;

{ AText is a library's source }
function IsLibrarySource(const AText: string): Boolean;

implementation

type
  TBuiltin = record
    Pascal, C, CSharp, Attribute: string;
  end;

const
  { C# marshals a Boolean as four bytes unless told }
  Builtins: array[0..62] of TBuiltin = (
    (Pascal: 'byte'; C: 'uint8_t'; CSharp: 'byte'; Attribute: ''),
    (Pascal: 'uint8'; C: 'uint8_t'; CSharp: 'byte'; Attribute: ''),
    (Pascal: 'shortint'; C: 'int8_t'; CSharp: 'sbyte'; Attribute: ''),
    (Pascal: 'int8'; C: 'int8_t'; CSharp: 'sbyte'; Attribute: ''),
    (Pascal: 'word'; C: 'uint16_t'; CSharp: 'ushort'; Attribute: ''),
    (Pascal: 'uint16'; C: 'uint16_t'; CSharp: 'ushort'; Attribute: ''),
    (Pascal: 'smallint'; C: 'int16_t'; CSharp: 'short'; Attribute: ''),
    (Pascal: 'int16'; C: 'int16_t'; CSharp: 'short'; Attribute: ''),
    (Pascal: 'integer'; C: 'int32_t'; CSharp: 'int'; Attribute: ''),
    (Pascal: 'longint'; C: 'int32_t'; CSharp: 'int'; Attribute: ''),
    (Pascal: 'int32'; C: 'int32_t'; CSharp: 'int'; Attribute: ''),
    (Pascal: 'hresult'; C: 'int32_t'; CSharp: 'int'; Attribute: ''),
    (Pascal: 'cardinal'; C: 'uint32_t'; CSharp: 'uint'; Attribute: ''),
    (Pascal: 'longword'; C: 'uint32_t'; CSharp: 'uint'; Attribute: ''),
    (Pascal: 'uint32'; C: 'uint32_t'; CSharp: 'uint'; Attribute: ''),
    (Pascal: 'dword'; C: 'uint32_t'; CSharp: 'uint'; Attribute: ''),
    (Pascal: 'uint'; C: 'uint32_t'; CSharp: 'uint'; Attribute: ''),
    (Pascal: 'int64'; C: 'int64_t'; CSharp: 'long'; Attribute: ''),
    (Pascal: 'uint64'; C: 'uint64_t'; CSharp: 'ulong'; Attribute: ''),
    (Pascal: 'qword'; C: 'uint64_t'; CSharp: 'ulong'; Attribute: ''),
    (Pascal: 'nativeint'; C: 'intptr_t'; CSharp: 'IntPtr'; Attribute: ''),
    (Pascal: 'nativeuint'; C: 'uintptr_t'; CSharp: 'UIntPtr'; Attribute: ''),
    (Pascal: 'wparam'; C: 'uintptr_t'; CSharp: 'UIntPtr'; Attribute: ''),
    (Pascal: 'lparam'; C: 'intptr_t'; CSharp: 'IntPtr'; Attribute: ''),
    (Pascal: 'lresult'; C: 'intptr_t'; CSharp: 'IntPtr'; Attribute: ''),
    (Pascal: 'single'; C: 'float'; CSharp: 'float'; Attribute: ''),
    (Pascal: 'double'; C: 'double'; CSharp: 'double'; Attribute: ''),
    (Pascal: 'real'; C: 'double'; CSharp: 'double'; Attribute: ''),
    (Pascal: 'extended'; C: 'double'; CSharp: 'double'; Attribute: ''),
    { days since 1899-12-30: DateTime.FromOADate }
    (Pascal: 'tdatetime'; C: 'double /* TDateTime */'; CSharp: 'double'; Attribute: ''),
    (Pascal: 'tdate'; C: 'double /* TDate */'; CSharp: 'double'; Attribute: ''),
    (Pascal: 'ttime'; C: 'double /* TTime */'; CSharp: 'double'; Attribute: ''),
    { ten thousandths: decimal.FromOACurrency }
    (Pascal: 'currency'; C: 'int64_t /* Currency: 1/10000 */'; CSharp: 'long'; Attribute: ''),
    (Pascal: 'boolean'; C: 'uint8_t /* Boolean */'; CSharp: 'bool'; Attribute: 'MarshalAs(UnmanagedType.U1)'),
    (Pascal: 'bytebool'; C: 'uint8_t /* Boolean */'; CSharp: 'bool'; Attribute: 'MarshalAs(UnmanagedType.U1)'),
    (Pascal: 'wordbool'; C: 'int16_t /* WordBool */'; CSharp: 'bool'; Attribute: 'MarshalAs(UnmanagedType.VariantBool)'),
    (Pascal: 'longbool'; C: 'int32_t /* BOOL */'; CSharp: 'bool'; Attribute: 'MarshalAs(UnmanagedType.Bool)'),
    (Pascal: 'bool'; C: 'int32_t /* BOOL */'; CSharp: 'bool'; Attribute: 'MarshalAs(UnmanagedType.Bool)'),
    (Pascal: 'ansichar'; C: 'char'; CSharp: 'byte'; Attribute: ''),
    (Pascal: 'char'; C: 'wchar_t'; CSharp: 'char'; Attribute: ''),
    (Pascal: 'widechar'; C: 'wchar_t'; CSharp: 'char'; Attribute: ''),
    (Pascal: 'pointer'; C: 'void*'; CSharp: 'IntPtr'; Attribute: ''),
    (Pascal: 'thandle'; C: 'void*'; CSharp: 'IntPtr'; Attribute: ''),
    (Pascal: 'handle'; C: 'void*'; CSharp: 'IntPtr'; Attribute: ''),
    (Pascal: 'hwnd'; C: 'void*'; CSharp: 'IntPtr'; Attribute: ''),
    (Pascal: 'hdc'; C: 'void*'; CSharp: 'IntPtr'; Attribute: ''),
    (Pascal: 'hinst'; C: 'void*'; CSharp: 'IntPtr'; Attribute: ''),
    (Pascal: 'hmodule'; C: 'void*'; CSharp: 'IntPtr'; Attribute: ''),
    (Pascal: 'hicon'; C: 'void*'; CSharp: 'IntPtr'; Attribute: ''),
    (Pascal: 'hbitmap'; C: 'void*'; CSharp: 'IntPtr'; Attribute: ''),
    (Pascal: 'hmenu'; C: 'void*'; CSharp: 'IntPtr'; Attribute: ''),
    (Pascal: 'hfont'; C: 'void*'; CSharp: 'IntPtr'; Attribute: ''),
    (Pascal: 'pchar'; C: 'wchar_t*'; CSharp: 'IntPtr'; Attribute: ''),
    (Pascal: 'pwidechar'; C: 'wchar_t*'; CSharp: 'IntPtr'; Attribute: ''),
    (Pascal: 'pansichar'; C: 'char*'; CSharp: 'IntPtr'; Attribute: ''),
    (Pascal: 'pbyte'; C: 'uint8_t*'; CSharp: 'IntPtr'; Attribute: ''),
    (Pascal: 'pinteger'; C: 'int32_t*'; CSharp: 'IntPtr'; Attribute: ''),
    (Pascal: 'pint64'; C: 'int64_t*'; CSharp: 'IntPtr'; Attribute: ''),
    (Pascal: 'pdouble'; C: 'double*'; CSharp: 'IntPtr'; Attribute: ''),
    { the shapes below, written into the file that names them }
    (Pascal: 'tguid'; C: 'TGUID'; CSharp: 'Guid'; Attribute: ''),
    (Pascal: 'tpoint'; C: 'TPoint'; CSharp: 'TPoint'; Attribute: ''),
    (Pascal: 'tsize'; C: 'TSize'; CSharp: 'TSize'; Attribute: ''),
    (Pascal: 'trect'; C: 'TRect'; CSharp: 'TRect'; Attribute: ''));

  CShapes: array[0..3] of string = (
    'typedef struct { uint32_t D1; uint16_t D2; uint16_t D3; uint8_t D4[8]; } TGUID;',
    'typedef struct { int32_t X; int32_t Y; } TPoint;',
    'typedef struct { int32_t cx; int32_t cy; } TSize;',
    'typedef struct { int32_t Left; int32_t Top; int32_t Right; int32_t Bottom; } TRect;');
  CSharpShapes: array[0..2] of string = (
    'public struct TPoint { public int X; public int Y; }',
    'public struct TSize { public int cx; public int cy; }',
    'public struct TRect { public int Left; public int Top; public int Right; public int Bottom; }');

  { of the COM server's own (System.Win.ComServ): nobody calls them by a header }
  ServerExports: array[0..4] of string = ('DllGetClassObject', 'DllCanUnloadNow', 'DllRegisterServer',
    'DllUnregisterServer', 'DllInstall');

  Conventions: array[0..6] of string = ('stdcall', 'cdecl', 'register', 'pascal', 'winapi', 'safecall', 'vectorcall');

{$REGION 'helpers'}

function IndexIn(const AText: string; const AList: array of string): Integer;
begin
  for var I := 0 to High(AList) do
    if SameText(AText, AList[I]) then
      Exit(I);
  Result := -1;
end;

function BuiltinOf(const AName: string; out ABuiltin: TBuiltin): Boolean;
begin
  for var Item in Builtins do
    if SameText(Item.Pascal, AName) then
    begin
      ABuiltin := Item;
      Exit(True);
    end;
  Result := False;
end;

function IsLibrarySource(const AText: string): Boolean;
begin
  for var Token in Tokenize(AText) do
    if Token.Kind <> tkDirective then
      Exit(Token.IsWord('library'));
  Result := False;
end;

function CName(const AName: string): string;
begin
  Result := AName;
  if IndexIn(AName, ['auto', 'break', 'case', 'char', 'const', 'continue', 'default', 'do', 'double', 'else', 'enum', 'extern',
    'float', 'for', 'goto', 'if', 'int', 'long', 'register', 'return', 'short', 'signed', 'sizeof', 'static', 'struct', 'switch',
    'typedef', 'union', 'unsigned', 'void', 'volatile', 'while', 'class', 'new', 'delete', 'this', 'template', 'operator',
    'private', 'public', 'protected', 'namespace', 'bool']) >= 0 then
    Result := AName + '_';
end;

function CSharpName(const AName: string): string;
begin
  Result := AName;
  { its words are lower case, and case counts }
  for var Word in ['abstract', 'as', 'base', 'bool', 'break', 'byte', 'case', 'char', 'checked', 'class', 'const', 'continue',
    'decimal', 'default', 'delegate', 'do', 'double', 'else', 'enum', 'event', 'explicit', 'extern', 'false', 'fixed', 'float',
    'for', 'foreach', 'goto', 'if', 'implicit', 'in', 'int', 'internal', 'is', 'lock', 'long', 'namespace', 'new', 'null',
    'object', 'operator', 'out', 'override', 'params', 'private', 'public', 'ref', 'return', 'sbyte', 'short', 'sizeof',
    'static', 'string', 'struct', 'switch', 'this', 'throw', 'true', 'try', 'typeof', 'uint', 'ulong', 'unsafe', 'ushort',
    'using', 'virtual', 'void', 'while'] do
    if AName = Word then
      Exit('@' + AName);
end;

constructor TApiSource.Create(const AFileName, AText: string);
begin
  inherited Create;
  FileName := AFileName;
  Text := AText;
  Tokens := Tokenize(AText);
  Outline := ParseOutline(AText);
end;

destructor TApiSource.Destroy;
begin
  Outline.Free;
  inherited Destroy;
end;

{ the token at a node of the outline; -1 none }
function TokenAt(ASource: TApiSource; ANode: TOutlineNode): Integer;
begin
  for var I := 0 to High(ASource.Tokens) do
    if (ASource.Tokens[I].Line = ANode.Line) and (ASource.Tokens[I].Column = ANode.Column) then
      Exit(I);
  Result := -1;
end;

{ the text from one token up to another (without it) }
function Slice(ASource: TApiSource; AFirst, AStop: Integer): string;
begin
  var First := ASource.Tokens[AFirst].Offset;
  Result := Copy(ASource.Text, First + 1, ASource.Tokens[AStop].Offset - First).TrimRight;
end;

{ past what one declaration has: the token after its semicolon }
function AfterDeclaration(ASource: TApiSource; AAt: Integer): Integer;
begin
  Result := AAt;
  var Depth := 0;
  while ASource.Tokens[Result].Kind <> tkEnd do
  begin
    var Token := ASource.Tokens[Result];
    if Token.IsWord('(') or Token.IsWord('[') or Token.IsWord('record') then
      Inc(Depth)
    else if Token.IsWord(')') or Token.IsWord(']') or Token.IsWord('end') then
      Dec(Depth)
    else if Token.IsWord(';') and (Depth <= 0) then
      Exit(Result + 1);
    Inc(Result);
  end;
end;

{$ENDREGION}

{$REGION 'reading'}

constructor TLibraryApi.Create(const AMainFile, AMainText: string; const AUnitFiles, AUnitTexts: TArray<string>;
  const ALibraryFile: string);
begin
  inherited Create;
  FFileName := ExtractFileName(ALibraryFile);
  FLibrary := ChangeFileExt(FFileName, '');
  FSources := TObjectList<TApiSource>.Create(True);
  FTypes := TObjectList<TApiType>.Create(True);
  FMain := TApiSource.Create(AMainFile, AMainText);
  FSources.Add(FMain);
  for var I := 0 to High(AUnitFiles) do
    if not SameText(AUnitFiles[I], AMainFile) then
      FSources.Add(TApiSource.Create(AUnitFiles[I], AUnitTexts[I]));

  for var Source in FSources do
    ReadExports(Source);
  for var Routine in FRoutines do
    if Assigned(Routine.Shape) then
      Declare(Routine.Shape, Routine.Source);
end;

destructor TLibraryApi.Destroy;
begin
  FTypes.Free;
  FSources.Free;
  inherited Destroy;
end;

function TLibraryApi.NewType(AKind: TApiTypeKind): TApiType;
begin
  Result := TApiType.Create;
  Result.Kind := AKind;
  FTypes.Add(Result);
end;

procedure TLibraryApi.Say(const AProblem: string);
begin
  if IndexIn(AProblem, FProblems) < 0 then
    FProblems := FProblems + [AProblem];
end;

procedure TLibraryApi.ReadExports(ASource: TApiSource);
begin
  var At := 0;
  while ASource.Tokens[At].Kind <> tkEnd do
  begin
    if not ASource.Tokens[At].IsWord('exports') then
    begin
      Inc(At);
      Continue;
    end;
    Inc(At);
    while ASource.Tokens[At].Kind = tkIdentifier do
    begin
      var Name := ASource.Tokens[At].Text;
      Inc(At);
      while ASource.Tokens[At].IsWord('.') do
      begin
        Name := ASource.Tokens[At + 1].Text;
        Inc(At, 2);
      end;
      var Routine := Default(TApiRoutine);
      var IsFound := FindRoutine(Name, Routine);
      Routine.ExportName := Name;
      Routine.Index := 0;
      { its parameters, to tell overloads }
      var IsOverload := ASource.Tokens[At].IsWord('(');
      while not (ASource.Tokens[At].IsWord(',') or ASource.Tokens[At].IsWord(';')) and (ASource.Tokens[At].Kind <> tkEnd) do
      begin
        if ASource.Tokens[At].IsWord('(') then
          while not ASource.Tokens[At].IsWord(')') and (ASource.Tokens[At].Kind <> tkEnd) do
            Inc(At)
        else if ASource.Tokens[At].IsWord('index') then
        begin
          Inc(At);
          Routine.Index := StrToIntDef(ASource.Tokens[At].Text, 0);
        end
        else if ASource.Tokens[At].IsWord('name') then
        begin
          Inc(At);
          Routine.ExportName := AnsiDequotedStr(ASource.Tokens[At].Text, '''');
        end;
        if ASource.Tokens[At].Kind <> tkEnd then
          Inc(At);
      end;
      if IsOverload then
        Say(Name + ': overloaded, told apart by hand')
      else if IsFound then
        FRoutines := FRoutines + [Routine]
      else if IndexIn(Name, ServerExports) < 0 then
        Say(Name + ': no such routine in the project''s sources');
      if ASource.Tokens[At].IsWord(',') then
        Inc(At)
      else
        Break;
    end;
  end;
end;

function TLibraryApi.FindRoutine(const AName: string; out ARoutine: TApiRoutine): Boolean;
begin
  ARoutine := Default(TApiRoutine);
  for var Source in FSources do
    for var I := 0 to Source.Outline.Root.Count - 1 do
    begin
      var Node := Source.Outline.Root[I];
      if (Node.Kind <> okRoutine) or not SameText(Node.Name, AName) then
        Continue;
      var At := TokenAt(Source, Node);
      if At < 1 then
        Continue;
      ARoutine.Name := Node.Name;
      ARoutine.Source := Source;
      var First := At - 1;
      At := First;
      ARoutine.Shape := ReadShape(Source, At);
      ARoutine.Heading := Slice(Source, First, At);
      { the directives: words, each to its semicolon }
      while Source.Tokens[At].IsWord(';') and (Source.Tokens[At + 1].Kind = tkIdentifier) do
      begin
        var Convention := IndexIn(Source.Tokens[At + 1].Text, Conventions);
        if (Convention < 0) and (IndexIn(Source.Tokens[At + 1].Text, ['export', 'overload', 'inline', 'platform', 'deprecated']) < 0) then
          Break;
        if Convention >= 0 then
          ARoutine.Convention := Conventions[Convention];
        Inc(At, 2);
        while not Source.Tokens[At].IsWord(';') and (Source.Tokens[At].Kind <> tkEnd) do
          Inc(At);
      end;
      if ARoutine.Convention = 'safecall' then
        ARoutine.Shape.Problem := 'safecall';
      Exit(True);
    end;
  Result := False;
end;

{ a whole number, or a constant of the sources that is one, with + - * between them }
function TLibraryApi.ReadNumber(ASource: TApiSource; var AAt: Integer; out AValue: Int64): Boolean;

  function One(out ANumber: Int64): Boolean;
  begin
    ANumber := 0;
    var Sign := 1;
    if ASource.Tokens[AAt].IsWord('-') then
    begin
      Sign := -1;
      Inc(AAt);
    end;
    var Token := ASource.Tokens[AAt];
    Result := False;
    if Token.Kind = tkNumber then
      Result := TryStrToInt64(Token.Text.Replace('_', ''), ANumber)
    else if Token.Kind = tkIdentifier then
      for var Source in FSources do
        for var I := 0 to Source.Outline.Root.Count - 1 do
        begin
          var Node := Source.Outline.Root[I];
          if Result or (Node.Kind <> okConst) or not SameText(Node.Name, Token.Text) then
            Continue;
          var At := TokenAt(Source, Node) + 1;
          { an untyped one: NAME = value }
          if (At > 0) and Source.Tokens[At].IsWord('=') and not SameText(Source.Tokens[At + 1].Text, Token.Text) then
          begin
            Inc(At);
            Result := ReadNumber(Source, At, ANumber) and Source.Tokens[At].IsWord(';');
            var Line := Node.Name + ' = ' + IntToStr(ANumber);
            if Result and (IndexIn(Line, FConstants) < 0) then
              FConstants := FConstants + [Line];
          end;
        end;
    Inc(AAt);
    ANumber := ANumber * Sign;
  end;

begin
  Result := One(AValue);
  while Result and (IndexIn(ASource.Tokens[AAt].Text, ['+', '-', '*']) >= 0) do
  begin
    var Operation := ASource.Tokens[AAt].Text;
    Inc(AAt);
    var Right: Int64;
    Result := One(Right);
    if Operation = '+' then
      AValue := AValue + Right
    else if Operation = '-' then
      AValue := AValue - Right
    else
      AValue := AValue * Right;
  end;
end;

{ a type where it is used: a parameter's, a field's, a result's. AAt: past it }
function TLibraryApi.ReadType(ASource: TApiSource; var AAt: Integer): TApiType;
begin
  var Token := ASource.Tokens[AAt];
  if Token.IsWord('^') then
  begin
    Inc(AAt);
    Result := NewType(atPointer);
    Result.Target := ReadType(ASource, AAt);
    Exit;
  end;
  if Token.IsWord('array') or Token.IsWord('record') or Token.IsWord('packed') or Token.IsWord('(') or
    Token.IsWord('function') or Token.IsWord('procedure') or Token.IsWord('reference') or Token.IsWord('set') or
    Token.IsWord('class') or Token.IsWord('interface') then
    Exit(ReadShape(ASource, AAt));

  Result := NewType(atNamed);
  Result.Name := Token.Text;
  if Token.Kind <> tkIdentifier then
  begin
    Result.Kind := atUnknown;
    Result.Problem := 'a type that is not a name: ' + Token.Text;
  end;
  Inc(AAt);
  while ASource.Tokens[AAt].IsWord('.') do
  begin
    Result.Name := ASource.Tokens[AAt + 1].Text;
    Inc(AAt, 2);
  end;
  if ASource.Tokens[AAt].IsWord('<') or ASource.Tokens[AAt].IsWord('[') or ASource.Tokens[AAt].IsWord('..') then
  begin
    Result.Kind := atUnknown;
    Result.Problem := 'the type ' + Result.Name + ' with a parameter or a range';
    while (IndexIn(ASource.Tokens[AAt].Text, [';', ')', '=']) < 0) and (ASource.Tokens[AAt].Kind <> tkEnd) do
      Inc(AAt);
  end;
end;

{ what a type declaration has after its =, a routine's heading, or an array where it is used. AAt: past it (at the ;) }
function TLibraryApi.ReadShape(ASource: TApiSource; var AAt: Integer): TApiType;

  function Now: TToken;
  begin
    Result := ASource.Tokens[AAt];
  end;

  procedure Skip;
  begin
    while not Now.IsWord(';') and (Now.Kind <> tkEnd) do
      Inc(AAt);
  end;

  { names : type, of fields and parameters; AStop where the group ends }
  procedure ReadGroup(AShape: TApiType; const APassed: string);
  begin
    var Names: TArray<string> := nil;
    while Now.Kind = tkIdentifier do
    begin
      Names := Names + [Now.Text];
      Inc(AAt);
      if Now.IsWord(',') then
        Inc(AAt)
      else
        Break;
    end;
    var Kind: TApiType := nil;
    if Now.IsWord(':') then
    begin
      Inc(AAt);
      Kind := ReadType(ASource, AAt);
    end
    else
      Kind := NewType(atUntyped);
    { a default value }
    if Now.IsWord('=') then
      while not Now.IsWord(';') and not Now.IsWord(')') and (Now.Kind <> tkEnd) do
        Inc(AAt);
    for var Name in Names do
    begin
      AShape.Names := AShape.Names + [Name];
      AShape.Types := AShape.Types + [Kind];
      AShape.Passed := AShape.Passed + [APassed];
    end;
  end;

begin
  var IsPacked := Now.IsWord('packed');
  if IsPacked then
    Inc(AAt);

  if Now.IsWord('record') then
  begin
    Result := NewType(atRecord);
    Result.IsPacked := IsPacked;
    Inc(AAt);
    while not Now.IsWord('end') and (Now.Kind <> tkEnd) do
    begin
      if (Now.Kind <> tkIdentifier) or (IndexIn(Now.Text, ['case', 'procedure', 'function', 'property', 'class', 'const', 'type',
        'constructor', 'private', 'strict', 'public']) >= 0) then
      begin
        Result.Problem := 'a record with more than fields';
        Break;
      end;
      ReadGroup(Result, '');
      if Now.IsWord(';') then
        Inc(AAt);
    end;
    var Depth := 1;
    while (Depth > 0) and (Now.Kind <> tkEnd) do
    begin
      if Now.IsWord('record') then
        Inc(Depth)
      else if Now.IsWord('end') then
        Dec(Depth);
      Inc(AAt);
    end;
    Exit;
  end;

  if Now.IsWord('array') then
  begin
    Inc(AAt);
    Result := NewType(atOpenArray);
    if Now.IsWord('[') then
    begin
      Result.Kind := atArray;
      Inc(AAt);
      var First: Int64 := 0;
      var Last: Int64 := 0;
      var IsKnown := ReadNumber(ASource, AAt, First) and Now.IsWord('..');
      if IsKnown then
      begin
        Inc(AAt);
        IsKnown := ReadNumber(ASource, AAt, Last) and Now.IsWord(']') and (Last >= First);
      end;
      Result.Count := Last - First + 1;
      if not IsKnown then
        Result.Problem := 'an array whose bounds are not plain numbers';
      while not Now.IsWord(']') and (Now.Kind <> tkEnd) do
        Inc(AAt);
      Inc(AAt);
    end;
    if Now.IsWord('of') then
      Inc(AAt);
    Result.Target := ReadType(ASource, AAt);
    Exit;
  end;

  if Now.IsWord('(') then
  begin
    { its size is the $Z (MINENUMSIZE) in force where it is declared }
    Result := NewType(atEnum);
    Result.Size := 1;
    for var I := 0 to AAt - 1 do
      if ASource.Tokens[I].Kind = tkDirective then
      begin
        var Directive := UpperCase(ASource.Tokens[I].Text);
        for var Size in [1, 2, 4] do
          if Directive.StartsWith('{$Z' + IntToStr(Size)) or Directive.StartsWith('{$MINENUMSIZE ' + IntToStr(Size)) then
            Result.Size := Size;
        if Directive.StartsWith('{$Z+') then
          Result.Size := 4
        else if Directive.StartsWith('{$Z-') then
          Result.Size := 1;
      end;
    Inc(AAt);
    var Value: Int64 := 0;
    while Now.Kind = tkIdentifier do
    begin
      Result.Names := Result.Names + [Now.Text];
      Inc(AAt);
      if Now.IsWord('=') then
      begin
        Inc(AAt);
        if not ReadNumber(ASource, AAt, Value) then
          Result.Problem := 'an enumeration whose values are not plain numbers';
      end;
      Result.Values := Result.Values + [Value];
      if (Value > 255) and (Result.Size < 2) then
        Result.Size := 2;
      if (Value > 65535) or (Value < 0) then
        Result.Size := 4;
      Inc(Value);
      if Now.IsWord(',') then
        Inc(AAt);
    end;
    while not Now.IsWord(')') and (Now.Kind <> tkEnd) do
      Inc(AAt);
    Inc(AAt);
    Exit;
  end;

  if Now.IsWord('function') or Now.IsWord('procedure') then
  begin
    Result := NewType(atRoutine);
    var IsFunction := Now.IsWord('function');
    Inc(AAt);
    if Now.Kind = tkIdentifier then
      Inc(AAt);
    if Now.IsWord('(') then
    begin
      Inc(AAt);
      while not Now.IsWord(')') and (Now.Kind <> tkEnd) do
      begin
        var Passed := '';
        while Now.IsWord('[') do
        begin
          { an attribute }
          while not Now.IsWord(']') and (Now.Kind <> tkEnd) do
            Inc(AAt);
          Inc(AAt);
        end;
        if (IndexIn(Now.Text, ['const', 'var', 'out', 'constref']) >= 0) and (ASource.Tokens[AAt + 1].Kind = tkIdentifier) then
        begin
          Passed := LowerCase(Now.Text);
          Inc(AAt);
        end;
        var Before := AAt;
        ReadGroup(Result, Passed);
        if Now.IsWord(';') then
          Inc(AAt);
        if AAt = Before then
          Inc(AAt);
      end;
      Inc(AAt);
    end;
    if IsFunction and Now.IsWord(':') then
    begin
      Inc(AAt);
      Result.ReturnType := ReadType(ASource, AAt);
    end;
    if Now.IsWord('of') then
    begin
      Result.Problem := 'a method (of object)';
      Skip;
    end;
    Exit;
  end;

  { an alias: a name, a pointer }
  if (Now.Kind = tkIdentifier) and (IndexIn(Now.Text, ['class', 'interface', 'dispinterface', 'object', 'set', 'reference',
    'string']) < 0) or Now.IsWord('^') then
  begin
    if Now.IsWord('type') then
      Inc(AAt);
    Result := ReadType(ASource, AAt);
    if not Now.IsWord(';') and (Result.Problem = '') and (IndexIn(Now.Text, [')', '=', ',']) < 0) then
      Skip;
    Exit;
  end;

  Result := NewType(atUnknown);
  Result.Problem := 'a ' + LowerCase(Now.Text);
  if Now.IsWord('set') then
    Result.Problem := 'a set';
  while (IndexIn(Now.Text, [';', ')']) < 0) and (Now.Kind <> tkEnd) do
    Inc(AAt);
end;

function TLibraryApi.Declaration(const AName: string): Integer;
begin
  for var I := 0 to High(FDeclarations) do
    if SameText(FDeclarations[I].Name, AName) then
      Exit(I);
  Result := -1;
end;

procedure TLibraryApi.DeclareNamed(const AName: string; ASource: TApiSource);
begin
  var Builtin: TBuiltin;
  if (Declaration(AName) >= 0) or BuiltinOf(AName, Builtin) and (IndexIn(AName, ['tguid', 'tpoint', 'tsize', 'trect', 'hwnd',
    'hdc', 'hinst', 'hicon', 'hbitmap', 'hmenu', 'hfont', 'dword', 'bool', 'uint', 'wparam', 'lparam', 'lresult', 'handle']) < 0) then
    Exit;
  if IndexIn(AName, ['string', 'ansistring', 'widestring', 'unicodestring', 'utf8string', 'rawbytestring', 'variant',
    'olevariant', 'tobject', 'iunknown', 'iinterface', 'idispatch', 'shortstring']) >= 0 then
    Exit;

  for var Source in FSources do
  begin
    var Node := Source.Outline.FindType(AName);
    if not Assigned(Node) then
      Continue;
    var First := TokenAt(Source, Node);
    if First < 0 then
      Continue;
    var At := First + 1;
    if not Source.Tokens[At].IsWord('=') then
      Continue;
    Inc(At);
    var Item := Default(TApiDeclaration);
    Item.Name := Node.Name;
    Item.Source := Source;
    Item.Text := Slice(Source, First, AfterDeclaration(Source, First));
    Item.Shape := ReadShape(Source, At);
    { a callback's convention stands after its semicolon }
    if Item.Shape.Kind = atRoutine then
    begin
      var After := AfterDeclaration(Source, First);
      if (IndexIn(Source.Tokens[After].Text, Conventions) >= 0) and Source.Tokens[After + 1].IsWord(';') then
        Item.Text := Slice(Source, First, After + 2);
    end;
    if (Item.Shape.Problem = 'a class') or (Item.Shape.Problem = 'a interface') then
      Exit;
    { its place first, so that two that name each other end; behind the ones it needs }
    FDeclarations := FDeclarations + [Item];
    Declare(Item.Shape, Source);
    var Place := Declaration(Item.Name);
    Delete(FDeclarations, Place, 1);
    FDeclarations := FDeclarations + [Item];
    Exit;
  end;

  { of a unit that is not the project's: its import unit uses what the source uses }
  for var UnitName in ASource.Outline.UsedUnits do
  begin
    var IsOwn := False;
    for var Source in FSources do
      IsOwn := IsOwn or SameText(ChangeFileExt(ExtractFileName(Source.FileName), ''), UnitName);
    if not IsOwn and (IndexIn(UnitName, FUsedUnits) < 0) then
      FUsedUnits := FUsedUnits + [UnitName];
  end;
end;

procedure TLibraryApi.Declare(AType: TApiType; ASource: TApiSource);
begin
  if not Assigned(AType) then
    Exit;
  if AType.Kind = atNamed then
    DeclareNamed(AType.Name, ASource);
  Declare(AType.Target, ASource);
  for var Item in AType.Types do
    Declare(Item, ASource);
  Declare(AType.ReturnType, ASource);
end;

function TLibraryApi.Resolved(AType: TApiType): TApiType;
begin
  Result := AType;
  for var Step := 0 to Length(FDeclarations) do
  begin
    if not Assigned(Result) or (Result.Kind <> atNamed) then
      Exit;
    var Place := Declaration(Result.Name);
    if Place < 0 then
      Exit;
    var Shape := FDeclarations[Place].Shape;
    { a record, an enumeration and a callback keep their names }
    if Shape.Kind in [atRecord, atEnum, atRoutine] then
      Exit;
    Result := Shape;
  end;
end;

function TLibraryApi.ProblemOf(AType: TApiType; ADepth: Integer): string;
const
  { records that name each other through pointers }
  DepthLimit = 24;
begin
  Result := '';
  if not Assigned(AType) or (ADepth > DepthLimit) then
    Exit;
  if AType.Problem <> '' then
    Exit(AType.Problem);
  if AType.Kind = atNamed then
  begin
    var Place := Declaration(AType.Name);
    if Place >= 0 then
      Exit(ProblemOf(FDeclarations[Place].Shape, ADepth + 1));
    var Builtin: TBuiltin;
    if not BuiltinOf(AType.Name, Builtin) then
      Exit(AType.Name);
    Exit;
  end;
  if (AType.Kind = atPointer) or (AType.Kind = atArray) or (AType.Kind = atOpenArray) then
    Exit(ProblemOf(AType.Target, ADepth + 1));
  for var I := 0 to High(AType.Types) do
  begin
    Result := ProblemOf(AType.Types[I], ADepth + 1);
    var Kind := Resolved(AType.Types[I]);
    if (Result = '') and (AType.Kind = atRecord) and (Kind.Kind = atOpenArray) then
      Result := 'a dynamic array';
    { an array given by value is by reference or in a register, as its size is }
    if (Result = '') and (AType.Kind = atRoutine) and (Kind.Kind = atArray) and
      ((AType.Passed[I] = '') or (AType.Passed[I] = 'const')) then
      Result := 'an array by value (var or constref would do)';
    { array of T is an open array only as it is written in the heading }
    if (Result = '') and (AType.Kind = atRoutine) and (Kind.Kind = atOpenArray) and (AType.Types[I].Kind = atNamed) then
      Result := 'a dynamic array';
    if Result <> '' then
      Exit(AType.Names[I] + ': ' + Result);
  end;
  Result := ProblemOf(AType.ReturnType, ADepth + 1);
  if (Result = '') and Assigned(AType.ReturnType) and (Resolved(AType.ReturnType).Kind in [atArray, atOpenArray]) then
    Result := 'an array as the result';
end;

{$ENDREGION}

{$REGION 'Pascal'}

function TLibraryApi.PascalText: string;
begin
  var Text := autofree TStringBuilder.Create;
  Text.AppendLine('unit ' + FLibrary + 'Import;').AppendLine;
  Text.AppendLine('{ ' + FFileName + ', made from its sources (lumi header): made again, it is written over }').AppendLine;
  Text.AppendLine('interface').AppendLine;
  if Length(FUsedUnits) > 0 then
    Text.AppendLine('uses').AppendLine('  ' + string.Join(', ', FUsedUnits) + ';').AppendLine;
  Text.AppendLine('const').AppendLine('  ' + FLibrary + 'Library = ''' + FFileName + ''';');
  for var Line in FConstants do
    Text.AppendLine('  ' + Line + ';');
  Text.AppendLine;

  if Length(FDeclarations) > 0 then
  begin
    { the sizes of the enumerations are the library's }
    Text.AppendLine('type');
    var Size := 0;
    for var Item in FDeclarations do
    begin
      if (Item.Shape.Kind = atEnum) and (Item.Shape.Size <> Size) then
      begin
        Size := Item.Shape.Size;
        Text.AppendLine('  {$MINENUMSIZE ' + IntToStr(Size) + '}');
      end;
      Text.AppendLine('  ' + Item.Text);
    end;
    Text.AppendLine;
  end;

  for var Routine in FRoutines do
  begin
    var Problem := ProblemOf(Routine.Shape);
    if Problem <> '' then
    begin
      { the library and the program each have their own memory and their own classes }
      Text.AppendLine('{ not for another module: ' + (if Routine.ExportName <> '' then Routine.ExportName else '#' +
        IntToStr(Routine.Index)) + ' (' + Problem + ') }');
      Continue;
    end;
    Text.AppendLine(Routine.Heading + ';' + (if Routine.Convention <> '' then ' ' + Routine.Convention + ';' else '') +
      ' external ' + FLibrary + 'Library ' + (if Routine.ExportName <> '' then 'name ''' + Routine.ExportName + ''';'
      else 'index ' + IntToStr(Routine.Index) + ';'));
  end;
  Text.AppendLine.AppendLine('implementation').AppendLine.AppendLine('end.');
  Result := Text.ToString;
end;

{$ENDREGION}

{$REGION 'C'}

{ AType with the name it declares: int32_t Values[4], void (*OnDone)(int32_t code) }
function TLibraryApi.CDeclared(AType: TApiType; const AName: string): string;
begin
  var Spaced := if AName <> '' then ' ' + AName else '';
  case AType.Kind of
    atNamed:
      begin
        var Builtin: TBuiltin;
        if Declaration(AType.Name) >= 0 then
          Result := FDeclarations[Declaration(AType.Name)].Name + Spaced
        else if BuiltinOf(AType.Name, Builtin) then
          Result := Builtin.C + Spaced
        else
          Result := AType.Name + Spaced;
      end;
    atPointer:
      Result := CDeclared(AType.Target, '') + '*' + Spaced;
    atArray:
      Result := CDeclared(AType.Target, AName + '[' + IntToStr(AType.Count) + ']');
    atRoutine:
      Result := (if Assigned(AType.ReturnType) then CDeclared(AType.ReturnType, '') else 'void') + ' (*' + AName + ')(' +
        CParameters(AType) + ')';
  else
    Result := 'void*' + Spaced;
  end;
end;

function TLibraryApi.CParameters(AShape: TApiType): string;
begin
  var Items: TArray<string> := nil;
  for var I := 0 to High(AShape.Types) do
  begin
    var Kind := AShape.Types[I];
    var Name := CName(AShape.Names[I]);
    var Passed := AShape.Passed[I];
    if Kind.Kind = atUntyped then
      Items := Items + [(if Passed = 'var' then 'void* ' else if Passed = 'out' then 'void* ' else 'const void* ') + Name]
    else if Kind.Kind = atOpenArray then
      { the array, then the index of its last element }
      Items := Items + [(if (Passed = 'var') or (Passed = 'out') then '' else 'const ') + CDeclared(Kind.Target, '') + '* ' + Name,
        'intptr_t ' + Name + '_high']
    else if (Passed = 'var') or (Passed = 'out') or (Passed = 'constref') then
    begin
      var Target := Resolved(Kind);
      Items := Items + [(if Passed = 'constref' then 'const ' else '') + (if Target.Kind = atArray then
        CDeclared(Target.Target, '') else CDeclared(Kind, '')) + '* ' + Name];
    end
    else if (Passed = 'const') and (IndexIn(Kind.Name, ['pchar', 'pwidechar', 'pansichar']) >= 0) then
      Items := Items + ['const ' + CDeclared(Kind, Name)]
    else
      Items := Items + [CDeclared(Kind, Name)];
  end;
  Result := if Length(Items) = 0 then 'void' else string.Join(', ', Items);
end;

function TLibraryApi.CText: string;
begin
  var Guard := UpperCase(FLibrary) + '_H';
  var Body := autofree TStringBuilder.Create;

  { every record's name first: a pointer may name one that comes later }
  for var Item in FDeclarations do
    if (Item.Shape.Kind = atRecord) and (ProblemOf(Item.Shape) = '') then
      Body.AppendLine('typedef struct ' + Item.Name + ' ' + Item.Name + ';');
  for var Item in FDeclarations do
  begin
    if ProblemOf(Item.Shape) <> '' then
      Continue;
    case Item.Shape.Kind of
      atRecord:
        begin
          Body.AppendLine;
          if Item.Shape.IsPacked then
            Body.AppendLine('#pragma pack(push, 1)');
          Body.AppendLine('struct ' + Item.Name + ' {');
          for var I := 0 to High(Item.Shape.Types) do
            Body.AppendLine('    ' + CDeclared(Item.Shape.Types[I], CName(Item.Shape.Names[I])) + ';');
          Body.AppendLine('};');
          if Item.Shape.IsPacked then
            Body.AppendLine('#pragma pack(pop)');
        end;
      atEnum:
        begin
          { a C enumeration is an int: the type is of the library's size, its values are the names }
          Body.AppendLine.AppendLine('typedef ' + (if Item.Shape.Size = 1 then 'uint8_t' else if Item.Shape.Size = 2 then
            'uint16_t' else 'int32_t') + ' ' + Item.Name + ';');
          Body.AppendLine('enum {');
          for var I := 0 to High(Item.Shape.Names) do
            Body.AppendLine('    ' + Item.Shape.Names[I] + ' = ' + IntToStr(Item.Shape.Values[I]) +
              (if I < High(Item.Shape.Names) then ',' else ''));
          Body.AppendLine('};');
        end;
      atOpenArray:
        ;
    else
      Body.AppendLine('typedef ' + CDeclared(Item.Shape, Item.Name) + ';');
    end;
  end;

  Body.AppendLine;
  for var Routine in FRoutines do
  begin
    var Problem := ProblemOf(Routine.Shape);
    if Problem <> '' then
      Body.AppendLine('/* not for C: ' + Routine.Name + ' (' + Problem + ') */')
    else if Routine.ExportName = '' then
      Body.AppendLine('/* by its number only: ' + Routine.Name + ' */')
    else
      Body.AppendLine('__declspec(dllimport) ' + (if Assigned(Routine.Shape.ReturnType) then CDeclared(Routine.Shape.ReturnType, '')
        else 'void') + ' ' + Routine.ExportName + '(' + CParameters(Routine.Shape) + ');');
  end;

  var Text := autofree TStringBuilder.Create;
  Text.AppendLine('/* ' + FFileName + ' (64-bit), made from its sources (lumi header): made again, it is written over.');
  Text.AppendLine('   The import library: lib /def:' + FLibrary + '.def /machine:x64 (Visual C++), dlltool -d ' + FLibrary +
    '.def -l lib' + FLibrary + '.a (MinGW). */');
  Text.AppendLine('#ifndef ' + Guard).AppendLine('#define ' + Guard).AppendLine;
  Text.AppendLine('#include <stdint.h>').AppendLine('#include <wchar.h>').AppendLine;
  Text.AppendLine('#ifdef __cplusplus').AppendLine('extern "C" {').AppendLine('#endif').AppendLine;
  var Written := Body.ToString;
  for var Shape in CShapes do
  begin
    var Name := Copy(Shape, Pos('} ', Shape) + 2, MaxInt).Replace(';', '');
    if Written.Contains(Name) and (Declaration(Name) < 0) then
      Text.AppendLine(Shape);
  end;
  Text.Append(Written).AppendLine;
  Text.AppendLine('#ifdef __cplusplus').AppendLine('}').AppendLine('#endif').AppendLine;
  Text.AppendLine('#endif');
  Result := Text.ToString;
end;

function TLibraryApi.DefText: string;
begin
  var Text := autofree TStringBuilder.Create;
  Text.AppendLine('LIBRARY "' + FFileName + '"').AppendLine('EXPORTS');
  for var Routine in FRoutines do
    if Routine.ExportName <> '' then
      Text.AppendLine('    ' + Routine.ExportName + (if Routine.Index > 0 then ' @' + IntToStr(Routine.Index) else ''));
  Result := Text.ToString;
end;

{$ENDREGION}

{$REGION 'C#'}

function TLibraryApi.CSharpType(AType: TApiType; AInRecord: Boolean; out AAttribute: string): string;
begin
  AAttribute := '';
  var Kind := Resolved(AType);
  Result := 'IntPtr';
  if Kind.Kind = atNamed then
  begin
    var Builtin: TBuiltin;
    if Declaration(Kind.Name) >= 0 then
      Result := FDeclarations[Declaration(Kind.Name)].Name
    else if BuiltinOf(Kind.Name, Builtin) then
    begin
      Result := Builtin.CSharp;
      AAttribute := Builtin.Attribute;
    end;
  end
  else if (Kind.Kind = atArray) and AInRecord then
  begin
    var Ignored: string;
    Result := CSharpType(Kind.Target, True, Ignored) + '[]';
    { a Boolean of one byte has no array of its own: the bytes }
    if Result = 'bool[]' then
      Result := 'byte[]';
    AAttribute := 'MarshalAs(UnmanagedType.ByValArray, SizeConst = ' + IntToStr(Kind.Count) + ')';
  end;
end;

function TLibraryApi.CSharpParameters(AShape: TApiType; ATextAsPointer: Boolean; out AHasText: Boolean): string;
begin
  AHasText := False;
  var Items: TArray<string> := nil;
  for var I := 0 to High(AShape.Types) do
  begin
    var Name := CSharpName(AShape.Names[I]);
    var Passed := AShape.Passed[I];
    var Kind := Resolved(AShape.Types[I]);
    var Attribute: string;
    if AShape.Types[I].Kind = atUntyped then
    begin
      Items := Items + ['IntPtr ' + Name];
      Continue;
    end;
    if (Kind.Kind = atOpenArray) or (Kind.Kind = atArray) then
    begin
      var Element := CSharpType(Kind.Target, False, Attribute);
      if Element = 'bool' then
        Element := 'byte';
      Items := Items + [(if (Passed = 'var') or (Passed = 'out') then '[In, Out] ' else '') + Element + '[] ' + Name];
      if Kind.Kind = atOpenArray then
        Items := Items + ['IntPtr ' + Name + 'High'];
      Continue;
    end;
    var Written := CSharpType(AShape.Types[I], False, Attribute);
    if (Passed = '') or (Passed = 'const') then
    begin
      var IsWide := IndexIn(Kind.Name, ['pchar', 'pwidechar']) >= 0;
      if IsWide or SameText(Kind.Name, 'pansichar') then
      begin
        AHasText := AHasText or (Passed = '');
        if not ATextAsPointer or (Passed = 'const') then
        begin
          Written := 'string';
          Attribute := if IsWide then 'MarshalAs(UnmanagedType.LPWStr)' else 'MarshalAs(UnmanagedType.LPStr)';
        end;
      end;
      Passed := '';
    end;
    Items := Items + [(if Attribute <> '' then '[' + Attribute + '] ' else '') + (if Passed = 'var' then 'ref ' else
      if Passed = 'out' then 'out ' else if Passed = 'constref' then 'in ' else '') + Written + ' ' + Name];
  end;
  Result := string.Join(', ', Items);
end;

function TLibraryApi.CSharpText: string;
begin
  var Body := autofree TStringBuilder.Create;
  var HasText := False;
  var Attribute: string;
  for var Item in FDeclarations do
  begin
    if ProblemOf(Item.Shape) <> '' then
      Continue;
    case Item.Shape.Kind of
      atRecord:
        begin
          Body.AppendLine('    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode' +
            (if Item.Shape.IsPacked then ', Pack = 1' else '') + ')]');
          Body.AppendLine('    public struct ' + Item.Name).AppendLine('    {');
          for var I := 0 to High(Item.Shape.Types) do
          begin
            var Written := CSharpType(Item.Shape.Types[I], True, Attribute);
            Body.AppendLine('        ' + (if Attribute <> '' then '[' + Attribute + '] ' else '') + 'public ' + Written + ' ' +
              CSharpName(Item.Shape.Names[I]) + ';');
          end;
          Body.AppendLine('    }').AppendLine;
        end;
      atEnum:
        begin
          Body.AppendLine('    public enum ' + Item.Name + ' : ' + (if Item.Shape.Size = 1 then 'byte' else
            if Item.Shape.Size = 2 then 'ushort' else 'int')).AppendLine('    {');
          for var I := 0 to High(Item.Shape.Names) do
            Body.AppendLine('        ' + CSharpName(Item.Shape.Names[I]) + ' = ' + IntToStr(Item.Shape.Values[I]) + ',');
          Body.AppendLine('    }').AppendLine;
        end;
      atRoutine:
        begin
          var Returned := if Assigned(Item.Shape.ReturnType) then CSharpType(Item.Shape.ReturnType, False, Attribute) else 'void';
          if Assigned(Item.Shape.ReturnType) and (Attribute <> '') then
            Body.AppendLine('    [return: ' + Attribute + ']');
          Body.AppendLine('    [UnmanagedFunctionPointer(CallingConvention.Winapi)]');
          Body.AppendLine('    public delegate ' + Returned + ' ' + Item.Name + '(' +
            CSharpParameters(Item.Shape, True, HasText) + ');').AppendLine;
        end;
    end;
  end;

  Body.AppendLine('    public static class ' + FLibrary).AppendLine('    {');
  Body.AppendLine('        private const string FileName = "' + FFileName + '";');
  for var Routine in FRoutines do
  begin
    Body.AppendLine;
    var Problem := ProblemOf(Routine.Shape);
    if Problem <> '' then
    begin
      Body.AppendLine('        // not for C#: ' + Routine.Name + ' (' + Problem + ')');
      Continue;
    end;
    var Returned := 'void';
    Attribute := '';
    if Assigned(Routine.Shape.ReturnType) then
      Returned := CSharpType(Routine.Shape.ReturnType, False, Attribute);
    var Import := '        [DllImport(FileName, EntryPoint = "' + (if Routine.ExportName <> '' then Routine.ExportName else
      '#' + IntToStr(Routine.Index)) + '", ExactSpelling = true)]';
    { a text the library reads, or a place it writes into: the source does not tell which, so both }
    for var IsPointer in [False, True] do
    begin
      var Parameters := CSharpParameters(Routine.Shape, IsPointer, HasText);
      if IsPointer and not HasText then
        Break;
      if IsPointer then
        Body.AppendLine('        // the texts as memory: for one the library writes into');
      Body.AppendLine(Import);
      if Attribute <> '' then
        Body.AppendLine('        [return: ' + Attribute + ']');
      Body.AppendLine('        public static extern ' + Returned + ' ' + CSharpName(Routine.Name) + '(' + Parameters + ');');
    end;
  end;
  Body.AppendLine('    }');

  var Text := autofree TStringBuilder.Create;
  Text.AppendLine('// ' + FFileName + ' (64-bit), made from its sources (lumi header): made again, it is written over.');
  Text.AppendLine('// TDateTime: DateTime.FromOADate; Currency: decimal.FromOACurrency; a text returned: Marshal.PtrToStringUni.');
  Text.AppendLine('using System;').AppendLine('using System.Runtime.InteropServices;').AppendLine;
  Text.AppendLine('namespace ' + FLibrary + 'Import').AppendLine('{');
  var Written := Body.ToString;
  for var Shape in CSharpShapes do
  begin
    var Name := Shape.Split([' '])[2];
    if Written.Contains(Name) and (Declaration(Name) < 0) then
      Text.AppendLine('    ' + Shape).AppendLine;
  end;
  Text.Append(Written).AppendLine('}');
  Result := Text.ToString;
end;

{$ENDREGION}

function TLibraryApi.Files(ALanguages: TApiLanguages): TArray<TApiFile>;

  procedure Add(var AFiles: TArray<TApiFile>; const AName, AText: string);
  begin
    var Item: TApiFile;
    Item.Name := AName;
    Item.Text := AText;
    AFiles := AFiles + [Item];
  end;

begin
  Result := nil;
  if alPascal in ALanguages then
    Add(Result, FLibrary + 'Import.pas', PascalText);
  if alC in ALanguages then
  begin
    Add(Result, FLibrary + '.h', CText);
    Add(Result, FLibrary + '.def', DefText);
  end;
  if alCSharp in ALanguages then
    Add(Result, FLibrary + '.cs', CSharpText);
  for var Routine in FRoutines do
  begin
    var Problem := ProblemOf(Routine.Shape);
    if Problem <> '' then
      Say(Routine.Name + ': ' + Problem + ' - Pascal only');
  end;
end;

end.
