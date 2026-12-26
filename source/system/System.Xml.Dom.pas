/// <summary>
///   순수 델파이 XML DOM — 파서·직렬화·값 변환.
/// </summary>
/// <remarks>
///   <c>[[System.Xml]]</c> 과 <c>[[System.Xml.Api]]</c> 의 엔진이다. 외부 DLL 을 쓰지 않는다.
///   주의: 읽기·쓰기 규칙은 pugixml 1.15 의 <c>parse_default | parse_ws_pcdata</c> 읽기와
///   들여쓰기(탭) 쓰기를 그대로 따른다. 저장 결과가 바이트 단위로 같아야 저장된 문서의 해시가
///   유지되므로, 이스케이프·빈 요소 표기·줄바꿈 위치를 바꾸지 않는다.
///   읽을 때 주석·처리 지시(PI)·XML 선언·DOCTYPE 은 버리고, 공백뿐인 텍스트는 남긴다.
/// </remarks>
unit System.Xml.Dom;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>DOM 노드 종류.</summary>
  TXmlDomKind = (
    dkNull,
    dkDocument,
    dkElement,
    dkPCData,
    dkCData,
    dkComment,
    dkPI,
    dkDeclaration
  );

  /// <summary>직렬화 옵션.</summary>
  TXmlDomFormat = (
    dfIndent,
    dfRaw,
    dfNoDeclaration
  );
  /// <summary>직렬화 옵션 집합.</summary>
  TXmlDomFormats = set of TXmlDomFormat;

  TXmlArena = class;

  /// <summary>노드가 가리키는 글자 구간. 내부용.</summary>
  /// <remarks>
  ///   주의: <c>Cap</c> 이 0 이면 읽은 원문을 그대로 가리키므로 고쳐 쓰지 않는다.
  ///   <c>Cls</c> 가 0 이 아니면 그 크기 등급의 블록이라 놓을 때 재사용 목록으로 돌아간다.
  /// </remarks>
  TXmlSlice = record
    P: PChar;
    Len: Integer;
    Cap: Integer;
    Cls: Byte;
  end;

  /// <summary>속성 하나. 내부용.</summary>
  TXmlAttrSlot = record
    Name: TXmlSlice;
    Value: TXmlSlice;
  end;

  /// <summary>속성 배열. 내부용.</summary>
  TXmlAttrSlotArray = array[0..MaxInt div SizeOf(TXmlAttrSlot) - 1] of TXmlAttrSlot;
  /// <summary>속성 배열 포인터. 내부용.</summary>
  PXmlAttrSlots = ^TXmlAttrSlotArray;

  /// <summary>
  ///   DOM 노드. 문서가 만들고 문서와 함께 사라진다.
  /// </summary>
  /// <remarks>
  ///   주의: 지운 노드는 곧바로 거둬 다시 쓴다 — 그 노드나 하위 노드를 가리키던 참조는 무효가 된다.
  ///   주의: 노드는 문서의 메모리 덩어리에 놓이므로 직접 <c>Free</c> 하지 않는다(불러도 아무 일도 하지 않는다).
  /// </remarks>
  TXmlDomNode = class
  private
    FArena: TXmlArena;
    FAttrCap: Integer;
    FAttrCls: Byte;
    FAttrCount: Integer;
    FAttrs: PXmlAttrSlots;
    FFirstChild: TXmlDomNode;
    FKind: TXmlDomKind;
    FLastChild: TXmlDomNode;
    FName: TXmlSlice;
    FNext: TXmlDomNode;
    FParent: TXmlDomNode;
    FPrev: TXmlDomNode;
    FValue: TXmlSlice;

    function GetAttrName(AIndex: Integer): string;
    function GetAttrValue(AIndex: Integer): string;
    function GetName: string;
    function GetValue: string;
    procedure GrowAttrs;
    procedure Link(AChild, ABefore: TXmlDomNode);
    procedure Unlink(AChild: TXmlDomNode);
  public
    /// <summary>메모리는 문서가 거두므로 아무 일도 하지 않는다.</summary>
    procedure FreeInstance; override;

    /// <summary>이 노드 아래에 <c>AKind</c> 노드를 둘 수 있는지.</summary>
    function CanInsert(AKind: TXmlDomKind): Boolean;
    /// <summary>이름이 <c>AName</c> 인 첫 자식. 없으면 nil.</summary>
    function Child(const AName: string): TXmlDomNode;
    /// <summary>직계 자식 수(종류 무관).</summary>
    function ChildCount: Integer;
    /// <summary>
    ///   <c>ABefore</c> 앞에(nil 이면 끝에) <c>AKind</c> 노드를 새로 만들어 넣는다.
    /// </summary>
    /// <returns>새 노드. 넣을 수 없는 종류이거나 <c>ABefore</c> 가 이 노드의 자식이 아니면 nil.</returns>
    function InsertChild(AKind: TXmlDomKind; ABefore: TXmlDomNode): TXmlDomNode;
    /// <summary>직계 자식 <c>AChild</c> 를 떼어 해제한다. 자식이 아니면 False.</summary>
    function RemoveChild(AChild: TXmlDomNode): Boolean;

    /// <summary>이름이 <c>AName</c> 인 첫 속성의 위치. 없으면 -1.</summary>
    function AttrIndex(const AName: string): Integer;
    /// <summary>속성값. 없으면 빈 문자열.</summary>
    function GetAttr(const AName: string): string;
    /// <summary>속성값을 쓴다. 없으면 끝에 더한다. 속성을 둘 수 없는 종류면 False.</summary>
    function SetAttr(const AName, AValue: string): Boolean;
    /// <summary>이름이 <c>AName</c> 인 첫 속성을 지운다. 없으면 False.</summary>
    function RemoveAttr(const AName: string): Boolean;

    /// <summary>
    ///   글자 노드 — 자신이 PCDATA·CDATA 면 자신, 아니면 첫 PCDATA·CDATA 자식. 없으면 nil.
    /// </summary>
    function TextNode: TXmlDomNode;
    /// <summary><c>TextNode</c> 의 값. 없으면 빈 문자열.</summary>
    function GetText: string;
    /// <summary><c>TextNode</c> 에 쓴다. 없으면 PCDATA 자식을 더한다. 더할 수 없으면 False.</summary>
    function SetText(const AValue: string): Boolean;
    /// <summary>이름을 바꾼다. 이름이 없는 종류면 False.</summary>
    function SetName(const AValue: string): Boolean;
    /// <summary>값을 바꾼다. 값이 없는 종류(문서·엘리먼트·선언)면 False.</summary>
    function SetValue(const AValue: string): Boolean;

    /// <summary>속성 수.</summary>
    property AttrCount: Integer read FAttrCount;
    /// <summary><c>AIndex</c>(0 기반) 번째 속성 이름. 범위 밖이면 빈 문자열.</summary>
    property AttrNames[AIndex: Integer]: string read GetAttrName;
    /// <summary><c>AIndex</c>(0 기반) 번째 속성값. 범위 밖이면 빈 문자열.</summary>
    property AttrValues[AIndex: Integer]: string read GetAttrValue;
    /// <summary>첫 자식. 없으면 nil.</summary>
    property FirstChild: TXmlDomNode read FFirstChild;
    /// <summary>노드 종류.</summary>
    property Kind: TXmlDomKind read FKind;
    /// <summary>마지막 자식. 없으면 nil.</summary>
    property LastChild: TXmlDomNode read FLastChild;
    /// <summary>이름(엘리먼트·PI·선언). 그 밖의 종류는 빈 문자열.</summary>
    property Name: string read GetName;
    /// <summary>다음 형제. 없으면 nil.</summary>
    property Next: TXmlDomNode read FNext;
    /// <summary>부모. 문서 노드는 nil.</summary>
    property Parent: TXmlDomNode read FParent;
    /// <summary>앞 형제. 없으면 nil.</summary>
    property Prev: TXmlDomNode read FPrev;
    /// <summary>값(PCDATA·CDATA·주석·PI 본문). 그 밖의 종류는 빈 문자열.</summary>
    property Value: string read GetValue;
  end;

  /// <summary>
  ///   문서 하나의 메모리 덩어리. 노드·속성 배열·고쳐 쓴 글자를 여기서 잘라 쓴다. 내부용.
  /// </summary>
  /// <remarks>
  ///   주의: 읽은 원문은 복사하지 않고 참조만 붙잡는다 — 이름·값은 대부분 그 원문을 가리킨다.
  ///   덩어리는 문서와 함께 한꺼번에 놓는다. 놓은 노드·블록은 크기별 목록에서 다시 쓴다.
  /// </remarks>
  TXmlArena = class
  private
    FChunkCount: Integer;
    FChunks: TArray<Pointer>;
    FCur: PByte;
    FEnd: PByte;
    FFree: array[0..47] of Pointer;
    FFreeNodes: Pointer;
    FNextChunk: NativeInt;
    FSource: string;

    function AllocBlock(ABytes: NativeInt; out AClass: Byte): Pointer;
    function Bump(ASize: NativeInt): Pointer;
    procedure FreeBlock(AP: Pointer; AClass: Byte);
    function NewNode(AKind: TXmlDomKind): TXmlDomNode;
    procedure ReleaseNode(ANode: TXmlDomNode);
    procedure ReleaseOne(ANode: TXmlDomNode);
    procedure ReleaseSlice(var ASlice: TXmlSlice);
    procedure SetSlice(var ASlice: TXmlSlice; AP: PChar; ALength: Integer);
  public
    destructor Destroy; override;
  end;

  /// <summary>
  ///   XPath 축소판의 결과. <c>AttrName</c> 이 비어 있지 않으면 <c>Nodes</c> 는 그 속성을 가진 노드들이다.
  /// </summary>
  TXmlXPathResult = record
    /// <summary>식을 읽을 수 있었는지. 받지 않는 문법이면 False.</summary>
    Valid: Boolean;
    /// <summary>찾은 노드(문서 순서, 중복 없음).</summary>
    Nodes: TArray<TXmlDomNode>;
    /// <summary>마지막 단계가 <c>@이름</c> 이면 그 이름.</summary>
    AttrName: string;
  end;

  /// <summary>
  ///   XML 문서. 문서 노드와 그 아래 트리를 소유한다.
  /// </summary>
  TXmlDomDocument = class
  private
    FArena: TXmlArena;
    FLastError: string;
    FRoot: TXmlDomNode;

    function GetDocumentElement: TXmlDomNode;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>트리를 비운다. 이전 노드 참조는 모두 무효가 된다.</summary>
    procedure Clear;
    /// <summary>
    ///   문자열을 읽어 트리를 바꾼다. 실패하면 트리를 비우고 <c>LastError</c> 를 남긴 뒤 False.
    /// </summary>
    /// <remarks>주의: 첫 #0 에서 입력이 끝난 것으로 본다. 맨 앞의 U+FEFF 는 건너뛴다.</remarks>
    function Parse(const AXml: string): Boolean;
    /// <summary>문서를 직렬화한다. 옵션이 비어 있으면 들여쓰기로 본다.</summary>
    function Save(AFormats: TXmlDomFormats): string;

    /// <summary>문서 노드 아래 첫 엘리먼트. 없으면 nil.</summary>
    property DocumentElement: TXmlDomNode read GetDocumentElement;
    /// <summary>마지막 읽기 오류. 성공하면 빈 문자열.</summary>
    property LastError: string read FLastError write FLastError;
    /// <summary>문서 노드.</summary>
    property Root: TXmlDomNode read FRoot;
  end;

/// <summary>값을 첫 #0 앞에서 자른다 — 핸들 API 와 같은 결과를 내려고 글자를 받는 쪽이 부른다.</summary>
function XmlCutAtNul(const AValue: string): string;

/// <summary>
///   바이트를 XML 글자로 바꾼다. BOM 을 따르고, 없으면 UTF-16 모양·XML 선언의 encoding 을 따르며,
///   그래도 모르면 UTF-8 로 읽는다.
/// </summary>
function XmlDecodeBytes(const ABytes: TBytes): string;

/// <summary>
///   XPath 의 단순 경로만 받는 축소판으로 노드를 찾는다.
/// </summary>
/// <remarks>
///   받는 것: <c>/</c>(문서부터), <c>//</c>(자손), 이름·<c>*</c>·<c>.</c>·<c>..</c>·<c>text()</c>·<c>node()</c>,
///   마지막 단계의 <c>@이름</c>·<c>@*</c>, 조건 <c>[n]</c>·<c>[last()]</c>·<c>[@a]</c>·<c>[@a='v']</c>·<c>[이름='v']</c>.
///   주의: 함수·연산자·축(axis::)은 받지 않는다 — 그런 식은 <c>Valid = False</c> 다.
/// </remarks>
function XmlXPathSelect(AContext: TXmlDomNode; const AExpr: string): TXmlXPathResult;

/// <summary>노드의 글자값 — 하위의 PCDATA·CDATA 를 문서 순서로 이은 것(XPath 의 string-value).</summary>
function XmlStringValue(ANode: TXmlDomNode): string;

/// <summary>
///   노드 하나와 그 하위 트리를 직렬화한다(XML 선언 없음).
/// </summary>
/// <param name="ANode">직렬화할 노드. nil 이면 빈 문자열.</param>
/// <param name="AFormats">비어 있으면 들여쓰기로 본다.</param>
function XmlDomPrint(ANode: TXmlDomNode; AFormats: TXmlDomFormats): string;

/// <summary>
///   실수를 C 의 <c>%.17g</c> 형식으로 바꾼다(속성값에 실수를 쓸 때의 표기).
/// </summary>
function XmlFormatDouble(AValue: Double): string;

/// <summary>
///   글자를 정수로 읽는다. 앞 공백·부호·<c>0x</c> 16진을 받고, 범위를 넘으면 Int64 끝값으로 자른다.
///   숫자가 아닌 곳에서 멈추며, 숫자가 없으면 0.
/// </summary>
function XmlParseInt64(const AText: string): Int64;

/// <summary>
///   글자를 실수로 읽는다(C 의 <c>wcstod</c> 와 같은 범위 — 앞 공백, 부호, 소수, 지수, inf·nan, 0x 16진).
///   숫자가 아닌 곳에서 멈추며, 숫자가 없으면 0.
/// </summary>
function XmlParseDouble(const AText: string): Double;

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections,
  System.Math,
  System.RegularExpressions,
  System.EncodingDetect;
{$ENDREGION}

{$REGION 'Char classes'}

function IsSpaceChar(AChar: Char): Boolean; inline;
begin
  Result := (AChar = ' ') or (AChar = #9) or (AChar = #10) or (AChar = #13);
end;

const
  CCharStart = 1;
  CCharSymbol = 2;
  // 속성값을 훑다 멈출 글자 — 따옴표·#0·& 와 정규화할 공백.
  CCharAttrStop = 4;
  // 글자 노드를 훑다 멈출 글자 — < ·#0·& ·#13.
  CCharTextStop = 8;

type
  // 멈출 글자 여섯 — 글자마다 8번 되풀이해 SSE2 레지스터 하나(16바이트)를 채운다.
  TScanSet = array[0..47] of Word;

var
  GCharClass: array[0..127] of Byte;
  GScanText: TScanSet;
  GScanAttr: array[Boolean] of TScanSet;


procedure FillScanSet(var ASet: TScanSet; const AChars: array of Char);
var
  I: Integer;
  J: Integer;
begin
  for I := 0 to 5 do
  begin
    for J := 0 to 7 do
    begin
      ASet[I * 8 + J] := Ord(AChars[Min(I, High(AChars))]);
    end;
  end;
end;

procedure InitCharClass;
var
  C: Char;
begin
  for C := #0 to #127 do
  begin
    case C of
      'a'..'z', 'A'..'Z', '_', ':':
        GCharClass[Ord(C)] := CCharStart or CCharSymbol;
      '0'..'9', '-', '.':
        GCharClass[Ord(C)] := CCharSymbol;
    end;
  end;

  for C in ['"', '''', #0, '&', #9, #10, #13] do
  begin
    GCharClass[Ord(C)] := GCharClass[Ord(C)] or CCharAttrStop;
  end;

  for C in ['<', #0, '&', #13] do
  begin
    GCharClass[Ord(C)] := GCharClass[Ord(C)] or CCharTextStop;
  end;

  FillScanSet(GScanText, ['<', #0, '&', #13]);
  FillScanSet(GScanAttr[False], ['"', #0, '&', #9, #10, #13]);
  FillScanSet(GScanAttr[True], ['''', #0, '&', #9, #10, #13]);
end;

// 주의: 훑는 루프는 표 한 번으로 가른다 — 공백처럼 흔한 글자에서 분기가 갈리면
//   공백이 촘촘한 값(SVG 경로 등)에서 예측이 빗나가 몇 배 느려진다.
function IsAttrStop(AChar: Char): Boolean; inline;
begin
  Result := (Ord(AChar) < 128) and ((GCharClass[Ord(AChar)] and CCharAttrStop) <> 0);
end;

function IsTextStop(AChar: Char): Boolean; inline;
begin
  Result := (Ord(AChar) < 128) and ((GCharClass[Ord(AChar)] and CCharTextStop) <> 0);
end;

{$IFDEF CPUX64}
/// <summary><c>AP</c> 부터 <c>ASet</c> 의 글자가 처음 나오는 자리. 8글자씩 SSE2 로 비교한다.</summary>
/// <remarks>주의: 멈출 글자에 #0 이 있어야 한다 — 끝 표시 없이 문자열 밖까지 읽는다. 16바이트 정렬 단위로
///   읽으므로 페이지를 넘지 않고, 시작 앞의 바이트는 비트를 밀어 버린다.</remarks>
function ScanSet(AP: PChar; ASet: Pointer): PChar;
asm
  mov      r10, rcx
  mov      r8, rcx
  and      r8, -16
  sub      rcx, r8
  movdqa   xmm0, [r8]
  movdqu   xmm2, [rdx]
  pcmpeqw  xmm2, xmm0
  movdqu   xmm1, [rdx + 16]
  pcmpeqw  xmm1, xmm0
  por      xmm2, xmm1
  movdqu   xmm1, [rdx + 32]
  pcmpeqw  xmm1, xmm0
  por      xmm2, xmm1
  movdqu   xmm1, [rdx + 48]
  pcmpeqw  xmm1, xmm0
  por      xmm2, xmm1
  movdqu   xmm1, [rdx + 64]
  pcmpeqw  xmm1, xmm0
  por      xmm2, xmm1
  movdqu   xmm1, [rdx + 80]
  pcmpeqw  xmm1, xmm0
  por      xmm2, xmm1
  pmovmskb eax, xmm2
  shr      eax, cl
  test     eax, eax
  jz       @@next
  bsf      eax, eax
  lea      rax, [r10 + rax]
  jmp      @@done
@@next:
  movdqu   xmm3, [rdx]
  movdqu   xmm4, [rdx + 16]
  movdqu   xmm5, [rdx + 32]
@@loop:
  add      r8, 16
  movdqa   xmm0, [r8]
  movdqa   xmm2, xmm0
  pcmpeqw  xmm2, xmm3
  movdqa   xmm1, xmm0
  pcmpeqw  xmm1, xmm4
  por      xmm2, xmm1
  movdqa   xmm1, xmm0
  pcmpeqw  xmm1, xmm5
  por      xmm2, xmm1
  movdqu   xmm1, [rdx + 48]
  pcmpeqw  xmm1, xmm0
  por      xmm2, xmm1
  movdqu   xmm1, [rdx + 64]
  pcmpeqw  xmm1, xmm0
  por      xmm2, xmm1
  movdqu   xmm1, [rdx + 80]
  pcmpeqw  xmm1, xmm0
  por      xmm2, xmm1
  pmovmskb eax, xmm2
  test     eax, eax
  jz       @@loop
  bsf      eax, eax
  lea      rax, [r8 + rax]
@@done:
end;
{$ENDIF}

/// <summary><c>AP</c> 부터 글자 노드를 멈출 글자(< ·#0·& ·#13)가 처음 나오는 자리.</summary>
function ScanText(AP: PChar): PChar; inline;
begin
{$IFDEF CPUX64}
  Result := ScanSet(AP, @GScanText);
{$ELSE}
  Result := AP;
  while not IsTextStop(Result^) do
  begin
    Inc(Result);
  end;
{$ENDIF}
end;

/// <summary><c>AP</c> 부터 속성값을 멈출 글자(<c>AQuote</c>·#0·& ·정규화할 공백)가 처음 나오는 자리.</summary>
function ScanAttr(AP: PChar; AQuote: Char): PChar; inline;
begin
{$IFDEF CPUX64}
  Result := ScanSet(AP, @GScanAttr[AQuote = '''']);
{$ELSE}
  Result := AP;
  while not (IsAttrStop(Result^) and (Result^ <> '"') and (Result^ <> '''')) and (Result^ <> AQuote) do
  begin
    Inc(Result);
  end;
{$ENDIF}
end;

function IsStartSymbol(AChar: Char): Boolean; inline;
begin
  if Ord(AChar) > 127 then
  begin
    Result := True;
  end
  else
  begin
    Result := (GCharClass[Ord(AChar)] and CCharStart) <> 0;
  end;
end;

function IsSymbol(AChar: Char): Boolean; inline;
begin
  if Ord(AChar) > 127 then
  begin
    Result := True;
  end
  else
  begin
    Result := (GCharClass[Ord(AChar)] and CCharSymbol) <> 0;
  end;
end;

function XmlCutAtNul(const AValue: string): string;
var
  LPos: Integer;
begin
  LPos := Pos(#0, AValue);
  if LPos = 0 then
  begin
    Result := AValue;
  end
  else
  begin
    Result := Copy(AValue, 1, LPos - 1);
  end;
end;

{$ENDREGION}

{$REGION 'TXmlDomNode'}

function SliceStr(const ASlice: TXmlSlice): string; inline;
begin
  SetString(Result, ASlice.P, ASlice.Len);
end;

function SliceEquals(const ASlice: TXmlSlice; const AText: string): Boolean;
begin
  Result := (ASlice.Len = Length(AText)) and ((ASlice.Len = 0) or CompareMem(ASlice.P, Pointer(AText), ASlice.Len * SizeOf(Char)));
end;

function MakeSlice(AP: PChar; ALength: NativeInt): TXmlSlice; inline;
begin
  Result.P := AP;
  Result.Len := ALength;
  Result.Cap := 0;
  Result.Cls := 0;
end;

procedure TXmlDomNode.FreeInstance;
begin
end;

function TXmlDomNode.GetName: string;
begin
  Result := SliceStr(FName);
end;

function TXmlDomNode.GetValue: string;
begin
  Result := SliceStr(FValue);
end;

procedure TXmlDomNode.GrowAttrs;
var
  LNew: PXmlAttrSlots;
  LCls: Byte;
begin
  LNew := FArena.AllocBlock(Max(4, FAttrCap * 2) * SizeOf(TXmlAttrSlot), LCls);
  if FAttrCount > 0 then
  begin
    Move(FAttrs^, LNew^, FAttrCount * SizeOf(TXmlAttrSlot));
  end;

  if FAttrs <> nil then
  begin
    FArena.FreeBlock(FAttrs, FAttrCls);
  end;

  FAttrs := LNew;
  FAttrCls := LCls;
  FAttrCap := (NativeInt(1) shl LCls) div SizeOf(TXmlAttrSlot);
end;

procedure TXmlDomNode.Link(AChild, ABefore: TXmlDomNode);
begin
  AChild.FParent := Self;
  if ABefore = nil then
  begin
    AChild.FPrev := FLastChild;
    AChild.FNext := nil;
    if FLastChild <> nil then
    begin
      FLastChild.FNext := AChild;
    end
    else
    begin
      FFirstChild := AChild;
    end;

    FLastChild := AChild;
  end
  else
  begin
    AChild.FPrev := ABefore.FPrev;
    AChild.FNext := ABefore;
    if ABefore.FPrev <> nil then
    begin
      ABefore.FPrev.FNext := AChild;
    end
    else
    begin
      FFirstChild := AChild;
    end;

    ABefore.FPrev := AChild;
  end;
end;

procedure TXmlDomNode.Unlink(AChild: TXmlDomNode);
begin
  if AChild.FPrev <> nil then
  begin
    AChild.FPrev.FNext := AChild.FNext;
  end
  else
  begin
    FFirstChild := AChild.FNext;
  end;

  if AChild.FNext <> nil then
  begin
    AChild.FNext.FPrev := AChild.FPrev;
  end
  else
  begin
    FLastChild := AChild.FPrev;
  end;

  AChild.FParent := nil;
  AChild.FPrev := nil;
  AChild.FNext := nil;
end;

function TXmlDomNode.CanInsert(AKind: TXmlDomKind): Boolean;
begin
  if not (FKind in [dkDocument, dkElement]) then
  begin
    Exit(False);
  end;

  if AKind in [dkNull, dkDocument] then
  begin
    Exit(False);
  end;

  Result := (FKind = dkDocument) or (AKind <> dkDeclaration);
end;

function TXmlDomNode.Child(const AName: string): TXmlDomNode;
begin
  Result := FFirstChild;
  while (Result <> nil) and not ((Result.FKind in [dkElement, dkPI, dkDeclaration]) and SliceEquals(Result.FName, AName)) do
  begin
    Result := Result.FNext;
  end;
end;

function TXmlDomNode.ChildCount: Integer;
var
  LChild: TXmlDomNode;
begin
  Result := 0;
  LChild := FFirstChild;
  while LChild <> nil do
  begin
    Inc(Result);
    LChild := LChild.FNext;
  end;
end;

function TXmlDomNode.InsertChild(AKind: TXmlDomKind; ABefore: TXmlDomNode): TXmlDomNode;
begin
  if not CanInsert(AKind) then
  begin
    Exit(nil);
  end;

  if (ABefore <> nil) and (ABefore.FParent <> Self) then
  begin
    Exit(nil);
  end;

  Result := FArena.NewNode(AKind);
  if AKind = dkDeclaration then
  begin
    FArena.SetSlice(Result.FName, 'xml', 3);
  end;

  Link(Result, ABefore);
end;

function TXmlDomNode.RemoveChild(AChild: TXmlDomNode): Boolean;
begin
  if (AChild = nil) or (AChild.FParent <> Self) then
  begin
    Exit(False);
  end;

  Unlink(AChild);
  FArena.ReleaseNode(AChild);
  Result := True;
end;

function TXmlDomNode.AttrIndex(const AName: string): Integer;
var
  I: Integer;
begin
  for I := 0 to FAttrCount - 1 do
  begin
    if SliceEquals(FAttrs[I].Name, AName) then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

function TXmlDomNode.GetAttrName(AIndex: Integer): string;
begin
  if (AIndex < 0) or (AIndex >= FAttrCount) then
  begin
    Exit('');
  end;

  Result := SliceStr(FAttrs[AIndex].Name);
end;

function TXmlDomNode.GetAttrValue(AIndex: Integer): string;
begin
  if (AIndex < 0) or (AIndex >= FAttrCount) then
  begin
    Exit('');
  end;

  Result := SliceStr(FAttrs[AIndex].Value);
end;

function TXmlDomNode.GetAttr(const AName: string): string;
var
  LIndex: Integer;
begin
  LIndex := AttrIndex(AName);
  if LIndex < 0 then
  begin
    Exit('');
  end;

  Result := SliceStr(FAttrs[LIndex].Value);
end;

function TXmlDomNode.SetAttr(const AName, AValue: string): Boolean;
var
  LIndex: Integer;
begin
  if not (FKind in [dkElement, dkDeclaration]) then
  begin
    Exit(False);
  end;

  LIndex := AttrIndex(AName);
  if LIndex < 0 then
  begin
    if FAttrCount = FAttrCap then
    begin
      GrowAttrs;
    end;

    LIndex := FAttrCount;
    FillChar(FAttrs[LIndex], SizeOf(TXmlAttrSlot), 0);
    FArena.SetSlice(FAttrs[LIndex].Name, PChar(AName), Length(AName));
    Inc(FAttrCount);
  end;

  FArena.SetSlice(FAttrs[LIndex].Value, PChar(AValue), Length(AValue));
  Result := True;
end;

function TXmlDomNode.RemoveAttr(const AName: string): Boolean;
var
  LIndex: Integer;
begin
  LIndex := AttrIndex(AName);
  if LIndex < 0 then
  begin
    Exit(False);
  end;

  FArena.ReleaseSlice(FAttrs[LIndex].Name);
  FArena.ReleaseSlice(FAttrs[LIndex].Value);
  if LIndex < FAttrCount - 1 then
  begin
    Move(FAttrs[LIndex + 1], FAttrs[LIndex], (FAttrCount - LIndex - 1) * SizeOf(TXmlAttrSlot));
  end;

  Dec(FAttrCount);
  Result := True;
end;

function TXmlDomNode.TextNode: TXmlDomNode;
begin
  if FKind in [dkPCData, dkCData] then
  begin
    Exit(Self);
  end;

  Result := FFirstChild;
  while (Result <> nil) and not (Result.FKind in [dkPCData, dkCData]) do
  begin
    Result := Result.FNext;
  end;
end;

function TXmlDomNode.GetText: string;
var
  LNode: TXmlDomNode;
begin
  LNode := TextNode;
  if LNode = nil then
  begin
    Exit('');
  end;

  Result := SliceStr(LNode.FValue);
end;

function TXmlDomNode.SetText(const AValue: string): Boolean;
var
  LNode: TXmlDomNode;
begin
  LNode := TextNode;
  if LNode = nil then
  begin
    LNode := InsertChild(dkPCData, nil);
  end;

  if LNode = nil then
  begin
    Exit(False);
  end;

  FArena.SetSlice(LNode.FValue, PChar(AValue), Length(AValue));
  Result := True;
end;

function TXmlDomNode.SetName(const AValue: string): Boolean;
begin
  Result := FKind in [dkElement, dkPI, dkDeclaration];
  if Result then
  begin
    FArena.SetSlice(FName, PChar(AValue), Length(AValue));
  end;
end;

function TXmlDomNode.SetValue(const AValue: string): Boolean;
begin
  Result := FKind in [dkPCData, dkCData, dkComment, dkPI];
  if Result then
  begin
    FArena.SetSlice(FValue, PChar(AValue), Length(AValue));
  end;
end;


const
  CFirstChunk = 4096;
  CMaxChunk = 1 shl 20;

destructor TXmlArena.Destroy;
var
  I: Integer;
begin
  for I := 0 to FChunkCount - 1 do
  begin
    FreeMem(FChunks[I]);
  end;

  inherited;
end;

function TXmlArena.Bump(ASize: NativeInt): Pointer;
var
  LChunk: NativeInt;
begin
  ASize := (ASize + 15) and not NativeInt(15);
  if FEnd - FCur < ASize then
  begin
    if FChunkCount = Length(FChunks) then
    begin
      SetLength(FChunks, Max(8, FChunkCount * 2));
    end;

    // 큰 요청은 따로 잡는다 — 쓰던 덩어리의 남은 자리를 버리지 않는다.
    if ASize > CMaxChunk div 4 then
    begin
      GetMem(Result, ASize);
      FChunks[FChunkCount] := Result;
      Inc(FChunkCount);
      Exit;
    end;

    if FNextChunk = 0 then
    begin
      FNextChunk := CFirstChunk;
    end;

    LChunk := Max(FNextChunk, ASize);
    if FNextChunk < CMaxChunk then
    begin
      FNextChunk := FNextChunk * 2;
    end;

    GetMem(FCur, LChunk);
    FChunks[FChunkCount] := FCur;
    Inc(FChunkCount);
    FEnd := FCur + LChunk;
  end;

  Result := FCur;
  Inc(FCur, ASize);
end;

function TXmlArena.AllocBlock(ABytes: NativeInt; out AClass: Byte): Pointer;
var
  LCls: Integer;
begin
  LCls := 4;
  while (NativeInt(1) shl LCls) < ABytes do
  begin
    Inc(LCls);
  end;

  AClass := LCls;
  Result := FFree[LCls];
  if Result <> nil then
  begin
    FFree[LCls] := PPointer(Result)^;
  end
  else
  begin
    Result := Bump(NativeInt(1) shl LCls);
  end;
end;

procedure TXmlArena.FreeBlock(AP: Pointer; AClass: Byte);
begin
  // 등급 0 은 읽을 때 정확한 크기로 잘라 쓴 자리라 돌려받지 않는다.
  if AClass = 0 then
  begin
    Exit;
  end;

  PPointer(AP)^ := FFree[AClass];
  FFree[AClass] := AP;
end;

function TXmlArena.NewNode(AKind: TXmlDomKind): TXmlDomNode;
var
  LMem: Pointer;
begin
  if FFreeNodes <> nil then
  begin
    LMem := FFreeNodes;
    FFreeNodes := PPointer(LMem)^;
  end
  else
  begin
    LMem := Bump(TXmlDomNode.InstanceSize);
  end;

  // 주의: 생성자를 거치지 않고 자리를 잡는다 — 관리형 필드가 없어야 0 으로 채우는 것으로 충분하다.
  FillChar(LMem^, TXmlDomNode.InstanceSize, 0);
  PPointer(LMem)^ := Pointer(TXmlDomNode);
  Result := TXmlDomNode(LMem);
  Result.FKind := AKind;
  Result.FArena := Self;
end;

procedure TXmlArena.ReleaseNode(ANode: TXmlDomNode);
var
  LNode: TXmlDomNode;
  LNext: TXmlDomNode;
  LParent: TXmlDomNode;
begin
  // 주의: 재귀로 내려가지 않는다 — 수만 겹 중첩된 문서에서 노드 하나를 지우면 스택이 넘친다.
  //   잎부터 거두고, 형제가 없으면 부모로 올라가 그 첫 자식 고리를 끊는다.
  LNode := ANode;
  while True do
  begin
    while LNode.FFirstChild <> nil do
    begin
      LNode := LNode.FFirstChild;
    end;

    if LNode = ANode then
    begin
      ReleaseOne(LNode);
      Exit;
    end;

    LParent := LNode.FParent;
    LNext := LNode.FNext;
    ReleaseOne(LNode);
    if LNext <> nil then
    begin
      LNode := LNext;
    end
    else
    begin
      LParent.FFirstChild := nil;
      LNode := LParent;
    end;
  end;
end;

procedure TXmlArena.ReleaseOne(ANode: TXmlDomNode);
var
  I: Integer;
begin
  ReleaseSlice(ANode.FName);
  ReleaseSlice(ANode.FValue);
  for I := 0 to ANode.FAttrCount - 1 do
  begin
    ReleaseSlice(ANode.FAttrs[I].Name);
    ReleaseSlice(ANode.FAttrs[I].Value);
  end;

  if ANode.FAttrs <> nil then
  begin
    FreeBlock(ANode.FAttrs, ANode.FAttrCls);
  end;

  PPointer(ANode)^ := FFreeNodes;
  FFreeNodes := ANode;
end;

procedure TXmlArena.ReleaseSlice(var ASlice: TXmlSlice);
begin
  if ASlice.Cls <> 0 then
  begin
    FreeBlock(ASlice.P, ASlice.Cls);
  end;

  FillChar(ASlice, SizeOf(ASlice), 0);
end;

procedure TXmlArena.SetSlice(var ASlice: TXmlSlice; AP: PChar; ALength: Integer);
var
  LNew: TXmlSlice;
begin
  if ALength <= 0 then
  begin
    ReleaseSlice(ASlice);
    Exit;
  end;

  // 고쳐 쓸 수 있는 자리면 제자리에 쓴다 — 같은 값을 거듭 바꿔도 메모리가 늘지 않는다.
  if ASlice.Cap >= ALength then
  begin
    Move(AP^, ASlice.P^, ALength * SizeOf(Char));
    ASlice.Len := ALength;
    Exit;
  end;

  LNew.P := AllocBlock(ALength * SizeOf(Char), LNew.Cls);
  LNew.Cap := (NativeInt(1) shl LNew.Cls) div SizeOf(Char);
  LNew.Len := ALength;
  Move(AP^, LNew.P^, ALength * SizeOf(Char));
  ReleaseSlice(ASlice);
  ASlice := LNew;
end;

{$ENDREGION}

{$REGION 'Parser'}

type
  TXmlParseStatus = (
    psOk,
    psUnrecognizedTag,
    psBadPI,
    psBadComment,
    psBadCData,
    psBadDoctype,
    psBadStartElement,
    psBadAttribute,
    psBadEndElement,
    psEndElementMismatch,
    psNoDocumentElement
  );

  EXmlParseAbort = class(Exception)
  private
    FPos: PChar;
    FStatus: TXmlParseStatus;
  public
    constructor Create(AStatus: TXmlParseStatus; APos: PChar);
  end;

type
  TXmlParser = record
  private
    FArena: TXmlArena;
    FCursor: TXmlDomNode;
    FP: PChar;

    procedure Fail(AStatus: TXmlParseStatus);
    function DecodeAttr(AStart, AEnd: PChar): TXmlSlice;
    function DecodeCData(AStart, AEnd: PChar): TXmlSlice;
    function DecodeText(AStart, AEnd: PChar): TXmlSlice;
    procedure ParseAttributes;
    procedure ParseDoctype;
    procedure ParseDoctypePrimitive;
    procedure ParseDoctypeIgnore;
    procedure ParseEndTag;
    procedure ParseExclamation;
    procedure ParseQuestion;
    procedure ParseStartTag;
    procedure SkipSpace; inline;
  public
    procedure Run(ADocument: TXmlDomNode; AText: PChar);
  end;

const
  CParseStatusText: array[TXmlParseStatus] of string = (
    'No error',
    'Could not determine tag type',
    'Error parsing document declaration/processing instruction',
    'Error parsing comment',
    'Error parsing CDATA section',
    'Error parsing document type declaration',
    'Error parsing start element tag',
    'Error parsing element attribute',
    'Error parsing end element tag',
    'Start-end tags mismatch',
    'No document element found'
  );

constructor EXmlParseAbort.Create(AStatus: TXmlParseStatus; APos: PChar);
begin
  inherited Create(CParseStatusText[AStatus]);

  FStatus := AStatus;
  FPos := APos;
end;

procedure TXmlParser.Fail(AStatus: TXmlParseStatus);
begin
  raise EXmlParseAbort.Create(AStatus, FP);
end;

// 주의: 같은 이름·값을 문자열 하나로 나눠 쓰지 않는다 — 참조 카운트를 원자 연산으로 올리고 내리는
//   값이 원문을 가리키는 것보다 비쌌다(EMR 서식 실측).

procedure TXmlParser.SkipSpace;
var
  LP: PChar;
begin
  LP := FP;
  while IsSpaceChar(LP^) do
  begin
    Inc(LP);
  end;

  FP := LP;
end;

/// <summary>
///   <c>&amp;</c> 로 시작하는 참조 하나를 풀어 <c>ADst</c> 에 쓴다.
/// </summary>
/// <returns>푼 뒤 원문 위치. 알 수 없는 참조면 nil(호출자는 <c>&amp;</c> 를 글자 그대로 둔다).</returns>
function DecodeReference(ASrc: PChar; var ADst: PChar): PChar;
var
  LCode: Cardinal;
  LCh: Char;
begin
  {$Q-}
  {$R-}
  Result := nil;
  case ASrc[1] of
    '#':
      begin
        LCode := 0;
        if ASrc[2] = 'x' then
        begin
          Result := ASrc + 3;
          if Result^ = ';' then
          begin
            Exit(nil);
          end;

          while True do
          begin
            LCh := Result^;
            if (LCh >= '0') and (LCh <= '9') then
            begin
              LCode := 16 * LCode + Cardinal(Ord(LCh) - Ord('0'));
            end
            else
            if CharInSet(LCh, ['a'..'f', 'A'..'F']) then
            begin
              LCode := 16 * LCode + Cardinal((Ord(LCh) or $20) - Ord('a') + 10);
            end
            else
            if LCh = ';' then
            begin
              Break;
            end
            else
            begin
              Exit(nil);
            end;

            Inc(Result);
          end;
        end
        else
        begin
          Result := ASrc + 2;
          if Result^ = ';' then
          begin
            Exit(nil);
          end;

          while True do
          begin
            LCh := Result^;
            if (LCh >= '0') and (LCh <= '9') then
            begin
              LCode := 10 * LCode + Cardinal(Ord(LCh) - Ord('0'));
            end
            else
            if LCh = ';' then
            begin
              Break;
            end
            else
            begin
              Exit(nil);
            end;

            Inc(Result);
          end;
        end;

        Inc(Result);
        if LCode < $10000 then
        begin
          ADst^ := Char(LCode);
          Inc(ADst);
        end
        else
        begin
          // 주의: U+10FFFF 를 넘는 값도 원본 엔진처럼 계산 그대로 대리쌍으로 쓴다.
          ADst^ := Char(Word($D800 + ((LCode - $10000) shr 10)));
          Inc(ADst);
          ADst^ := Char(Word($DC00 + ((LCode - $10000) and $3FF)));
          Inc(ADst);
        end;
      end;
    'a':
      begin
        if (ASrc[2] = 'm') and (ASrc[3] = 'p') and (ASrc[4] = ';') then
        begin
          ADst^ := '&';
          Inc(ADst);
          Result := ASrc + 5;
        end
        else
        if (ASrc[2] = 'p') and (ASrc[3] = 'o') and (ASrc[4] = 's') and (ASrc[5] = ';') then
        begin
          ADst^ := '''';
          Inc(ADst);
          Result := ASrc + 6;
        end;
      end;
    'g':
      begin
        if (ASrc[2] = 't') and (ASrc[3] = ';') then
        begin
          ADst^ := '>';
          Inc(ADst);
          Result := ASrc + 4;
        end;
      end;
    'l':
      begin
        if (ASrc[2] = 't') and (ASrc[3] = ';') then
        begin
          ADst^ := '<';
          Inc(ADst);
          Result := ASrc + 4;
        end;
      end;
    'q':
      begin
        if (ASrc[2] = 'u') and (ASrc[3] = 'o') and (ASrc[4] = 't') and (ASrc[5] = ';') then
        begin
          ADst^ := '"';
          Inc(ADst);
          Result := ASrc + 6;
        end;
      end;
  end;
end;

function TXmlParser.DecodeText(AStart, AEnd: PChar): TXmlSlice;
var
  LBase: PChar;
  LSrc: PChar;
  LDst: PChar;
  LRun: PChar;
  LNext: PChar;
  LHasReference: Boolean;
begin
  // 참조·줄바꿈을 풀면 길이는 줄기만 한다. 특수 글자 사이 구간은 통째로 옮긴다.
  // 해독하면 길이는 줄기만 하므로 원문 길이만큼 잡는다.
  LBase := FArena.Bump((AEnd - AStart) * SizeOf(Char));
  LDst := LBase;
  LSrc := AStart;
  LHasReference := False;
  while LSrc < AEnd do
  begin
    // AEnd 는 < 나 #0 이므로 훑기는 늦어도 AEnd 에서 멈춘다.
    LRun := LSrc;
    LSrc := ScanText(LSrc);

    if LSrc > LRun then
    begin
      Move(LRun^, LDst^, (LSrc - LRun) * SizeOf(Char));
      Inc(LDst, LSrc - LRun);
    end;

    if LSrc = AEnd then
    begin
      Break;
    end;

    if LSrc^ = #13 then
    begin
      LDst^ := #10;
      Inc(LDst);
      Inc(LSrc);
      if (LSrc < AEnd) and (LSrc^ = #10) then
      begin
        Inc(LSrc);
      end;
    end
    else
    begin
      LNext := DecodeReference(LSrc, LDst);
      if LNext = nil then
      begin
        LDst^ := '&';
        Inc(LDst);
        Inc(LSrc);
      end
      else
      begin
        LHasReference := True;
        LSrc := LNext;
      end;
    end;
  end;

  // #0 은 &#0; 같은 참조로만 생긴다 — 값은 그 앞에서 끝난다.
  if LHasReference then
  begin
    LRun := LBase;
    while (LRun < LDst) and (LRun^ <> #0) do
    begin
      Inc(LRun);
    end;

    LDst := LRun;
  end;

  Result.P := LBase;
  Result.Len := LDst - LBase;
  Result.Cap := AEnd - AStart;
  Result.Cls := 0;
end;

function TXmlParser.DecodeAttr(AStart, AEnd: PChar): TXmlSlice;
var
  LBase: PChar;
  LSrc: PChar;
  LDst: PChar;
  LRun: PChar;
  LNext: PChar;
  LHasReference: Boolean;
begin
  // 해독하면 길이는 줄기만 하므로 원문 길이만큼 잡는다.
  LBase := FArena.Bump((AEnd - AStart) * SizeOf(Char));
  LDst := LBase;
  LSrc := AStart;
  LHasReference := False;
  while LSrc < AEnd do
  begin
    // AEnd 는 이 값을 닫는 따옴표이므로 훑기는 늦어도 AEnd 에서 멈춘다.
    LRun := LSrc;
    LSrc := ScanAttr(LSrc, AEnd^);

    if LSrc > LRun then
    begin
      Move(LRun^, LDst^, (LSrc - LRun) * SizeOf(Char));
      Inc(LDst, LSrc - LRun);
    end;

    if LSrc = AEnd then
    begin
      Break;
    end;

    case LSrc^ of
      #13:
        begin
          LDst^ := ' ';
          Inc(LDst);
          Inc(LSrc);
          if (LSrc < AEnd) and (LSrc^ = #10) then
          begin
            Inc(LSrc);
          end;
        end;
      #9, #10:
        begin
          LDst^ := ' ';
          Inc(LDst);
          Inc(LSrc);
        end;
    else
      LNext := DecodeReference(LSrc, LDst);
      if LNext = nil then
      begin
        LDst^ := '&';
        Inc(LDst);
        Inc(LSrc);
      end
      else
      begin
        LHasReference := True;
        LSrc := LNext;
      end;
    end;
  end;

  // #0 은 &#0; 같은 참조로만 생긴다 — 값은 그 앞에서 끝난다.
  if LHasReference then
  begin
    LRun := LBase;
    while (LRun < LDst) and (LRun^ <> #0) do
    begin
      Inc(LRun);
    end;

    LDst := LRun;
  end;

  Result.P := LBase;
  Result.Len := LDst - LBase;
  Result.Cap := AEnd - AStart;
  Result.Cls := 0;
end;

function TXmlParser.DecodeCData(AStart, AEnd: PChar): TXmlSlice;
var
  LSrc: PChar;
  LDst: PChar;
  LBase: PChar;
begin
  LSrc := AStart;
  while (LSrc < AEnd) and (LSrc^ <> #13) do
  begin
    Inc(LSrc);
  end;

  if LSrc = AEnd then
  begin
    Exit(MakeSlice(AStart, AEnd - AStart));
  end;

  LBase := FArena.Bump((AEnd - AStart) * SizeOf(Char));
  LDst := LBase;
  LSrc := AStart;
  while LSrc < AEnd do
  begin
    if LSrc^ = #13 then
    begin
      LDst^ := #10;
      Inc(LSrc);
      if (LSrc < AEnd) and (LSrc^ = #10) then
      begin
        Inc(LSrc);
      end;
    end
    else
    begin
      LDst^ := LSrc^;
      Inc(LSrc);
    end;

    Inc(LDst);
  end;

  Result.P := LBase;
  Result.Len := LDst - LBase;
  Result.Cap := AEnd - AStart;
  Result.Cls := 0;
end;

procedure TXmlParser.ParseAttributes;
var
  LNode: TXmlDomNode;
  LName: PChar;
  LNameSlice: TXmlSlice;
  LQuote: Char;
  LCh: Char;
  LValue: PChar;
  LP: PChar;
  LSpecial: Boolean;
begin
  LNode := FCursor;
  while True do
  begin
    SkipSpace;
    if IsStartSymbol(FP^) then
    begin
      // 주의: 훑는 루프는 지역 포인터로 돈다 — 레코드 필드 FP 로 돌면 글자마다 메모리를 읽고 써서 몇 배 느리다.
      LName := FP;
      LP := FP;
      while IsSymbol(LP^) do
      begin
        Inc(LP);
      end;

      FP := LP;
      LNameSlice := MakeSlice(LName, FP - LName);
      if IsSpaceChar(FP^) then
      begin
        SkipSpace;
      end;

      LCh := FP^;
      if LCh <> #0 then
      begin
        Inc(FP);
      end;

      if LCh <> '=' then
      begin
        Fail(psBadAttribute);
      end;

      SkipSpace;
      if (FP^ <> '"') and (FP^ <> '''') then
      begin
        Fail(psBadAttribute);
      end;

      LQuote := FP^;
      LP := FP + 1;
      LValue := LP;
      LSpecial := False;
      while True do
      begin
        LP := ScanAttr(LP, LQuote);
        LCh := LP^;
        if (LCh = LQuote) or (LCh = #0) then
        begin
          Break;
        end;

        LSpecial := True;
        Inc(LP);
      end;

      FP := LP;
      if FP^ = #0 then
      begin
        FP := LValue;
        Fail(psBadAttribute);
      end;

      // 주의: 같은 이름의 속성이 둘이어도 둘 다 남긴다(원본 엔진과 같다). SetAttr 는 덮어쓰므로 직접 붙인다.
      if LNode.FAttrCount = LNode.FAttrCap then
      begin
        LNode.GrowAttrs;
      end;

      LNode.FAttrs[LNode.FAttrCount].Name := LNameSlice;
      if LSpecial then
      begin
        LNode.FAttrs[LNode.FAttrCount].Value := DecodeAttr(LValue, FP);
      end
      else
      begin
        LNode.FAttrs[LNode.FAttrCount].Value := MakeSlice(LValue, FP - LValue);
      end;
      Inc(LNode.FAttrCount);
      Inc(FP);
      if IsStartSymbol(FP^) then
      begin
        Fail(psBadAttribute);
      end;
    end
    else
    if FP^ = '/' then
    begin
      Inc(FP);
      if FP^ <> '>' then
      begin
        Fail(psBadStartElement);
      end;

      FCursor := FCursor.FParent;
      Inc(FP);
      Exit;
    end
    else
    if FP^ = '>' then
    begin
      Inc(FP);
      Exit;
    end
    else
    begin
      Fail(psBadStartElement);
    end;
  end;
end;

procedure TXmlParser.ParseStartTag;
var
  LNode: TXmlDomNode;
  LName: PChar;
  LCh: Char;
  LP: PChar;
begin
  LNode := FArena.NewNode(dkElement);
  FCursor.Link(LNode, nil);
  FCursor := LNode;
  LName := FP;
  LP := FP;
  while IsSymbol(LP^) do
  begin
    Inc(LP);
  end;

  FP := LP;

  LNode.FName := MakeSlice(LName, FP - LName);
  LCh := FP^;
  if LCh = #0 then
  begin
    Fail(psBadStartElement);
  end;

  Inc(FP);
  if LCh = '>' then
  begin
    Exit;
  end;

  if IsSpaceChar(LCh) then
  begin
    ParseAttributes;
  end
  else
  if LCh = '/' then
  begin
    if FP^ <> '>' then
    begin
      Fail(psBadStartElement);
    end;

    FCursor := FCursor.FParent;
    Inc(FP);
  end
  else
  begin
    Dec(FP);
    Fail(psBadStartElement);
  end;
end;

procedure TXmlParser.ParseEndTag;
var
  LName: PChar;
  LLength: Integer;
  LMark: PChar;
  I: Integer;
begin
  LMark := FP;
  if FCursor.FKind <> dkElement then
  begin
    Fail(psEndElementMismatch);
  end;

  LName := FCursor.FName.P;
  LLength := FCursor.FName.Len;
  I := 0;
  while IsSymbol(FP^) do
  begin
    if (I >= LLength) or (FP^ <> LName[I]) then
    begin
      FP := LMark;
      Fail(psEndElementMismatch);
    end;

    Inc(I);
    Inc(FP);
  end;

  if I < LLength then
  begin
    FP := LMark;
    Fail(psEndElementMismatch);
  end;

  FCursor := FCursor.FParent;
  SkipSpace;
  if FP^ <> '>' then
  begin
    Fail(psBadEndElement);
  end;

  Inc(FP);
end;

procedure TXmlParser.ParseQuestion;
begin
  // FP 는 '?' 다음. 처리 지시와 XML 선언은 읽되 트리에 남기지 않는다.
  if not IsStartSymbol(FP^) then
  begin
    Fail(psBadPI);
  end;

  while IsSymbol(FP^) do
  begin
    Inc(FP);
  end;

  if FP^ = #0 then
  begin
    Fail(psBadPI);
  end;

  while (FP^ <> #0) and not ((FP[0] = '?') and (FP[1] = '>')) do
  begin
    Inc(FP);
  end;

  if FP^ = #0 then
  begin
    Fail(psBadPI);
  end;

  Inc(FP, 2);
end;

procedure TXmlParser.ParseDoctypePrimitive;
var
  LQuote: Char;
begin
  if (FP^ = '"') or (FP^ = '''') then
  begin
    LQuote := FP^;
    Inc(FP);
    while (FP^ <> #0) and (FP^ <> LQuote) do
    begin
      Inc(FP);
    end;

    if FP^ = #0 then
    begin
      Fail(psBadDoctype);
    end;

    Inc(FP);
  end
  else
  if (FP[0] = '<') and (FP[1] = '?') then
  begin
    Inc(FP, 2);
    while (FP^ <> #0) and not ((FP[0] = '?') and (FP[1] = '>')) do
    begin
      Inc(FP);
    end;

    if FP^ = #0 then
    begin
      Fail(psBadDoctype);
    end;

    Inc(FP, 2);
  end
  else
  if (FP[0] = '<') and (FP[1] = '!') and (FP[2] = '-') and (FP[3] = '-') then
  begin
    Inc(FP, 4);
    while (FP^ <> #0) and not ((FP[0] = '-') and (FP[1] = '-') and (FP[2] = '>')) do
    begin
      Inc(FP);
    end;

    if FP^ = #0 then
    begin
      Fail(psBadDoctype);
    end;

    Inc(FP, 3);
  end
  else
  begin
    Fail(psBadDoctype);
  end;
end;

procedure TXmlParser.ParseDoctypeIgnore;
var
  LDepth: Integer;
begin
  LDepth := 0;
  Inc(FP, 3);
  while FP^ <> #0 do
  begin
    if (FP[0] = '<') and (FP[1] = '!') and (FP[2] = '[') then
    begin
      Inc(FP, 3);
      Inc(LDepth);
    end
    else
    if (FP[0] = ']') and (FP[1] = ']') and (FP[2] = '>') then
    begin
      Inc(FP, 3);
      if LDepth = 0 then
      begin
        Exit;
      end;

      Dec(LDepth);
    end
    else
    begin
      Inc(FP);
    end;
  end;

  Fail(psBadDoctype);
end;

procedure TXmlParser.ParseDoctype;
var
  LDepth: Integer;
begin
  // FP 는 '<!DOCTYPE' 의 '<'.
  LDepth := 0;
  Inc(FP, 2);
  while FP^ <> #0 do
  begin
    if (FP[0] = '<') and (FP[1] = '!') and (FP[2] <> '-') then
    begin
      if FP[2] = '[' then
      begin
        ParseDoctypeIgnore;
      end
      else
      begin
        Inc(FP, 2);
        Inc(LDepth);
      end;
    end
    else
    if (FP^ = '<') or (FP^ = '"') or (FP^ = '''') then
    begin
      ParseDoctypePrimitive;
    end
    else
    if FP^ = '>' then
    begin
      if LDepth = 0 then
      begin
        Inc(FP);
        Exit;
      end;

      Dec(LDepth);
      Inc(FP);
    end
    else
    begin
      Inc(FP);
    end;
  end;

  Fail(psBadDoctype);
end;

procedure TXmlParser.ParseExclamation;
var
  LStart: PChar;
  LNode: TXmlDomNode;
begin
  // FP 는 '!' 다음.
  if FP^ = '-' then
  begin
    Inc(FP);
    if FP^ <> '-' then
    begin
      Fail(psBadComment);
    end;

    Inc(FP);
    while (FP^ <> #0) and not ((FP[0] = '-') and (FP[1] = '-') and (FP[2] = '>')) do
    begin
      Inc(FP);
    end;

    if FP^ = #0 then
    begin
      Fail(psBadComment);
    end;

    Inc(FP, 3);
  end
  else
  if FP^ = '[' then
  begin
    if not ((FP[1] = 'C') and (FP[2] = 'D') and (FP[3] = 'A') and (FP[4] = 'T') and (FP[5] = 'A') and (FP[6] = '[')) then
    begin
      Fail(psBadCData);
    end;

    Inc(FP, 7);
    LStart := FP;
    while (FP^ <> #0) and not ((FP[0] = ']') and (FP[1] = ']') and (FP[2] = '>')) do
    begin
      Inc(FP);
    end;

    if FP^ = #0 then
    begin
      FP := LStart;
      Fail(psBadCData);
    end;

    LNode := FArena.NewNode(dkCData);
    FCursor.Link(LNode, nil);
    LNode.FValue := DecodeCData(LStart, FP);
    Inc(FP, 3);
  end
  else
  if (FP[0] = 'D') and (FP[1] = 'O') and (FP[2] = 'C') and (FP[3] = 'T') and (FP[4] = 'Y') and (FP[5] = 'P') and (FP[6] = 'E') then
  begin
    Dec(FP, 2);
    if FCursor.FParent <> nil then
    begin
      Fail(psBadDoctype);
    end;

    ParseDoctype;
  end
  else
  begin
    Fail(psUnrecognizedTag);
  end;
end;

procedure TXmlParser.Run(ADocument: TXmlDomNode; AText: PChar);
var
  LMark: PChar;
  LNode: TXmlDomNode;
  LP: PChar;
  LCh: Char;
  LSpecial: Boolean;
begin
  FArena := ADocument.FArena;
  FCursor := ADocument;
  FP := AText;
  while FP^ <> #0 do
  begin
    if FP^ = '<' then
    begin
      Inc(FP);
      if IsStartSymbol(FP^) then
      begin
        ParseStartTag;
      end
      else
      if FP^ = '/' then
      begin
        Inc(FP);
        ParseEndTag;
      end
      else
      if FP^ = '?' then
      begin
        Inc(FP);
        ParseQuestion;
      end
      else
      if FP^ = '!' then
      begin
        Inc(FP);
        ParseExclamation;
      end
      else
      begin
        Fail(psUnrecognizedTag);
      end;
    end
    else
    begin
      LMark := FP;
      LP := FP;
      LSpecial := False;
      while True do
      begin
        LP := ScanText(LP);
        LCh := LP^;
        if (LCh = '<') or (LCh = #0) then
        begin
          Break;
        end;

        LSpecial := True;
        Inc(LP);
      end;

      FP := LP;
      // 문서 노드 바로 아래의 글자(루트 앞뒤 공백 포함)는 버린다.
      if FCursor.FKind <> dkDocument then
      begin
        LNode := FArena.NewNode(dkPCData);
        FCursor.Link(LNode, nil);
        if LSpecial then
        begin
          LNode.FValue := DecodeText(LMark, FP);
        end
        else
        begin
          LNode.FValue := MakeSlice(LMark, FP - LMark);
        end;
      end;
    end;
  end;

  if FCursor <> ADocument then
  begin
    Fail(psEndElementMismatch);
  end;
end;

{$ENDREGION}

{$REGION 'Writer'}

procedure AppendSlice(ABuilder: TStringBuilder; const ASlice: TXmlSlice); inline;
begin
  ABuilder.Append(ASlice.P, 0, ASlice.Len);
end;

procedure WriteEscaped(ABuilder: TStringBuilder; AText: PChar; ALength: Integer; AAttr: Boolean);
var
  I: Integer;
  LStart: Integer;
  LCh: Char;
  LSpecial: Boolean;
begin
  LStart := 0;
  for I := 0 to ALength - 1 do
  begin
    LCh := AText[I];
    if Ord(LCh) < 32 then
    begin
      LSpecial := AAttr or not ((LCh = #9) or (LCh = #10) or (LCh = #13));
    end
    else
    begin
      LSpecial := (LCh = '&') or (LCh = '<') or (AAttr and (LCh = '"')) or (not AAttr and (LCh = '>'));
    end;

    if not LSpecial then
    begin
      Continue;
    end;

    if I > LStart then
    begin
      ABuilder.Append(AText, LStart, I - LStart);
    end;

    case LCh of
      '&':
        ABuilder.Append('&amp;');
      '<':
        ABuilder.Append('&lt;');
      '>':
        ABuilder.Append('&gt;');
      '"':
        ABuilder.Append('&quot;');
    else
      ABuilder.Append('&#');
      ABuilder.Append(Char(Ord('0') + Ord(LCh) div 10));
      ABuilder.Append(Char(Ord('0') + Ord(LCh) mod 10));
      ABuilder.Append(';');
    end;

    LStart := I + 1;
  end;

  if LStart < ALength then
  begin
    ABuilder.Append(AText, LStart, ALength - LStart);
  end;
end;

procedure WriteCData(ABuilder: TStringBuilder; const AText: string);
var
  LPos: Integer;
  LEnd: Integer;
begin
  // 본문에 ]]> 가 있으면 ]] 와 > 사이에서 섹션을 나눈다.
  LPos := 1;
  repeat
    ABuilder.Append('<![CDATA[');
    LEnd := Pos(']]>', AText, LPos);
    if LEnd = 0 then
    begin
      ABuilder.Append(AText, LPos - 1, Length(AText) - LPos + 1);
      LPos := Length(AText) + 1;
    end
    else
    begin
      ABuilder.Append(AText, LPos - 1, LEnd + 2 - LPos);
      LPos := LEnd + 2;
    end;

    ABuilder.Append(']]>');
  until LPos > Length(AText);
end;

procedure WriteComment(ABuilder: TStringBuilder; const AText: string);
var
  I: Integer;
begin
  // 본문의 -- 와 끝의 - 는 주석을 닫으므로 - 뒤에 공백을 끼운다.
  ABuilder.Append('<!--');
  for I := 1 to Length(AText) do
  begin
    ABuilder.Append(AText[I]);
    if (AText[I] = '-') and ((I = Length(AText)) or (AText[I + 1] = '-')) then
    begin
      ABuilder.Append(' ');
    end;
  end;

  ABuilder.Append('-->');
end;

procedure WriteAttributes(ABuilder: TStringBuilder; ANode: TXmlDomNode);
var
  I: Integer;
begin
  for I := 0 to ANode.FAttrCount - 1 do
  begin
    ABuilder.Append(' ');
    AppendSlice(ABuilder, ANode.FAttrs[I].Name);
    ABuilder.Append('="');
    WriteEscaped(ABuilder, ANode.FAttrs[I].Value.P, ANode.FAttrs[I].Value.Len, True);
    ABuilder.Append('"');
  end;
end;

procedure WriteSimple(ABuilder: TStringBuilder; ANode: TXmlDomNode);
begin
  case ANode.FKind of
    dkPCData:
      WriteEscaped(ABuilder, ANode.FValue.P, ANode.FValue.Len, False);
    dkCData:
      WriteCData(ABuilder, SliceStr(ANode.FValue));
    dkComment:
      WriteComment(ABuilder, SliceStr(ANode.FValue));
    dkPI:
      begin
        ABuilder.Append('<?');
        AppendSlice(ABuilder, ANode.FName);
        if ANode.FValue.Len > 0 then
        begin
          ABuilder.Append(' ');
          ABuilder.Append(SliceStr(ANode.FValue).Replace('?>', '? >'));
        end;

        ABuilder.Append('?>');
      end;
    dkDeclaration:
      begin
        ABuilder.Append('<?');
        AppendSlice(ABuilder, ANode.FName);
        WriteAttributes(ABuilder, ANode);
        ABuilder.Append('?>');
      end;
  end;
end;

/// <summary>
///   노드 하나와 하위 트리를 쓴다. 들여쓰기 판단은 pugixml 의 node_output 과 같다 —
///   글자 노드 뒤에는 줄을 바꾸지 않으므로 공백 글자 노드를 가진 문서는 읽은 모양 그대로 나간다.
/// </summary>
procedure WriteNode(ABuilder: TStringBuilder; ARoot: TXmlDomNode; AFormats: TXmlDomFormats);
const
  CNewline = 1;
  CIndent = 2;
var
  LNode: TXmlDomNode;
  LFlags: Integer;
  LDepth: Integer;
  LIndent: Boolean;
  LRaw: Boolean;
begin
  LRaw := dfRaw in AFormats;
  LIndent := (dfIndent in AFormats) and not LRaw;
  LFlags := CIndent;
  LDepth := 0;
  LNode := ARoot;
  repeat
    if LNode.FKind in [dkPCData, dkCData] then
    begin
      WriteSimple(ABuilder, LNode);
      LFlags := 0;
    end
    else
    begin
      if ((LFlags and CNewline) <> 0) and not LRaw then
      begin
        ABuilder.Append(#10);
      end;

      if ((LFlags and CIndent) <> 0) and LIndent then
      begin
        ABuilder.Append(#9, LDepth);
      end;

      if LNode.FKind = dkElement then
      begin
        LFlags := CNewline or CIndent;
        ABuilder.Append('<');
        AppendSlice(ABuilder, LNode.FName);
        WriteAttributes(ABuilder, LNode);
        if LNode.FFirstChild <> nil then
        begin
          ABuilder.Append('>');
          LNode := LNode.FFirstChild;
          Inc(LDepth);
          Continue;
        end;

        if not LRaw then
        begin
          ABuilder.Append(' ');
        end;

        ABuilder.Append('/>');
      end
      else
      if LNode.FKind = dkDocument then
      begin
        LFlags := CIndent;
        if LNode.FFirstChild <> nil then
        begin
          LNode := LNode.FFirstChild;
          Continue;
        end;
      end
      else
      begin
        WriteSimple(ABuilder, LNode);
        LFlags := CNewline or CIndent;
      end;
    end;

    while LNode <> ARoot do
    begin
      if LNode.FNext <> nil then
      begin
        LNode := LNode.FNext;
        Break;
      end;

      LNode := LNode.FParent;
      if LNode.FKind = dkElement then
      begin
        Dec(LDepth);
        if ((LFlags and CNewline) <> 0) and not LRaw then
        begin
          ABuilder.Append(#10);
        end;

        if ((LFlags and CIndent) <> 0) and LIndent then
        begin
          ABuilder.Append(#9, LDepth);
        end;

        ABuilder.Append('</');
        AppendSlice(ABuilder, LNode.FName);
        ABuilder.Append('>');
        LFlags := CNewline or CIndent;
      end;
    end;
  until LNode = ARoot;

  if ((LFlags and CNewline) <> 0) and not LRaw then
  begin
    ABuilder.Append(#10);
  end;
end;

function NormalizeFormats(AFormats: TXmlDomFormats): TXmlDomFormats;
begin
  if AFormats = [] then
  begin
    Result := [dfIndent];
  end
  else
  begin
    Result := AFormats;
  end;
end;

function XmlDomPrint(ANode: TXmlDomNode; AFormats: TXmlDomFormats): string;
var
  LBuilder: TStringBuilder;
begin
  if ANode = nil then
  begin
    Exit('');
  end;

  LBuilder := TStringBuilder.Create;
  try
    WriteNode(LBuilder, ANode, NormalizeFormats(AFormats));
    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;
end;

{$ENDREGION}

{$REGION 'TXmlDomDocument'}

constructor TXmlDomDocument.Create;
begin
  inherited Create;

  FArena := TXmlArena.Create;
  FRoot := FArena.NewNode(dkDocument);
end;

destructor TXmlDomDocument.Destroy;
begin
  FArena.Free;

  inherited;
end;

procedure TXmlDomDocument.Clear;
begin
  FArena.Free;
  FArena := TXmlArena.Create;
  FRoot := FArena.NewNode(dkDocument);
end;

function TXmlDomDocument.GetDocumentElement: TXmlDomNode;
begin
  Result := FRoot.FFirstChild;
  while (Result <> nil) and (Result.FKind <> dkElement) do
  begin
    Result := Result.FNext;
  end;
end;

function TXmlDomDocument.Parse(const AXml: string): Boolean;
var
  LParser: TXmlParser;
  LStart: PChar;
  LText: PChar;
  LStatus: TXmlParseStatus;
  LOffset: NativeInt;
begin
  // 글자 표는 초기화 구역에서 채우지만, IDE 가 디자인 패키지(dbsql)로 부르면 비어 있었다(표가 0이면 모든 태그가
  //   "태그 종류를 알 수 없음"으로 실패). 처음 쓸 때 채워도 같은 표라 다시 채울 값이 아니다.
  if GCharClass[Ord('m')] = 0 then
  begin
    InitCharClass;
  end;
  Clear;
  // 이름·값이 원문을 가리키므로 문서가 원문을 붙잡는다(복사하지 않는다).
  FArena.FSource := AXml;
  LStart := PChar(FArena.FSource);
  LText := LStart;
  if LText^ = #$FEFF then
  begin
    Inc(LText);
  end;

  LStatus := psOk;
  LOffset := 0;
  try
    LParser.Run(FRoot, LText);
    if DocumentElement = nil then
    begin
      LStatus := psNoDocumentElement;
      LOffset := Max(0, Length(AXml) - 1);
    end;
  except
    on E: EXmlParseAbort do
    begin
      LStatus := E.FStatus;
      LOffset := E.FPos - LStart;
    end;
  end;

  Result := LStatus = psOk;
  if Result then
  begin
    FLastError := '';
  end
  else
  begin
    Clear;
    FLastError := Format('Parse error at offset %d: %s', [LOffset, CParseStatusText[LStatus]]);
  end;
end;

function TXmlDomDocument.Save(AFormats: TXmlDomFormats): string;
var
  LBuilder: TStringBuilder;
  LFormats: TXmlDomFormats;
  LChild: TXmlDomNode;
  LHasDeclaration: Boolean;
begin
  LFormats := NormalizeFormats(AFormats);
  LBuilder := TStringBuilder.Create;
  try
    LHasDeclaration := False;
    LChild := FRoot.FFirstChild;
    while (LChild <> nil) and (LChild.FKind <> dkElement) do
    begin
      if LChild.FKind = dkDeclaration then
      begin
        LHasDeclaration := True;
        Break;
      end;

      LChild := LChild.FNext;
    end;

    if not (dfNoDeclaration in LFormats) and not LHasDeclaration then
    begin
      LBuilder.Append('<?xml version="1.0"?>');
      if not (dfRaw in LFormats) then
      begin
        LBuilder.Append(#10);
      end;
    end;

    WriteNode(LBuilder, FRoot, LFormats);
    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;
end;

{$ENDREGION}

{$REGION 'Bytes'}

/// <summary>
///   BOM 없는 XML 의 인코딩 — XML 1.0 부록 F 의 순서: UTF-16(첫 '&lt;' 의 바이트 모양), 그다음 선언의 encoding.
///   선언이 없거나 모르는 이름이면 nil(호출자가 UTF-8 로 읽는다). 표준 인스턴스가 아니면 호출자가 해제한다.
/// </summary>
function XmlDeclaredEncoding(const ABytes: TBytes): TEncoding;
var
  LHead: string;
  LEnd: Integer;
  LMatch: TMatch;
begin
  Result := nil;
  if (Length(ABytes) >= 2) and (ABytes[0] = Ord('<')) and (ABytes[1] = 0) then
  begin
    Exit(TEncoding.Unicode);
  end;

  if (Length(ABytes) >= 2) and (ABytes[0] = 0) and (ABytes[1] = Ord('<')) then
  begin
    Exit(TEncoding.BigEndianUnicode);
  end;

  // 선언은 ASCII 범위다 — 앞부분만 1바이트씩 읽어 encoding 값을 찾는다.
  LHead := TEncoding.ANSI.GetString(ABytes, 0, Min(Length(ABytes), 200));
  LEnd := Pos('?>', LHead);
  if not LHead.StartsWith('<?xml') or (LEnd = 0) then
  begin
    Exit;
  end;

  LMatch := TRegEx.Match(Copy(LHead, 1, LEnd), 'encoding\s*=\s*["'']([A-Za-z0-9._:-]+)["'']');
  if not LMatch.Success or SameText(LMatch.Groups[1].Value, 'UTF-8') then
  begin
    Exit;
  end;

  try
    Result := TEncoding.GetEncoding(LMatch.Groups[1].Value);
  except
    on EEncodingError do
    begin
      Result := nil;
    end;
  end;
end;

function XmlDecodeBytes(const ABytes: TBytes): string;
var
  LBomLen: Integer;
  LEnc: TEncoding;
  LOwned: TEncoding;
begin
  if Length(ABytes) = 0 then
  begin
    Exit('');
  end;

  // 주의: BOM 이 없으면 선언의 encoding 을 따른다 — 무조건 UTF-8 로 읽으면 「encoding="EUC-KR"」 문서의
  //   한글이 전부 U+FFFD 로 깨진다. BOM 판별은 System.EncodingDetect 이 한다(UTF-32 포함).
  LEnc := TEncodingDetector.DetectWithBomLength(ABytes, LBomLen);
  LOwned := nil;
  if LBomLen = 0 then
  begin
    LOwned := XmlDeclaredEncoding(ABytes);
    if TEncoding.IsStandardEncoding(LOwned) then
    begin
      LEnc := LOwned;
      LOwned := nil;
    end
    else
    if LOwned <> nil then
    begin
      LEnc := LOwned;
    end
    else
    begin
      LEnc := TEncoding.UTF8;
    end;
  end;

  try
    Result := LEnc.GetString(ABytes, LBomLen, Length(ABytes) - LBomLen);
  finally
    LOwned.Free;
  end;
end;

{$ENDREGION}

{$REGION 'XPath subset'}

function XmlStringValue(ANode: TXmlDomNode): string;
var
  LBuilder: TStringBuilder;
  LNode: TXmlDomNode;
begin
  if ANode = nil then
  begin
    Exit('');
  end;

  if ANode.FKind in [dkPCData, dkCData, dkComment, dkPI] then
  begin
    Exit(SliceStr(ANode.FValue));
  end;

  LBuilder := TStringBuilder.Create;
  try
    LNode := ANode.FFirstChild;
    while (LNode <> nil) and (LNode <> ANode) do
    begin
      if LNode.FKind in [dkPCData, dkCData] then
      begin
        AppendSlice(LBuilder, LNode.FValue);
      end;

      if LNode.FFirstChild <> nil then
      begin
        LNode := LNode.FFirstChild;
        Continue;
      end;

      while (LNode <> ANode) and (LNode.FNext = nil) do
      begin
        LNode := LNode.FParent;
      end;

      if LNode <> ANode then
      begin
        LNode := LNode.FNext;
      end;
    end;

    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;
end;

type
  TXPathTest = (xtName, xtAny, xtText, xtNode, xtSelf, xtParent, xtAttr);

  TXPathPredicate = record
    Position: Integer;
    Last: Boolean;
    AttrName: string;
    ChildName: string;
    HasValue: Boolean;
    Value: string;
  end;

  TXPathStep = record
    Descendant: Boolean;
    Test: TXPathTest;
    Name: string;
    Predicates: TArray<TXPathPredicate>;
  end;

function ParseXPath(const AExpr: string; out AAbsolute: Boolean; out ASteps: TArray<TXPathStep>): Boolean;
var
  I: Integer;
  LLen: Integer;
  LStep: TXPathStep;
  LPred: TXPathPredicate;
  LStart: Integer;
  LQuote: Char;
  LText: string;

  function ReadName: string;
  var
    LFrom: Integer;
  begin
    LFrom := I;
    while (I <= LLen) and IsSymbol(AExpr[I]) do
    begin
      Inc(I);
    end;

    Result := Copy(AExpr, LFrom, I - LFrom);
  end;

begin
  Result := False;
  ASteps := nil;
  LLen := Length(AExpr);
  I := 1;
  while (I <= LLen) and IsSpaceChar(AExpr[I]) do
  begin
    Inc(I);
  end;

  AAbsolute := (I <= LLen) and (AExpr[I] = '/');
  if (I > LLen) then
  begin
    Exit;
  end;

  if AAbsolute and ((I = LLen) or (AExpr[I + 1] <> '/')) then
  begin
    Inc(I);
    if I > LLen then
    begin
      Exit(True);
    end;
  end;

  while I <= LLen do
  begin
    LStep := Default(TXPathStep);
    if (I < LLen) and (AExpr[I] = '/') and (AExpr[I + 1] = '/') then
    begin
      LStep.Descendant := True;
      Inc(I, 2);
    end
    else
    if (AExpr[I] = '/') and (Length(ASteps) > 0) then
    begin
      Inc(I);
    end;

    if I > LLen then
    begin
      Exit;
    end;

    if AExpr[I] = '@' then
    begin
      Inc(I);
      LStep.Test := xtAttr;
      if (I <= LLen) and (AExpr[I] = '*') then
      begin
        Inc(I);
      end
      else
      begin
        LStep.Name := ReadName;
        if LStep.Name = '' then
        begin
          Exit;
        end;
      end;
    end
    else
    if AExpr[I] = '*' then
    begin
      Inc(I);
      LStep.Test := xtAny;
    end
    else
    if Copy(AExpr, I, 2) = '..' then
    begin
      Inc(I, 2);
      LStep.Test := xtParent;
    end
    else
    if AExpr[I] = '.' then
    begin
      Inc(I);
      LStep.Test := xtSelf;
    end
    else
    begin
      LStep.Name := ReadName;
      if LStep.Name = '' then
      begin
        Exit;
      end;

      if Copy(AExpr, I, 2) = '()' then
      begin
        Inc(I, 2);
        if LStep.Name = 'text' then
        begin
          LStep.Test := xtText;
        end
        else
        if LStep.Name = 'node' then
        begin
          LStep.Test := xtNode;
        end
        else
        begin
          Exit;
        end;
      end
      else
      begin
        LStep.Test := xtName;
      end;
    end;

    while (I <= LLen) and (AExpr[I] = '[') do
    begin
      Inc(I);
      LPred := Default(TXPathPredicate);
      LStart := I;
      while (I <= LLen) and CharInSet(AExpr[I], ['0'..'9']) do
      begin
        Inc(I);
      end;

      if I > LStart then
      begin
        // 주의: 넘치는 번호([99999999999])는 예외 대신 받지 않는 식으로 돌려준다.
        if not TryStrToInt(Copy(AExpr, LStart, I - LStart), LPred.Position) then
        begin
          Exit;
        end;
      end
      else
      if Copy(AExpr, I, 6) = 'last()' then
      begin
        Inc(I, 6);
        LPred.Last := True;
      end
      else
      begin
        if (I <= LLen) and (AExpr[I] = '@') then
        begin
          Inc(I);
          LPred.AttrName := ReadName;
          if LPred.AttrName = '' then
          begin
            Exit;
          end;
        end
        else
        begin
          LPred.ChildName := ReadName;
          if LPred.ChildName = '' then
          begin
            Exit;
          end;
        end;

        if (I <= LLen) and (AExpr[I] = '=') then
        begin
          Inc(I);
          if (I > LLen) or not CharInSet(AExpr[I], ['"', '''']) then
          begin
            Exit;
          end;

          LQuote := AExpr[I];
          Inc(I);
          LStart := I;
          while (I <= LLen) and (AExpr[I] <> LQuote) do
          begin
            Inc(I);
          end;

          if I > LLen then
          begin
            Exit;
          end;

          LText := Copy(AExpr, LStart, I - LStart);
          Inc(I);
          LPred.HasValue := True;
          LPred.Value := LText;
        end;
      end;

      if (I > LLen) or (AExpr[I] <> ']') then
      begin
        Exit;
      end;

      Inc(I);
      LStep.Predicates := LStep.Predicates + [LPred];
    end;

    ASteps := ASteps + [LStep];
    if (I <= LLen) and (AExpr[I] <> '/') then
    begin
      Exit;
    end;

    if (LStep.Test = xtAttr) and (I <= LLen) then
    begin
      Exit;
    end;
  end;

  Result := True;
end;

function MatchesPredicate(ANode: TXmlDomNode; const APred: TXPathPredicate): Boolean;
var
  LChild: TXmlDomNode;
begin
  if APred.AttrName <> '' then
  begin
    if ANode.AttrIndex(APred.AttrName) < 0 then
    begin
      Exit(False);
    end;

    Exit(not APred.HasValue or (ANode.GetAttr(APred.AttrName) = APred.Value));
  end;

  LChild := ANode.FFirstChild;
  while LChild <> nil do
  begin
    if (LChild.FKind = dkElement) and SliceEquals(LChild.FName, APred.ChildName) then
    begin
      if not APred.HasValue or (XmlStringValue(LChild) = APred.Value) then
      begin
        Exit(True);
      end;
    end;

    LChild := LChild.FNext;
  end;

  Result := False;
end;

function MatchesTest(ANode: TXmlDomNode; const AStep: TXPathStep): Boolean;
begin
  case AStep.Test of
    xtName:
      Result := (ANode.FKind = dkElement) and SliceEquals(ANode.FName, AStep.Name);
    xtAny:
      Result := ANode.FKind = dkElement;
    xtText:
      Result := ANode.FKind in [dkPCData, dkCData];
    xtNode:
      Result := True;
    xtAttr:
      Result := (ANode.FKind = dkElement) and ((AStep.Name = '') and (ANode.FAttrCount > 0) or (AStep.Name <> '') and (ANode.AttrIndex(AStep.Name) >= 0));
  else
    Result := False;
  end;
end;

procedure CollectCandidates(AContext: TXmlDomNode; const AStep: TXPathStep; var AOut: TArray<TXmlDomNode>);
var
  LNode: TXmlDomNode;
begin
  AOut := nil;
  if AStep.Test = xtSelf then
  begin
    AOut := [AContext];
    Exit;
  end;

  if AStep.Test = xtParent then
  begin
    if AContext.FParent <> nil then
    begin
      AOut := [AContext.FParent];
    end;

    Exit;
  end;

  if AStep.Test = xtAttr then
  begin
    if not AStep.Descendant then
    begin
      if MatchesTest(AContext, AStep) then
      begin
        AOut := [AContext];
      end;

      Exit;
    end;

    // //@a — 자신과 자손 중 그 속성을 가진 엘리먼트
    LNode := AContext;
  end
  else
  if not AStep.Descendant then
  begin
    LNode := AContext.FFirstChild;
    while LNode <> nil do
    begin
      if MatchesTest(LNode, AStep) then
      begin
        AOut := AOut + [LNode];
      end;

      LNode := LNode.FNext;
    end;

    Exit;
  end
  else
  begin
    LNode := AContext.FFirstChild;
  end;

  // 자손을 문서 순서로 훑는다.
  while (LNode <> nil) do
  begin
    if MatchesTest(LNode, AStep) then
    begin
      AOut := AOut + [LNode];
    end;

    if LNode.FFirstChild <> nil then
    begin
      LNode := LNode.FFirstChild;
      Continue;
    end;

    while (LNode <> nil) and (LNode <> AContext) and (LNode.FNext = nil) do
    begin
      LNode := LNode.FParent;
    end;

    if (LNode = nil) or (LNode = AContext) then
    begin
      Break;
    end;

    LNode := LNode.FNext;
  end;
end;

function XmlXPathSelect(AContext: TXmlDomNode; const AExpr: string): TXmlXPathResult;
var
  LAbsolute: Boolean;
  LSteps: TArray<TXPathStep>;
  LStep: TXPathStep;
  LContexts: TArray<TXmlDomNode>;
  LNext: TArray<TXmlDomNode>;
  LCandidates: TArray<TXmlDomNode>;
  LFiltered: TArray<TXmlDomNode>;
  LSeen: TDictionary<TXmlDomNode, Boolean>;
  LContext: TXmlDomNode;
  LPred: TXPathPredicate;
  LNode: TXmlDomNode;
  I: Integer;
begin
  Result := Default(TXmlXPathResult);
  if (AContext = nil) or not ParseXPath(AExpr, LAbsolute, LSteps) then
  begin
    Exit;
  end;

  Result.Valid := True;
  LContext := AContext;
  if LAbsolute then
  begin
    while LContext.FParent <> nil do
    begin
      LContext := LContext.FParent;
    end;
  end;

  LContexts := [LContext];
  LSeen := TDictionary<TXmlDomNode, Boolean>.Create;
  try
    for LStep in LSteps do
    begin
      LNext := nil;
      LSeen.Clear;
      for LContext in LContexts do
      begin
        CollectCandidates(LContext, LStep, LCandidates);
        for LPred in LStep.Predicates do
        begin
          LFiltered := nil;
          for I := 0 to High(LCandidates) do
          begin
            if LPred.Last then
            begin
              if I = High(LCandidates) then
              begin
                LFiltered := LFiltered + [LCandidates[I]];
              end;
            end
            else
            if LPred.Position > 0 then
            begin
              if I + 1 = LPred.Position then
              begin
                LFiltered := LFiltered + [LCandidates[I]];
              end;
            end
            else
            if MatchesPredicate(LCandidates[I], LPred) then
            begin
              LFiltered := LFiltered + [LCandidates[I]];
            end;
          end;

          LCandidates := LFiltered;
        end;

        for LNode in LCandidates do
        begin
          if not LSeen.ContainsKey(LNode) then
          begin
            LSeen.Add(LNode, True);
            LNext := LNext + [LNode];
          end;
        end;
      end;

      LContexts := LNext;
      if LStep.Test = xtAttr then
      begin
        Result.AttrName := LStep.Name;
      end;
    end;
  finally
    LSeen.Free;
  end;

  Result.Nodes := LContexts;
end;

{$ENDREGION}

{$REGION 'Number conversion'}

function XmlParseInt64(const AText: string): Int64;
var
  LP: PChar;
  LNegative: Boolean;
  LValue: UInt64;
  LStart: PChar;
  LDigits: Integer;
  LOverflow: Boolean;
begin
  {$Q-}
  {$R-}
  LP := PChar(AText);
  while IsSpaceChar(LP^) do
  begin
    Inc(LP);
  end;

  LNegative := LP^ = '-';
  if (LP^ = '+') or (LP^ = '-') then
  begin
    Inc(LP);
  end;

  LValue := 0;
  if (LP[0] = '0') and ((Ord(LP[1]) or $20) = Ord('x')) then
  begin
    Inc(LP, 2);
    while LP^ = '0' do
    begin
      Inc(LP);
    end;

    LStart := LP;
    while True do
    begin
      if (LP^ >= '0') and (LP^ <= '9') then
      begin
        LValue := LValue * 16 + UInt64(Ord(LP^) - Ord('0'));
      end
      else
      if CharInSet(LP^, ['a'..'f', 'A'..'F']) then
      begin
        LValue := LValue * 16 + UInt64((Ord(LP^) or $20) - Ord('a') + 10);
      end
      else
      begin
        Break;
      end;

      Inc(LP);
    end;

    LOverflow := (LP - LStart) > 16;
  end
  else
  begin
    while LP^ = '0' do
    begin
      Inc(LP);
    end;

    LStart := LP;
    while (LP^ >= '0') and (LP^ <= '9') do
    begin
      LValue := LValue * 10 + UInt64(Ord(LP^) - Ord('0'));
      Inc(LP);
    end;

    LDigits := LP - LStart;
    LOverflow := (LDigits >= 20) and not ((LDigits = 20) and ((LStart^ < '1') or ((LStart^ = '1') and ((LValue shr 63) <> 0))));
  end;

  if LNegative then
  begin
    if LOverflow or (LValue > UInt64(High(Int64)) + 1) then
    begin
      Result := Low(Int64);
    end
    else
    begin
      Result := Int64(0 - LValue);
    end;
  end
  else
  begin
    if LOverflow or (LValue > UInt64(High(Int64))) then
    begin
      Result := High(Int64);
    end
    else
    begin
      Result := Int64(LValue);
    end;
  end;
end;

type
  /// <summary>음이 아닌 큰 정수(2^32 진법, 낮은 자리부터). 실수 읽기의 정확한 비교에만 쓴다.</summary>
  TBigBinary = record
  private
    FCount: Integer;
    FLimbs: TArray<Cardinal>;

    procedure Grow(ACount: Integer);
  public
    class function Compare(const A, B: TBigBinary): Integer; static;
    procedure Init(AValue: UInt64);
    procedure MulAdd(AFactor, AAddend: Cardinal);
    procedure MulPow5(AExp: Integer);
    procedure ShiftLeft(ABits: Integer);
  end;

procedure TBigBinary.Grow(ACount: Integer);
begin
  if ACount > Length(FLimbs) then
  begin
    SetLength(FLimbs, Max(ACount, Length(FLimbs) * 2));
  end;
end;

procedure TBigBinary.Init(AValue: UInt64);
begin
  FLimbs := nil;
  Grow(4);
  FLimbs[0] := Cardinal(AValue);
  FLimbs[1] := Cardinal(AValue shr 32);
  if FLimbs[1] <> 0 then
  begin
    FCount := 2;
  end
  else
  if FLimbs[0] <> 0 then
  begin
    FCount := 1;
  end
  else
  begin
    FCount := 0;
  end;
end;

procedure TBigBinary.MulAdd(AFactor, AAddend: Cardinal);
var
  I: Integer;
  LCarry: UInt64;
  LProduct: UInt64;
begin
  LCarry := AAddend;
  for I := 0 to FCount - 1 do
  begin
    LProduct := UInt64(FLimbs[I]) * AFactor + LCarry;
    FLimbs[I] := Cardinal(LProduct);
    LCarry := LProduct shr 32;
  end;

  if LCarry <> 0 then
  begin
    Grow(FCount + 1);
    FLimbs[FCount] := Cardinal(LCarry);
    Inc(FCount);
  end;
end;

procedure TBigBinary.MulPow5(AExp: Integer);
begin
  while AExp >= 13 do
  begin
    MulAdd(1220703125, 0);
    Dec(AExp, 13);
  end;

  while AExp > 0 do
  begin
    MulAdd(5, 0);
    Dec(AExp);
  end;
end;

procedure TBigBinary.ShiftLeft(ABits: Integer);
var
  LWords: Integer;
  LBits: Integer;
  I: Integer;
begin
  if (FCount = 0) or (ABits <= 0) then
  begin
    Exit;
  end;

  LWords := ABits div 32;
  LBits := ABits mod 32;
  Grow(FCount + LWords + 1);
  FLimbs[FCount + LWords] := 0;
  if LBits = 0 then
  begin
    for I := FCount - 1 downto 0 do
    begin
      FLimbs[I + LWords] := FLimbs[I];
    end;
  end
  else
  begin
    for I := FCount - 1 downto 0 do
    begin
      FLimbs[I + LWords + 1] := FLimbs[I + LWords + 1] or (FLimbs[I] shr (32 - LBits));
      FLimbs[I + LWords] := FLimbs[I] shl LBits;
    end;
  end;

  for I := 0 to LWords - 1 do
  begin
    FLimbs[I] := 0;
  end;

  FCount := FCount + LWords + 1;
  while (FCount > 0) and (FLimbs[FCount - 1] = 0) do
  begin
    Dec(FCount);
  end;
end;

class function TBigBinary.Compare(const A, B: TBigBinary): Integer;
var
  I: Integer;
begin
  if A.FCount <> B.FCount then
  begin
    Exit(Sign(A.FCount - B.FCount));
  end;

  for I := A.FCount - 1 downto 0 do
  begin
    if A.FLimbs[I] <> B.FLimbs[I] then
    begin
      if A.FLimbs[I] > B.FLimbs[I] then
      begin
        Exit(1);
      end;

      Exit(-1);
    end;
  end;

  Result := 0;
end;

/// <summary>
///   <c>ADigits</c>×10^<c>AExp10</c> 와 <c>AOdd</c>×2^<c>AExp2</c> 를 정확히 비교한다.
/// </summary>
function CompareDecimal(const ADigits: TBigBinary; AExp10: Integer; AOdd: UInt64; AExp2: Integer): Integer;
var
  LLeft: TBigBinary;
  LRight: TBigBinary;
  LShift: Integer;
begin
  LLeft := ADigits;
  LLeft.FLimbs := Copy(ADigits.FLimbs);
  LRight.Init(AOdd);
  // 값 = 수×5^e×2^e. 5 의 거듭제곱은 지수가 양수인 쪽에 붙인다.
  if AExp10 >= 0 then
  begin
    LLeft.MulPow5(AExp10);
  end
  else
  begin
    LRight.MulPow5(-AExp10);
  end;

  LShift := Min(AExp10, AExp2);
  LLeft.ShiftLeft(AExp10 - LShift);
  LRight.ShiftLeft(AExp2 - LShift);
  Result := TBigBinary.Compare(LLeft, LRight);
end;

/// <summary>10^AExp(0~22) — 이 범위의 10 의 거듭제곱은 Double 로 정확하다.</summary>
function ExactPow10(AExp: Integer): Double;
var
  I: Integer;
begin
  Result := 1;
  for I := 1 to AExp do
  begin
    Result := Result * 10;
  end;
end;

/// <summary>
///   부호 없는 십진 실수 글자(가수[.가수][e[부호]지수])를 가장 가까운 Double 로(동률이면 짝수 쪽) 바꾼다.
/// </summary>
/// <remarks>
///   주의: RTL 의 TextToFloat 는 끝자리가 1비트 어긋나는 일이 있어 쓰지 않는다. 근삿값을 구한 뒤
///   이웃 값과의 중점을 큰 정수로 정확히 비교해 바로잡는다.
/// </remarks>
function DecimalTextToDouble(const AText: string): Double;
const
  CMaxGuessDigits = 19;
  // 가장 가까운 Double 을 가리는 데 필요한 유효 숫자는 767개다 — 그 뒤는 「0 이 아닌 무엇이 더 있다」만 남겨도
  // 중점과의 대소가 같다. 자르지 않으면 숫자 수십만 개짜리 속성값 하나가 큰 정수 연산으로 초 단위를 먹는다.
  CMaxExactDigits = 800;
var
  LDigits: string;
  LExp10: Integer;
  LExpPart: Integer;
  LExpNegative: Boolean;
  I: Integer;
  LInFraction: Boolean;
  LCh: Char;
  LBig: TBigBinary;
  LGuess: UInt64;
  LGuessExp: Integer;
  LValue: Double;
  LBits: UInt64;
  LExpBits: Integer;
  LMantissa: UInt64;
  LExp2: Integer;
  LCmp: Integer;
  LStep: Integer;
begin
  LDigits := '';
  LExp10 := 0;
  LInFraction := False;
  I := 1;
  while I <= Length(AText) do
  begin
    LCh := AText[I];
    if LCh = '.' then
    begin
      LInFraction := True;
    end
    else
    if (LCh >= '0') and (LCh <= '9') then
    begin
      if (LDigits <> '') or (LCh <> '0') then
      begin
        LDigits := LDigits + LCh;
      end;

      if LInFraction then
      begin
        Dec(LExp10);
      end;
    end
    else
    begin
      Break;
    end;

    Inc(I);
  end;

  if (I <= Length(AText)) and ((AText[I] = 'e') or (AText[I] = 'E')) then
  begin
    Inc(I);
    LExpNegative := (I <= Length(AText)) and (AText[I] = '-');
    if (I <= Length(AText)) and ((AText[I] = '+') or (AText[I] = '-')) then
    begin
      Inc(I);
    end;

    LExpPart := 0;
    while (I <= Length(AText)) and (AText[I] >= '0') and (AText[I] <= '9') do
    begin
      if LExpPart < 100000 then
      begin
        LExpPart := LExpPart * 10 + Ord(AText[I]) - Ord('0');
      end;

      Inc(I);
    end;

    if LExpNegative then
    begin
      LExp10 := LExp10 - LExpPart;
    end
    else
    begin
      LExp10 := LExp10 + LExpPart;
    end;
  end;

  // 끝의 0 은 지수로 옮긴다.
  I := Length(LDigits);
  while (I > 0) and (LDigits[I] = '0') do
  begin
    Dec(I);
    Inc(LExp10);
  end;

  LDigits := Copy(LDigits, 1, I);
  if LDigits = '' then
  begin
    Exit(0);
  end;

  if Length(LDigits) + LExp10 - 1 > 309 then
  begin
    Exit(Infinity);
  end;

  if Length(LDigits) + LExp10 - 1 < -325 then
  begin
    Exit(0);
  end;

  // 끝자리가 0 이 아니므로 잘라 낸 부분은 0 보다 크다 — 그 사실을 끝에 1 하나로 남긴다.
  if Length(LDigits) > CMaxExactDigits then
  begin
    Inc(LExp10, Length(LDigits) - CMaxExactDigits - 1);
    LDigits := Copy(LDigits, 1, CMaxExactDigits) + '1';
  end;

  // 근삿값 — 앞 19자리를 정확한 10 의 거듭제곱(1e22 이하)으로 나눠 곱한다.
  LGuess := 0;
  for I := 1 to Min(Length(LDigits), CMaxGuessDigits) do
  begin
    LGuess := LGuess * 10 + UInt64(Ord(LDigits[I]) - Ord('0'));
  end;

  LGuessExp := LExp10 + Max(0, Length(LDigits) - CMaxGuessDigits);
  LValue := LGuess;
  while LGuessExp > 0 do
  begin
    LValue := LValue * ExactPow10(Min(LGuessExp, 22));
    Dec(LGuessExp, Min(LGuessExp, 22));
  end;

  while LGuessExp < 0 do
  begin
    LValue := LValue / ExactPow10(Min(-LGuessExp, 22));
    Inc(LGuessExp, Min(-LGuessExp, 22));
  end;

  if IsInfinite(LValue) then
  begin
    LValue := MaxDouble;
  end;

  LBig.Init(0);
  for I := 1 to Length(LDigits) do
  begin
    LBig.MulAdd(10, Cardinal(Ord(LDigits[I]) - Ord('0')));
  end;

  for LStep := 1 to 4096 do
  begin
    LBits := PUInt64(@LValue)^;
    if LBits >= $7FF0000000000000 then
    begin
      Break;
    end;

    LExpBits := Integer(LBits shr 52);
    LMantissa := LBits and $000FFFFFFFFFFFFF;
    if LExpBits = 0 then
    begin
      LExp2 := -1074;
    end
    else
    begin
      LMantissa := LMantissa or (UInt64(1) shl 52);
      LExp2 := LExpBits - 1075;
    end;

    // 위 이웃과의 중점 (2m+1)·2^(e-1)
    LCmp := CompareDecimal(LBig, LExp10, 2 * LMantissa + 1, LExp2 - 1);
    if (LCmp > 0) or ((LCmp = 0) and Odd(LMantissa)) then
    begin
      Inc(LBits);
      LValue := PDouble(@LBits)^;
      Continue;
    end;

    if LBits = 0 then
    begin
      Break;
    end;

    // 아래 이웃과의 중점 — 지수가 바뀌는 자리(가수가 2^52)에서는 아래 간격이 절반이다.
    if (LExpBits > 1) and (LMantissa = UInt64(1) shl 52) then
    begin
      LCmp := CompareDecimal(LBig, LExp10, 4 * LMantissa - 1, LExp2 - 2);
    end
    else
    begin
      LCmp := CompareDecimal(LBig, LExp10, 2 * LMantissa - 1, LExp2 - 1);
    end;

    if (LCmp < 0) or ((LCmp = 0) and Odd(LMantissa)) then
    begin
      Dec(LBits);
      LValue := PDouble(@LBits)^;
      Continue;
    end;

    Break;
  end;

  Result := LValue;
end;

function XmlParseDouble(const AText: string): Double;
var
  LP: PChar;
  LStart: PChar;
  LNegative: Boolean;
  LHasDigits: Boolean;
  LText: string;
  LMantissa: Double;
  LExp: Integer;
  LExpNegative: Boolean;
  LExpValue: Integer;
  LMark: PChar;
begin
  LP := PChar(AText);
  while CharInSet(LP^, [' ', #9, #10, #11, #12, #13]) do
  begin
    Inc(LP);
  end;

  LNegative := LP^ = '-';
  if (LP^ = '+') or (LP^ = '-') then
  begin
    Inc(LP);
  end;

  if SameText(Copy(string(LP), 1, 3), 'inf') then
  begin
    Result := Infinity;
  end
  else
  if SameText(Copy(string(LP), 1, 3), 'nan') then
  begin
    Result := NaN;
  end
  else
  if (LP[0] = '0') and ((Ord(LP[1]) or $20) = Ord('x')) and CharInSet(LP[2], ['0'..'9', 'a'..'f', 'A'..'F', '.']) then
  begin
    // 16진 실수 — 0x 가수[.가수][p 지수]
    Inc(LP, 2);
    LMantissa := 0;
    LExp := 0;
    LHasDigits := False;
    while CharInSet(LP^, ['0'..'9', 'a'..'f', 'A'..'F']) do
    begin
      LMantissa := LMantissa * 16 + StrToInt('$' + LP^);
      LHasDigits := True;
      Inc(LP);
    end;

    if LP^ = '.' then
    begin
      Inc(LP);
      while CharInSet(LP^, ['0'..'9', 'a'..'f', 'A'..'F']) do
      begin
        LMantissa := LMantissa * 16 + StrToInt('$' + LP^);
        Dec(LExp, 4);
        LHasDigits := True;
        Inc(LP);
      end;
    end;

    // 지수 숫자가 없으면 p 부분은 값에 보태지 않는다.
    if LHasDigits and ((LP^ = 'p') or (LP^ = 'P')) then
    begin
      Inc(LP);
      LExpNegative := LP^ = '-';
      if (LP^ = '+') or (LP^ = '-') then
      begin
        Inc(LP);
      end;

      if (LP^ >= '0') and (LP^ <= '9') then
      begin
        LExpValue := 0;
        while (LP^ >= '0') and (LP^ <= '9') do
        begin
          if LExpValue < 100000 then
          begin
            LExpValue := LExpValue * 10 + Ord(LP^) - Ord('0');
          end;

          Inc(LP);
        end;

        if LExpNegative then
        begin
          LExp := LExp - LExpValue;
        end
        else
        begin
          LExp := LExp + LExpValue;
        end;
      end;
    end;

    Result := Ldexp(LMantissa, LExp);
  end
  else
  begin
    LStart := LP;
    LHasDigits := False;
    while (LP^ >= '0') and (LP^ <= '9') do
    begin
      LHasDigits := True;
      Inc(LP);
    end;

    if LP^ = '.' then
    begin
      Inc(LP);
      while (LP^ >= '0') and (LP^ <= '9') do
      begin
        LHasDigits := True;
        Inc(LP);
      end;
    end;

    if not LHasDigits then
    begin
      Exit(0);
    end;

    if (LP^ = 'e') or (LP^ = 'E') then
    begin
      LMark := LP;
      Inc(LP);
      if (LP^ = '+') or (LP^ = '-') then
      begin
        Inc(LP);
      end;

      if (LP^ >= '0') and (LP^ <= '9') then
      begin
        while (LP^ >= '0') and (LP^ <= '9') do
        begin
          Inc(LP);
        end;
      end
      else
      begin
        LP := LMark;
      end;
    end;

    SetString(LText, LStart, LP - LStart);
    Result := DecimalTextToDouble(LText);
  end;

  if LNegative then
  begin
    Result := -Result;
  end;
end;

type
  TBigDecimal = record
  private
    FLimbs: TArray<Cardinal>;
    FCount: Integer;
  public
    procedure Init(AValue: UInt64);
    procedure Multiply(AFactor: Cardinal);
    function ToDigits: string;
  end;

const
  CLimbBase = 1000000000;

procedure TBigDecimal.Init(AValue: UInt64);
begin
  SetLength(FLimbs, 8);
  FCount := 0;
  repeat
    FLimbs[FCount] := Cardinal(AValue mod CLimbBase);
    Inc(FCount);
    AValue := AValue div CLimbBase;
  until AValue = 0;
end;

procedure TBigDecimal.Multiply(AFactor: Cardinal);
var
  I: Integer;
  LCarry: UInt64;
  LProduct: UInt64;
begin
  LCarry := 0;
  for I := 0 to FCount - 1 do
  begin
    LProduct := UInt64(FLimbs[I]) * AFactor + LCarry;
    FLimbs[I] := Cardinal(LProduct mod CLimbBase);
    LCarry := LProduct div CLimbBase;
  end;

  while LCarry <> 0 do
  begin
    if FCount = Length(FLimbs) then
    begin
      SetLength(FLimbs, FCount * 2);
    end;

    FLimbs[FCount] := Cardinal(LCarry mod CLimbBase);
    Inc(FCount);
    LCarry := LCarry div CLimbBase;
  end;
end;

function TBigDecimal.ToDigits: string;
var
  I: Integer;
  LBuilder: TStringBuilder;
begin
  LBuilder := TStringBuilder.Create(FCount * 9);
  try
    LBuilder.Append(UIntToStr(FLimbs[FCount - 1]));
    for I := FCount - 2 downto 0 do
    begin
      LBuilder.Append(Format('%.9d', [Integer(FLimbs[I])]));
    end;

    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;
end;

function XmlFormatDouble(AValue: Double): string;
const
  CPrecision = 17;
var
  LBits: UInt64;
  LNegative: Boolean;
  LExpBits: Integer;
  LMantissa: UInt64;
  LExp2: Integer;
  LBig: TBigDecimal;
  LDigits: string;
  LExp10: Integer;
  LRoundUp: Boolean;
  LCut: Integer;
  I: Integer;
  LFrac: string;
  LSign: string;
begin
  // 주의: 이진 값을 정확한 십진으로 펼친 뒤 17자리에서 반올림한다 — RTL 의 FloatToStrF 는
  //   C 런타임의 %.17g 와 끝자리가 다를 수 있어 쓰지 않는다.
  LBits := PUInt64(@AValue)^;
  LNegative := (LBits shr 63) <> 0;
  LExpBits := Integer((LBits shr 52) and $7FF);
  LMantissa := LBits and $000FFFFFFFFFFFFF;
  if LNegative then
  begin
    LSign := '-';
  end
  else
  begin
    LSign := '';
  end;

  if LExpBits = $7FF then
  begin
    if LMantissa = 0 then
    begin
      Exit(LSign + 'inf');
    end;

    if (LMantissa and $0008000000000000) = 0 then
    begin
      Exit(LSign + 'nan(snan)');
    end;

    if LNegative and (LMantissa = $0008000000000000) then
    begin
      Exit('-nan(ind)');
    end;

    Exit(LSign + 'nan');
  end;

  if (LExpBits = 0) and (LMantissa = 0) then
  begin
    Exit(LSign + '0');
  end;

  if LExpBits = 0 then
  begin
    LExp2 := -1074;
  end
  else
  begin
    LMantissa := LMantissa or (UInt64(1) shl 52);
    LExp2 := LExpBits - 1075;
  end;

  // 값 = LMantissa * 2^LExp2 = 정수 * 10^LExp10
  LBig.Init(LMantissa);
  LExp10 := 0;
  if LExp2 >= 0 then
  begin
    while LExp2 >= 29 do
    begin
      LBig.Multiply(Cardinal(1) shl 29);
      Dec(LExp2, 29);
    end;

    if LExp2 > 0 then
    begin
      LBig.Multiply(Cardinal(1) shl LExp2);
    end;
  end
  else
  begin
    LExp10 := LExp2;
    LExp2 := -LExp2;
    while LExp2 >= 13 do
    begin
      LBig.Multiply(1220703125);
      Dec(LExp2, 13);
    end;

    for I := 1 to LExp2 do
    begin
      LBig.Multiply(5);
    end;
  end;

  LDigits := LBig.ToDigits;
  LExp10 := LExp10 + Length(LDigits) - 1;
  if Length(LDigits) > CPrecision then
  begin
    LRoundUp := LDigits[CPrecision + 1] > '5';
    if LDigits[CPrecision + 1] = '5' then
    begin
      LRoundUp := Odd(Ord(LDigits[CPrecision]));
      for I := CPrecision + 2 to Length(LDigits) do
      begin
        if LDigits[I] <> '0' then
        begin
          LRoundUp := True;
          Break;
        end;
      end;
    end;

    LDigits := Copy(LDigits, 1, CPrecision);
    if LRoundUp then
    begin
      I := CPrecision;
      while (I >= 1) and (LDigits[I] = '9') do
      begin
        LDigits[I] := '0';
        Dec(I);
      end;

      if I >= 1 then
      begin
        LDigits[I] := Char(Ord(LDigits[I]) + 1);
      end
      else
      begin
        LDigits := '1' + Copy(LDigits, 1, CPrecision - 1);
        Inc(LExp10);
      end;
    end;
  end;

  LCut := Length(LDigits);
  while (LCut > 1) and (LDigits[LCut] = '0') do
  begin
    Dec(LCut);
  end;

  LDigits := Copy(LDigits, 1, LCut);
  if (LExp10 < -4) or (LExp10 >= CPrecision) then
  begin
    Result := LSign + LDigits[1];
    if Length(LDigits) > 1 then
    begin
      Result := Result + '.' + Copy(LDigits, 2, MaxInt);
    end;

    if LExp10 < 0 then
    begin
      Result := Result + 'e-' + Format('%.2d', [-LExp10]);
    end
    else
    begin
      Result := Result + 'e+' + Format('%.2d', [LExp10]);
    end;
  end
  else
  if LExp10 < 0 then
  begin
    Result := LSign + '0.' + StringOfChar('0', -LExp10 - 1) + LDigits;
  end
  else
  begin
    if Length(LDigits) <= LExp10 + 1 then
    begin
      Result := LSign + LDigits + StringOfChar('0', LExp10 + 1 - Length(LDigits));
    end
    else
    begin
      LFrac := Copy(LDigits, LExp10 + 2, MaxInt);
      Result := LSign + Copy(LDigits, 1, LExp10 + 1) + '.' + LFrac;
    end;
  end;
end;

{$ENDREGION}

initialization
  InitCharClass;

end.
