/// <summary>
///   XML 핸들 API — 불투명 핸들 + PWideChar 버퍼로 DOM 을 다룬다.
/// </summary>
/// <remarks>
///   엔진은 순수 델파이 <c>[[System.Xml.Dom]]</c> 이다(외부 DLL 없음). 새 코드는 객체 API 인 <c>[[System.Xml]]</c> 을 쓴다.
///   주의: XPath 는 단순 경로만 받는 축소판이고(<c>XmlXPathSelect</c> 참조), XSD 검증은 늘 실패를 돌려준다.
/// </remarks>
unit System.Xml.Api;

interface

type
  /// <summary>
  ///   불투명 XML 문서 핸들
  /// </summary>
  HXmlDoc = type Pointer;
  /// <summary>
  ///   불투명 XML 노드 핸들 (경량, 소유권 없음)
  /// </summary>
  HXmlNode = type Pointer;

const

  { 결과 코드 }
  XML_OK               =  0;
  XML_ERROR             = -1;
  XML_PARSE_ERROR       = -2;
  XML_FILE_ERROR        = -3;
  XML_XPATH_ERROR       = -4;
  XML_INVALID_HANDLE    = -5;
  XML_BUFFER_TOO_SMALL  = -6;

  { 노드 타입 }
  XML_NODE_NULL         = 0;
  XML_NODE_DOCUMENT     = 1;
  XML_NODE_ELEMENT      = 2;
  XML_NODE_PCDATA       = 3;
  XML_NODE_CDATA        = 4;
  XML_NODE_COMMENT      = 5;
  XML_NODE_PI           = 6;
  XML_NODE_DECLARATION  = 7;

  { 인코딩 }
  XML_ENCODING_AUTO  = 0;
  XML_ENCODING_UTF8  = 1;
  XML_ENCODING_UTF16 = 2;

  { 포맷 플래그 }
  XML_FORMAT_INDENT  = 1;
  XML_FORMAT_RAW     = 2;
  XML_FORMAT_NO_DECL = 4;

// ================================================================
//  Lifecycle
// ================================================================

/// <summary>
///   빈 XML 문서를 생성합니다.
/// </summary>
function XML_Create: HXmlDoc;

/// <summary>
///   XML 문서를 해제합니다.
/// </summary>
procedure XML_Destroy(ADoc: HXmlDoc);

// ================================================================
//  Parse / Load
// ================================================================

/// <summary>
///   문자열에서 XML을 파싱합니다.
/// </summary>
function XML_ParseString(ADoc: HXmlDoc; AXml: PWideChar): Integer;

/// <summary>
///   파일에서 XML을 로드합니다.
/// </summary>
function XML_LoadFile(ADoc: HXmlDoc; AFilePath: PWideChar): Integer;

/// <summary>
///   마지막 파싱 에러 메시지를 가져옵니다.
/// </summary>
procedure XML_GetLastError(ADoc: HXmlDoc; ABuf: PWideChar; ABufLen: Integer);

// ================================================================
//  Save / Serialize
// ================================================================

/// <summary>
///   문서를 파일로 저장합니다.
/// </summary>
function XML_SaveFile(ADoc: HXmlDoc; AFilePath: PWideChar; AEncoding, AFlags: Integer): Integer;

/// <summary>
///   문서를 문자열 버퍼로 직렬화합니다. 필요한 버퍼 크기를 반환합니다.
/// </summary>
function XML_SaveString(ADoc: HXmlDoc; ABuf: PWideChar; ABufLen: Integer; AFlags: Integer): Integer;

// ================================================================
//  Navigation
// ================================================================

/// <summary>
///   루트 엘리먼트 노드를 반환합니다.
/// </summary>
function XML_Root(ADoc: HXmlDoc): HXmlNode;

/// <summary>
///   문서 노드를 반환합니다.
/// </summary>
function XML_DocumentNode(ADoc: HXmlDoc): HXmlNode;

/// <summary>
///   첫 번째 자식 노드.
/// </summary>
function XML_FirstChild(ANode: HXmlNode): HXmlNode;

/// <summary>
///   마지막 자식 노드.
/// </summary>
function XML_LastChild(ANode: HXmlNode): HXmlNode;

/// <summary>
///   다음 형제 노드.
/// </summary>
function XML_NextSibling(ANode: HXmlNode): HXmlNode;

/// <summary>
///   이전 형제 노드.
/// </summary>
function XML_PrevSibling(ANode: HXmlNode): HXmlNode;

/// <summary>
///   부모 노드.
/// </summary>
function XML_Parent(ANode: HXmlNode): HXmlNode;

/// <summary>
///   이름으로 자식 노드를 찾습니다.
/// </summary>
function XML_Child(ANode: HXmlNode; AName: PWideChar): HXmlNode;

/// <summary>
///   노드 타입 (XML_NODE_*).
/// </summary>
function XML_NodeType(ANode: HXmlNode): Integer;

/// <summary>
///   노드 핸들이 유효한지 확인합니다.
/// </summary>
function XML_NodeValid(ANode: HXmlNode): Integer;

// ================================================================
//  Node Properties (read)
// ================================================================

/// <summary>
///   노드 태그 이름.
/// </summary>
procedure XML_NodeName(ANode: HXmlNode; ABuf: PWideChar; ABufLen: Integer);

/// <summary>
///   노드 텍스트 내용.
/// </summary>
procedure XML_NodeText(ANode: HXmlNode; ABuf: PWideChar; ABufLen: Integer);

/// <summary>
///   내부 XML (자식 직렬화).
/// </summary>
function XML_InnerXml(ANode: HXmlNode; ABuf: PWideChar; ABufLen: Integer): Integer;

/// <summary>
///   속성 값 (이름으로).
/// </summary>
procedure XML_GetAttr(ANode: HXmlNode; AName: PWideChar; ABuf: PWideChar; ABufLen: Integer);

/// <summary>
///   속성 값 (정수).
/// </summary>
function XML_GetAttrInt(ANode: HXmlNode; AName: PWideChar): Int64;

/// <summary>
///   속성 값 (실수).
/// </summary>
function XML_GetAttrDouble(ANode: HXmlNode; AName: PWideChar): Double;

/// <summary>
///   자식 엘리먼트 수.
/// </summary>
function XML_ChildCount(ANode: HXmlNode): Integer;

/// <summary>
///   속성 수.
/// </summary>
function XML_AttrCount(ANode: HXmlNode): Integer;
/// <summary>AIndex 번째 속성의 이름(0 기반, 문서 순서). 범위를 벗어나면 빈 문자열.</summary>
procedure XML_AttrNameAt(ANode: HXmlNode; AIndex: Integer; ABuf: PWideChar;
  ABufLen: Integer);

// ================================================================
//  Node Modification
// ================================================================

/// <summary>
///   노드 텍스트를 설정합니다.
/// </summary>
function XML_SetNodeText(ANode: HXmlNode; AText: PWideChar): Integer;

/// <summary>
///   노드 이름을 변경합니다.
/// </summary>
function XML_SetNodeName(ANode: HXmlNode; AName: PWideChar): Integer;

/// <summary>
///   속성 설정 (없으면 생성).
/// </summary>
function XML_SetAttr(ANode: HXmlNode; AName, AValue: PWideChar): Integer;

/// <summary>
///   정수 속성 설정.
/// </summary>
function XML_SetAttrInt(ANode: HXmlNode; AName: PWideChar; AValue: Int64): Integer;

/// <summary>
///   실수 속성 설정.
/// </summary>
function XML_SetAttrDouble(ANode: HXmlNode; AName: PWideChar; AValue: Double): Integer;

/// <summary>
///   속성 제거.
/// </summary>
function XML_RemoveAttr(ANode: HXmlNode; AName: PWideChar): Integer;

// ================================================================
//  Tree Modification
// ================================================================

/// <summary>
///   자식 엘리먼트 추가 (맨 뒤).
/// </summary>
function XML_AppendChild(AParent: HXmlNode; AName: PWideChar): HXmlNode;

/// <summary>
///   자식 엘리먼트 추가 (맨 앞).
/// </summary>
function XML_PrependChild(AParent: HXmlNode; AName: PWideChar): HXmlNode;

/// <summary>
///   형제 뒤에 자식 엘리먼트 삽입.
/// </summary>
function XML_InsertAfter(AParent: HXmlNode; AName: PWideChar; AAfter: HXmlNode): HXmlNode;

/// <summary>
///   형제 앞에 자식 엘리먼트 삽입.
/// </summary>
function XML_InsertBefore(AParent: HXmlNode; AName: PWideChar; ABefore: HXmlNode): HXmlNode;

/// <summary>
///   자식 노드 제거.
/// </summary>
function XML_RemoveChild(AParent, AChild: HXmlNode): Integer;

/// <summary>
///   지정한 종류(XML_NODE_*)의 자식 노드를 맨 뒤에 추가.
///   element 외 종류는 본문을 XML_SetValue 로 설정.
/// </summary>
function XML_AppendChildKind(AParent: HXmlNode; AKind: Integer): HXmlNode;

/// <summary>
///   지정한 종류의 자식 노드를 형제 뒤에 삽입.
/// </summary>
function XML_InsertChildKindAfter(AParent: HXmlNode; AKind: Integer; AAfter: HXmlNode): HXmlNode;

/// <summary>
///   지정한 종류의 자식 노드를 형제 앞에 삽입.
/// </summary>
function XML_InsertChildKindBefore(AParent: HXmlNode; AKind: Integer; ABefore: HXmlNode): HXmlNode;

/// <summary>
///   노드의 raw 값(cdata/pcdata/comment/pi 본문)을 설정. element text 와 구분.
/// </summary>
function XML_SetValue(ANode: HXmlNode; AValue: PWideChar): Integer;

/// <summary>
///   노드의 raw 값(node.value(): cdata/pcdata/comment/pi 본문)을 읽음.
/// </summary>
procedure XML_NodeValueRaw(ANode: HXmlNode; ABuf: PWideChar; ABufLen: Integer);

// ================================================================
//  XPath
// ================================================================

/// <summary>
///   XPath 평가 → 첫 번째 매칭 노드.
/// </summary>
function XML_XPathNode(AContext: HXmlNode; AExpr: PWideChar): HXmlNode;

/// <summary>
///   XPath 평가 → 매칭 노드 핸들 JSON 배열. 매칭 수 반환.
/// </summary>
function XML_XPathNodes(AContext: HXmlNode; AExpr: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer;

/// <summary>
///   XPath 평가 → 문자열 결과.
/// </summary>
procedure XML_XPathString(AContext: HXmlNode; AExpr: PWideChar; ABuf: PWideChar; ABufLen: Integer);

/// <summary>
///   XPath 평가 → 수치 결과.
/// </summary>
function XML_XPathNumber(AContext: HXmlNode; AExpr: PWideChar): Double;

/// <summary>
///   XPath 평가 → 불리언 결과.
/// </summary>
function XML_XPathBool(AContext: HXmlNode; AExpr: PWideChar): Integer;

// ================================================================
//  Utility
// ================================================================

/// <summary>
///   엔진 버전 (major * 1000000 + minor * 1000 + patch).
/// </summary>
function XML_Version: Integer;

// ================================================================
//  Schema Validation (XSD)
// ================================================================

/// <summary>
///   문서를 XSD 스키마 파일로 검증. 0=valid, 음수=오류. 오류 상세는 XML_GetLastError.
/// </summary>
function XML_ValidateSchema(ADoc: HXmlDoc; AXsdPath: PWideChar): Integer;

/// <summary>
///   문서를 XSD 스키마 문자열로 검증. 0=valid, 음수=오류.
/// </summary>
function XML_ValidateSchemaString(ADoc: HXmlDoc; AXsdText: PWideChar): Integer;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.SysUtils,
  System.Xml.Dom;
{$ENDREGION}

{$REGION 'helpers'}

const
  CSchemaUnavailable = 'Schema validation is not available';

function AsDoc(ADoc: HXmlDoc): TXmlDomDocument; inline;
begin
  Result := TXmlDomDocument(ADoc);
end;

function AsNode(ANode: HXmlNode): TXmlDomNode; inline;
begin
  Result := TXmlDomNode(ANode);
end;

/// <summary>
///   버퍼에 글자를 옮긴다. 다 들어가면 널로 끝내고, 모자라면 버퍼를 끝까지 원문으로 채운다 —
///   호출자는 마지막 칸이 #0 이 아니면 잘렸다고 보고 버퍼를 키워 다시 부른다.
/// </summary>
procedure CopyOut(ABuf: PWideChar; ABufLen: Integer; const AText: string);
begin
  if (ABuf = nil) or (ABufLen <= 0) then
  begin
    Exit;
  end;

  if Length(AText) <= ABufLen - 1 then
  begin
    if AText <> '' then
    begin
      Move(PChar(AText)^, ABuf^, Length(AText) * SizeOf(Char));
    end;

    ABuf[Length(AText)] := #0;
  end
  else
  begin
    Move(PChar(AText)^, ABuf^, ABufLen * SizeOf(Char));
  end;
end;

/// <summary>크기 반환형 — 널을 포함한 필요 길이를 돌려주고, 버퍼가 충분할 때만 옮긴다.</summary>
function CopyOutSized(ABuf: PWideChar; ABufLen: Integer; const AText: string): Integer;
begin
  Result := Length(AText) + 1;
  if (ABuf <> nil) and (ABufLen >= Result) then
  begin
    CopyOut(ABuf, ABufLen, AText);
  end;
end;

function Text(AValue: PWideChar): string; inline;
begin
  Result := string(AValue);
end;

function FormatsOf(AFlags: Integer): TXmlDomFormats;
begin
  Result := [];
  if (AFlags and XML_FORMAT_INDENT) <> 0 then
  begin
    Include(Result, dfIndent);
  end;

  if (AFlags and XML_FORMAT_RAW) <> 0 then
  begin
    Include(Result, dfRaw);
  end;

  if (AFlags and XML_FORMAT_NO_DECL) <> 0 then
  begin
    Include(Result, dfNoDeclaration);
  end;
end;

function KindToApi(AKind: TXmlDomKind): Integer;
begin
  Result := Ord(AKind);
end;

function ApiToKind(AKind: Integer): TXmlDomKind;
begin
  case AKind of
    XML_NODE_ELEMENT:
      Result := dkElement;
    XML_NODE_PCDATA:
      Result := dkPCData;
    XML_NODE_CDATA:
      Result := dkCData;
    XML_NODE_COMMENT:
      Result := dkComment;
    XML_NODE_PI:
      Result := dkPI;
  else
    Result := dkNull;
  end;
end;

function SetAttrText(ANode: HXmlNode; AName: PWideChar; const AValue: string): Integer;
begin
  if AName = nil then
  begin
    Exit(XML_ERROR);
  end;

  if ANode = nil then
  begin
    Exit(XML_INVALID_HANDLE);
  end;

  if AsNode(ANode).SetAttr(Text(AName), AValue) then
  begin
    Result := XML_OK;
  end
  else
  begin
    Result := XML_ERROR;
  end;
end;

function InsertNamed(AParent: HXmlNode; AName: PWideChar; ABefore: TXmlDomNode): HXmlNode;
var
  LNode: TXmlDomNode;
begin
  if (AName = nil) or (AParent = nil) then
  begin
    Exit(nil);
  end;

  LNode := AsNode(AParent).InsertChild(dkElement, ABefore);
  if LNode <> nil then
  begin
    LNode.SetName(Text(AName));
  end;

  Result := HXmlNode(LNode);
end;

function InsertKind(AParent: HXmlNode; AKind: Integer; ABefore: TXmlDomNode): HXmlNode;
var
  LKind: TXmlDomKind;
begin
  LKind := ApiToKind(AKind);
  if (AParent = nil) or (LKind = dkNull) then
  begin
    Exit(nil);
  end;

  Result := HXmlNode(AsNode(AParent).InsertChild(LKind, ABefore));
end;

{$ENDREGION}

{$REGION 'Lifecycle / parse / save'}

function XML_Create: HXmlDoc;
begin
  Result := HXmlDoc(TXmlDomDocument.Create);
end;

procedure XML_Destroy(ADoc: HXmlDoc);
begin
  AsDoc(ADoc).Free;
end;

function XML_ParseString(ADoc: HXmlDoc; AXml: PWideChar): Integer;
begin
  if ADoc = nil then
  begin
    Exit(XML_INVALID_HANDLE);
  end;

  if AXml = nil then
  begin
    Exit(XML_ERROR);
  end;

  if AsDoc(ADoc).Parse(Text(AXml)) then
  begin
    Result := XML_OK;
  end
  else
  begin
    Result := XML_PARSE_ERROR;
  end;
end;

function XML_LoadFile(ADoc: HXmlDoc; AFilePath: PWideChar): Integer;
var
  LBytes: TBytes;
begin
  if ADoc = nil then
  begin
    Exit(XML_INVALID_HANDLE);
  end;

  if AFilePath = nil then
  begin
    Exit(XML_ERROR);
  end;

  try
    LBytes := TFile.ReadAllBytes(Text(AFilePath));
  except
    on E: Exception do
    begin
      AsDoc(ADoc).Clear;
      AsDoc(ADoc).LastError := E.Message;
      Exit(XML_FILE_ERROR);
    end;
  end;

  if AsDoc(ADoc).Parse(XmlDecodeBytes(LBytes)) then
  begin
    Result := XML_OK;
  end
  else
  begin
    Result := XML_PARSE_ERROR;
  end;
end;

procedure XML_GetLastError(ADoc: HXmlDoc; ABuf: PWideChar; ABufLen: Integer);
begin
  if ADoc = nil then
  begin
    Exit;
  end;

  CopyOut(ABuf, ABufLen, AsDoc(ADoc).LastError);
end;

function XML_SaveFile(ADoc: HXmlDoc; AFilePath: PWideChar; AEncoding, AFlags: Integer): Integer;
var
  LText: string;
  LBytes: TBytes;
begin
  if ADoc = nil then
  begin
    Exit(XML_INVALID_HANDLE);
  end;

  if AFilePath = nil then
  begin
    Exit(XML_ERROR);
  end;

  // 주의: 파일에는 BOM 을 쓰지 않는다(원본 엔진과 같다). BOM 이 필요하면 SaveToBytes 를 쓴다.
  LText := AsDoc(ADoc).Save(FormatsOf(AFlags));
  if AEncoding = XML_ENCODING_UTF16 then
  begin
    LBytes := TEncoding.Unicode.GetBytes(LText);
  end
  else
  begin
    LBytes := TEncoding.UTF8.GetBytes(LText);
  end;

  try
    TFile.WriteAllBytes(Text(AFilePath), LBytes);
    Result := XML_OK;
  except
    on E: Exception do
    begin
      AsDoc(ADoc).LastError := 'Failed to save file: ' + E.Message;
      Result := XML_FILE_ERROR;
    end;
  end;
end;

function XML_SaveString(ADoc: HXmlDoc; ABuf: PWideChar; ABufLen: Integer; AFlags: Integer): Integer;
begin
  if ADoc = nil then
  begin
    Exit(XML_INVALID_HANDLE);
  end;

  Result := CopyOutSized(ABuf, ABufLen, AsDoc(ADoc).Save(FormatsOf(AFlags)));
end;

{$ENDREGION}

{$REGION 'Navigation'}

function XML_Root(ADoc: HXmlDoc): HXmlNode;
begin
  if ADoc = nil then
  begin
    Exit(nil);
  end;

  Result := HXmlNode(AsDoc(ADoc).DocumentElement);
end;

function XML_DocumentNode(ADoc: HXmlDoc): HXmlNode;
begin
  if ADoc = nil then
  begin
    Exit(nil);
  end;

  Result := HXmlNode(AsDoc(ADoc).Root);
end;

function XML_FirstChild(ANode: HXmlNode): HXmlNode;
begin
  if ANode = nil then
  begin
    Exit(nil);
  end;

  Result := HXmlNode(AsNode(ANode).FirstChild);
end;

function XML_LastChild(ANode: HXmlNode): HXmlNode;
begin
  if ANode = nil then
  begin
    Exit(nil);
  end;

  Result := HXmlNode(AsNode(ANode).LastChild);
end;

function XML_NextSibling(ANode: HXmlNode): HXmlNode;
begin
  if ANode = nil then
  begin
    Exit(nil);
  end;

  Result := HXmlNode(AsNode(ANode).Next);
end;

function XML_PrevSibling(ANode: HXmlNode): HXmlNode;
begin
  if ANode = nil then
  begin
    Exit(nil);
  end;

  Result := HXmlNode(AsNode(ANode).Prev);
end;

function XML_Parent(ANode: HXmlNode): HXmlNode;
begin
  if ANode = nil then
  begin
    Exit(nil);
  end;

  Result := HXmlNode(AsNode(ANode).Parent);
end;

function XML_Child(ANode: HXmlNode; AName: PWideChar): HXmlNode;
begin
  if (ANode = nil) or (AName = nil) then
  begin
    Exit(nil);
  end;

  Result := HXmlNode(AsNode(ANode).Child(Text(AName)));
end;

function XML_NodeType(ANode: HXmlNode): Integer;
begin
  if ANode = nil then
  begin
    Exit(XML_NODE_NULL);
  end;

  Result := KindToApi(AsNode(ANode).Kind);
end;

function XML_NodeValid(ANode: HXmlNode): Integer;
begin
  if ANode = nil then
  begin
    Result := 0;
  end
  else
  begin
    Result := 1;
  end;
end;

{$ENDREGION}

{$REGION 'Node properties'}

procedure XML_NodeName(ANode: HXmlNode; ABuf: PWideChar; ABufLen: Integer);
begin
  if ANode = nil then
  begin
    CopyOut(ABuf, ABufLen, '');
  end
  else
  begin
    CopyOut(ABuf, ABufLen, AsNode(ANode).Name);
  end;
end;

procedure XML_NodeText(ANode: HXmlNode; ABuf: PWideChar; ABufLen: Integer);
begin
  if ANode = nil then
  begin
    CopyOut(ABuf, ABufLen, '');
  end
  else
  begin
    CopyOut(ABuf, ABufLen, AsNode(ANode).GetText);
  end;
end;

function XML_InnerXml(ANode: HXmlNode; ABuf: PWideChar; ABufLen: Integer): Integer;
var
  LBuilder: TStringBuilder;
  LChild: TXmlDomNode;
begin
  LBuilder := TStringBuilder.Create;
  try
    if ANode <> nil then
    begin
      LChild := AsNode(ANode).FirstChild;
      while LChild <> nil do
      begin
        LBuilder.Append(XmlDomPrint(LChild, [dfIndent]));
        LChild := LChild.Next;
      end;
    end;

    Result := CopyOutSized(ABuf, ABufLen, LBuilder.ToString);
  finally
    LBuilder.Free;
  end;
end;

procedure XML_GetAttr(ANode: HXmlNode; AName: PWideChar; ABuf: PWideChar; ABufLen: Integer);
begin
  if (ANode = nil) or (AName = nil) then
  begin
    CopyOut(ABuf, ABufLen, '');
  end
  else
  begin
    CopyOut(ABuf, ABufLen, AsNode(ANode).GetAttr(Text(AName)));
  end;
end;

function XML_GetAttrInt(ANode: HXmlNode; AName: PWideChar): Int64;
begin
  if (ANode = nil) or (AName = nil) or (AsNode(ANode).AttrIndex(Text(AName)) < 0) then
  begin
    Exit(0);
  end;

  Result := XmlParseInt64(AsNode(ANode).GetAttr(Text(AName)));
end;

function XML_GetAttrDouble(ANode: HXmlNode; AName: PWideChar): Double;
begin
  if (ANode = nil) or (AName = nil) or (AsNode(ANode).AttrIndex(Text(AName)) < 0) then
  begin
    Exit(0);
  end;

  Result := XmlParseDouble(AsNode(ANode).GetAttr(Text(AName)));
end;

function XML_ChildCount(ANode: HXmlNode): Integer;
begin
  if ANode = nil then
  begin
    Exit(0);
  end;

  Result := AsNode(ANode).ChildCount;
end;

function XML_AttrCount(ANode: HXmlNode): Integer;
begin
  if ANode = nil then
  begin
    Exit(0);
  end;

  Result := AsNode(ANode).AttrCount;
end;

procedure XML_AttrNameAt(ANode: HXmlNode; AIndex: Integer; ABuf: PWideChar; ABufLen: Integer);
begin
  if ANode = nil then
  begin
    CopyOut(ABuf, ABufLen, '');
  end
  else
  begin
    CopyOut(ABuf, ABufLen, AsNode(ANode).AttrNames[AIndex]);
  end;
end;

{$ENDREGION}

{$REGION 'Node modification'}

function XML_SetNodeText(ANode: HXmlNode; AText: PWideChar): Integer;
begin
  if AText = nil then
  begin
    Exit(XML_ERROR);
  end;

  if ANode = nil then
  begin
    Exit(XML_INVALID_HANDLE);
  end;

  if AsNode(ANode).SetText(Text(AText)) then
  begin
    Result := XML_OK;
  end
  else
  begin
    Result := XML_ERROR;
  end;
end;

function XML_SetNodeName(ANode: HXmlNode; AName: PWideChar): Integer;
begin
  if AName = nil then
  begin
    Exit(XML_ERROR);
  end;

  if ANode = nil then
  begin
    Exit(XML_INVALID_HANDLE);
  end;

  if AsNode(ANode).SetName(Text(AName)) then
  begin
    Result := XML_OK;
  end
  else
  begin
    Result := XML_ERROR;
  end;
end;

function XML_SetAttr(ANode: HXmlNode; AName, AValue: PWideChar): Integer;
begin
  if AValue = nil then
  begin
    Exit(XML_ERROR);
  end;

  Result := SetAttrText(ANode, AName, Text(AValue));
end;

function XML_SetAttrInt(ANode: HXmlNode; AName: PWideChar; AValue: Int64): Integer;
begin
  Result := SetAttrText(ANode, AName, IntToStr(AValue));
end;

function XML_SetAttrDouble(ANode: HXmlNode; AName: PWideChar; AValue: Double): Integer;
begin
  Result := SetAttrText(ANode, AName, XmlFormatDouble(AValue));
end;

function XML_RemoveAttr(ANode: HXmlNode; AName: PWideChar): Integer;
begin
  if AName = nil then
  begin
    Exit(XML_ERROR);
  end;

  if ANode = nil then
  begin
    Exit(XML_INVALID_HANDLE);
  end;

  if AsNode(ANode).RemoveAttr(Text(AName)) then
  begin
    Result := XML_OK;
  end
  else
  begin
    Result := XML_ERROR;
  end;
end;

{$ENDREGION}

{$REGION 'Tree modification'}

function XML_AppendChild(AParent: HXmlNode; AName: PWideChar): HXmlNode;
begin
  Result := InsertNamed(AParent, AName, nil);
end;

function XML_PrependChild(AParent: HXmlNode; AName: PWideChar): HXmlNode;
begin
  if AParent = nil then
  begin
    Exit(nil);
  end;

  Result := InsertNamed(AParent, AName, AsNode(AParent).FirstChild);
end;

function XML_InsertAfter(AParent: HXmlNode; AName: PWideChar; AAfter: HXmlNode): HXmlNode;
begin
  if (AParent = nil) or (AAfter = nil) or (AsNode(AAfter).Parent <> AsNode(AParent)) then
  begin
    Exit(nil);
  end;

  Result := InsertNamed(AParent, AName, AsNode(AAfter).Next);
end;

function XML_InsertBefore(AParent: HXmlNode; AName: PWideChar; ABefore: HXmlNode): HXmlNode;
begin
  if (AParent = nil) or (ABefore = nil) then
  begin
    Exit(nil);
  end;

  Result := InsertNamed(AParent, AName, AsNode(ABefore));
end;

function XML_RemoveChild(AParent, AChild: HXmlNode): Integer;
begin
  if (AParent = nil) or (AChild = nil) then
  begin
    Exit(XML_INVALID_HANDLE);
  end;

  if AsNode(AParent).RemoveChild(AsNode(AChild)) then
  begin
    Result := XML_OK;
  end
  else
  begin
    Result := XML_ERROR;
  end;
end;

function XML_AppendChildKind(AParent: HXmlNode; AKind: Integer): HXmlNode;
begin
  Result := InsertKind(AParent, AKind, nil);
end;

function XML_InsertChildKindAfter(AParent: HXmlNode; AKind: Integer; AAfter: HXmlNode): HXmlNode;
begin
  if (AParent = nil) or (AAfter = nil) or (AsNode(AAfter).Parent <> AsNode(AParent)) then
  begin
    Exit(nil);
  end;

  Result := InsertKind(AParent, AKind, AsNode(AAfter).Next);
end;

function XML_InsertChildKindBefore(AParent: HXmlNode; AKind: Integer; ABefore: HXmlNode): HXmlNode;
begin
  if (AParent = nil) or (ABefore = nil) then
  begin
    Exit(nil);
  end;

  Result := InsertKind(AParent, AKind, AsNode(ABefore));
end;

function XML_SetValue(ANode: HXmlNode; AValue: PWideChar): Integer;
begin
  if AValue = nil then
  begin
    Exit(XML_ERROR);
  end;

  if ANode = nil then
  begin
    Exit(XML_INVALID_HANDLE);
  end;

  if AsNode(ANode).SetValue(Text(AValue)) then
  begin
    Result := XML_OK;
  end
  else
  begin
    Result := XML_ERROR;
  end;
end;

procedure XML_NodeValueRaw(ANode: HXmlNode; ABuf: PWideChar; ABufLen: Integer);
begin
  if ANode = nil then
  begin
    CopyOut(ABuf, ABufLen, '');
  end
  else
  begin
    CopyOut(ABuf, ABufLen, AsNode(ANode).Value);
  end;
end;

{$ENDREGION}

{$REGION 'XPath'}

function XML_XPathNode(AContext: HXmlNode; AExpr: PWideChar): HXmlNode;
var
  LResult: TXmlXPathResult;
begin
  if (AContext = nil) or (AExpr = nil) then
  begin
    Exit(nil);
  end;

  LResult := XmlXPathSelect(AsNode(AContext), Text(AExpr));
  if (LResult.AttrName <> '') or (Length(LResult.Nodes) = 0) then
  begin
    Exit(nil);
  end;

  Result := HXmlNode(LResult.Nodes[0]);
end;

function XML_XPathNodes(AContext: HXmlNode; AExpr: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer;
var
  LResult: TXmlXPathResult;
  LBuilder: TStringBuilder;
  I: Integer;
begin
  if AExpr = nil then
  begin
    Exit(XML_XPATH_ERROR);
  end;

  if AContext = nil then
  begin
    Exit(XML_INVALID_HANDLE);
  end;

  LResult := XmlXPathSelect(AsNode(AContext), Text(AExpr));
  if not LResult.Valid then
  begin
    Exit(XML_XPATH_ERROR);
  end;

  // 결과는 노드 핸들의 JSON 배열이다. 속성 결과는 노드가 아니라 0 으로 둔다.
  LBuilder := TStringBuilder.Create;
  try
    LBuilder.Append('[');
    for I := 0 to High(LResult.Nodes) do
    begin
      if I > 0 then
      begin
        LBuilder.Append(',');
      end;

      if LResult.AttrName <> '' then
      begin
        LBuilder.Append('0');
      end
      else
      begin
        LBuilder.Append(UIntToStr(NativeUInt(LResult.Nodes[I])));
      end;
    end;

    LBuilder.Append(']');
    CopyOut(ABuf, ABufLen, LBuilder.ToString);
  finally
    LBuilder.Free;
  end;

  Result := Length(LResult.Nodes);
end;

function XPathStringOf(AContext: HXmlNode; AExpr: PWideChar): string;
var
  LResult: TXmlXPathResult;
begin
  if (AContext = nil) or (AExpr = nil) then
  begin
    Exit('');
  end;

  LResult := XmlXPathSelect(AsNode(AContext), Text(AExpr));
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

procedure XML_XPathString(AContext: HXmlNode; AExpr: PWideChar; ABuf: PWideChar; ABufLen: Integer);
begin
  if (AExpr = nil) or (ABuf = nil) or (ABufLen <= 0) then
  begin
    Exit;
  end;

  CopyOut(ABuf, ABufLen, XPathStringOf(AContext, AExpr));
end;

function XML_XPathNumber(AContext: HXmlNode; AExpr: PWideChar): Double;
var
  LText: string;
begin
  LText := Trim(XPathStringOf(AContext, AExpr));
  if LText = '' then
  begin
    Exit(0);
  end;

  Result := XmlParseDouble(LText);
end;

function XML_XPathBool(AContext: HXmlNode; AExpr: PWideChar): Integer;
begin
  if (AContext = nil) or (AExpr = nil) then
  begin
    Exit(0);
  end;

  if Length(XmlXPathSelect(AsNode(AContext), Text(AExpr)).Nodes) > 0 then
  begin
    Result := 1;
  end
  else
  begin
    Result := 0;
  end;
end;

{$ENDREGION}

{$REGION 'Utility / schema'}

function XML_Version: Integer;
begin
  Result := 2000000;
end;

function XML_ValidateSchema(ADoc: HXmlDoc; AXsdPath: PWideChar): Integer;
begin
  if ADoc <> nil then
  begin
    AsDoc(ADoc).LastError := CSchemaUnavailable;
  end;

  Result := XML_ERROR;
end;

function XML_ValidateSchemaString(ADoc: HXmlDoc; AXsdText: PWideChar): Integer;
begin
  if ADoc <> nil then
  begin
    AsDoc(ADoc).LastError := CSchemaUnavailable;
  end;

  Result := XML_ERROR;
end;

{$ENDREGION}

end.
