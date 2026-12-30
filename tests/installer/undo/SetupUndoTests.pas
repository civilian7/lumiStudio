unit SetupUndoTests;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  fpcunit,
  testregistry,
  Setup.Common,
  Setup.Undo;
{$ENDREGION}

type
  TSetupUndoTests = class(TTestCase)
  strict private
    FDir, FStaging, FTarget, FNew, FOld: string;
    function Hold(const AFileName: string): THandle;
    procedure Replaced(AUndo: TUndo);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure OldFile_ComesBack;
    procedure HeldFile_IsKeptAndComesBackLater;
    procedure HeldFileOutsideTheStaging_IsKept;
  end;

implementation

procedure TSetupUndoTests.SetUp;
begin
  FDir := TPath.Combine(ExtractFilePath(ParamStr(0)), 'undo-' + IntToStr(GetCurrentProcessId));
  FStaging := FDir + '\is-test.tmp';
  TDirectory.CreateDirectory(FStaging);
  FTarget := FDir + '\program.txt';
  FNew := FStaging + '\1';
  FOld := FStaging + '\2';
  TFile.WriteAllText(FTarget, 'old');
  TFile.WriteAllText(FNew, 'new');
end;

procedure TSetupUndoTests.TearDown;
begin
  TDirectory.Delete(FDir, True);
end;

{ as a virus scanner may }
function TSetupUndoTests.Hold(const AFileName: string): THandle;
begin
  Result := CreateFile(PChar(AFileName), GENERIC_READ, 0, nil, OPEN_EXISTING, 0, 0);
  CheckTrue(Result <> INVALID_HANDLE_VALUE);
end;

procedure TSetupUndoTests.Replaced(AUndo: TUndo);
begin
  AUndo.Open(FStaging + '\' + JournalName);
  AUndo.ReplaceFile(FNew, FTarget, FOld);
  CheckEquals('new', TFile.ReadAllText(FTarget));
end;

procedure TSetupUndoTests.OldFile_ComesBack;
begin
  var Undo := autofree TUndo.Create;
  Replaced(Undo);
  CheckTrue(Undo.TakeBack(FStaging));
  CheckEquals('old', TFile.ReadAllText(FTarget));
  CheckFalse(TDirectory.Exists(FStaging));
end;

procedure TSetupUndoTests.HeldFile_IsKeptAndComesBackLater;
begin
  var Undo := autofree TUndo.Create;
  Replaced(Undo);
  var Held := Hold(FOld);
  try
    CheckFalse(Undo.TakeBack(FStaging));
    CheckTrue(TFile.Exists(FOld), 'the only copy');
    CheckTrue(TFile.Exists(FStaging + '\' + JournalName));
    var Refused := False;
    try
      TUndo.Recover(FDir);
    except
      on ESetupError do
        Refused := True;
    end;
    CheckTrue(Refused, 'no new installation over it');
  finally
    CloseHandle(Held);
  end;
  TUndo.Recover(FDir);
  CheckEquals('old', TFile.ReadAllText(FTarget));
  CheckFalse(TDirectory.Exists(FStaging));
end;

procedure TSetupUndoTests.HeldFileOutsideTheStaging_IsKept;
begin
  FOld := FDir + '\is-beside.tmp';
  var Undo := autofree TUndo.Create;
  Undo.NoteTemporary(FOld);
  Replaced(Undo);
  var Held := Hold(FOld);
  CheckFalse(Undo.TakeBack(FStaging));
  CloseHandle(Held);
  CheckTrue(TFile.Exists(FOld), 'the only copy');
  TUndo.Recover(FDir);
  CheckEquals('old', TFile.ReadAllText(FTarget));
end;

initialization
  RegisterTest(TSetupUndoTests);
end.
