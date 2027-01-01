{ TDirectory.Move: the folders inside keep their places, and a file that meets one of its name is not lost. }
unit DirectoryMoveTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TDirectoryMoveTests = class(TTestCase)
  private
    FRoot: string;
    { AName is written with \ and means the system's own separator }
    function PathOf(const AName: string): string;
    procedure Put(const AName, AText: string);
    function Read(const AName: string): string;
    procedure Move(const AFrom, ATo: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Folders_KeepTheirPlaces;
    procedure IntoAnExisting_IsMerged;
    procedure SameName_RaisesAndMovesNothing;
    procedure CaseOnly_Renames;
    procedure IntoItself_Raises;
    procedure Missing_Raises;
{$IFDEF MSWINDOWS}
    procedure FileInUse_MovesNothing;
{$ENDIF}
  end;

implementation

procedure TDirectoryMoveTests.SetUp;
begin
  FRoot := TPath.Combine(TPath.GetTempPath, 'lumi-move-' + TGUID.NewGuid.ToString.Substring(1, 36));
  Put('from\top.txt', 'top');
  Put('from\a\one.txt', 'a one');
  Put('from\b\one.txt', 'b one');
  Put('from\b\deep\two.txt', 'two');
end;

procedure TDirectoryMoveTests.TearDown;
begin
  TDirectory.Delete(FRoot, True);
end;

function TDirectoryMoveTests.PathOf(const AName: string): string;
begin
  Result := TPath.Combine(FRoot, AName.Replace('\', PathDelim));
end;

procedure TDirectoryMoveTests.Put(const AName, AText: string);
begin
  var Path := PathOf(AName);
  ForceDirectories(ExtractFileDir(Path));
  TFile.WriteAllText(Path, AText);
end;

function TDirectoryMoveTests.Read(const AName: string): string;
begin
  var Path := PathOf(AName);
  Result := if FileExists(Path) then TFile.ReadAllText(Path) else '(none)';
end;

procedure TDirectoryMoveTests.Move(const AFrom, ATo: string);
begin
  TDirectory.Move(PathOf(AFrom), PathOf(ATo));
end;

procedure TDirectoryMoveTests.Folders_KeepTheirPlaces;
begin
  Move('from', 'new\to');
  Chk.AreEqual('top', Read('new\to\top.txt'));
  Chk.AreEqual('a one', Read('new\to\a\one.txt'));
  Chk.AreEqual('b one', Read('new\to\b\one.txt'));
  Chk.AreEqual('two', Read('new\to\b\deep\two.txt'));
  Chk.IsFalse(DirectoryExists(TPath.Combine(FRoot, 'from')), 'the source is gone');
end;

procedure TDirectoryMoveTests.IntoAnExisting_IsMerged;
begin
  Put('to\b\three.txt', 'three');
  Move('from', 'to');
  Chk.AreEqual('three', Read('to\b\three.txt'));
  Chk.AreEqual('a one', Read('to\a\one.txt'));
  Chk.AreEqual('b one', Read('to\b\one.txt'));
  Chk.AreEqual('two', Read('to\b\deep\two.txt'));
  Chk.IsFalse(DirectoryExists(TPath.Combine(FRoot, 'from')), 'the source is gone');
end;

procedure TDirectoryMoveTests.SameName_RaisesAndMovesNothing;
begin
  Put('to\b\deep\two.txt', 'kept');
  Chk.WillRaise(procedure begin Move('from', 'to'); end, EInOutError);
  Chk.AreEqual('kept', Read('to\b\deep\two.txt'));
  Chk.AreEqual('two', Read('from\b\deep\two.txt'));
  Chk.AreEqual('top', Read('from\top.txt'));
  Chk.AreEqual('(none)', Read('to\top.txt'));
end;

procedure TDirectoryMoveTests.CaseOnly_Renames;
begin
  Move('from', 'FROM');
  Chk.AreEqual('two', Read('FROM\b\deep\two.txt'));
  Chk.AreEqual('FROM', ExtractFileName(TDirectory.GetDirectories(FRoot)[0]));
end;

procedure TDirectoryMoveTests.IntoItself_Raises;
begin
  Chk.WillRaise(procedure begin Move('from', 'from\a\in'); end, EArgumentException);
  Chk.AreEqual('two', Read('from\b\deep\two.txt'));
end;

procedure TDirectoryMoveTests.Missing_Raises;
begin
  Chk.WillRaise(procedure begin Move('nothing', 'to'); end, EDirectoryNotFoundException);
  Chk.IsFalse(DirectoryExists(TPath.Combine(FRoot, 'to')));
end;

{$IFDEF MSWINDOWS}
procedure TDirectoryMoveTests.FileInUse_MovesNothing;
begin
  var InUse := TFileStream.Create(PathOf('from\b\one.txt'), fmOpenRead or fmShareExclusive);
  try
    Chk.WillRaise(procedure begin Move('from', 'to'); end, EInOutError);
  finally
    InUse.Free;
  end;
  Chk.AreEqual('top', Read('from\top.txt'));
  Chk.AreEqual('a one', Read('from\a\one.txt'));
  Chk.AreEqual('b one', Read('from\b\one.txt'));
  Chk.IsFalse(DirectoryExists(PathOf('to')));
end;
{$ENDIF}

initialization
  RegisterTest(TDirectoryMoveTests);

end.
