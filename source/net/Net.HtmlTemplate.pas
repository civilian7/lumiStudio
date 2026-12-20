{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       단순 HTML 서비스용 템플릿 엔진(Mustache 서브셋, 데이터=System.Json)           }
{                                                                              }
{******************************************************************************}
unit Net.HtmlTemplate;

(*
  Mustache 스타일 서브셋 템플릿 엔진. 데이터 컨텍스트는 System.Json TJsonObject.

  문법:
    {{name}}          변수(HTML 이스케이프)
    {{{name}}}        변수(원본, 미이스케이프)
    {{& name}}        변수(원본, 미이스케이프)
    {{#name}}...{{/name}}   섹션: 배열→루프, 객체→컨텍스트 push, 참값→1회, 거짓/빈배열→생략
    {{^name}}...{{/name}}   역섹션: 거짓/빈배열/없음일 때 렌더
    {{! comment }}    주석(무시)
    {{> partial}}     파셜 포함(등록된 파셜 또는 뷰 디렉터리 파일)
    {{.}}             현재 스칼라(스칼라 배열 루프 안)
    {{a.b.c}}         닷 경로(중첩 객체)

  사용:
    var LT := THtmlTemplate.Create;
    LT.ViewsDir := 'views';                  // 파일/파셜/레이아웃 루트
    // 문자열 렌더
    LHtml := LT.Render('Hi {{name}}', LData); // LData: TJsonObject(nil 허용)
    // 파일 렌더(캐싱): views/page.html
    LHtml := LT.RenderFile('page', LData);
    // 레이아웃 적용: views/layout.html 의 {{{body}}} 에 page 주입
    LHtml := LT.RenderFileWithLayout('layout', 'page', LData);
    // HTTP 응답으로 바로
    LT.RenderFileTo(AResponse, 'page', LData);

  스레드: 캐시는 컴파일한 프로그램을 참조 계수로 나눠 준다 — 렌더 중에 다른 스레드가 다시
          컴파일하거나(CacheEnabled=False 의 파일 변경) 캐시를 비워도 렌더 중인 트리는 살아 있다.
*)

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.IOUtils,
  System.RegularExpressions,
  System.Generics.Collections,

  System.Json,
  Net.HttpServer.Base;
{$ENDREGION}

type
  /// <summary>템플릿 노드 종류(텍스트, 변수, 원시 변수, 섹션, 반전 섹션, 파셜).</summary>
  THtmlTemplateNodeKind = (nkText, nkVar, nkRawVar, nkSection, nkInverted, nkPartial);

  /// <summary>컴파일된 템플릿 노드(트리). 섹션은 Children 보유.</summary>
  THtmlTemplateNode = class
  public
    Kind: THtmlTemplateNodeKind;
    Text: string;                          // 텍스트 / 변수명 / 섹션명 / 파셜명
    Children: TObjectList<THtmlTemplateNode>;
    constructor Create(const AKind: THtmlTemplateNodeKind; const AText: string);
    destructor Destroy; override;
  end;

  THtmlTemplateProgram = TObjectList<THtmlTemplateNode>;

  /// <summary>캐시가 나눠 주는 컴파일된 템플릿. 마지막 참조가 놓일 때 해제된다.</summary>
  /// <remarks>
  ///   주의: 캐시가 프로그램을 직접 소유하고 날 포인터를 돌려주면, 렌더 도중 다른 스레드가 파일
  ///   변경으로 다시 컴파일하거나 <c>ClearCache</c>·<c>RegisterPartial</c> 을 부르는 순간 렌더 중인
  ///   트리가 해제된다. 참조 계수로 쥐고 있는 동안은 살아 있다.
  /// </remarks>
  IHtmlTemplateProgramRef = interface
    ['{5C0F2D8E-7A41-4B39-9E62-1D3B8F4A6C17}']
    function Nodes: THtmlTemplateProgram;
  end;

  /// <summary>Mustache 서브셋 HTML 템플릿 엔진(데이터=System.Json TJsonObject).</summary>
  THtmlTemplate = class
  private
    FLock: TCriticalSection;
    FCache: TDictionary<string, IHtmlTemplateProgramRef>;     // 이름→컴파일(참조 계수)
    FStamps: TDictionary<string, TDateTime>;                 // 파일 mtime
    FPartials: TDictionary<string, string>;                  // 등록 파셜(문자열)
    FViewsDir: string;
    FExt: string;
    FCacheEnabled: Boolean;
    FTrimStandalone: Boolean;
    function Compile(const ASource: string): THtmlTemplateProgram;
    function ResolvePath(const AName: string): string;
    function LoadProgram(const AName: string): IHtmlTemplateProgramRef;       // 파일+캐시
    function RegisteredProgram(const AName: string): IHtmlTemplateProgramRef; // 등록 파셜+캐시
    function TryResolve(const AStack: TList<TJsonObject>; const AName: string;
      out AOwner: TJsonObject; out AKey: string): Boolean;
    function IsTruthy(const AOwner: TJsonObject; const AKey: string): Boolean;
    function LookupString(const AStack: TList<TJsonObject>; const AName: string): string;
    procedure RenderNodes(const ANodes: THtmlTemplateProgram; const AStack: TList<TJsonObject>;
      const ASB: TStringBuilder; const ADepth: Integer);
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>등록 파셜 추가(문자열). 이름으로 {{> 이름}} 참조.</summary>
    procedure RegisterPartial(const AName, ATemplate: string);
    /// <summary>캐시 비우기(개발 중 강제 리로드).</summary>
    procedure ClearCache;

    /// <summary>문자열 템플릿 렌더(AData nil 허용).</summary>
    function Render(const ATemplate: string; const AData: TJsonObject): string;
    /// <summary>뷰 파일 렌더(ViewsDir/AName+Ext, 캐싱).</summary>
    function RenderFile(const AName: string; const AData: TJsonObject): string;
    /// <summary>레이아웃 적용 렌더. 레이아웃의 {{{body}}} 에 AName 렌더 결과 주입.</summary>
    function RenderFileWithLayout(const ALayout, AName: string; const AData: TJsonObject): string;

    /// <summary>문자열 템플릿을 렌더하여 HTTP 응답으로 전송(text/html).</summary>
    procedure RenderTo(const AResponse: IHttpResponse; const ATemplate: string; const AData: TJsonObject);
    /// <summary>뷰 파일을 렌더하여 HTTP 응답으로 전송.</summary>
    procedure RenderFileTo(const AResponse: IHttpResponse; const AName: string; const AData: TJsonObject);
    /// <summary>레이아웃 적용 렌더를 HTTP 응답으로 전송.</summary>
    procedure RenderFileWithLayoutTo(const AResponse: IHttpResponse; const ALayout, AName: string;
      const AData: TJsonObject);

    /// <summary>뷰/파셜/레이아웃 파일 루트 디렉터리.</summary>
    property ViewsDir: string read FViewsDir write FViewsDir;
    /// <summary>뷰 파일 확장자(기본 '.html').</summary>
    property Ext: string read FExt write FExt;
    /// <summary>True(기본)=1회 컴파일 후 영구 캐시. False=파일 변경 시 재컴파일(개발).</summary>
    property CacheEnabled: Boolean read FCacheEnabled write FCacheEnabled;
    /// <summary>True(기본)=standalone 블록 태그({{#}}{{/}}{{^}}{{!}}{{>}}) 가 한 줄을 단독 차지하면
    ///   그 줄의 앞뒤 공백과 줄바꿈을 제거(Mustache standalone). 루프/주석으로 인한 빈 줄 방지.</summary>
    property TrimStandalone: Boolean read FTrimStandalone write FTrimStandalone;
  end;

/// <summary>HTML 특수문자 이스케이프(&amp; &lt; &gt; &quot; &#39;).</summary>
function HtmlEscape(const AText: string): string;

implementation

const
  MAX_PARTIAL_DEPTH = 50;

{$REGION 'helpers'}
function HtmlEscape(const AText: string): string;
begin
  Result := AText;
  Result := Result.Replace('&', '&amp;', [rfReplaceAll]);
  Result := Result.Replace('<', '&lt;', [rfReplaceAll]);
  Result := Result.Replace('>', '&gt;', [rfReplaceAll]);
  Result := Result.Replace('"', '&quot;', [rfReplaceAll]);
  Result := Result.Replace('''', '&#39;', [rfReplaceAll]);
end;
{$ENDREGION}

{$REGION 'THtmlTemplateNode'}
constructor THtmlTemplateNode.Create(const AKind: THtmlTemplateNodeKind; const AText: string);
begin
  inherited Create;
  Kind := AKind;
  Text := AText;
  if (AKind in [nkSection, nkInverted]) then
    Children := TObjectList<THtmlTemplateNode>.Create(True);
end;

destructor THtmlTemplateNode.Destroy;
begin
  FreeAndNil(Children);
  inherited;
end;
{$ENDREGION}

type
  THtmlTemplateProgramRef = class(TInterfacedObject, IHtmlTemplateProgramRef)
  private
    FNodes: THtmlTemplateProgram;
  public
    constructor Create(const ANodes: THtmlTemplateProgram);
    destructor Destroy; override;
    function Nodes: THtmlTemplateProgram;
  end;

constructor THtmlTemplateProgramRef.Create(const ANodes: THtmlTemplateProgram);
begin
  inherited Create;
  FNodes := ANodes;
end;

destructor THtmlTemplateProgramRef.Destroy;
begin
  FreeAndNil(FNodes);
  inherited;
end;

function THtmlTemplateProgramRef.Nodes: THtmlTemplateProgram;
begin
  Result := FNodes;
end;

{$REGION 'THtmlTemplate — lifecycle'}
constructor THtmlTemplate.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FCache := TDictionary<string, IHtmlTemplateProgramRef>.Create;
  FStamps := TDictionary<string, TDateTime>.Create;
  FPartials := TDictionary<string, string>.Create;
  FExt := '.html';
  FCacheEnabled := True;
  FTrimStandalone := True;
end;

destructor THtmlTemplate.Destroy;
begin
  FreeAndNil(FCache);
  FreeAndNil(FStamps);
  FreeAndNil(FPartials);
  FreeAndNil(FLock);
  inherited;
end;

procedure THtmlTemplate.ClearCache;
begin
  FLock.Enter;
  try
    FCache.Clear;
    FStamps.Clear;
  finally
    FLock.Leave;
  end;
end;

procedure THtmlTemplate.RegisterPartial(const AName, ATemplate: string);
begin
  FLock.Enter;
  try
    FPartials.AddOrSetValue(AName, ATemplate);
    FCache.Remove('@' + AName);   // 캐시된 컴파일 무효화
  finally
    FLock.Leave;
  end;
end;
{$ENDREGION}

{$REGION 'THtmlTemplate — compile (parser)'}
function THtmlTemplate.Compile(const ASource: string): THtmlTemplateProgram;
var
  LRoot: THtmlTemplateProgram;
  LOpen: TList<THtmlTemplateNode>;             // 열린 섹션 노드 스택
  LCur: TObjectList<THtmlTemplateNode>;        // 현재 대상 자식 목록
  LPos, LLen, LTagOpen, LTagClose: Integer;
  LSrc, LInner, LName: string;
  LSig: Char;
  LNode: THtmlTemplateNode;

  procedure AddText(const AText: string);
  begin
    if (AText <> '') then
      LCur.Add(THtmlTemplateNode.Create(nkText, AText));
  end;

begin
  LRoot := TObjectList<THtmlTemplateNode>.Create(True);
  LOpen := TList<THtmlTemplateNode>.Create;
  try
    LCur := LRoot;
    LPos := 1;

    // standalone 블록 태그({{#}}{{/}}{{^}}{{!}}{{>}})가 한 줄을 단독 차지하면 앞뒤 공백+줄바꿈 제거
    // (Mustache standalone). 변수({{x}}/{{{x}}})는 sigil 이 없어 제외.
    LSrc := ASource;
    if FTrimStandalone then
      LSrc := TRegEx.Replace(LSrc, '(?m)^[ \t]*(\{\{[#^/!>][^}]*\}\})[ \t]*\r?\n', '$1');
    LLen := Length(LSrc);

    while (LPos <= LLen) do
    begin
      LTagOpen := Pos('{{', LSrc, LPos);
      if (LTagOpen = 0) then
      begin
        AddText(Copy(LSrc, LPos, LLen - LPos + 1));
        Break;
      end;

      if (LTagOpen > LPos) then
        AddText(Copy(LSrc, LPos, LTagOpen - LPos));

      // 원본 변수 {{{ ... }}}
      if (LTagOpen + 2 <= LLen) and (LSrc[LTagOpen + 2] = '{') then
      begin
        LTagClose := Pos('}}}', LSrc, LTagOpen + 3);
        if (LTagClose = 0) then
        begin
          AddText(Copy(LSrc, LTagOpen, LLen - LTagOpen + 1));
          Break;
        end;
        LName := Trim(Copy(LSrc, LTagOpen + 3, LTagClose - (LTagOpen + 3)));
        LCur.Add(THtmlTemplateNode.Create(nkRawVar, LName));
        LPos := LTagClose + 3;
        Continue;
      end;

      LTagClose := Pos('}}', LSrc, LTagOpen + 2);
      if (LTagClose = 0) then
      begin
        AddText(Copy(LSrc, LTagOpen, LLen - LTagOpen + 1));
        Break;
      end;

      LInner := Trim(Copy(LSrc, LTagOpen + 2, LTagClose - (LTagOpen + 2)));
      LPos := LTagClose + 2;
      if (LInner = '') then Continue;

      LSig := LInner[1];
      case LSig of
        '!':
          ;   // 주석 무시
        '&':
          LCur.Add(THtmlTemplateNode.Create(nkRawVar, Trim(LInner.Substring(1))));
        '>':
          LCur.Add(THtmlTemplateNode.Create(nkPartial, Trim(LInner.Substring(1))));
        '#', '^':
          begin
            LName := Trim(LInner.Substring(1));
            if (LSig = '#') then
              LNode := THtmlTemplateNode.Create(nkSection, LName)
            else
              LNode := THtmlTemplateNode.Create(nkInverted, LName);
            LCur.Add(LNode);
            LOpen.Add(LNode);
            LCur := LNode.Children;
          end;
        '/':
          begin
            if (LOpen.Count = 0) then
              raise Exception.Create('템플릿 섹션 닫힘 불일치: {{/' + Trim(LInner.Substring(1)) + '}}');
            LOpen.Delete(LOpen.Count - 1);
            if (LOpen.Count = 0) then
              LCur := LRoot
            else
              LCur := LOpen[LOpen.Count - 1].Children;
          end;
      else
        LCur.Add(THtmlTemplateNode.Create(nkVar, LInner));
      end;
    end;

    if (LOpen.Count > 0) then
      raise Exception.Create('템플릿 섹션이 닫히지 않음: {{#' + LOpen[LOpen.Count - 1].Text + '}}');

    Result := LRoot;
  except
    LRoot.Free;
    LOpen.Free;
    raise;
  end;
  LOpen.Free;
end;
{$ENDREGION}

{$REGION 'THtmlTemplate — load/cache'}
function THtmlTemplate.ResolvePath(const AName: string): string;
var
  LFile: string;
begin
  LFile := AName;
  if (ExtractFileExt(LFile) = '') then
    LFile := LFile + FExt;
  if (FViewsDir <> '') then
    Result := TPath.Combine(FViewsDir, LFile)
  else
    Result := LFile;
end;

function THtmlTemplate.LoadProgram(const AName: string): IHtmlTemplateProgramRef;
var
  LPath: string;
  LStamp, LCached: TDateTime;
  LProg: IHtmlTemplateProgramRef;
begin
  FLock.Enter;
  try
    // 프로덕션 캐시: 1회 로드 후 재사용(파일 stat 생략)
    if FCacheEnabled and FCache.TryGetValue(AName, LProg) then
      Exit(LProg);

    LPath := ResolvePath(AName);
    if not TFile.Exists(LPath) then
      raise Exception.Create('템플릿 파일 없음: ' + LPath);

    LStamp := TFile.GetLastWriteTime(LPath);
    if FCache.TryGetValue(AName, LProg) and FStamps.TryGetValue(AName, LCached)
       and (LCached = LStamp) then
      Exit(LProg);

    LProg := THtmlTemplateProgramRef.Create(Compile(TFile.ReadAllText(LPath, TEncoding.UTF8)));
    FCache.AddOrSetValue(AName, LProg);   // 옛 것은 쥔 쪽이 다 놓을 때 해제
    FStamps.AddOrSetValue(AName, LStamp);
    Result := LProg;
  finally
    FLock.Leave;
  end;
end;

function THtmlTemplate.RegisteredProgram(const AName: string): IHtmlTemplateProgramRef;
var
  LKey, LSrc: string;
  LProg: IHtmlTemplateProgramRef;
begin
  LKey := '@' + AName;
  FLock.Enter;
  try
    if FCache.TryGetValue(LKey, LProg) then Exit(LProg);
    if not FPartials.TryGetValue(AName, LSrc) then
      raise Exception.Create('등록되지 않은 파셜: ' + AName);
    LProg := THtmlTemplateProgramRef.Create(Compile(LSrc));
    FCache.AddOrSetValue(LKey, LProg);
    Result := LProg;
  finally
    FLock.Leave;
  end;
end;
{$ENDREGION}

{$REGION 'THtmlTemplate — value resolution'}
function THtmlTemplate.TryResolve(const AStack: TList<TJsonObject>; const AName: string;
  out AOwner: TJsonObject; out AKey: string): Boolean;
var
  LParts: TArray<string>;
  LObj: TJsonObject;
  I, J: Integer;
begin
  Result := False;
  AOwner := nil;
  AKey := '';
  if (AName = '') then Exit;

  LParts := AName.Split(['.']);

  // 첫 파트를 스택 상단→하단으로 탐색
  LObj := nil;
  for I := AStack.Count - 1 downto 0 do
    if (AStack[I] <> nil) and AStack[I].Contains(LParts[0]) then
    begin
      LObj := AStack[I];
      Break;
    end;
  if (LObj = nil) then Exit;

  // 중간 파트는 객체로 하강
  for J := 0 to High(LParts) - 1 do
  begin
    if (LObj.Types[LParts[J]] <> jdtObject) then Exit;
    LObj := LObj.O[LParts[J]];
  end;

  AOwner := LObj;
  AKey := LParts[High(LParts)];
  Result := True;
end;

function THtmlTemplate.IsTruthy(const AOwner: TJsonObject; const AKey: string): Boolean;
begin
  case AOwner.Types[AKey] of
    jdtNone:   Result := False;
    jdtString: Result := AOwner.S[AKey] <> '';
    jdtInt, jdtLong, jdtULong: Result := AOwner.L[AKey] <> 0;
    jdtFloat:  Result := AOwner.F[AKey] <> 0;
    jdtBool:   Result := AOwner.B[AKey];
    jdtArray:  Result := AOwner.A[AKey].Count > 0;
    jdtObject: Result := True;
  else
    Result := True;
  end;
end;

function THtmlTemplate.LookupString(const AStack: TList<TJsonObject>; const AName: string): string;
var
  LOwner: TJsonObject;
  LKey: string;
begin
  Result := '';
  if (AName = '.') then
  begin
    // 현재 스칼라(스칼라 배열 루프): 상단 프레임의 '.' 키
    if (AStack.Count > 0) and (AStack[AStack.Count - 1] <> nil)
       and AStack[AStack.Count - 1].Contains('.') then
      Result := AStack[AStack.Count - 1].S['.'];
    Exit;
  end;
  if TryResolve(AStack, AName, LOwner, LKey) then
    Result := LOwner.S[LKey];   // S 는 스칼라 캐스트, 배열/객체는 '' 반환
end;
{$ENDREGION}

{$REGION 'THtmlTemplate — render'}
procedure THtmlTemplate.RenderNodes(const ANodes: THtmlTemplateProgram;
  const AStack: TList<TJsonObject>; const ASB: TStringBuilder; const ADepth: Integer);
var
  LNode: THtmlTemplateNode;
  LOwner, LTmp: TJsonObject;
  LKey: string;
  LArr: TJsonArray;
  I: Integer;
  LProg: IHtmlTemplateProgramRef;
  LFalsy: Boolean;
begin
  // 섹션/파셜 통합 깊이 상한 — 무한 중첩 {{#a}}...{{/a}} 또는 무한 partial 체인으로
  // 스택 오버플로 유도하던 경로 차단. MAX_PARTIAL_DEPTH 와 단일 상한 공유.
  if (ADepth >= MAX_PARTIAL_DEPTH) then Exit;
  for LNode in ANodes do
  begin
    case LNode.Kind of
      nkText:
        ASB.Append(LNode.Text);

      nkVar:
        ASB.Append(HtmlEscape(LookupString(AStack, LNode.Text)));

      nkRawVar:
        ASB.Append(LookupString(AStack, LNode.Text));

      nkSection:
        begin
          if not TryResolve(AStack, LNode.Text, LOwner, LKey) then Continue;
          case LOwner.Types[LKey] of
            jdtArray:
              begin
                LArr := LOwner.A[LKey];
                for I := 0 to LArr.Count - 1 do
                begin
                  if (LArr.Types[I] = jdtObject) then
                  begin
                    AStack.Add(LArr.O[I]);
                    try
                      RenderNodes(LNode.Children, AStack, ASB, ADepth + 1);
                    finally
                      AStack.Delete(AStack.Count - 1);
                    end;
                  end
                  else if (LArr.Types[I] = jdtArray) then
                    // 배열-of-배열은 드묾: 항목을 컨텍스트로 두지 않고 생략
                  else
                  begin
                    // 스칼라 원소 → '.' 키로 래핑하여 {{.}} 지원
                    LTmp := TJsonObject.Create;
                    try
                      LTmp.S['.'] := LArr.S[I];
                      AStack.Add(LTmp);
                      try
                        RenderNodes(LNode.Children, AStack, ASB, ADepth + 1);
                      finally
                        AStack.Delete(AStack.Count - 1);
                      end;
                    finally
                      LTmp.Free;
                    end;
                  end;
                end;
              end;
            jdtObject:
              begin
                AStack.Add(LOwner.O[LKey]);
                try
                  RenderNodes(LNode.Children, AStack, ASB, ADepth + 1);
                finally
                  AStack.Delete(AStack.Count - 1);
                end;
              end;
          else
            if IsTruthy(LOwner, LKey) then
              RenderNodes(LNode.Children, AStack, ASB, ADepth + 1);   // 참값 스칼라 → 현재 컨텍스트 1회
          end;
        end;

      nkInverted:
        begin
          LFalsy := (not TryResolve(AStack, LNode.Text, LOwner, LKey)) or (not IsTruthy(LOwner, LKey));
          if LFalsy then
            RenderNodes(LNode.Children, AStack, ASB, ADepth + 1);
        end;

      nkPartial:
        begin
          if (ADepth >= MAX_PARTIAL_DEPTH) then
          begin
            ASB.Append('<!-- partial depth exceeded: ' + LNode.Text + ' -->');
            Continue;
          end;
          FLock.Enter;
          try
            if FPartials.ContainsKey(LNode.Text) then
              LProg := RegisteredProgram(LNode.Text)
            else
              LProg := nil;
          finally
            FLock.Leave;
          end;
          if (LProg = nil) then
            LProg := LoadProgram(LNode.Text);   // 파일 파셜
          RenderNodes(LProg.Nodes, AStack, ASB, ADepth + 1);
        end;
    end;
  end;
end;

function THtmlTemplate.Render(const ATemplate: string; const AData: TJsonObject): string;
var
  LProg: THtmlTemplateProgram;
  LStack: TList<TJsonObject>;
  LSB: TStringBuilder;
  LEmpty: TJsonObject;
begin
  LProg := Compile(ATemplate);
  LStack := TList<TJsonObject>.Create;
  LSB := TStringBuilder.Create;
  LEmpty := nil;
  try
    if (AData <> nil) then
      LStack.Add(AData)
    else
    begin
      LEmpty := TJsonObject.Create;
      LStack.Add(LEmpty);
    end;
    RenderNodes(LProg, LStack, LSB, 0);
    Result := LSB.ToString;
  finally
    LSB.Free;
    LStack.Free;
    LEmpty.Free;
    LProg.Free;
  end;
end;

function THtmlTemplate.RenderFile(const AName: string; const AData: TJsonObject): string;
var
  LProg: IHtmlTemplateProgramRef;
  LStack: TList<TJsonObject>;
  LSB: TStringBuilder;
  LEmpty: TJsonObject;
begin
  LProg := LoadProgram(AName);   // 렌더가 끝날 때까지 참조로 붙든다
  LStack := TList<TJsonObject>.Create;
  LSB := TStringBuilder.Create;
  LEmpty := nil;
  try
    if (AData <> nil) then
      LStack.Add(AData)
    else
    begin
      LEmpty := TJsonObject.Create;
      LStack.Add(LEmpty);
    end;
    RenderNodes(LProg.Nodes, LStack, LSB, 0);
    Result := LSB.ToString;
  finally
    LSB.Free;
    LStack.Free;
    LEmpty.Free;
  end;
end;

function THtmlTemplate.RenderFileWithLayout(const ALayout, AName: string; const AData: TJsonObject): string;
var
  LPage: string;
  LProg: IHtmlTemplateProgramRef;
  LStack: TList<TJsonObject>;
  LSB: TStringBuilder;
  LCtx: TJsonObject;
begin
  LPage := RenderFile(AName, AData);
  LProg := LoadProgram(ALayout);
  LStack := TList<TJsonObject>.Create;
  LSB := TStringBuilder.Create;
  LCtx := TJsonObject.Create;
  try
    LCtx.S['body'] := LPage;
    if (AData <> nil) then LStack.Add(AData);
    LStack.Add(LCtx);   // 상단 프레임에 body(레이아웃은 {{{body}}} 로 원본 출력)
    RenderNodes(LProg.Nodes, LStack, LSB, 0);
    Result := LSB.ToString;
  finally
    LSB.Free;
    LStack.Free;
    LCtx.Free;
  end;
end;
{$ENDREGION}

{$REGION 'THtmlTemplate — HTTP'}
procedure THtmlTemplate.RenderTo(const AResponse: IHttpResponse; const ATemplate: string;
  const AData: TJsonObject);
begin
  AResponse.Send(Render(ATemplate, AData));   // Send(string): Content-Type 미설정 시 text/html
end;

procedure THtmlTemplate.RenderFileTo(const AResponse: IHttpResponse; const AName: string;
  const AData: TJsonObject);
begin
  AResponse.Send(RenderFile(AName, AData));
end;

procedure THtmlTemplate.RenderFileWithLayoutTo(const AResponse: IHttpResponse;
  const ALayout, AName: string; const AData: TJsonObject);
begin
  AResponse.Send(RenderFileWithLayout(ALayout, AName, AData));
end;
{$ENDREGION}

end.
