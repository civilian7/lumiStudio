unit ZipTests;

{ System.Zip: OnProgress as Delphi's - what is written has to be the same with it and without. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.Zip,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TZipTests = class(TTestCase)
  private
    FData: TBytes;
    FNames: TArray<string>;
    FPositions: TArray<Int64>;
    FStopAt: Int64;
    FFolder: string;
    procedure Step(Sender: TObject; FileName: string; Header: TZipHeader; Position: Int64);
    procedure Forget;
    procedure CheckSteps(const AName: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure ProgressWhileAddingAndReading;
    procedure ProgressWhileExtracting;
    procedure StoppedAddLeavesArchive;
    procedure StoppedExtractMakesNoFile;
    procedure FoldersAndEmptyFiles;
  end;

implementation

type
  EStopped = class(Exception);

procedure TZipTests.Step(Sender: TObject; FileName: string; Header: TZipHeader; Position: Int64);
begin
  Chk.IsTrue(Sender is TZipFile);
  FNames := FNames + [FileName];
  FPositions := FPositions + [Position];
  if (FStopAt > 0) and (Position >= FStopAt) then
    raise EStopped.Create('stopped');
end;

procedure TZipTests.Forget;
begin
  FNames := nil;
  FPositions := nil;
end;

procedure TZipTests.CheckSteps(const AName: string);
begin
  Chk.IsTrue(Length(FPositions) > 1, 'more than one step');
  for var I := 0 to High(FPositions) do
  begin
    Chk.AreEqual(AName, FNames[I]);
    if I > 0 then
      Chk.IsTrue(FPositions[I] > FPositions[I - 1], 'forward');
  end;
  Chk.AreEqual(Int64(Length(FData)), FPositions[High(FPositions)], 'ends at the size');
end;

procedure TZipTests.SetUp;
begin
  { half of it compresses, half does not }
  SetLength(FData, 500000);
  RandSeed := 7;
  for var I := 0 to High(FData) do
    FData[I] := if I < 250000 then Byte(Random(256)) else Byte(I div 1000);
  FStopAt := 0;
  Forget;
  FFolder := TPath.Combine(ExtractFilePath(ParamStr(0)), 'ziptest');
end;

procedure TZipTests.TearDown;
begin
  if TDirectory.Exists(FFolder) then
    TDirectory.Delete(FFolder, True);
end;

procedure TZipTests.ProgressWhileAddingAndReading;
begin
  for var Method in [zcDeflate, zcStored] do
  begin
    var Stream := TMemoryStream.Create;
    var Zip := TZipFile.Create;
    try
      Zip.OnProgress := Step;
      Zip.Open(Stream, zmWrite);
      Forget;
      Zip.Add(FData, 'a/b.bin', Method);
      if Method = zcDeflate then
        CheckSteps('a/b.bin');
      Zip.Close;

      Stream.Position := 0;
      Zip.Open(Stream, zmRead);
      Forget;
      var Back: TBytes;
      Zip.Read('a/b.bin', Back);
      if Method = zcDeflate then
        CheckSteps('a/b.bin');
      Chk.AreEqual(Length(FData), Length(Back));
      Chk.IsTrue(CompareMem(@FData[0], @Back[0], Length(Back)), 'the same bytes');

      { and without it }
      Zip.OnProgress := nil;
      Zip.Read('a/b.bin', Back);
      Chk.IsTrue(CompareMem(@FData[0], @Back[0], Length(Back)), 'the same bytes without it');
    finally
      Zip.Free;
      Stream.Free;
    end;
  end;
end;

procedure TZipTests.ProgressWhileExtracting;
begin
  var Stream := TMemoryStream.Create;
  var Zip := TZipFile.Create;
  try
    Zip.Open(Stream, zmWrite);
    Zip.Add(FData, 'a/b.bin');
    Zip.Close;
    Stream.Position := 0;
    Zip.Open(Stream, zmRead);
    Zip.OnProgress := Step;
    Zip.ExtractAll(FFolder);
    CheckSteps(TPath.Combine(FFolder, 'a\b.bin'));
    var Back := TFile.ReadAllBytes(TPath.Combine(FFolder, 'a\b.bin'));
    Chk.IsTrue((Length(Back) = Length(FData)) and CompareMem(@FData[0], @Back[0], Length(Back)), 'the file');
  finally
    Zip.Free;
    Stream.Free;
  end;
end;

procedure TZipTests.StoppedAddLeavesArchive;
begin
  for var StopAt in [Int64(100000), Int64(500000)] do
  begin
    var Stream := TMemoryStream.Create;
    var Zip := TZipFile.Create;
    try
      Zip.Open(Stream, zmWrite);
      Zip.Add(FData, 'first.bin');
      FStopAt := StopAt;
      Zip.OnProgress := Step;
      var Stopped := False;
      try
        Zip.Add(FData, 'second.bin');
      except
        on EStopped do
          Stopped := True;
      end;
      Chk.IsTrue(Stopped);
      FStopAt := 0;
      Zip.Close;
      Stream.Position := 0;
      Zip.Open(Stream, zmRead);
      Chk.AreEqual(1, Zip.FileCount);
      var Back: TBytes;
      Zip.Read('first.bin', Back);
      Chk.AreEqual(Length(FData), Length(Back));
    finally
      Zip.Free;
      Stream.Free;
    end;
  end;
end;

procedure TZipTests.StoppedExtractMakesNoFile;
begin
  var Stream := TMemoryStream.Create;
  var Zip := TZipFile.Create;
  try
    Zip.Open(Stream, zmWrite);
    Zip.Add(FData, 'b.bin');
    Zip.Close;
    Stream.Position := 0;
    Zip.Open(Stream, zmRead);
    Zip.OnProgress := Step;
    FStopAt := 100000;
    var Stopped := False;
    try
      Zip.Extract('b.bin', FFolder);
    except
      on EStopped do
        Stopped := True;
    end;
    Chk.IsTrue(Stopped);
    Chk.IsFalse(TFile.Exists(TPath.Combine(FFolder, 'b.bin')));
  finally
    Zip.Free;
    Stream.Free;
  end;
end;

procedure TZipTests.FoldersAndEmptyFiles;
begin
  var Stream := TMemoryStream.Create;
  var Zip := TZipFile.Create;
  try
    Zip.OnProgress := Step;
    Zip.Open(Stream, zmWrite);
    Zip.Add(TBytes(nil), 'folder/');
    Zip.Add(TBytes(nil), 'empty.txt');
    Zip.Close;
    Stream.Position := 0;
    Zip.Open(Stream, zmRead);
    Zip.ExtractAll(FFolder);
    Chk.IsTrue(TDirectory.Exists(TPath.Combine(FFolder, 'folder')));
    Chk.IsTrue(TFile.Exists(TPath.Combine(FFolder, 'empty.txt')));
  finally
    Zip.Free;
    Stream.Free;
  end;
end;

initialization
  RegisterTest(TZipTests);

end.
