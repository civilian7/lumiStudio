/// <summary>
///   XML 문서 객체 API.
/// </summary>
/// <remarks>
///   엔진은 순수 델파이 <c>[[System.Xml.Dom]]</c> 이다(외부 DLL 없음).
///   <c>TXMLDocument</c> — 문서 수명/파싱/직렬화 담당(소유자).
///   <c>TXmlNode</c>     — 경량 레코드(소유권 없음). 탐색/속성/XPath.
///   <c>Handle</c> 은 <c>[[System.Xml.Api]]</c> 의 핸들 함수에 그대로 넘길 수 있다.
/// </remarks>
unit System.Xml;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Xml.Api,
  System.Xml.Dom;
{$ENDREGION}

resourcestring
  SXmlParseFailed = 'XML parse 실패(%d): %s';
  SXmlFileLoadFailed = 'XML 파일 로드 실패(%d): %s — %s';
  SXmlFileSaveFailed = 'XML 파일 저장 실패(%d): %s';
  SXmlSchemaUnavailable = 'XSD 스키마 검증을 지원하지 않습니다';

type
  /// <summary>XML 문서 생성, 로드, 파일 저장 및 노드 변경 실패를 알리는 예외.</summary>
  EXmlError = class(Exception);

  /// <summary>
  ///   노드 종류. <c>XML_NODE_*</c> 와 일대일.
  /// </summary>
  TXmlNodeKind = (
    xnkNull,
    xnkDocument,
    xnkElement,
    xnkPCData,
    xnkCData,
    xnkComment,
    xnkPI,
    xnkDeclaration
  );

  /// <summary>
  ///   직렬화 포맷 옵션.
  /// </summary>
  TXmlSaveOption = (
    xsoIndent,
    xsoRaw,
    xsoNoDecl
  );
  /// <summary>들여쓰기, 줄바꿈 없는 출력, XML 선언 자동 생성 생략을 조합하는 직렬화 옵션 집합.</summary>
  TXmlSaveOptions = set of TXmlSaveOption;

  /// <summary>
  ///   인코딩.
  /// </summary>
  TXmlEncoding = (xeAuto, xeUtf8, xeUtf16);

  /// <summary>
  ///   경량 노드(opaque 핸들 래퍼). 소유권 없음 — 문서 free 시 무효화.
  /// </summary>
  TXmlNode = record
  private
    FHandle: HXmlNode;

    function  GetAttrCount: Integer;
    function  GetChildCount: Integer;
    function  GetFirstChild: TXmlNode;
    function  GetInnerXml: string;
    function  GetIsValid: Boolean;
    function  GetKind: TXmlNodeKind;
    function  GetLastChild: TXmlNode;
    function  GetName: string;
    function  GetNextSibling: TXmlNode;
    function  GetParent: TXmlNode;
    function  GetPrevSibling: TXmlNode;
    function  GetText: string;
    function  InsertElement(const AName, AWhat: string; ABefore: HXmlNode): TXmlNode;
    function  InsertKind(AKind: TXmlNodeKind; const AText, AWhat: string): TXmlNode;
    procedure SetName(const AValue: string);
    procedure SetText(const AValue: string);
  public
    /// <summary>기존 노드 핸들을 소유권 없이 감싼 레코드를 반환.</summary>
    class function FromHandle(AHandle: HXmlNode): TXmlNode; static;

    /// <summary>
    ///   유효한 노드인지(<c>IsValid</c> 의 짧은 별칭).
    /// </summary>
    function IsAssigned: Boolean; inline;

    { 탐색 }
    /// <summary>
    ///   이름으로 자식 엘리먼트 찾기.
    /// </summary>
    function Child(const AName: string): TXmlNode;

    { 속성 read }
    /// <summary>지정한 이름의 속성에 비어 있지 않은 값이 있는지 확인.</summary>
    /// <remarks>주의: 값이 빈 문자열인 속성이 있어도 False 를 반환한다.</remarks>
    function HasAttr(const AName: string): Boolean;
    /// <summary>이름으로 속성 문자열을 읽고, 속성이 없으면 <c>ADefault</c> 를 반환.</summary>
    /// <remarks>주의: 속성값이 빈 문자열이어도 <c>ADefault</c> 를 반환한다.</remarks>
    function GetAttr(const AName: string; const ADefault: string = ''): string;
    /// <summary>속성값을 Int64 로 읽고, 속성이 없거나 값이 비어 있으면 <c>ADefault</c> 를 반환.</summary>
    /// <remarks>주의: 비어 있지 않은 값에서 정수를 읽을 수 없으면 0 을 반환한다.</remarks>
    function GetAttrInt(const AName: string; ADefault: Int64 = 0): Int64;
    /// <summary>속성값을 Double 로 읽고, 속성이 없거나 값이 비어 있으면 <c>ADefault</c> 를 반환.</summary>
    /// <remarks>주의: 비어 있지 않은 값에서 실수를 읽을 수 없으면 0 을 반환한다.</remarks>
    function GetAttrDouble(const AName: string; ADefault: Double = 0): Double;
    /// <summary><c>AIndex</c> 번째 속성의 이름(0 기반, 문서 순서).</summary>
    /// <param name="AIndex">0 ~ <see cref="AttrCount"/>-1.</param>
    /// <returns>속성 이름. 범위를 벗어나면 빈 문자열.</returns>
    /// <remarks>주의: 이름을 모르는 채 속성을 <b>훑어야 할 때</b> 쓴다(다른 XML DOM 을 이 위로
    ///   옮길 때 필요). 위치로 바로 읽는다.</remarks>
    function AttrNameAt(AIndex: Integer): string;

    { 속성 write }
    /// <summary>지정한 이름의 속성을 찾아 문자열 값을 설정합니다. 속성이 없으면 추가합니다.</summary>
    procedure SetAttr(const AName, AValue: string);
    /// <summary>지정한 이름의 속성에 Int64 값을 문자열로 저장합니다. 속성이 없으면 추가합니다.</summary>
    procedure SetAttrInt(const AName: string; AValue: Int64);
    /// <summary>지정한 이름의 속성에 Double 값을 문자열로 저장합니다. 속성이 없으면 추가합니다.</summary>
    procedure SetAttrDouble(const AName: string; AValue: Double);
    /// <summary>지정한 이름의 속성을 삭제합니다. 해당 속성이나 현재 노드가 없으면 그대로 둡니다.</summary>
    procedure RemoveAttr(const AName: string);

    { 트리 수정 }
    /// <summary>자식 목록의 끝에 지정한 이름의 엘리먼트를 추가하고 반환합니다.</summary>
    function AppendChild(const AName: string): TXmlNode;
    /// <summary>자식 목록의 처음에 지정한 이름의 엘리먼트를 추가하고 반환합니다.</summary>
    function PrependChild(const AName: string): TXmlNode;
    /// <summary>현재 노드의 자식 <c>ASibling</c> 바로 뒤에 새 엘리먼트를 삽입하고 반환합니다.</summary>
    function InsertAfter(const AName: string; const ASibling: TXmlNode): TXmlNode;
    /// <summary>현재 노드의 자식 <c>ASibling</c> 바로 앞에 새 엘리먼트를 삽입하고 반환합니다.</summary>
    function InsertBefore(const AName: string; const ASibling: TXmlNode): TXmlNode;
    /// <summary>지정한 직계 자식과 그 하위 트리를 삭제합니다. 두 핸들 중 하나가 nil 이면 그대로 둡니다.</summary>
    procedure RemoveChild(const AChild: TXmlNode);

    { CDATA / 노드종류 생성 }
    /// <summary>
    ///   CDATA 섹션 자식을 추가하고 본문을 설정합니다.
    ///   본문에 종료자 <c>]]&gt;</c> 가 포함되면 호출측이 여러 CDATA 로 분할해야 합니다(라이브러리는 그대로 기록).
    /// </summary>
    /// <param name="AText">CDATA 본문</param>
    /// <returns>생성된 CDATA 노드</returns>
    /// <exception cref="EXmlError">현재 노드가 null 이거나 생성 실패 시</exception>
    function AppendCData(const AText: string): TXmlNode;

    /// <summary>
    ///   주석(comment) 자식을 추가하고 본문을 설정합니다.
    /// </summary>
    /// <param name="AText">주석 본문</param>
    /// <returns>생성된 comment 노드</returns>
    /// <exception cref="EXmlError">현재 노드가 null 이거나 생성 실패 시</exception>
    function AppendComment(const AText: string): TXmlNode;

    /// <summary>
    ///   PCDATA(일반 텍스트) 자식을 추가하고 본문을 설정합니다.
    /// </summary>
    /// <param name="AText">텍스트 본문</param>
    /// <returns>생성된 pcdata 노드</returns>
    /// <exception cref="EXmlError">현재 노드가 null 이거나 생성 실패 시</exception>
    function AppendPCData(const AText: string): TXmlNode;

    /// <summary>
    ///   노드의 raw 값(cdata/pcdata/comment/pi 본문)을 설정합니다. element 의 <c>Text</c> 와 구분됩니다.
    /// </summary>
    /// <param name="AValue">설정할 raw 값</param>
    /// <exception cref="EXmlError">현재 노드가 null 이거나 설정 실패 시</exception>
    procedure SetValue(const AValue: string);

    /// <summary>
    ///   노드의 raw 값(cdata/pcdata/comment/pi 본문)을 반환합니다.
    /// </summary>
    function GetValue: string;

    { XPath (현재 노드를 컨텍스트로)
      주의: 단순 경로만 받는 축소판이다 — 받는 문법은 System.Xml.Dom 의 XmlXPathSelect 를 본다.
      받지 않는 식은 일치 없음과 같게(null 노드·빈 배열·빈 문자열·0·False) 돌아온다. }
    /// <summary>현재 노드에서 XPath 로 찾은 첫 일치 항목을 노드로 반환합니다. 일치 항목이 없거나 평가에 실패하면 null 노드를 반환합니다.</summary>
    /// <remarks>주의: 첫 일치 항목이 속성이면 null 노드를 반환합니다.</remarks>
    function XPathNode(const AExpr: string): TXmlNode;
    /// <summary>현재 노드에서 XPath 로 찾은 결과를 노드 배열로 반환합니다. 일치 항목이 없거나 평가에 실패하면 빈 배열을 반환합니다.</summary>
    /// <remarks>주의: XPath 결과에 포함된 속성은 배열에서 null 노드로 나타납니다.</remarks>
    function XPathNodes(const AExpr: string): TArray<TXmlNode>;
    /// <summary>현재 노드에서 XPath 식을 평가해 문자열로 반환합니다. 평가에 실패하면 빈 문자열을 반환합니다.</summary>
    function XPathString(const AExpr: string): string;
    /// <summary>현재 노드에서 XPath 식을 평가해 Double 값으로 반환합니다. 식의 평가에 실패하면 0 을 반환합니다.</summary>
    function XPathNumber(const AExpr: string): Double;
    /// <summary>현재 노드에서 XPath 식을 평가해 Boolean 값으로 반환합니다. 평가에 실패하면 False 를 반환합니다.</summary>
    function XPathBool(const AExpr: string): Boolean;

    /// <summary>현재 노드에 직접 붙은 XML 속성 수.</summary>
    property AttrCount: Integer read GetAttrCount;
    /// <summary>텍스트 등 모든 종류를 포함한 직계 자식 노드 수.</summary>
    property ChildCount: Integer read GetChildCount;
    /// <summary>자식 목록의 첫 노드. 자식이 없으면 null 노드.</summary>
    property FirstChild: TXmlNode read GetFirstChild;
    /// <summary>핸들 API(System.Xml.Api)에 넘길 노드 핸들. 소유권 없음.</summary>
    property Handle: HXmlNode read FHandle;
    /// <summary>직계 자식 노드와 그 하위 트리를 문서 순서로 직렬화한 XML 문자열.</summary>
    property InnerXml: string read GetInnerXml;
    /// <summary>노드 핸들이 nil 이 아닌지 확인.</summary>
    /// <remarks>주의: 삭제된 노드나 해제된 문서의 핸들도 True 를 반환할 수 있다.</remarks>
    property IsValid: Boolean read GetIsValid;
    /// <summary>현재 노드의 XML 종류. 핸들이 nil 이면 <c>xnkNull</c>.</summary>
    property Kind: TXmlNodeKind read GetKind;
    /// <summary>자식 목록의 마지막 노드. 자식이 없으면 null 노드.</summary>
    property LastChild: TXmlNode read GetLastChild;
    /// <summary>엘리먼트명 등 노드에 부여된 이름을 읽거나 변경. 이름이 없는 노드에서 읽으면 빈 문자열.</summary>
    property Name: string read GetName write SetName;
    /// <summary>같은 부모 아래에서 바로 뒤에 있는 노드. 뒤에 노드가 없으면 null 노드.</summary>
    property NextSibling: TXmlNode read GetNextSibling;
    /// <summary>현재 노드를 직접 포함하는 부모 노드. 부모가 없으면 null 노드.</summary>
    property Parent: TXmlNode read GetParent;
    /// <summary>같은 부모 아래에서 바로 앞에 있는 노드. 앞에 노드가 없으면 null 노드.</summary>
    property PrevSibling: TXmlNode read GetPrevSibling;
    /// <summary>PCDATA 또는 CDATA 노드 자체의 텍스트나 첫 직계 텍스트 자식의 값을 읽거나 변경.</summary>
    /// <remarks>엘리먼트에 텍스트 자식이 없을 때 값을 쓰면 PCDATA 자식을 추가한다.</remarks>
    property Text: string read GetText write SetText;
  end;

  /// <summary>
  ///   XML 문서 인터페이스. 참조 카운트로 수명 관리.
  /// </summary>
  IXMLDocument = interface
    ['{8A1F0F2C-3F6E-4E2C-9A1B-7B0F4C1A2D11}']
    /// <summary>최상위 노드들을 담는 문서 노드를 반환.</summary>
    function  GetDocumentNode: TXmlNode;
    /// <summary>핸들 API(System.Xml.Api)에 넘길 문서 핸들을 반환. 소유권은 문서에 있음.</summary>
    function  GetHandle: HXmlDoc;
    /// <summary>마지막 읽기 오류 메시지를 반환. 기록된 메시지가 없으면 빈 문자열.</summary>
    function  GetLastError: string;
    /// <summary>문서 노드 아래 첫 엘리먼트를 반환. 엘리먼트가 없으면 null 노드.</summary>
    function  GetRoot: TXmlNode;

    /// <summary>기존 문서를 해제하고 빈 문서를 생성. 기존 문서의 노드 핸들도 무효화.</summary>
    procedure Clear;
    /// <summary>바이트 배열에서 XML 로드. BOM 이 없으면 UTF-8 로 읽고, 배열이 비어 있으면 문서를 초기화.</summary>
    procedure LoadFromBytes(const ABytes: TBytes);
    /// <summary>지정한 파일에서 XML 로드. 파일 읽기나 파싱 실패 시 <c>EXmlError</c>.</summary>
    procedure LoadFromFile(const AFileName: string);
    /// <summary>스트림의 현재 위치부터 끝까지 XML 로드. 남은 데이터가 없으면 문서를 초기화.</summary>
    procedure LoadFromStream(AStream: TStream);
    /// <summary>문자열을 파싱해 문서에 로드. 파싱 실패 시 <c>EXmlError</c>.</summary>
    procedure LoadFromString(const AXml: string);
    /// <summary>XML 을 BOM 이 포함된 바이트 배열로 직렬화. <c>xeAuto</c> 는 UTF-8 로 취급.</summary>
    function  SaveToBytes(AEncoding: TXmlEncoding = xeUtf8; AOptions: TXmlSaveOptions = [xsoIndent]): TBytes;
    /// <summary>지정한 인코딩과 서식으로 XML 파일 저장. 실패 시 <c>EXmlError</c>.</summary>
    procedure SaveToFile(const AFileName: string; AEncoding: TXmlEncoding = xeUtf8; AOptions: TXmlSaveOptions = [xsoIndent]);
    /// <summary>스트림의 현재 위치에 BOM 을 포함한 XML 바이트를 기록. <c>xeAuto</c> 는 UTF-8 로 취급.</summary>
    procedure SaveToStream(AStream: TStream; AEncoding: TXmlEncoding = xeUtf8; AOptions: TXmlSaveOptions = [xsoIndent]);
    /// <summary>지정한 서식으로 문서를 UTF-16 문자열로 직렬화.</summary>
    function  SaveToString(AOptions: TXmlSaveOptions = [xsoIndent]): string;
    /// <summary>XSD 검증 자리. 주의: 검증기를 싣지 않아 늘 False 이고 <c>LastError</c> 에 사유를 남긴다.</summary>
    function  ValidateSchema(const AXsdPath: string): Boolean;
    /// <summary>XSD 검증 자리. 주의: 검증기를 싣지 않아 늘 False 이고 <c>LastError</c> 에 사유를 남긴다.</summary>
    function  ValidateSchemaText(const AXsdText: string): Boolean;

    /// <summary>최상위 노드들을 담는 문서 노드.</summary>
    property DocumentNode: TXmlNode read GetDocumentNode;
    /// <summary>핸들 API(System.Xml.Api)에 넘길 문서 핸들. 소유권은 문서에 있음.</summary>
    property Handle: HXmlDoc read GetHandle;
    /// <summary>마지막 읽기 오류 메시지. 기록된 메시지가 없으면 빈 문자열.</summary>
    property LastError: string read GetLastError;
    /// <summary>문서 노드 아래 첫 엘리먼트. 엘리먼트가 없으면 null 노드.</summary>
    property Root: TXmlNode read GetRoot;
  end;

  /// <summary>
  ///   XML 문서. DOM 트리 소유자. <c>IXMLDocument</c> 구현.
  /// </summary>
  TXMLDocument = class(TInterfacedObject, IXMLDocument)
  strict private
    FDoc: TXmlDomDocument;

    function GetDocumentNode: TXmlNode;
    function GetHandle: HXmlDoc;
    function GetLastError: string;
    function GetRoot: TXmlNode;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>
    ///   새 문서 인스턴스를 인터페이스로 반환(DI 친화).
    /// </summary>
    class function New: IXMLDocument; static;

    /// <summary>
    ///   모든 내용을 비우고 새 문서로 초기화.
    /// </summary>
    procedure Clear;
    /// <summary>
    ///   바이트 배열에서 XML 로드. BOM 자동 감지, 없으면 UTF-8.
    /// </summary>
    procedure LoadFromBytes(const ABytes: TBytes);
    /// <summary>
    ///   파일에서 XML 로드. 실패 시 <c>EXmlError</c>.
    /// </summary>
    procedure LoadFromFile(const AFileName: string);
    /// <summary>
    ///   스트림에서 XML 로드(현재 위치 ~ 끝). BOM 자동 감지(UTF-8/16 LE/BE), 없으면 UTF-8.
    /// </summary>
    procedure LoadFromStream(AStream: TStream);
    /// <summary>
    ///   문자열에서 XML 파싱. 실패 시 <c>EXmlError</c>(메시지 = <c>LastError</c>).
    /// </summary>
    procedure LoadFromString(const AXml: string);
    /// <summary>
    ///   바이트 배열로 직렬화(BOM 포함).
    /// </summary>
    function SaveToBytes(AEncoding: TXmlEncoding = xeUtf8; AOptions: TXmlSaveOptions = [xsoIndent]): TBytes;
    /// <summary>
    ///   파일로 저장. 실패 시 <c>EXmlError</c>.
    /// </summary>
    procedure SaveToFile(const AFileName: string; AEncoding: TXmlEncoding = xeUtf8; AOptions: TXmlSaveOptions = [xsoIndent]);
    /// <summary>
    ///   스트림으로 직렬화. <c>AEncoding=xeUtf8/Utf16</c>(BOM 포함), <c>xeAuto</c>는 UTF-8 로 취급.
    /// </summary>
    procedure SaveToStream(AStream: TStream; AEncoding: TXmlEncoding = xeUtf8; AOptions: TXmlSaveOptions = [xsoIndent]);
    /// <summary>
    ///   문자열로 직렬화(인메모리 UTF-16).
    /// </summary>
    function SaveToString(AOptions: TXmlSaveOptions = [xsoIndent]): string;

    /// <summary>XSD 검증 자리. 주의: 검증기를 싣지 않아 늘 False 이고 <c>LastError</c> 에 사유를 남긴다.</summary>
    /// <param name="AXsdPath">XSD 스키마 파일 경로</param>
    function ValidateSchema(const AXsdPath: string): Boolean;
    /// <summary>XSD 검증 자리. 주의: 검증기를 싣지 않아 늘 False 이고 <c>LastError</c> 에 사유를 남긴다.</summary>
    /// <param name="AXsdText">XSD 스키마 텍스트</param>
    function ValidateSchemaText(const AXsdText: string): Boolean;

    /// <summary>
    ///   XML 엔진 버전 ('M.m.p').
    /// </summary>
    class function Version: string; static;

    /// <summary>최상위 노드들을 담는 문서 노드.</summary>
    property DocumentNode: TXmlNode read GetDocumentNode;
    /// <summary>핸들 API(System.Xml.Api)에 넘길 문서 핸들. 소유권은 문서에 있음.</summary>
    property Handle: HXmlDoc read GetHandle;
    /// <summary>마지막 읽기 오류 메시지. 기록된 메시지가 없으면 빈 문자열.</summary>
    property LastError: string read GetLastError;
    /// <summary>문서 노드 아래 첫 엘리먼트. 엘리먼트가 없으면 null 노드.</summary>
    property Root: TXmlNode read GetRoot;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.Lang;
{$ENDREGION}

{$REGION 'helpers'}

function DomOf(AHandle: HXmlNode): TXmlDomNode; inline;
begin
  Result := TXmlDomNode(AHandle);
end;

function FormatsOf(AOptions: TXmlSaveOptions): TXmlDomFormats;
begin
  Result := [];
  if xsoIndent in AOptions then
  begin
    Include(Result, dfIndent);
  end;

  if xsoRaw in AOptions then
  begin
    Include(Result, dfRaw);
  end;

  if xsoNoDecl in AOptions then
  begin
    Include(Result, dfNoDeclaration);
  end;
end;

{$ENDREGION}

{$REGION 'TXmlNode'}

class function TXmlNode.FromHandle(AHandle: HXmlNode): TXmlNode;
begin
  Result.FHandle := AHandle;
end;

function TXmlNode.IsAssigned: Boolean;
begin
  Result := GetIsValid;
end;

function TXmlNode.GetIsValid: Boolean;
begin
  Result := FHandle <> nil;
end;

function TXmlNode.GetKind: TXmlNodeKind;
begin
  if FHandle = nil then
  begin
    Exit(xnkNull);
  end;

  // TXmlDomKind 와 TXmlNodeKind 는 순서가 같다.
  Result := TXmlNodeKind(Ord(DomOf(FHandle).Kind));
end;

function TXmlNode.GetChildCount: Integer;
begin
  if FHandle = nil then
  begin
    Exit(0);
  end;

  Result := DomOf(FHandle).ChildCount;
end;

function TXmlNode.GetAttrCount: Integer;
begin
  if FHandle = nil then
  begin
    Exit(0);
  end;

  Result := DomOf(FHandle).AttrCount;
end;

function TXmlNode.AttrNameAt(AIndex: Integer): string;
begin
  if FHandle = nil then
  begin
    Exit('');
  end;

  Result := DomOf(FHandle).AttrNames[AIndex];
end;

function TXmlNode.GetName: string;
begin
  if FHandle = nil then
  begin
    Exit('');
  end;

  Result := DomOf(FHandle).Name;
end;

function TXmlNode.GetText: string;
begin
  if FHandle = nil then
  begin
    Exit('');
  end;

  Result := DomOf(FHandle).GetText;
end;

function TXmlNode.GetInnerXml: string;
var
  LBuilder: TStringBuilder;
  LChild: TXmlDomNode;
begin
  if FHandle = nil then
  begin
    Exit('');
  end;

  LBuilder := TStringBuilder.Create;
  try
    LChild := DomOf(FHandle).FirstChild;
    while LChild <> nil do
    begin
      LBuilder.Append(XmlDomPrint(LChild, [dfIndent]));
      LChild := LChild.Next;
    end;

    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;
end;

procedure TXmlNode.SetName(const AValue: string);
begin
  if FHandle = nil then
  begin
    raise EXmlError.Create('SetName: null node');
  end;

  if not DomOf(FHandle).SetName(XmlCutAtNul(AValue)) then
  begin
    raise EXmlError.CreateFmt('SetName(%s) failed', [AValue]);
  end;
end;

procedure TXmlNode.SetText(const AValue: string);
begin
  if FHandle = nil then
  begin
    raise EXmlError.Create('SetText: null node');
  end;

  if not DomOf(FHandle).SetText(XmlCutAtNul(AValue)) then
  begin
    raise EXmlError.Create('SetText failed');
  end;
end;

function TXmlNode.GetParent: TXmlNode;
begin
  if FHandle = nil then
  begin
    Result.FHandle := nil;
  end
  else
  begin
    Result.FHandle := HXmlNode(DomOf(FHandle).Parent);
  end;
end;

function TXmlNode.GetFirstChild: TXmlNode;
begin
  if FHandle = nil then
  begin
    Result.FHandle := nil;
  end
  else
  begin
    Result.FHandle := HXmlNode(DomOf(FHandle).FirstChild);
  end;
end;

function TXmlNode.GetLastChild: TXmlNode;
begin
  if FHandle = nil then
  begin
    Result.FHandle := nil;
  end
  else
  begin
    Result.FHandle := HXmlNode(DomOf(FHandle).LastChild);
  end;
end;

function TXmlNode.GetNextSibling: TXmlNode;
begin
  if FHandle = nil then
  begin
    Result.FHandle := nil;
  end
  else
  begin
    Result.FHandle := HXmlNode(DomOf(FHandle).Next);
  end;
end;

function TXmlNode.GetPrevSibling: TXmlNode;
begin
  if FHandle = nil then
  begin
    Result.FHandle := nil;
  end
  else
  begin
    Result.FHandle := HXmlNode(DomOf(FHandle).Prev);
  end;
end;

function TXmlNode.Child(const AName: string): TXmlNode;
begin
  if FHandle = nil then
  begin
    Result.FHandle := nil;
  end
  else
  begin
    Result.FHandle := HXmlNode(DomOf(FHandle).Child(XmlCutAtNul(AName)));
  end;
end;

function TXmlNode.HasAttr(const AName: string): Boolean;
begin
  Result := GetAttr(AName) <> '';
end;

function TXmlNode.GetAttr(const AName, ADefault: string): string;
begin
  if FHandle = nil then
  begin
    Exit(ADefault);
  end;

  Result := DomOf(FHandle).GetAttr(XmlCutAtNul(AName));
  if Result = '' then
  begin
    Result := ADefault;
  end;
end;

function TXmlNode.GetAttrInt(const AName: string; ADefault: Int64): Int64;
begin
  if not HasAttr(AName) then
  begin
    Exit(ADefault);
  end;

  Result := XmlParseInt64(GetAttr(AName));
end;

function TXmlNode.GetAttrDouble(const AName: string; ADefault: Double): Double;
begin
  if not HasAttr(AName) then
  begin
    Exit(ADefault);
  end;

  Result := XmlParseDouble(GetAttr(AName));
end;

procedure TXmlNode.SetAttr(const AName, AValue: string);
begin
  if FHandle = nil then
  begin
    raise EXmlError.Create('SetAttr: null node');
  end;

  if not DomOf(FHandle).SetAttr(XmlCutAtNul(AName), XmlCutAtNul(AValue)) then
  begin
    raise EXmlError.CreateFmt('SetAttr(%s) failed', [AName]);
  end;
end;

procedure TXmlNode.SetAttrInt(const AName: string; AValue: Int64);
begin
  if FHandle = nil then
  begin
    raise EXmlError.Create('SetAttrInt: null node');
  end;

  if not DomOf(FHandle).SetAttr(XmlCutAtNul(AName), IntToStr(AValue)) then
  begin
    raise EXmlError.CreateFmt('SetAttrInt(%s) failed', [AName]);
  end;
end;

procedure TXmlNode.SetAttrDouble(const AName: string; AValue: Double);
begin
  if FHandle = nil then
  begin
    raise EXmlError.Create('SetAttrDouble: null node');
  end;

  if not DomOf(FHandle).SetAttr(XmlCutAtNul(AName), XmlFormatDouble(AValue)) then
  begin
    raise EXmlError.CreateFmt('SetAttrDouble(%s) failed', [AName]);
  end;
end;

procedure TXmlNode.RemoveAttr(const AName: string);
begin
  if FHandle = nil then
  begin
    Exit;
  end;

  DomOf(FHandle).RemoveAttr(XmlCutAtNul(AName));
end;

function TXmlNode.InsertElement(const AName, AWhat: string; ABefore: HXmlNode): TXmlNode;
var
  LNode: TXmlDomNode;
begin
  if FHandle = nil then
  begin
    raise EXmlError.CreateFmt('%s: null parent', [AWhat]);
  end;

  LNode := DomOf(FHandle).InsertChild(dkElement, DomOf(ABefore));
  if LNode = nil then
  begin
    raise EXmlError.CreateFmt('%s(%s) failed', [AWhat, AName]);
  end;

  LNode.SetName(XmlCutAtNul(AName));
  Result.FHandle := HXmlNode(LNode);
end;

function TXmlNode.InsertKind(AKind: TXmlNodeKind; const AText, AWhat: string): TXmlNode;
var
  LNode: TXmlDomNode;
begin
  if FHandle = nil then
  begin
    raise EXmlError.CreateFmt('%s: null parent', [AWhat]);
  end;

  LNode := DomOf(FHandle).InsertChild(TXmlDomKind(Ord(AKind)), nil);
  if LNode = nil then
  begin
    raise EXmlError.CreateFmt('%s failed', [AWhat]);
  end;

  Result.FHandle := HXmlNode(LNode);
  Result.SetValue(AText);
end;

function TXmlNode.AppendChild(const AName: string): TXmlNode;
begin
  Result := InsertElement(AName, 'AppendChild', nil);
end;

function TXmlNode.PrependChild(const AName: string): TXmlNode;
begin
  if FHandle = nil then
  begin
    raise EXmlError.Create('PrependChild: null parent');
  end;

  Result := InsertElement(AName, 'PrependChild', HXmlNode(DomOf(FHandle).FirstChild));
end;

function TXmlNode.InsertAfter(const AName: string; const ASibling: TXmlNode): TXmlNode;
begin
  if (FHandle <> nil) and ((ASibling.FHandle = nil) or (DomOf(ASibling.FHandle).Parent <> DomOf(FHandle))) then
  begin
    raise EXmlError.CreateFmt('InsertAfter(%s) failed', [AName]);
  end;

  if FHandle = nil then
  begin
    Result := InsertElement(AName, 'InsertAfter', nil);
  end
  else
  begin
    Result := InsertElement(AName, 'InsertAfter', HXmlNode(DomOf(ASibling.FHandle).Next));
  end;
end;

function TXmlNode.InsertBefore(const AName: string; const ASibling: TXmlNode): TXmlNode;
begin
  if (FHandle <> nil) and (ASibling.FHandle = nil) then
  begin
    raise EXmlError.CreateFmt('InsertBefore(%s) failed', [AName]);
  end;

  Result := InsertElement(AName, 'InsertBefore', ASibling.FHandle);
end;

procedure TXmlNode.RemoveChild(const AChild: TXmlNode);
begin
  if (FHandle = nil) or (AChild.FHandle = nil) then
  begin
    Exit;
  end;

  if not DomOf(FHandle).RemoveChild(DomOf(AChild.FHandle)) then
  begin
    raise EXmlError.Create('RemoveChild failed');
  end;
end;

function TXmlNode.AppendCData(const AText: string): TXmlNode;
begin
  Result := InsertKind(xnkCData, AText, 'AppendCData');
end;

function TXmlNode.AppendComment(const AText: string): TXmlNode;
begin
  Result := InsertKind(xnkComment, AText, 'AppendComment');
end;

function TXmlNode.AppendPCData(const AText: string): TXmlNode;
begin
  Result := InsertKind(xnkPCData, AText, 'AppendPCData');
end;

procedure TXmlNode.SetValue(const AValue: string);
begin
  if FHandle = nil then
  begin
    raise EXmlError.Create('SetValue: null node');
  end;

  if not DomOf(FHandle).SetValue(XmlCutAtNul(AValue)) then
  begin
    raise EXmlError.Create('SetValue failed');
  end;
end;

function TXmlNode.GetValue: string;
begin
  if FHandle = nil then
  begin
    Exit('');
  end;

  Result := DomOf(FHandle).Value;
end;

function TXmlNode.XPathNode(const AExpr: string): TXmlNode;
var
  LResult: TXmlXPathResult;
begin
  Result.FHandle := nil;
  if FHandle = nil then
  begin
    Exit;
  end;

  LResult := XmlXPathSelect(DomOf(FHandle), AExpr);
  if (LResult.AttrName = '') and (Length(LResult.Nodes) > 0) then
  begin
    Result.FHandle := HXmlNode(LResult.Nodes[0]);
  end;
end;

function TXmlNode.XPathNodes(const AExpr: string): TArray<TXmlNode>;
var
  LResult: TXmlXPathResult;
  I: Integer;
begin
  Result := nil;
  if FHandle = nil then
  begin
    Exit;
  end;

  LResult := XmlXPathSelect(DomOf(FHandle), AExpr);
  SetLength(Result, Length(LResult.Nodes));
  for I := 0 to High(LResult.Nodes) do
  begin
    if LResult.AttrName = '' then
    begin
      Result[I].FHandle := HXmlNode(LResult.Nodes[I]);
    end
    else
    begin
      Result[I].FHandle := nil;
    end;
  end;
end;

function TXmlNode.XPathString(const AExpr: string): string;
var
  LResult: TXmlXPathResult;
begin
  if FHandle = nil then
  begin
    Exit('');
  end;

  LResult := XmlXPathSelect(DomOf(FHandle), AExpr);
  if Length(LResult.Nodes) = 0 then
  begin
    Exit('');
  end;

  if LResult.AttrName <> '' then
  begin
    Result := LResult.Nodes[0].GetAttr(LResult.AttrName);
  end
  else
  begin
    Result := XmlStringValue(LResult.Nodes[0]);
  end;
end;

function TXmlNode.XPathNumber(const AExpr: string): Double;
var
  LText: string;
begin
  LText := Trim(XPathString(AExpr));
  if LText = '' then
  begin
    Exit(0);
  end;

  Result := XmlParseDouble(LText);
end;

function TXmlNode.XPathBool(const AExpr: string): Boolean;
begin
  if FHandle = nil then
  begin
    Exit(False);
  end;

  Result := Length(XmlXPathSelect(DomOf(FHandle), AExpr).Nodes) > 0;
end;

{$ENDREGION}

{$REGION 'TXMLDocument'}

constructor TXMLDocument.Create;
begin
  inherited Create;

  FDoc := TXmlDomDocument.Create;
end;

class function TXMLDocument.New: IXMLDocument;
begin
  Result := TXMLDocument.Create;
end;

destructor TXMLDocument.Destroy;
begin
  FDoc.Free;

  inherited;
end;

function TXMLDocument.GetHandle: HXmlDoc;
begin
  Result := HXmlDoc(FDoc);
end;

procedure TXMLDocument.Clear;
begin
  FDoc.Clear;
  FDoc.LastError := '';
end;

function TXMLDocument.GetLastError: string;
begin
  Result := FDoc.LastError;
end;

procedure TXMLDocument.LoadFromString(const AXml: string);
begin
  if not FDoc.Parse(AXml) then
  begin
    raise EXmlError.Create(SRes(@SXmlParseFailed, [XML_PARSE_ERROR, FDoc.LastError]));
  end;
end;

procedure TXMLDocument.LoadFromBytes(const ABytes: TBytes);
begin
  if Length(ABytes) = 0 then
  begin
    Clear;
    Exit;
  end;

  LoadFromString(XmlDecodeBytes(ABytes));
end;

procedure TXMLDocument.LoadFromStream(AStream: TStream);
var
  LBytes: TBytes;
  LSize: Int64;
begin
  LSize := AStream.Size - AStream.Position;
  if LSize <= 0 then
  begin
    Clear;
    Exit;
  end;

  SetLength(LBytes, LSize);
  AStream.ReadBuffer(LBytes[0], LSize);
  LoadFromBytes(LBytes);
end;

procedure TXMLDocument.LoadFromFile(const AFileName: string);
var
  LBytes: TBytes;
begin
  try
    LBytes := TFile.ReadAllBytes(AFileName);
  except
    on E: Exception do
    begin
      FDoc.Clear;
      FDoc.LastError := E.Message;
      raise EXmlError.Create(SRes(@SXmlFileLoadFailed, [XML_FILE_ERROR, AFileName, E.Message]));
    end;
  end;

  if not FDoc.Parse(XmlDecodeBytes(LBytes)) then
  begin
    raise EXmlError.Create(SRes(@SXmlFileLoadFailed, [XML_PARSE_ERROR, AFileName, FDoc.LastError]));
  end;
end;

procedure TXMLDocument.SaveToFile(const AFileName: string; AEncoding: TXmlEncoding; AOptions: TXmlSaveOptions);
var
  LText: string;
  LBytes: TBytes;
begin
  // 주의: 파일에는 BOM 을 쓰지 않는다. SaveToBytes·SaveToStream 은 BOM 을 붙인다.
  LText := SaveToString(AOptions);
  if AEncoding = xeUtf16 then
  begin
    LBytes := TEncoding.Unicode.GetBytes(LText);
  end
  else
  begin
    LBytes := TEncoding.UTF8.GetBytes(LText);
  end;

  try
    TFile.WriteAllBytes(AFileName, LBytes);
  except
    on E: Exception do
    begin
      raise EXmlError.Create(SRes(@SXmlFileSaveFailed, [XML_FILE_ERROR, AFileName]));
    end;
  end;
end;

function TXMLDocument.SaveToString(AOptions: TXmlSaveOptions): string;
begin
  Result := FDoc.Save(FormatsOf(AOptions));
end;

function TXMLDocument.SaveToBytes(AEncoding: TXmlEncoding; AOptions: TXmlSaveOptions): TBytes;
var
  LText: string;
  LEnc: TEncoding;
  LBom: TBytes;
  LBody: TBytes;
begin
  LText := SaveToString(AOptions);
  if AEncoding = xeUtf16 then
  begin
    LEnc := TEncoding.Unicode;
  end
  else
  begin
    LEnc := TEncoding.UTF8;
  end;

  LBom := LEnc.GetPreamble;
  LBody := LEnc.GetBytes(LText);
  SetLength(Result, Length(LBom) + Length(LBody));
  if Length(LBom) > 0 then
  begin
    Move(LBom[0], Result[0], Length(LBom));
  end;

  if Length(LBody) > 0 then
  begin
    Move(LBody[0], Result[Length(LBom)], Length(LBody));
  end;
end;

procedure TXMLDocument.SaveToStream(AStream: TStream; AEncoding: TXmlEncoding; AOptions: TXmlSaveOptions);
var
  LBytes: TBytes;
begin
  LBytes := SaveToBytes(AEncoding, AOptions);
  if Length(LBytes) > 0 then
  begin
    AStream.WriteBuffer(LBytes[0], Length(LBytes));
  end;
end;

function TXMLDocument.GetRoot: TXmlNode;
begin
  Result.FHandle := HXmlNode(FDoc.DocumentElement);
end;

function TXMLDocument.GetDocumentNode: TXmlNode;
begin
  Result.FHandle := HXmlNode(FDoc.Root);
end;

function TXMLDocument.ValidateSchema(const AXsdPath: string): Boolean;
begin
  FDoc.LastError := SRes(@SXmlSchemaUnavailable);
  Result := False;
end;

function TXMLDocument.ValidateSchemaText(const AXsdText: string): Boolean;
begin
  FDoc.LastError := SRes(@SXmlSchemaUnavailable);
  Result := False;
end;

class function TXMLDocument.Version: string;
begin
  Result := '2.0.0';
end;

{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  XmlResStrings: array[0..3] of TResStringItem;

initialization
  XmlResStrings[0].Res := @SXmlParseFailed; XmlResStrings[0].Name := 'SXmlParseFailed';
  XmlResStrings[1].Res := @SXmlFileLoadFailed; XmlResStrings[1].Name := 'SXmlFileLoadFailed';
  XmlResStrings[2].Res := @SXmlFileSaveFailed; XmlResStrings[2].Name := 'SXmlFileSaveFailed';
  XmlResStrings[3].Res := @SXmlSchemaUnavailable; XmlResStrings[3].Name := 'SXmlSchemaUnavailable';
  RegisterLangStrings('System.Xml', XmlResStrings);

finalization
  UnregisterLangStrings(XmlResStrings);

end.
