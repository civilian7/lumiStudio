unit UrlProtocolTests;

{ TUrlLink and TUrlProtocol (System.FileAssoc) }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.FileAssoc,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TUrlProtocolTests = class(TTestCase)
  published
    procedure Parts;
    procedure SeparatorsInValues;
    procedure BrowserForms;
    procedure Broken;
    procedure OnlyAfterItsSwitch;
    procedure WithoutSwitch;
    procedure RegisterAndUnregister;
  end;

implementation

function Parsed(const AUri: string): TUrlLink;
begin
  Chk.IsTrue(TUrlLink.TryParse(AUri, Result), AUri);
end;

procedure TUrlProtocolTests.Parts;
begin
  var Link := Parsed('lumitest://open/%ED%99%98%EC%9E%90/12?tab=memo&name=%EA%B9%80+a#bottom');
  Chk.AreEqual('lumitest', Link.Scheme);
  Chk.AreEqual(3, Length(Link.Segments));
  Chk.AreEqual('open/환자/12', Link.Path);
  Chk.AreEqual('memo', Link.Value('TAB'));
  Chk.AreEqual('김 a', Link.Value('name'));
  Chk.AreEqual('none', Link.Value('other', 'none'));
  Chk.AreEqual('bottom', Link.Fragment);
end;

procedure TUrlProtocolTests.SeparatorsInValues;
begin
  { decoded after it is taken apart: an encoded separator is a letter of the value }
  var Link := Parsed('lumitest://a%2Fb/c+d?q=1%262%3D3%23&r=x=y');
  Chk.AreEqual(2, Length(Link.Segments));
  Chk.AreEqual('a/b', Link.Segments[0]);
  Chk.AreEqual('c+d', Link.Segments[1]);
  Chk.AreEqual('1&2=3#', Link.Value('q'));
  Chk.AreEqual('x=y', Link.Value('r'));
end;

procedure TUrlProtocolTests.BrowserForms;
begin
  Chk.AreEqual('open', Parsed('LumiTest://open/').Path);
  Chk.AreEqual('lumitest', Parsed('LumiTest://open/').Scheme);
  Chk.AreEqual('open', Parsed('lumitest:open').Path);
  Chk.AreEqual('', Parsed('lumitest:').Path);
end;

procedure TUrlProtocolTests.Broken;
begin
  var Link: TUrlLink;
  for var Text in ['', 'open', '://open', '1a://open', 'lumi test://open', 'lumitest://a%2', 'lumitest://a%zz', 'lumitest://a?b=%'] do
    Chk.IsFalse(TUrlLink.TryParse(Text, Link), Text);
end;

procedure TUrlProtocolTests.OnlyAfterItsSwitch;
begin
  var Spec := TUrlProtocolSpec.Make('lumitest', 'URL:Lumi test', '--uri');
  var Link: TUrlLink;
  Chk.IsTrue(TUrlProtocol.FindLink(Spec, ['file.txt', '--uri', 'lumitest://open'], Link));
  Chk.AreEqual('open', Link.Path);
  Chk.IsFalse(TUrlProtocol.FindLink(Spec, ['lumitest://open'], Link), 'no switch before it');
  Chk.IsFalse(TUrlProtocol.FindLink(Spec, ['--uri', 'other://open'], Link), 'another scheme');
  Chk.IsFalse(TUrlProtocol.FindLink(Spec, ['--uri'], Link), 'nothing after it');
  Chk.IsFalse(TUrlProtocol.FindLink(Spec, ['--uri', 'x', '--uri', 'lumitest://open'], Link), 'the first switch only');
end;

procedure TUrlProtocolTests.WithoutSwitch;
begin
  var Spec := TUrlProtocolSpec.Make('lumitest', 'URL:Lumi test', '');
  var Link: TUrlLink;
  Chk.IsTrue(TUrlProtocol.FindLink(Spec, ['C:\a.txt', 'lumitest://open'], Link));
  Chk.AreEqual('open', Link.Path);
end;

procedure TUrlProtocolTests.RegisterAndUnregister;
begin
  var Spec := TUrlProtocolSpec.Make('lumiurlprotocoltest', 'URL:Lumi test', '--uri');
  Chk.IsTrue(TUrlProtocol.State(Spec) = upsNone, 'not there before');
  try
    TUrlProtocol.Register(Spec);
    Chk.IsTrue(TUrlProtocol.State(Spec) = upsThisExe, 'this program');
  finally
    TUrlProtocol.Unregister(Spec);
  end;
  Chk.IsTrue(TUrlProtocol.State(Spec) = upsNone, 'gone');
end;

initialization
  RegisterTest(TUrlProtocolTests);
end.
