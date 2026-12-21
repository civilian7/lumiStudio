/// <summary>System.Manifest: a server's file list (path, MD5, size) against the files on disk.</summary>
unit ManifestTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.IOUtils,
  System.Hash,
  fpcunit,
  testregistry,
  TestChk,
  System.Manifest;
{$ENDREGION}

type
  TManifestTests = class(TTestCase)
  private
    FRoot: string;
    function Entry(const APath, AText: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Parse_DefaultAndOwnKeys;
    procedure Parse_NotAnArray_Raises;
    procedure Compare_NewModifiedUnchangedDeleted;
  end;

implementation

procedure TManifestTests.SetUp;
begin
  { beside the test program, in the build output }
  FRoot := TPath.Combine(ExtractFilePath(ParamStr(0)), 'manifest-files');
  if TDirectory.Exists(FRoot) then
    TDirectory.Delete(FRoot, True);
  TDirectory.CreateDirectory(TPath.Combine(FRoot, 'sub'));
end;

procedure TManifestTests.TearDown;
begin
  if TDirectory.Exists(FRoot) then
    TDirectory.Delete(FRoot, True);
end;

{ a manifest entry for APath with AText's MD5 and size }
function TManifestTests.Entry(const APath, AText: string): string;
begin
  var Bytes := TEncoding.UTF8.GetBytes(AText);
  Result := Format('{"name":"%s","path":"%s","md5":"%s","size":%d}',
    [ExtractFileName(APath.Replace('/', '\')), APath, THashMD5.GetHashString(AText).ToUpper, Length(Bytes)]);
end;

procedure TManifestTests.Parse_DefaultAndOwnKeys;
begin
  var Entries := TManifest.Parse('[{"name":"a.txt","path":"sub/a.txt","md5":"AB","size":3,"csize":2}]');
  Chk.AreEqual(1, Integer(Length(Entries)));
  Chk.AreEqual('sub/a.txt', Entries[0].RelPath);
  Chk.AreEqual(Int64(3), Entries[0].Size);
  Chk.AreEqual(Int64(2), Entries[0].CompressedSize);

  var Keys := TManifestKeys.Default;
  Keys.ArrayField := 'files';
  Keys.RelPathKey := 'p';
  Entries := TManifest.Parse('{"files":[{"p":"b.txt","md5":"CD","size":1}]}', Keys);
  Chk.AreEqual('b.txt', Entries[0].RelPath, 'the keys a server names');
end;

procedure TManifestTests.Parse_NotAnArray_Raises;
begin
  Chk.WillRaise(
    procedure
    begin
      TManifest.Parse('{"x":1}');
    end, Exception);
end;

procedure TManifestTests.Compare_NewModifiedUnchangedDeleted;
begin
  TFile.WriteAllBytes(TPath.Combine(FRoot, 'same.txt'), TEncoding.UTF8.GetBytes('same'));
  TFile.WriteAllBytes(TPath.Combine(FRoot, 'sub\changed.txt'), TEncoding.UTF8.GetBytes('old!'));
  TFile.WriteAllBytes(TPath.Combine(FRoot, 'extra.txt'), TEncoding.UTF8.GetBytes('x'));
  var Json := '[' + Entry('same.txt', 'same') + ',' + Entry('sub/changed.txt', 'new!') + ',' +
    Entry('missing.txt', 'm') + ']';

  var Changes := TManifest.CompareJson(Json, FRoot, True);
  var Kinds := '';
  for var Change in Changes do
    Kinds := Kinds + Change.RelPath + '=' + Change.Kind.ToString + ' ';
  for var Change in Changes do
    if Change.RelPath = 'same.txt' then
      Chk.AreEqual(Ord(ckUnchanged), Ord(Change.Kind), Kinds)
    else if Change.RelPath = 'sub/changed.txt' then
      Chk.AreEqual(Ord(ckModified), Ord(Change.Kind), 'same size, other MD5: ' + Kinds)
    else if Change.RelPath = 'missing.txt' then
      Chk.AreEqual(Ord(ckNew), Ord(Change.Kind), Kinds)
    else
      Chk.AreEqual(Ord(ckDeleted), Ord(Change.Kind), 'only on disk: ' + Kinds);
  Chk.AreEqual(4, Integer(Length(Changes)), Kinds);
  Chk.AreEqual(3, Integer(Length(TManifest.ChangedOnly(Changes))), 'all but the unchanged one');
end;

initialization
  RegisterTest(TManifestTests);

end.
