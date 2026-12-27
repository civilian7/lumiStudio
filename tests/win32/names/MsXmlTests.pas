/// <summary>Winapi.MSXML as Delphi code uses it: properties, a list's default index, the creators of the classes.</summary>
unit MsXmlTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Variants,
  Winapi.Windows,
  Winapi.ActiveX,
  Winapi.PsAPI,
  Winapi.MSXML,
  System.Win.ComObj,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TMsXmlTests = class(TTestCase)
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Loads_AndCounts;
    procedure Lists_HaveADefaultIndex;
    procedure Attributes;
    procedure Text_IsWritten;
    procedure Document_IsBuilt;
    procedure Select;
    procedure ParseError_IsTold;
    procedure EveryClass_IsMade;
    procedure Strings_AreNotLost;
  end;

implementation

procedure TMsXmlTests.SetUp;
begin
  CoInitialize(nil);
end;

procedure TMsXmlTests.TearDown;
begin
  CoUninitialize;
end;

function Loaded(const AText: string): IXMLDOMDocument;
begin
  Result := CoDOMDocument.Create;
  Result.async := False;
  if not Result.loadXML(AText) then
    raise Exception.Create(Result.parseError.reason);
end;

procedure TMsXmlTests.Loads_AndCounts;
begin
  var Doc: IXMLDOMDocument;
  Doc := CoDOMDocument.Create;
  Chk.IsTrue(Doc.loadXML('<a><b/></a>'), 'loaded');
  Chk.AreEqual(1, Doc.documentElement.childNodes.length, 'one child');
  Chk.AreEqual('a', string(Doc.documentElement.nodeName), 'its name');
  Chk.AreEqual('a', string(Doc.documentElement.tagName), 'and as an element');
  Chk.IsTrue(Doc.documentElement.nodeType = NODE_ELEMENT, 'an element');
end;

procedure TMsXmlTests.Lists_HaveADefaultIndex;
begin
  var Doc := Loaded('<a><b>one</b><b>two</b><c/></a>');
  var Nodes := Doc.documentElement.childNodes;
  Chk.AreEqual('two', string(Nodes.item[1].text), 'item');
  Chk.AreEqual('two', string(Nodes[1].text), 'the same without its name');
  var Names := '';
  for var I := 0 to Nodes.length - 1 do
    Names := Names + Nodes[I].nodeName;
  Chk.AreEqual('bbc', Names, 'one after another');
  Chk.IsTrue(Nodes[3] = nil, 'none past the end');
end;

procedure TMsXmlTests.Attributes;
begin
  var Doc := Loaded('<a code="7" name="가나"/>');
  Chk.AreEqual(2, Doc.documentElement.attributes.length, 'two');
  Chk.AreEqual('가나', string(Doc.documentElement.attributes[1].text), 'by number');
  Chk.AreEqual('7', string(Doc.documentElement.attributes.getNamedItem('code').text), 'by name');
  Chk.AreEqual('7', VarToStr(Doc.documentElement.getAttribute('code')), 'of the element');
  Chk.IsTrue(VarIsNull(Doc.documentElement.getAttribute('none')), 'null when it is not there');
end;

procedure TMsXmlTests.Text_IsWritten;
begin
  var Doc := Loaded('<a><b>one</b></a>');
  var Node: IXMLDOMNode := Doc.documentElement.firstChild;
  Node.text := '하나 < 둘';
  Chk.AreEqual('<b>하나 &lt; 둘</b>', string(Node.xml), 'escaped');
  Chk.AreEqual('하나 < 둘', string(Node.text), 'and read again');
end;

procedure TMsXmlTests.Document_IsBuilt;
begin
  var Doc: IXMLDOMDocument := CoDOMDocument60.Create;
  { by reference: putref_documentElement }
  Doc.documentElement := Doc.createElement('orders');
  var Order := Doc.createElement('order');
  Order.setAttribute('no', 12);
  Order.appendChild(Doc.createTextNode('책'));
  Doc.documentElement.appendChild(Order);
  Chk.AreEqual('<orders><order no="12">책</order></orders>', string(Doc.documentElement.xml), 'the text of it');
end;

procedure TMsXmlTests.Select;
begin
  var Doc := Loaded('<a><b id="1">x</b><b id="2">y</b></a>');
  Chk.AreEqual('y', string(Doc.selectSingleNode('/a/b[@id="2"]').text), 'one');
  Chk.AreEqual(2, Doc.selectNodes('//b').length, 'all');
  Chk.IsTrue(Doc.selectSingleNode('/a/z') = nil, 'none is nil');
end;

procedure TMsXmlTests.ParseError_IsTold;
begin
  var Doc: IXMLDOMDocument := CoDOMDocument.Create;
  Chk.IsFalse(Doc.loadXML('<a><b></a>'), 'refused');
  Chk.IsTrue(Doc.parseError.errorCode <> 0, 'a code');
  Chk.IsTrue(string(Doc.parseError.reason) <> '', 'a reason');
  Chk.AreEqual(1, Doc.parseError.line, 'a line');
  var Raised := False;
  try
    Doc.selectNodes('///');
  except
    on EOleException do
      Raised := True;
  end;
  Chk.IsTrue(Raised, 'a failed call raises');
end;

procedure TMsXmlTests.EveryClass_IsMade;
begin
  Chk.IsTrue(CoDOMDocument30.Create <> nil, 'CoDOMDocument30');
  Chk.IsTrue(CoFreeThreadedDOMDocument.Create <> nil, 'CoFreeThreadedDOMDocument');
  Chk.IsTrue(CoXMLSchemaCache.Create <> nil, 'CoXMLSchemaCache');
  Chk.IsTrue(CoXSLTemplate.Create <> nil, 'CoXSLTemplate');
  Chk.IsTrue(CoXMLHTTP.Create <> nil, 'CoXMLHTTP');
  Chk.IsTrue(CoServerXMLHTTP.Create <> nil, 'CoServerXMLHTTP');
  Chk.IsTrue(CoSAXXMLReader.Create <> nil, 'CoSAXXMLReader');
  Chk.IsTrue(CoMXXMLWriter.Create <> nil, 'CoMXXMLWriter');
  Chk.IsTrue(CoDOMDocument60.Create <> nil, 'CoDOMDocument60');
  Chk.IsTrue(CoXMLHTTP60.Create <> nil, 'CoXMLHTTP60');
end;

function PrivateBytes: NativeUInt;
begin
  var Counters := Default(TProcessMemoryCountersEx);
  Counters.cb := SizeOf(Counters);
  GetProcessMemoryInfo(GetCurrentProcess, @Counters, SizeOf(Counters));
  Result := Counters.PrivateUsage;
end;

{ one read a call: the compiler (36d98502) does not release what a variable holds before a safecall function's result is
  put there, so a second read into the same variable loses the first string - of every COM interface, not this unit's }
function LengthOfText(const ANode: IXMLDOMNode): Integer;
begin
  Result := Length(ANode.text);
end;

function LengthOfValue(const ANode: IXMLDOMNode): Integer;
begin
  Result := Length(VarToStr(ANode.nodeValue));
end;

procedure TMsXmlTests.Strings_AreNotLost;
begin
  { 20 KB each time: one lost each time around is 40 MB in the end. A string that comes back, one given, one in a
    variant, a failed call }
  var Doc := Loaded('<a>x</a>');
  var Node: IXMLDOMNode := Doc.documentElement;
  Node.text := string.Create('가', 10000);
  var Inside: IXMLDOMNode := nil;
  for var Part := 1 to 4 do
  begin
    var Before := NativeUInt(0);
    Inside := nil;
    Inside := Node.firstChild;
    for var I := 1 to 2200 do
    begin
      if I = 200 then
        Before := PrivateBytes;
      case Part of
        1: Chk.AreEqual(10000, LengthOfText(Node), 'read');
        2: Node.text := string.Create('나', 10000);
        3: Chk.AreEqual(10000, LengthOfValue(Inside), 'in a variant');
        4: Doc.loadXML('<a>' + string.Create('다', 10000));
      end;
    end;
    var Grown := (Int64(PrivateBytes) - Int64(Before)) div 1024;
    Chk.IsTrue(Grown < 8 * 1024, Format('part %d: %d KB more', [Part, Grown]));
    if Part = 4 then
      Chk.IsTrue(Doc.parseError.errorCode <> 0, 'and it failed');
  end;
end;

initialization
  RegisterTest(TMsXmlTests);

end.
