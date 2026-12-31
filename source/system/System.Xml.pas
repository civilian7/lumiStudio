/// <summary>
///   XML document object API.
/// </summary>
/// <remarks>
///   The engine is pure Delphi <c>[[System.Xml.Dom]]</c> (no external DLL).
///   <c>TXMLDocument</c>: handles document lifetime, parsing and serialization (the owner).
///   <c>TXmlNode</c>: a lightweight record (no ownership). Navigation, attributes, XPath.
///   <c>Handle</c> can be passed as it is to the handle functions of <c>[[System.Xml.Api]]</c>.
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
  /// <summary>Exception that reports failure to create, load or save an XML document to a file, or to change a
/// node.</summary>
  EXmlError = class(Exception);

  /// <summary>
  ///   Node kind. One-to-one with <c>XML_NODE_*</c>.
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
  ///   Serialization format option.
  /// </summary>
  TXmlSaveOption = (
    xsoIndent,
    xsoRaw,
    xsoNoDecl
  );
  /// <summary>Set of serialization options combining indentation, output without line breaks, and omitting the
/// automatic XML declaration.</summary>
  TXmlSaveOptions = set of TXmlSaveOption;

  /// <summary>
  ///   Encoding.
  /// </summary>
  TXmlEncoding = (xeAuto, xeUtf8, xeUtf16);

  /// <summary>
  ///   Lightweight node (opaque handle wrapper). No ownership: invalidated when the document is freed.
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
    /// <summary>Returns a record wrapping an existing node handle without ownership.</summary>
    class function FromHandle(AHandle: HXmlNode): TXmlNode; static;

    /// <summary>
    ///   Whether it is a valid node (a short alias of <c>IsValid</c>).
    /// </summary>
    function IsAssigned: Boolean; inline;

    { navigation }
    /// <summary>
    ///   Finds a child element by name.
    /// </summary>
    function Child(const AName: string): TXmlNode;

    { attribute read }
    /// <summary>Checks whether the attribute of the given name has a non-empty value.</summary>
    /// <remarks>Warning: returns False even if an attribute exists whose value is an empty string.</remarks>
    function HasAttr(const AName: string): Boolean;
    /// <summary>Reads an attribute string by name, and returns <c>ADefault</c> if there is no attribute.</summary>
    /// <remarks>Warning: returns <c>ADefault</c> even if the attribute value is an empty string.</remarks>
    function GetAttr(const AName: string; const ADefault: string = ''): string;
    /// <summary>Reads an attribute value as Int64, and returns <c>ADefault</c> if there is no attribute or the value is
/// empty.</summary>
    /// <remarks>Warning: returns 0 if an integer cannot be read from a non-empty value.</remarks>
    function GetAttrInt(const AName: string; ADefault: Int64 = 0): Int64;
    /// <summary>Reads an attribute value as Double, and returns <c>ADefault</c> if there is no attribute or the value is
/// empty.</summary>
    /// <remarks>Warning: returns 0 if a number cannot be read from a non-empty value.</remarks>
    function GetAttrDouble(const AName: string; ADefault: Double = 0): Double;
    /// <summary>Name of the <c>AIndex</c>-th attribute (0-based, document order).</summary>
    /// <param name="AIndex">0 to <see cref="AttrCount"/>-1.</param>
    /// <returns>Attribute name. An empty string if out of range.</returns>
    /// <remarks>Warning: use it when you must go through attributes without knowing their names (needed when porting
    ///   another XML DOM onto this). Reads directly by position.</remarks>
    function AttrNameAt(AIndex: Integer): string;

    { attribute write }
    /// <summary>Finds the attribute of the given name and sets its string value. Adds the attribute if missing.</summary>
    procedure SetAttr(const AName, AValue: string);
    /// <summary>Stores an Int64 value as a string in the attribute of the given name. Adds the attribute if
/// missing.</summary>
    procedure SetAttrInt(const AName: string; AValue: Int64);
    /// <summary>Stores a Double value as a string in the attribute of the given name. Adds the attribute if
/// missing.</summary>
    procedure SetAttrDouble(const AName: string; AValue: Double);
    /// <summary>Deletes the attribute of the given name. Leaves things as they are if there is no such attribute or no
/// current node.</summary>
    procedure RemoveAttr(const AName: string);

    { tree modification }
    /// <summary>Adds an element of the given name at the end of the child list and returns it.</summary>
    function AppendChild(const AName: string): TXmlNode;
    /// <summary>Adds an element of the given name at the start of the child list and returns it.</summary>
    function PrependChild(const AName: string): TXmlNode;
    /// <summary>Inserts a new element right after <c>ASibling</c>, a child of the current node, and returns it.</summary>
    function InsertAfter(const AName: string; const ASibling: TXmlNode): TXmlNode;
    /// <summary>Inserts a new element right before <c>ASibling</c>, a child of the current node, and returns it.</summary>
    function InsertBefore(const AName: string; const ASibling: TXmlNode): TXmlNode;
    /// <summary>Deletes the given direct child and its subtree. Leaves things as they are if either handle is
/// nil.</summary>
    procedure RemoveChild(const AChild: TXmlNode);

    { CDATA / creation by node kind }
    /// <summary>
    ///   Adds a CDATA section child and sets its content.
    ///   If the content contains the terminator <c>]]&gt;</c>, the caller must split it into several CDATAs (the
    ///   library writes it as it is).
    /// </summary>
    /// <param name="AText">CDATA content</param>
    /// <returns>The created CDATA node</returns>
    /// <exception cref="EXmlError">The current node is null or creation failed</exception>
    function AppendCData(const AText: string): TXmlNode;

    /// <summary>
    ///   Adds a comment child and sets its content.
    /// </summary>
    /// <param name="AText">Comment content</param>
    /// <returns>The created comment node</returns>
    /// <exception cref="EXmlError">The current node is null or creation failed</exception>
    function AppendComment(const AText: string): TXmlNode;

    /// <summary>
    ///   Adds a PCDATA (plain text) child and sets its content.
    /// </summary>
    /// <param name="AText">Text content</param>
    /// <returns>The created pcdata node</returns>
    /// <exception cref="EXmlError">The current node is null or creation failed</exception>
    function AppendPCData(const AText: string): TXmlNode;

    /// <summary>
    ///   Sets the raw value of a node (cdata/pcdata/comment/pi content). Distinct from an element's <c>Text</c>.
    /// </summary>
    /// <param name="AValue">Raw value to set</param>
    /// <exception cref="EXmlError">The current node is null or setting failed</exception>
    procedure SetValue(const AValue: string);

    /// <summary>
    ///   Returns the raw value of a node (cdata/pcdata/comment/pi content).
    /// </summary>
    function GetValue: string;

    { XPath (with the current node as the context)
      Warning: a reduced version that accepts only simple paths: see XmlXPathSelect in System.Xml.Dom for the accepted
      syntax. An unsupported expression returns the same as no match (null node, empty array, empty string, 0,
      False). }
    /// <summary>Returns the first match found by XPath from the current node as a node. Returns a null node if there is no
/// match or evaluation fails.</summary>
    /// <remarks>Warning: returns a null node if the first match is an attribute.</remarks>
    function XPathNode(const AExpr: string): TXmlNode;
    /// <summary>Returns the results found by XPath from the current node as a node array. Returns an empty array if there
/// is no match or evaluation fails.</summary>
    /// <remarks>Warning: attributes in the XPath result appear as null nodes in the array.</remarks>
    function XPathNodes(const AExpr: string): TArray<TXmlNode>;
    /// <summary>Evaluates an XPath expression from the current node and returns it as a string. Returns an empty string
/// if evaluation fails.</summary>
    function XPathString(const AExpr: string): string;
    /// <summary>Evaluates an XPath expression from the current node and returns it as a Double. Returns 0 if evaluating
/// the expression fails.</summary>
    function XPathNumber(const AExpr: string): Double;
    /// <summary>Evaluates an XPath expression from the current node and returns it as a Boolean. Returns False if
/// evaluation fails.</summary>
    function XPathBool(const AExpr: string): Boolean;

    /// <summary>Number of XML attributes attached directly to the current node.</summary>
    property AttrCount: Integer read GetAttrCount;
    /// <summary>Number of direct child nodes of all kinds, including text.</summary>
    property ChildCount: Integer read GetChildCount;
    /// <summary>First node of the child list. A null node if there are no children.</summary>
    property FirstChild: TXmlNode read GetFirstChild;
    /// <summary>Node handle to pass to the handle API (System.Xml.Api). No ownership.</summary>
    property Handle: HXmlNode read FHandle;
    /// <summary>XML string of the direct child nodes and their subtrees serialized in document order.</summary>
    property InnerXml: string read GetInnerXml;
    /// <summary>Checks that the node handle is not nil.</summary>
    /// <remarks>Warning: the handle of a deleted node or a freed document may also return True.</remarks>
    property IsValid: Boolean read GetIsValid;
    /// <summary>XML kind of the current node. <c>xnkNull</c> if the handle is nil.</summary>
    property Kind: TXmlNodeKind read GetKind;
    /// <summary>Last node of the child list. A null node if there are no children.</summary>
    property LastChild: TXmlNode read GetLastChild;
    /// <summary>Reads or changes the name given to the node, such as the element name. Reading from a node without a
/// name gives an empty string.</summary>
    property Name: string read GetName write SetName;
    /// <summary>The node right after this one under the same parent. A null node if there is none.</summary>
    property NextSibling: TXmlNode read GetNextSibling;
    /// <summary>The parent node that directly contains the current node. A null node if there is no parent.</summary>
    property Parent: TXmlNode read GetParent;
    /// <summary>The node right before this one under the same parent. A null node if there is none.</summary>
    property PrevSibling: TXmlNode read GetPrevSibling;
    /// <summary>Reads or changes the text of the PCDATA or CDATA node itself, or the value of the first direct text
/// child.</summary>
    /// <remarks>Writing a value to an element with no text child adds a PCDATA child.</remarks>
    property Text: string read GetText write SetText;
  end;

  /// <summary>
  ///   XML document interface. Lifetime managed by reference counting.
  /// </summary>
  IXMLDocument = interface
    ['{8A1F0F2C-3F6E-4E2C-9A1B-7B0F4C1A2D11}']
    /// <summary>Returns the document node that holds the top-level nodes.</summary>
    function  GetDocumentNode: TXmlNode;
    /// <summary>Returns the document handle to pass to the handle API (System.Xml.Api). The document owns it.</summary>
    function  GetHandle: HXmlDoc;
    /// <summary>Returns the last read error message. An empty string if no message is recorded.</summary>
    function  GetLastError: string;
    /// <summary>Returns the first element under the document node. A null node if there is no element.</summary>
    function  GetRoot: TXmlNode;

    /// <summary>Frees the existing document and creates an empty one. Node handles of the existing document become
/// invalid too.</summary>
    procedure Clear;
    /// <summary>Loads XML from a byte array. Without a BOM it is read as UTF-8, and if the array is empty the document
/// is reset.</summary>
    procedure LoadFromBytes(const ABytes: TBytes);
    /// <summary>Loads XML from the given file. <c>EXmlError</c> if reading or parsing the file fails.</summary>
    procedure LoadFromFile(const AFileName: string);
    /// <summary>Loads XML from the current position of the stream to the end. If no data remains, the document is
/// reset.</summary>
    procedure LoadFromStream(AStream: TStream);
    /// <summary>Parses a string and loads it into the document. <c>EXmlError</c> if parsing fails.</summary>
    procedure LoadFromString(const AXml: string);
    /// <summary>Serializes XML into a byte array including a BOM. <c>xeAuto</c> is treated as UTF-8.</summary>
    function  SaveToBytes(AEncoding: TXmlEncoding = xeUtf8; AOptions: TXmlSaveOptions = [xsoIndent]): TBytes;
    /// <summary>Saves an XML file in the given encoding and format. <c>EXmlError</c> on failure.</summary>
    procedure SaveToFile(const AFileName: string; AEncoding: TXmlEncoding = xeUtf8; AOptions: TXmlSaveOptions = [xsoIndent]);
    /// <summary>Writes XML bytes including a BOM at the current position of the stream. <c>xeAuto</c> is treated as
/// UTF-8.</summary>
    procedure SaveToStream(AStream: TStream; AEncoding: TXmlEncoding = xeUtf8; AOptions: TXmlSaveOptions = [xsoIndent]);
    /// <summary>Serializes the document into a UTF-16 string in the given format.</summary>
    function  SaveToString(AOptions: TXmlSaveOptions = [xsoIndent]): string;
    /// <summary>Place for XSD validation. Warning: no validator is included, so it is always False and leaves the reason
/// in <c>LastError</c>.</summary>
    function  ValidateSchema(const AXsdPath: string): Boolean;
    /// <summary>Place for XSD validation. Warning: no validator is included, so it is always False and leaves the reason
/// in <c>LastError</c>.</summary>
    function  ValidateSchemaText(const AXsdText: string): Boolean;

    /// <summary>The document node that holds the top-level nodes.</summary>
    property DocumentNode: TXmlNode read GetDocumentNode;
    /// <summary>The document handle to pass to the handle API (System.Xml.Api). The document owns it.</summary>
    property Handle: HXmlDoc read GetHandle;
    /// <summary>Last read error message. An empty string if no message is recorded.</summary>
    property LastError: string read GetLastError;
    /// <summary>The first element under the document node. A null node if there is no element.</summary>
    property Root: TXmlNode read GetRoot;
  end;

  /// <summary>
  ///   XML document. Owner of the DOM tree. Implements <c>IXMLDocument</c>.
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
    ///   Returns a new document instance as an interface (DI friendly).
    /// </summary>
    class function New: IXMLDocument; static;

    /// <summary>
    ///   Empties all content and resets to a new document.
    /// </summary>
    procedure Clear;
    /// <summary>
    ///   Loads XML from a byte array. The BOM is detected automatically; UTF-8 without one.
    /// </summary>
    procedure LoadFromBytes(const ABytes: TBytes);
    /// <summary>
    ///   Loads XML from a file. <c>EXmlError</c> on failure.
    /// </summary>
    procedure LoadFromFile(const AFileName: string);
    /// <summary>
    ///   Loads XML from a stream (current position to the end). The BOM is detected automatically
    ///   (UTF-8/16 LE/BE); UTF-8 without one.
    /// </summary>
    procedure LoadFromStream(AStream: TStream);
    /// <summary>
    ///   Parses XML from a string. <c>EXmlError</c> on failure (message = <c>LastError</c>).
    /// </summary>
    procedure LoadFromString(const AXml: string);
    /// <summary>
    ///   Serializes into a byte array (with BOM).
    /// </summary>
    function SaveToBytes(AEncoding: TXmlEncoding = xeUtf8; AOptions: TXmlSaveOptions = [xsoIndent]): TBytes;
    /// <summary>
    ///   Saves to a file. <c>EXmlError</c> on failure.
    /// </summary>
    procedure SaveToFile(const AFileName: string; AEncoding: TXmlEncoding = xeUtf8; AOptions: TXmlSaveOptions = [xsoIndent]);
    /// <summary>
    ///   Serializes to a stream. <c>AEncoding=xeUtf8/Utf16</c> (with BOM); <c>xeAuto</c> is treated as UTF-8.
    /// </summary>
    procedure SaveToStream(AStream: TStream; AEncoding: TXmlEncoding = xeUtf8; AOptions: TXmlSaveOptions = [xsoIndent]);
    /// <summary>
    ///   Serializes into a string (in-memory UTF-16).
    /// </summary>
    function SaveToString(AOptions: TXmlSaveOptions = [xsoIndent]): string;

    /// <summary>Place for XSD validation. Warning: no validator is included, so it is always False and leaves the reason
/// in <c>LastError</c>.</summary>
    /// <param name="AXsdPath">Path of the XSD schema file</param>
    function ValidateSchema(const AXsdPath: string): Boolean;
    /// <summary>Place for XSD validation. Warning: no validator is included, so it is always False and leaves the reason
/// in <c>LastError</c>.</summary>
    /// <param name="AXsdText">XSD schema text</param>
    function ValidateSchemaText(const AXsdText: string): Boolean;

    /// <summary>
    ///   XML engine version ('M.m.p').
    /// </summary>
    class function Version: string; static;

    /// <summary>The document node that holds the top-level nodes.</summary>
    property DocumentNode: TXmlNode read GetDocumentNode;
    /// <summary>The document handle to pass to the handle API (System.Xml.Api). The document owns it.</summary>
    property Handle: HXmlDoc read GetHandle;
    /// <summary>Last read error message. An empty string if no message is recorded.</summary>
    property LastError: string read GetLastError;
    /// <summary>The first element under the document node. A null node if there is no element.</summary>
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
