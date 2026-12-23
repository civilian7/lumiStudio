/// <summary>The frames an error window and an exception report show (System.StackWalk, System.ExceptionReport).</summary>
unit CallStackTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  fpcunit,
  testregistry,
  TestChk,
  System.StackWalk,
  System.ExceptionReport;
{$ENDREGION}

type
  TCallStackTests = class(TTestCase)
  published
    procedure Program_EndsAtItsOwnBegin;
    procedure Thread_LosesWindowsStart;
    procedure OnlyWindowsFrames_AreAllKept;
    procedure CutStack_IsLeftAlone;
    procedure ModulesWithoutLines_AreNamedOnce;
    procedure Report_LeavesTheStartOut;
  end;

implementation

type
  TFrames = TArray<CodePointer>;

function RtlCaptureStackBackTrace(ASkip, ACount: Cardinal; AFrames: PCodePointer; AHash: Pointer): Word; stdcall;
  external 'ntdll.dll';

function CurrentFrames: TFrames;
begin
  SetLength(Result, 60);
  SetLength(Result, RtlCaptureStackBackTrace(0, 60, @Result[0], nil));
end;

function LineOf(AAddress: CodePointer): string;
begin
  Result := string(BackTraceStrFunc(AAddress));
end;

procedure TCallStackTests.Program_EndsAtItsOwnBegin;
begin
  var Frames := CurrentFrames;
  var Kept := SCWithoutStartFrames(@Frames[0], Length(Frames));
  Chk.IsTrue(Kept < Length(Frames), 'the start is left out');
  Chk.IsTrue(LineOf(Frames[Kept - 1]).Contains('CallStackTest.fpr'), 'the last one: ' + LineOf(Frames[Kept - 1]));
end;

procedure TCallStackTests.Thread_LosesWindowsStart;
begin
  var Frames: TFrames;
  var Thread := autofree TThread.CreateAnonymousThread(
    procedure
    begin
      Frames := CurrentFrames;
    end);
  Thread.FreeOnTerminate := False;
  Thread.Start;
  Thread.WaitFor;
  var Kept := SCWithoutStartFrames(@Frames[0], Length(Frames));
  Chk.AreEqual(Length(Frames) - 2, Kept, 'RtlUserThreadStart and BaseThreadInitThunk');
end;

{ a waiting thread: nothing would be left to see }
procedure TCallStackTests.OnlyWindowsFrames_AreAllKept;
begin
  var Address := CodePointer(GetProcAddress(GetModuleHandle('ntdll.dll'), 'NtWaitForSingleObject'));
  var Frames: TFrames := [Address, Address];
  Chk.AreEqual(2, SCWithoutStartFrames(@Frames[0], 2));
  Chk.AreEqual(0, SCWithoutStartFrames(nil, 0), 'no frames');
end;

procedure TCallStackTests.CutStack_IsLeftAlone;
begin
  var Frames := CurrentFrames;
  Chk.AreEqual(3, SCWithoutStartFrames(@Frames[0], 3), 'the outer frames were not caught');
end;

procedure TCallStackTests.ModulesWithoutLines_AreNamedOnce;
begin
  var Frames := CurrentFrames;
  Chk.AreEqual(0, Length(ModulesWithoutLines(Frames)), 'this program has its lines');
  var Module := LoadLibrary('lumiripgrep.dll');
  Chk.IsTrue(Module <> 0, 'a library without debug information');
  try
    var Inside := CodePointer(NativeUInt(Module) + $1000);
    var Names := ModulesWithoutLines([Inside, Frames[0], Inside, Frames[1]]);
    Chk.AreEqual(1, Length(Names), string.Join(' ', Names));
    Chk.AreEqual('lumiripgrep.dll', Names[0].ToLower);
  finally
    FreeLibrary(Module);
  end;
end;

procedure TCallStackTests.Report_LeavesTheStartOut;
begin
  var Frames := CurrentFrames;
  var Error := autofree Exception.Create('told');
  var Text := ExceptionReportText(Error, Frames[0], Length(Frames) - 1, @Frames[1]);
  Text := Text.Substring(0, Text.IndexOf('Earlier exceptions:'));
  Chk.IsTrue(Text.Contains('CallStackTest.fpr'), Text);
  Chk.IsFalse(Text.Contains('main_wrapper'), 'the way to begin');
  Chk.IsFalse(Text.Contains('mainCRTStartup'), 'the entry point');
  Chk.IsFalse(Text.Contains('without debug information'), 'it has it');
end;

initialization
  RegisterTest(TCallStackTests);

end.
