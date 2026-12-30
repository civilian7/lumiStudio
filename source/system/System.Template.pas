/// <summary>
///   Mustache-style HTML template engine. The data is a <c>TJsonObject</c> of System.Json.
/// </summary>
/// <remarks>
///   <para>
///     Syntax: both families are accepted together:
///       {{name}}              variable (HTML escaped)
///       {{{name}}} · {{&amp; name}}  variable (as it is)
///       {{a.b.c}}             dot notation (nested objects)
///       {{.}} · {{@index}}    current scalar and index inside a loop
///       {{@lang_key}}         language file value (SLang, not escaped)
///       {{! comment }}        ignored
///       {{> partial}}         partial template (a registered one, otherwise a file in ViewsDir)
///     Mustache sections:
///       {{#name}}…{{/name}}   loops if an array, enters it if an object, once if truthy
///       {{^name}}…{{/name}}   when false, an empty array or missing
///     Handlebars-style directives:
///       {{#if name}}…{{else}}…{{/if}} · {{#unless name}}…{{/unless}} · {{#each list}}…{{/each}}
///       {{#if !name}}          negation
///   </para>
///   <para>
///     Warning: this is the only template engine: do not keep two engines of the same name.
///     The syntax and API are the union of Handlebars-style directives and the SetVar API with Mustache sections,
///     layouts, the view folder and the compile cache, and the core compiles into a tree once.
///     There are no HTTP sending conveniences (the <c>RenderTo(IHttpResponse)</c> kind):
///     passing the rendered text to the response's <c>Send</c> is the same.
///   </para>
///   <para>
///     Warning: <c>if</c>, <c>unless</c>, <c>each</c> and <c>else</c> are reserved words. Without an argument after
///     it, as in <c>{{#each}}</c>, it is read as a Mustache section of that name, but <c>{{else}}</c> is always the
///     branch inside an open <c>if</c>/<c>unless</c>.
///   </para>
///   <para>
///     Warning: it reads leniently. Unclosed blocks are closed at the end, and unmatched closing tags are ignored,
///     so that a template being written in the designer does not blow up with an exception (the old core behavior).
///   </para>
///   <para>
///     Threads: with <c>CacheEnabled = True</c> (default) a file template is compiled once and shared inside a lock.
///     <c>False</c> (hot reload for development) recompiles when the file changes and discards the old tree, so it is
///     not suitable for concurrent rendering.
///     The data APIs such as <c>SetVar</c> are not thread-safe.
///   </para>
/// </remarks>
unit System.Template;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  System.Json;
{$ENDREGION}

resourcestring
  STemplateRenderRecursionDepthExceeded = '템플릿 렌더링 재귀 깊이 초과(%d): 순환 partial 의심';
  STemplateSetDataFromJsonRootNotObject = 'SetDataFromJson: JSON 루트가 객체가 아닙니다';
  STemplateFileNotFound = '템플릿 파일이 없습니다: %s';

type
  /// <summary>Legacy compatibility: variable dictionary type.</summary>
  TTemplateVars = TDictionary<string, string>;

  /// <summary>Kind of a compiled template node (internal).</summary>
  TTemplateNodeKind = (
    tnkText,
    tnkVar,
    tnkRawVar,
    tnkSection,
    tnkInverted,
    tnkIf,
    tnkUnless,
    tnkEach,
    tnkPartial
  );

  /// <summary>Compiled template node (internal). A block has a list of children.</summary>
  TTemplateNode = class
  private
    FChildren: TObjectList<TTemplateNode>;
    FCloseName: string;
    FElseChildren: TObjectList<TTemplateNode>;
    FInElse: Boolean;
    FKind: TTemplateNodeKind;
    FText: string;
  public
    constructor Create(const AKind: TTemplateNodeKind; const AText: string);
    destructor Destroy; override;
  end;

  /// <summary>Compiled template (list of top-level nodes; owns the nodes).</summary>
  TTemplateProgram = TObjectList<TTemplateNode>;

  /// <summary>Mustache-style HTML template engine (data = System.Json <c>TJsonObject</c>).</summary>
  TTemplate = class
  private
    { name → compiled program. Warning: owns the values but does not let the dictionary free them, because another thread
      may be rendering a program while it is replaced or cleared. Changed ones are handed to Retire. }
    FCache: TDictionary<string, TTemplateProgram>;
    { programs removed from the cache during rendering: freed when all renders in progress have finished. }
    FRetired: TObjectList<TTemplateProgram>;
    { number of renders in progress (changed only inside FLock). }
    FActiveRenders: Integer;
    FCacheEnabled: Boolean;
    FData: TJsonObject;
    FExt: string;
    FLock: TCriticalSection;
    FOwnsData: Boolean;
    FPartials: TDictionary<string, string>;
    FStamps: TDictionary<string, TDateTime>;
    FTrimStandalone: Boolean;
    FViewsDir: string;
    function  Compile(const ASource: string): TTemplateProgram;
    function  IsTruthyName(const AStack: TList<TJsonObject>; const AName: string): Boolean;
    function  LoadProgram(const AName: string): TTemplateProgram;
    procedure Retire(const AProgram: TTemplateProgram);
    function  RenderLayoutLocked(const ALayout, APage: string; const AData: TJsonObject): string;
    procedure EnterRender;
    procedure LeaveRender;
    function  Lookup(const AStack: TList<TJsonObject>; const AIndex: TList<Integer>; const AName: string): string;
    function  PartialProgram(const AName: string): TTemplateProgram;
    function  RenderProgram(const AProgram: TTemplateProgram; const AData: TJsonObject): string;
    function  ResolvePath(const AName: string): string;
    procedure RenderNodes(const ANodes: TTemplateProgram; const AStack: TList<TJsonObject>;
      const AIndex: TList<Integer>; const ASB: TStringBuilder; const ADepth: Integer);
  public
    /// <summary>Creates with empty data (the engine owns the data).</summary>
    constructor Create; overload;
    /// <summary>Uses an external JSON object as data.</summary>
    /// <param name="AData">Data object.</param>
    /// <param name="AOwnsData">If True, it is freed together with the engine.</param>
    constructor Create(AData: TJsonObject; AOwnsData: Boolean = False); overload;
    destructor Destroy; override;

    /// <summary>Clears the compile cache (files and registered partials). Use it to force rereading during
/// development.</summary>
    procedure ClearCache;

    /// <summary>Registers a partial template. Call it with <c>{{> AName}}</c>. Replaces one with the same name.</summary>
    /// <param name="AName">Partial name.</param>
    /// <param name="ATemplate">Template text.</param>
    procedure RegisterPartial(const AName, ATemplate: string);

    /// <summary>Reads a file (UTF-8) and registers it as a partial template.</summary>
    /// <param name="AName">Partial name.</param>
    /// <param name="AFilePath">Template file path.</param>
    procedure RegisterPartialFromFile(const AName, AFilePath: string);

    /// <summary>Renders template text with the engine's <c>Data</c>.</summary>
    /// <param name="ATemplate">Template text.</param>
    /// <returns>Rendered text.</returns>
    /// <exception cref="Exception">Nesting or partial depth exceeded the limit (circular partial).</exception>
    function  Render(const ATemplate: string): string; overload;

    /// <summary>Renders template text with the given data. The engine's <c>Data</c> is not used.</summary>
    /// <param name="ATemplate">Template text. Compiled every time (not cached).</param>
    /// <param name="AData">Data. <c>nil</c> means empty data.</param>
    /// <returns>Rendered text.</returns>
    /// <exception cref="Exception">Nesting or partial depth exceeded the limit.</exception>
    function  Render(const ATemplate: string; const AData: TJsonObject): string; overload;

    /// <summary>Renders a template file (full path) with the engine's <c>Data</c>. Not cached.</summary>
    /// <param name="AFilePath">File path. <c>ViewsDir</c> and <c>Ext</c> are not used.</param>
    /// <returns>Rendered text. <c>&lt;!-- Template not found: … --&gt;</c> if there is no file.</returns>
    /// <remarks>Warning: the meaning differs from the two-argument version: this one takes a path, that one a name in
    /// the view folder.</remarks>
    function  RenderFile(const AFilePath: string): string; overload;

    /// <summary>Renders a template of the view folder with the given data (the compiled result is cached).</summary>
    /// <param name="AName">Name. Without an extension, <c>Ext</c> is appended, and it is looked up under
    /// <c>ViewsDir</c>.</param>
    /// <param name="AData">Data. <c>nil</c> means empty data.</param>
    /// <returns>Rendered text.</returns>
    /// <exception cref="Exception">There is no file or the depth limit was exceeded.</exception>
    function  RenderFile(const AName: string; const AData: TJsonObject): string; overload;

    /// <summary>
    ///   Renders <c>AName</c> and inserts it at the <c>{{{body}}}</c> place of layout <c>ALayout</c>.
    ///   The layout also sees the values of <c>AData</c>.
    /// </summary>
    /// <param name="ALayout">Layout view name.</param>
    /// <param name="AName">Body view name.</param>
    /// <param name="AData">Data (<c>nil</c> allowed).</param>
    /// <returns>Rendered text.</returns>
    /// <exception cref="Exception">There is no file or the depth limit was exceeded.</exception>
    function  RenderFileWithLayout(const ALayout, AName: string; const AData: TJsonObject): string;

    /// <summary>Saves as an EML (email) file (the plain text part is made by stripping tags).</summary>
    class procedure SaveToEml(const APath, AHtmlBody: string; const AFrom, ATo, ASubject: string;
      const ACc: string = ''); static;
    /// <summary>Saves as an HTML file (UTF-8).</summary>
    class procedure SaveToHtml(const APath, AHtml: string); static;
    /// <summary>Saves as an MHT (MIME HTML Archive) file.</summary>
    class procedure SaveToMht(const APath, AHtml: string; const ASubject: string = ''); static;

    /// <summary>Puts a string array value.</summary>
    procedure SetArray(const AKey: string; const AValues: array of string);
    /// <summary>Puts a true/false value.</summary>
    procedure SetBool(const AKey: string; AValue: Boolean);
    /// <summary>Replaces the whole data from JSON text (the engine owns the new data).</summary>
    /// <exception cref="Exception">The root is not an object.</exception>
    procedure SetDataFromJson(const AJson: string);
    /// <summary>Puts an integer value.</summary>
    procedure SetInt(const AKey: string; AValue: Int64);
    /// <summary>Legacy compatibility: puts a dictionary array as an object array.</summary>
    procedure SetList(const AKey: string; const AItems: TArray<TTemplateVars>);
    /// <summary>Puts a string value.</summary>
    procedure SetVar(const AKey, AValue: string);
    /// <summary>Puts several string values at once (<c>[key1, value1, key2, value2, …]</c>).</summary>
    procedure SetVars(const APairs: array of string);

    /// <summary>If True (default), caches the compiled result of file templates permanently. If False, recompiles when
/// the file time changes.</summary>
    property CacheEnabled: Boolean read FCacheEnabled write FCacheEnabled;
    /// <summary>The data the engine holds (used by <c>Render(text)</c> and <c>RenderFile(path)</c>).</summary>
    property Data: TJsonObject read FData;
    /// <summary>View file extension (default <c>.html</c>). Appended when the name has no extension.</summary>
    property Ext: string read FExt write FExt;
    /// <summary>
    ///   If True (default), when a block tag (<c>{{#}} {{/}} {{^}} {{!}} {{>}} {{else}}</c>) occupies a line by
    ///   itself, the surrounding whitespace and the line break are removed (Mustache standalone). Loops and comments
    ///   leave no blank lines.
    /// </summary>
    property TrimStandalone: Boolean read FTrimStandalone write FTrimStandalone;
    /// <summary>Folder where views, file partials and layouts are looked up. If empty, file partials are not looked
/// up.</summary>
    property ViewsDir: string read FViewsDir write FViewsDir;
  end;

/// <summary>Legacy compatibility: creates a dictionary for a single item (the caller frees it).</summary>
function TemplateItem(const APairs: array of string): TTemplateVars;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.RegularExpressions,
  System.NetEncoding,
  System.DateUtils,
  System.TimeSpan,
  System.Lang;
{$ENDREGION}

const
  // 블록 중첩·파셜 체인을 합친 깊이 상한 — 순환 파셜이 스택을 터뜨리지 않게 한다.
  MAX_RENDER_DEPTH = 50;

function EscapeHtml(const AText: string): string;
begin
  Result := AText.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;')
    .Replace('"', '&quot;').Replace('''', '&#39;');
end;

function TemplateItem(const APairs: array of string): TTemplateVars;
begin
  Result := TTemplateVars.Create;

  var I := 0;
  while I < Length(APairs) - 1 do
  begin
    Result.AddOrSetValue(APairs[I], APairs[I + 1]);
    Inc(I, 2);
  end;
end;

{$REGION 'TTemplateNode'}
constructor TTemplateNode.Create(const AKind: TTemplateNodeKind; const AText: string);
begin
  inherited Create;

  FKind := AKind;
  FText := AText;
  if AKind in [tnkSection, tnkInverted, tnkIf, tnkUnless, tnkEach] then
  begin
    FChildren := TObjectList<TTemplateNode>.Create(True);
  end;
end;

destructor TTemplateNode.Destroy;
begin
  FreeAndNil(FElseChildren);
  FreeAndNil(FChildren);

  inherited Destroy;
end;
{$ENDREGION}

{$REGION 'TTemplate'}
constructor TTemplate.Create;
begin
  Create(TJsonObject.Create, True);
end;

constructor TTemplate.Create(AData: TJsonObject; AOwnsData: Boolean);
begin
  inherited Create;

  FData := AData;
  FOwnsData := AOwnsData;
  FLock := TCriticalSection.Create;
  FCache := TDictionary<string, TTemplateProgram>.Create;
  FRetired := TObjectList<TTemplateProgram>.Create(True);
  FStamps := TDictionary<string, TDateTime>.Create;
  FPartials := TDictionary<string, string>.Create;
  FExt := '.html';
  FCacheEnabled := True;
  FTrimStandalone := True;
end;

destructor TTemplate.Destroy;
begin
  if Assigned(FCache) then
  begin
    for var LProgram in FCache.Values do
    begin
      LProgram.Free;
    end;
  end;

  FreeAndNil(FCache);
  FreeAndNil(FRetired);
  FreeAndNil(FStamps);
  FreeAndNil(FPartials);
  FreeAndNil(FLock);
  if FOwnsData then
  begin
    FreeAndNil(FData);
  end;

  inherited Destroy;
end;

procedure TTemplate.ClearCache;
begin
  FLock.Enter;
  try
    for var LProgram in FCache.Values do
    begin
      Retire(LProgram);
    end;

    FCache.Clear;
    FStamps.Clear;
  finally
    FLock.Leave;
  end;
end;

function TTemplate.Compile(const ASource: string): TTemplateProgram;
begin
  Result := TTemplateProgram.Create(True);
  var LOpen := TList<TTemplateNode>.Create;
  try
    try
      var LCur: TObjectList<TTemplateNode> := Result;
      var LSrc := ASource;
      if FTrimStandalone then
      begin
        LSrc := TRegEx.Replace(LSrc, '(?m)^[ \t]*(\{\{(?:[#^/!>][^}]*|\s*else\s*)\}\})[ \t]*\r?\n', '$1');
      end;

      var LLen := Length(LSrc);
      var LPos := 1;
      while LPos <= LLen do
      begin
        var LTagOpen := Pos('{{', LSrc, LPos);
        if LTagOpen = 0 then
        begin
          LCur.Add(TTemplateNode.Create(tnkText, Copy(LSrc, LPos, LLen - LPos + 1)));
          Break;
        end;

        if LTagOpen > LPos then
        begin
          LCur.Add(TTemplateNode.Create(tnkText, Copy(LSrc, LPos, LTagOpen - LPos)));
        end;

        // {{{ 원본 }}}
        if (LTagOpen + 2 <= LLen) and (LSrc[LTagOpen + 2] = '{') then
        begin
          var LRawClose := Pos('}}}', LSrc, LTagOpen + 3);
          if LRawClose > 0 then
          begin
            LCur.Add(TTemplateNode.Create(tnkRawVar, Trim(Copy(LSrc, LTagOpen + 3, LRawClose - LTagOpen - 3))));
            LPos := LRawClose + 3;
            Continue;
          end;
        end;

        var LTagClose := Pos('}}', LSrc, LTagOpen + 2);
        if LTagClose = 0 then
        begin
          LCur.Add(TTemplateNode.Create(tnkText, Copy(LSrc, LTagOpen, LLen - LTagOpen + 1)));
          Break;
        end;

        var LInner := Trim(Copy(LSrc, LTagOpen + 2, LTagClose - LTagOpen - 2));
        LPos := LTagClose + 2;
        if LInner = '' then
        begin
          Continue;
        end;

        case LInner[1] of
          '!':
            begin
              // 주석
            end;

          '&':
            LCur.Add(TTemplateNode.Create(tnkRawVar, Trim(LInner.Substring(1))));

          '>':
            LCur.Add(TTemplateNode.Create(tnkPartial, Trim(LInner.Substring(1))));

          '#', '^':
            begin
              var LBody := Trim(LInner.Substring(1));
              var LNode: TTemplateNode;
              var LSpace := LBody.IndexOf(' ');
              var LWord := '';
              if LSpace > 0 then
              begin
                LWord := LBody.Substring(0, LSpace);
              end;

              // 주의: 지시어는 <b>인자가 있을 때만</b>이다 — {{#each}} 혼자면 이름이 each 인 섹션이다.
              if (LInner[1] = '#') and ((LWord = 'if') or (LWord = 'unless') or (LWord = 'each')) then
              begin
                var LArg := Trim(LBody.Substring(LSpace + 1));
                if LWord = 'if' then
                begin
                  LNode := TTemplateNode.Create(tnkIf, LArg);
                end
                else
                if LWord = 'unless' then
                begin
                  LNode := TTemplateNode.Create(tnkUnless, LArg);
                end
                else
                begin
                  LNode := TTemplateNode.Create(tnkEach, LArg);
                end;

                LNode.FCloseName := LWord;
              end
              else
              if LInner[1] = '#' then
              begin
                LNode := TTemplateNode.Create(tnkSection, LBody);
                LNode.FCloseName := LBody;
              end
              else
              begin
                LNode := TTemplateNode.Create(tnkInverted, LBody);
                LNode.FCloseName := LBody;
              end;

              LCur.Add(LNode);
              LOpen.Add(LNode);
              LCur := LNode.FChildren;
            end;

          '/':
            begin
              // 주의: 짝이 맞을 때만 닫는다. 안 맞는 닫는 태그는 버린다(너그럽게 — 옛 core 의 동작).
              var LName := Trim(LInner.Substring(1));
              if (LOpen.Count > 0) and (LOpen[LOpen.Count - 1].FCloseName = LName) then
              begin
                LOpen.Delete(LOpen.Count - 1);
                if LOpen.Count = 0 then
                begin
                  LCur := Result;
                end
                else
                begin
                  var LTop := LOpen[LOpen.Count - 1];
                  if LTop.FInElse then
                  begin
                    LCur := LTop.FElseChildren;
                  end
                  else
                  begin
                    LCur := LTop.FChildren;
                  end;
                end;
              end;
            end;
        else
          begin
            var LTop: TTemplateNode := nil;
            if LOpen.Count > 0 then
            begin
              LTop := LOpen[LOpen.Count - 1];
            end;

            if (LInner = 'else') and Assigned(LTop) and (LTop.FKind in [tnkIf, tnkUnless]) and not LTop.FInElse then
            begin
              LTop.FInElse := True;
              LTop.FElseChildren := TObjectList<TTemplateNode>.Create(True);
              LCur := LTop.FElseChildren;
            end
            else
            begin
              LCur.Add(TTemplateNode.Create(tnkVar, LInner));
            end;
          end;
        end;
      end;
    except
      FreeAndNil(Result);
      raise;
    end;
  finally
    LOpen.Free;
  end;
end;

function TTemplate.IsTruthyName(const AStack: TList<TJsonObject>; const AName: string): Boolean;
begin
  // !key 부정 — 앞의 '!' 를 반복으로 소비한다('!!!!…x' 가 재귀로 스택을 먹지 않게).
  var LName := AName;
  var LNegate := False;
  while LName.StartsWith('!') do
  begin
    LNegate := not LNegate;
    LName := LName.Substring(1);
  end;

  if LName = '.' then
  begin
    var LTop := AStack[AStack.Count - 1];
    Result := LTop.Contains('.') and (LTop.S['.'] <> '');
  end
  else
  begin
    Result := False;
    var LOwner: TJsonObject := nil;
    var LKey := '';
    var LParts := LName.Split(['.']);
    for var I := AStack.Count - 1 downto 0 do
    begin
      if AStack[I].Contains(LParts[0]) then
      begin
        LOwner := AStack[I];
        Break;
      end;
    end;

    if Assigned(LOwner) then
    begin
      var LOk := True;
      for var J := 0 to High(LParts) - 1 do
      begin
        if LOwner.Types[LParts[J]] <> jdtObject then
        begin
          LOk := False;
          Break;
        end;

        LOwner := LOwner.O[LParts[J]];
      end;

      if LOk then
      begin
        LKey := LParts[High(LParts)];
        case LOwner.Types[LKey] of
          jdtString:
            Result := LOwner.S[LKey] <> '';
          jdtInt, jdtLong, jdtULong:
            Result := LOwner.L[LKey] <> 0;
          jdtFloat:
            Result := LOwner.F[LKey] <> 0;
          jdtBool:
            Result := LOwner.B[LKey];
          jdtArray:
            Result := LOwner.A[LKey].Count > 0;
          jdtObject:
            Result := True;
        else
          Result := False;
        end;
      end;
    end;
  end;

  if LNegate then
  begin
    Result := not Result;
  end;
end;

function TTemplate.LoadProgram(const AName: string): TTemplateProgram;
begin
  FLock.Enter;
  try
    if FCacheEnabled and FCache.TryGetValue(AName, Result) then
    begin
      Exit;
    end;

    var LPath := ResolvePath(AName);
    if not TFile.Exists(LPath) then
    begin
      raise Exception.Create(SRes(@STemplateFileNotFound, [LPath]));
    end;

    var LStamp := TFile.GetLastWriteTime(LPath);
    var LCached: TDateTime;
    if FCache.TryGetValue(AName, Result) and FStamps.TryGetValue(AName, LCached) and (LCached = LStamp) then
    begin
      Exit;
    end;

    { 주의: 새 프로그램이 만들어진 뒤에만 옛것을 물린다 — 읽기·컴파일이 실패하면(편집기가 잡고 있는 파일, 문법 오류)
      캐시는 옛것 그대로다. 먼저 물리면 캐시가 해제된 프로그램을 가리킨 채 남아 다음 렌더가 그것을 쓰거나 또 해제했다. }
    var LNew := Compile(TFile.ReadAllText(LPath, TEncoding.UTF8));

    var LOld: TTemplateProgram;
    if FCache.TryGetValue(AName, LOld) then
    begin
      Retire(LOld);
    end;

    Result := LNew;
    FCache.AddOrSetValue(AName, Result);
    FStamps.AddOrSetValue(AName, LStamp);
  finally
    FLock.Leave;
  end;
end;

function TTemplate.Lookup(const AStack: TList<TJsonObject>; const AIndex: TList<Integer>;
  const AName: string): string;
begin
  Result := '';

  if AName = '.' then
  begin
    var LTop := AStack[AStack.Count - 1];
    if LTop.Contains('.') then
    begin
      Result := LTop.S['.'];
    end;

    Exit;
  end;

  if AName = '@index' then
  begin
    if AIndex.Count > 0 then
    begin
      Result := IntToStr(AIndex[AIndex.Count - 1]);
    end
    else
    begin
      Result := '0';
    end;

    Exit;
  end;

  if AName.StartsWith('@') then
  begin
    Result := SLang(AName.Substring(1));
    Exit;
  end;

  var LParts := AName.Split(['.']);
  var LOwner: TJsonObject := nil;
  for var I := AStack.Count - 1 downto 0 do
  begin
    if AStack[I].Contains(Trim(LParts[0])) then
    begin
      LOwner := AStack[I];
      Break;
    end;
  end;

  if not Assigned(LOwner) then
  begin
    Exit;
  end;

  for var J := 0 to High(LParts) - 1 do
  begin
    var LPart := Trim(LParts[J]);
    if LOwner.Types[LPart] <> jdtObject then
    begin
      Exit;
    end;

    LOwner := LOwner.O[LPart];
  end;

  var LKey := Trim(LParts[High(LParts)]);
  case LOwner.Types[LKey] of
    jdtInt, jdtLong:
      Result := IntToStr(LOwner.L[LKey]);
    jdtFloat:
      // 주의: 옛 core 의 모양을 지킨다 — 소수 넷째 자리까지, 뒤의 0 은 버린다.
      // 로캘과 무관하게 점 소수로 쓴다 — 쉼표 로캘에서 3.14 가 「3,14」 로 찍혔다.
      Result := FormatFloat('0.####', LOwner.F[LKey], TFormatSettings.Invariant);
    jdtBool:
      // 주의: 거짓은 빈 글이다(옛 core). 'false' 가 화면에 찍히지 않게 한다.
      if LOwner.B[LKey] then
      begin
        Result := 'true';
      end;
    jdtNone:
      Result := '';
  else
    Result := LOwner.S[LKey];
  end;
end;

function TTemplate.PartialProgram(const AName: string): TTemplateProgram;
begin
  Result := nil;
  FLock.Enter;
  try
    var LSource: string;
    if FPartials.TryGetValue(AName, LSource) then
    begin
      var LKey := '@' + AName;
      if not FCache.TryGetValue(LKey, Result) then
      begin
        Result := Compile(LSource);
        FCache.AddOrSetValue(LKey, Result);
      end;

      Exit;
    end;
  finally
    FLock.Leave;
  end;

  // 주의: 뷰 폴더가 있을 때만 파일을 찾는다. 없는데 이름으로 파일을 찾으면 작업 폴더의 엉뚱한
  //   파일을 집을 수 있다 — 옛 core 는 등록한 파셜만 썼고, 없으면 빈 글이었다.
  if FViewsDir <> '' then
  begin
    Result := LoadProgram(AName);
  end;
end;

procedure TTemplate.RegisterPartial(const AName, ATemplate: string);
begin
  FLock.Enter;
  try
    FPartials.AddOrSetValue(AName, ATemplate);
    var LOld: TTemplateProgram;
    if FCache.TryGetValue('@' + AName, LOld) then
    begin
      FCache.Remove('@' + AName);
      Retire(LOld);
    end;
  finally
    FLock.Leave;
  end;
end;

procedure TTemplate.RegisterPartialFromFile(const AName, AFilePath: string);
begin
  RegisterPartial(AName, TFile.ReadAllText(AFilePath, TEncoding.UTF8));
end;

function TTemplate.Render(const ATemplate: string): string;
begin
  Result := Render(ATemplate, FData);
end;

function TTemplate.Render(const ATemplate: string; const AData: TJsonObject): string;
begin
  var LProgram := Compile(ATemplate);
  EnterRender;
  try
    Result := RenderProgram(LProgram, AData);
  finally
    LeaveRender;
    LProgram.Free;
  end;
end;

procedure TTemplate.Retire(const AProgram: TTemplateProgram);
begin
  // FLock 안에서 부른다.
  if FActiveRenders > 0 then
  begin
    FRetired.Add(AProgram);
  end
  else
  begin
    AProgram.Free;
  end;
end;

{ 렌더 구간 — 이 안에서 캐시가 바뀌어도 쓰고 있는 프로그램이 해제되지 않는다.
  주의: 캐시에서 프로그램을 꺼내는 일(LoadProgram·파셜)도 구간 안에서 해야 한다 — 꺼낸 뒤 들어가면 그 사이에 바뀐다. }
procedure TTemplate.EnterRender;
begin
  FLock.Enter;
  try
    Inc(FActiveRenders);
  finally
    FLock.Leave;
  end;
end;

procedure TTemplate.LeaveRender;
begin
  FLock.Enter;
  try
    Dec(FActiveRenders);
    if FActiveRenders = 0 then
    begin
      FRetired.Clear;
    end;
  finally
    FLock.Leave;
  end;
end;

function TTemplate.RenderFile(const AFilePath: string): string;
begin
  if not TFile.Exists(AFilePath) then
  begin
    Exit('<!-- Template not found: ' + AFilePath + ' -->');
  end;

  Result := Render(TFile.ReadAllText(AFilePath, TEncoding.UTF8));
end;

function TTemplate.RenderFile(const AName: string; const AData: TJsonObject): string;
begin
  // 캐시가 소유한다 — 여기서 해제하지 않는다.
  EnterRender;
  try
    Result := RenderProgram(LoadProgram(AName), AData);
  finally
    LeaveRender;
  end;
end;

function TTemplate.RenderFileWithLayout(const ALayout, AName: string; const AData: TJsonObject): string;
begin
  EnterRender;
  try
    Result := RenderLayoutLocked(ALayout, RenderFile(AName, AData), AData);
  finally
    LeaveRender;
  end;
end;

function TTemplate.RenderLayoutLocked(const ALayout, APage: string; const AData: TJsonObject): string;
begin
  var LPage := APage;
  var LProgram := LoadProgram(ALayout);
  var LStack := TList<TJsonObject>.Create;
  var LIndex := TList<Integer>.Create;
  var LSB := TStringBuilder.Create;
  var LBody := TJsonObject.Create;
  try
    LBody.S['body'] := LPage;
    if Assigned(AData) then
    begin
      LStack.Add(AData);
    end;

    // body 를 맨 위 프레임에 둔다 — 레이아웃은 {{{body}}} 로 원본 그대로 찍는다.
    LStack.Add(LBody);
    RenderNodes(LProgram, LStack, LIndex, LSB, 0);
    Result := LSB.ToString;
  finally
    LBody.Free;
    LSB.Free;
    LIndex.Free;
    LStack.Free;
  end;
end;

procedure TTemplate.RenderNodes(const ANodes: TTemplateProgram; const AStack: TList<TJsonObject>;
  const AIndex: TList<Integer>; const ASB: TStringBuilder; const ADepth: Integer);

  procedure RenderChild(const AChildren: TObjectList<TTemplateNode>);
  begin
    if Assigned(AChildren) then
    begin
      RenderNodes(AChildren, AStack, AIndex, ASB, ADepth + 1);
    end;
  end;

  procedure RenderInFrame(const AFrame: TJsonObject; const AChildren: TObjectList<TTemplateNode>);
  begin
    AStack.Add(AFrame);
    try
      RenderChild(AChildren);
    finally
      AStack.Delete(AStack.Count - 1);
    end;
  end;

  // 배열을 돈다. 객체는 그 안으로, 스칼라는 '.' 프레임으로 싼다.
  // 주의: AScalarArrays: each 는 배열 원소도 빈 스칼라로 한 번 돈다(옛 core), 섹션은 건너뛴다(옛 net).
  procedure RenderArray(const AArray: TJsonArray; const AChildren: TObjectList<TTemplateNode>;
    const AScalarArrays: Boolean);
  begin
    for var I := 0 to AArray.Count - 1 do
    begin
      if (AArray.Types[I] = jdtArray) and not AScalarArrays then
      begin
        Continue;
      end;

      AIndex.Add(I);
      try
        if AArray.Types[I] = jdtObject then
        begin
          RenderInFrame(AArray.O[I], AChildren);
        end
        else
        begin
          var LFrame := TJsonObject.Create;
          try
            if AArray.Types[I] <> jdtArray then
            begin
              LFrame.S['.'] := AArray.S[I];
            end
            else
            begin
              LFrame.S['.'] := '';
            end;

            RenderInFrame(LFrame, AChildren);
          finally
            LFrame.Free;
          end;
        end;
      finally
        AIndex.Delete(AIndex.Count - 1);
      end;
    end;
  end;

  function Resolve(const AName: string; out AOwner: TJsonObject; out AKey: string): Boolean;
  begin
    Result := False;
    AOwner := nil;
    AKey := '';
    var LParts := AName.Split(['.']);
    for var I := AStack.Count - 1 downto 0 do
    begin
      if AStack[I].Contains(LParts[0]) then
      begin
        AOwner := AStack[I];
        Break;
      end;
    end;

    if not Assigned(AOwner) then
    begin
      Exit;
    end;

    for var J := 0 to High(LParts) - 1 do
    begin
      if AOwner.Types[LParts[J]] <> jdtObject then
      begin
        Exit;
      end;

      AOwner := AOwner.O[LParts[J]];
    end;

    AKey := LParts[High(LParts)];
    Result := True;
  end;

begin
  if ADepth > MAX_RENDER_DEPTH then
  begin
    raise Exception.Create(SRes(@STemplateRenderRecursionDepthExceeded, [MAX_RENDER_DEPTH]));
  end;

  for var LNode in ANodes do
  begin
    case LNode.FKind of
      tnkText:
        ASB.Append(LNode.FText);

      tnkVar:
        // 주의: @lang_key 는 이스케이프하지 않는다(언어 파일에 마크업을 둘 수 있게 — 옛 core).
        if LNode.FText.StartsWith('@') and (LNode.FText <> '@index') then
        begin
          ASB.Append(Lookup(AStack, AIndex, LNode.FText));
        end
        else
        begin
          ASB.Append(EscapeHtml(Lookup(AStack, AIndex, LNode.FText)));
        end;

      tnkRawVar:
        ASB.Append(Lookup(AStack, AIndex, LNode.FText));

      tnkSection:
        begin
          var LOwner: TJsonObject;
          var LKey: string;
          if Resolve(LNode.FText, LOwner, LKey) then
          begin
            case LOwner.Types[LKey] of
              jdtArray:
                RenderArray(LOwner.A[LKey], LNode.FChildren, False);
              jdtObject:
                RenderInFrame(LOwner.O[LKey], LNode.FChildren);
            else
              if IsTruthyName(AStack, LNode.FText) then
              begin
                RenderChild(LNode.FChildren);
              end;
            end;
          end;
        end;

      tnkInverted:
        if not IsTruthyName(AStack, LNode.FText) then
        begin
          RenderChild(LNode.FChildren);
        end;

      tnkIf:
        if IsTruthyName(AStack, LNode.FText) then
        begin
          RenderChild(LNode.FChildren);
        end
        else
        begin
          RenderChild(LNode.FElseChildren);
        end;

      tnkUnless:
        if not IsTruthyName(AStack, LNode.FText) then
        begin
          RenderChild(LNode.FChildren);
        end
        else
        begin
          RenderChild(LNode.FElseChildren);
        end;

      tnkEach:
        begin
          var LOwner: TJsonObject;
          var LKey: string;
          if Resolve(LNode.FText, LOwner, LKey) and (LOwner.Types[LKey] = jdtArray) then
          begin
            RenderArray(LOwner.A[LKey], LNode.FChildren, True);
          end;
        end;

      tnkPartial:
        begin
          var LProgram := PartialProgram(LNode.FText);
          if Assigned(LProgram) then
          begin
            RenderNodes(LProgram, AStack, AIndex, ASB, ADepth + 1);
          end;
        end;
    end;
  end;
end;

function TTemplate.RenderProgram(const AProgram: TTemplateProgram; const AData: TJsonObject): string;
begin
  var LStack := TList<TJsonObject>.Create;
  var LIndex := TList<Integer>.Create;
  var LSB := TStringBuilder.Create;
  var LEmpty: TJsonObject := nil;
  try
    if Assigned(AData) then
    begin
      LStack.Add(AData);
    end
    else
    begin
      LEmpty := TJsonObject.Create;
      LStack.Add(LEmpty);
    end;

    RenderNodes(AProgram, LStack, LIndex, LSB, 0);
    Result := LSB.ToString;
  finally
    LEmpty.Free;
    LSB.Free;
    LIndex.Free;
    LStack.Free;
  end;
end;

function TTemplate.ResolvePath(const AName: string): string;
begin
  var LFile := AName;
  if ExtractFileExt(LFile) = '' then
  begin
    LFile := LFile + FExt;
  end;

  if FViewsDir <> '' then
  begin
    { 주의: 뷰 폴더 안의 파일만 — 이름이 템플릿 글의 파셜 태그나 요청에서 오면 "..\..\conf\secrets" 나 절대 경로로
      아무 파일이나 결과에 실려 나갔다. }
    var LBase := IncludeTrailingPathDelimiter(TPath.GetFullPath(FViewsDir));
    Result := TPath.GetFullPath(TPath.Combine(LBase, LFile));
    if TPath.IsPathRooted(LFile) or not SameText(Copy(Result, 1, Length(LBase)), LBase) then
    begin
      raise Exception.Create(SRes(@STemplateFileNotFound, [LFile]));
    end;
  end
  else
  begin
    Result := LFile;
  end;
end;

{ 메일 헤더 값 — ASCII 가 아니면 RFC 2047 인코딩(=?UTF-8?B?…?=)으로 싼다.
  주의: 그대로 쓰면 한글 제목이 메일 프로그램에서 깨지고, ASCII 로 저장하는 MHT 에서는 「???」 가 됐다. }
function MailHeaderText(const AText: string): string;
begin
  for var C in AText do
  begin
    if Ord(C) > 127 then
    begin
      Exit('=?UTF-8?B?' + TNetEncoding.Base64String.Encode(UTF8Encode(AText)) + '?=');
    end;
  end;

  Result := AText;
end;

{ RFC 5322 날짜 — 영어 요일·달 이름과 실제 UTC 오프셋.
  주의: 로캘 서식(ddd·mmm)이면 한국어 Windows 에서 「화, 24 11월」 이 되어 날짜로 읽히지 않았고, 현지 시각에 +0000 을
  붙여 9시간 어긋났다. }
function MailDateText(const AWhen: TDateTime): string;
const
  DAYS: array[1..7] of string = ('Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat');
  MONTHS: array[1..12] of string = ('Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct',
    'Nov', 'Dec');
begin
  var LOffset := Round(TTimeZone.Local.GetUtcOffset(AWhen).TotalMinutes);
  var LSign := '+';
  if LOffset < 0 then
  begin
    LSign := '-';
    LOffset := -LOffset;
  end;

  Result := Format('%s, %.2d %s %.4d %s %s%.2d%.2d', [DAYS[DayOfWeek(AWhen)], DayOf(AWhen), MONTHS[MonthOf(AWhen)],
    YearOf(AWhen), FormatDateTime('hh:nn:ss', AWhen), LSign, LOffset div 60, LOffset mod 60]);
end;

class procedure TTemplate.SaveToEml(const APath, AHtmlBody: string; const AFrom, ATo, ASubject, ACc: string);
begin
  var LBoundary := '----=_Part_' + FormatDateTime('yyyymmddhhnnsszzz', Now);

  var LSb := TStringBuilder.Create;
  try
    LSb.AppendFormat('From: %s', [AFrom]);
    LSb.AppendLine;
    LSb.AppendFormat('To: %s', [ATo]);
    LSb.AppendLine;
    if ACc <> '' then
    begin
      LSb.AppendFormat('Cc: %s', [ACc]);
      LSb.AppendLine;
    end;

    LSb.AppendFormat('Subject: %s', [MailHeaderText(ASubject)]);
    LSb.AppendLine;
    LSb.AppendLine('MIME-Version: 1.0');
    LSb.AppendFormat('Content-Type: multipart/alternative; boundary="%s"', [LBoundary]);
    LSb.AppendLine;
    LSb.AppendFormat('Date: %s', [MailDateText(Now)]);
    LSb.AppendLine;
    LSb.AppendLine;

    // 평문 파트(간이 태그 제거)
    LSb.AppendFormat('--%s', [LBoundary]);
    LSb.AppendLine;
    LSb.AppendLine('Content-Type: text/plain; charset="utf-8"');
    LSb.AppendLine('Content-Transfer-Encoding: 8bit');
    LSb.AppendLine;

    var LPlain := AHtmlBody;
    var LTagPos := Pos('<', LPlain);
    while LTagPos > 0 do
    begin
      var LTagEnd := Pos('>', LPlain, LTagPos);
      if LTagEnd = 0 then
      begin
        Break;
      end;

      Delete(LPlain, LTagPos, LTagEnd - LTagPos + 1);
      LTagPos := Pos('<', LPlain);
    end;

    LPlain := LPlain.Replace('&amp;', '&').Replace('&lt;', '<')
      .Replace('&gt;', '>').Replace('&quot;', '"').Replace('&#39;', '''');
    LSb.AppendLine(LPlain);
    LSb.AppendLine;

    // HTML 파트
    LSb.AppendFormat('--%s', [LBoundary]);
    LSb.AppendLine;
    LSb.AppendLine('Content-Type: text/html; charset="utf-8"');
    LSb.AppendLine('Content-Transfer-Encoding: 8bit');
    LSb.AppendLine;
    LSb.AppendLine(AHtmlBody);
    LSb.AppendLine;

    LSb.AppendFormat('--%s--', [LBoundary]);
    LSb.AppendLine;

    TFile.WriteAllText(APath, LSb.ToString, TEncoding.UTF8);
  finally
    LSb.Free;
  end;
end;

class procedure TTemplate.SaveToHtml(const APath, AHtml: string);
begin
  TFile.WriteAllText(APath, AHtml, TEncoding.UTF8);
end;

class procedure TTemplate.SaveToMht(const APath, AHtml, ASubject: string);
begin
  var LBoundary := '----=_NextPart_' + FormatDateTime('yyyymmddhhnnsszzz', Now);
  var LLocation := 'file:///' + APath.Replace('\', '/');

  var LSb := TStringBuilder.Create;
  try
    LSb.AppendLine('MIME-Version: 1.0');
    LSb.AppendFormat('Content-Type: multipart/related; boundary="%s"', [LBoundary]);
    LSb.AppendLine;
    if ASubject <> '' then
    begin
      LSb.AppendFormat('Subject: %s', [MailHeaderText(ASubject)]);
      LSb.AppendLine;
    end;

    LSb.AppendLine;
    LSb.AppendFormat('--%s', [LBoundary]);
    LSb.AppendLine;
    LSb.AppendLine('Content-Type: text/html; charset="utf-8"');
    LSb.AppendLine('Content-Transfer-Encoding: quoted-printable');
    LSb.AppendFormat('Content-Location: %s', [LLocation]);
    LSb.AppendLine;
    LSb.AppendLine;

    // Quoted-printable 인코딩
    var LBytes := TEncoding.UTF8.GetBytes(AHtml);
    var LLine := '';
    for var LIdx := 0 to Length(LBytes) - 1 do
    begin
      var LB := LBytes[LIdx];
      if (LB >= 33) and (LB <= 126) and (LB <> Ord('=')) then
      begin
        LLine := LLine + Chr(LB);
      end
      else
      if (LB = 32) or (LB = 9) then
      begin
        LLine := LLine + Chr(LB);
      end
      else
      if LB = 13 then
      begin
        Continue;
      end
      else
      if LB = 10 then
      begin
        LSb.AppendLine(LLine);
        LLine := '';
        Continue;
      end
      else
      begin
        LLine := LLine + Format('=%2.2X', [LB]);
      end;

      if Length(LLine) > 72 then
      begin
        // 주의: QP '=XX' 삼중자가 72자 소프트 개행에 갈리지 않게 자르는 자리를 앞당긴다
        //   (인코더가 만드는 '=' 는 언제나 '=XX' 의 시작이다).
        var LCut := 72;
        if LLine[LCut] = '=' then
        begin
          Dec(LCut);
        end
        else
        if LLine[LCut - 1] = '=' then
        begin
          Dec(LCut, 2);
        end;

        LSb.Append(Copy(LLine, 1, LCut));
        LSb.AppendLine('=');
        LLine := Copy(LLine, LCut + 1, Length(LLine));
      end;
    end;

    if LLine <> '' then
    begin
      LSb.AppendLine(LLine);
    end;

    LSb.AppendLine;
    LSb.AppendFormat('--%s--', [LBoundary]);
    LSb.AppendLine;

    TFile.WriteAllText(APath, LSb.ToString, TEncoding.ASCII);
  finally
    LSb.Free;
  end;
end;

procedure TTemplate.SetArray(const AKey: string; const AValues: array of string);
begin
  var LArr := FData.A[AKey];
  LArr.Clear;
  for var LVal in AValues do
  begin
    LArr.Add(LVal);
  end;
end;

procedure TTemplate.SetBool(const AKey: string; AValue: Boolean);
begin
  FData.B[AKey] := AValue;
end;

procedure TTemplate.SetDataFromJson(const AJson: string);
begin
  // 주의: 기반형으로 파싱한 뒤 타입을 본다 — 루트가 배열이면 'as TJsonObject' 가 EInvalidCast 를 던지며
  //   파싱한 객체를 누수시킨다.
  var LParsed := TJsonBaseObject.Parse(AJson);
  if not (LParsed is TJsonObject) then
  begin
    LParsed.Free;
    raise Exception.Create(SRes(@STemplateSetDataFromJsonRootNotObject));
  end;

  if FOwnsData then
  begin
    FData.Free;
  end;

  FData := TJsonObject(LParsed);
  FOwnsData := True;
end;

procedure TTemplate.SetInt(const AKey: string; AValue: Int64);
begin
  FData.L[AKey] := AValue;
end;

procedure TTemplate.SetList(const AKey: string; const AItems: TArray<TTemplateVars>);
begin
  var LArr := FData.A[AKey];
  LArr.Clear;
  for var LItem in AItems do
  begin
    var LObj := LArr.AddObject;
    for var LPair in LItem do
    begin
      LObj.S[LPair.Key] := LPair.Value;
    end;
  end;
end;

procedure TTemplate.SetVar(const AKey, AValue: string);
begin
  FData.S[AKey] := AValue;
end;

procedure TTemplate.SetVars(const APairs: array of string);
begin
  var I := 0;
  while I < Length(APairs) - 1 do
  begin
    FData.S[APairs[I]] := APairs[I + 1];
    Inc(I, 2);
  end;
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  TemplateResStrings: array[0..2] of TResStringItem;

initialization
  TemplateResStrings[0].Res := @STemplateRenderRecursionDepthExceeded; TemplateResStrings[0].Name := 'STemplateRenderRecursionDepthExceeded';
  TemplateResStrings[1].Res := @STemplateSetDataFromJsonRootNotObject; TemplateResStrings[1].Name := 'STemplateSetDataFromJsonRootNotObject';
  TemplateResStrings[2].Res := @STemplateFileNotFound; TemplateResStrings[2].Name := 'STemplateFileNotFound';
  RegisterLangStrings('System.Template', TemplateResStrings);

finalization
  UnregisterLangStrings(TemplateResStrings);

end.
