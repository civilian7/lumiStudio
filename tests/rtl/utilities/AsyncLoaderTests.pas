/// <summary>System.Async's Target after its component is freed; System.DllLoader's search without the current folder.</summary>
unit AsyncLoaderTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.IOUtils,
{$IFDEF MSWINDOWS}
  Winapi.Windows,
{$ELSE}
  PosixNames,
{$ENDIF}
  fpcunit,
  testregistry,
  TestChk,
  System.Async,
  System.DllLoader;
{$ENDREGION}

type
  TAsyncLoaderTests = class(TTestCase)
  private
    function RunWithTarget(AFreeTarget: Boolean): Integer;
  published
    procedure Async_LiveTargetIsCalledBack;
    procedure Async_FreedTargetIsNotCalledBack;
    procedure DllLoader_DoesNotLookInTheCurrentFolder;
  end;

implementation

{ A task whose Target is freed while it runs: the task kept the component's address and asked it whether it was alive
  when the work ended - an object that was gone. It keeps a guard the component tells of its end. }
function TAsyncLoaderTests.RunWithTarget(AFreeTarget: Boolean): Integer;
begin
  var Calls := 0;
  var Gate := TEvent.Create(nil, True, False, '');
  var Left := TEvent.Create(nil, True, False, '');
  var Target := TComponent.Create(nil);
  try
    TAsync.Start<Integer>(
      function: Integer
      begin
        Gate.WaitFor(5000);
        Left.SetEvent;
        Result := 7;
      end)
      .Target(Target)
      .OnSuccess(
        procedure(AValue: Integer)
        begin
          Inc(Calls, AValue);
        end)
      .OnFinally(
        procedure
        begin
          Inc(Calls, 100);
        end)
      .Launch;

    if AFreeTarget then
    begin
      FreeAndNil(Target);
      { what stood there is something else now }
      for var I := 1 to 64 do
        TObject.Create.Free;
    end;
    Gate.SetEvent;
    Chk.IsTrue(Left.WaitFor(5000) = wrSignaled, 'the work ran');
    { what the task queues for the main thread }
    for var I := 1 to 30 do
    begin
      CheckSynchronize(10);
      Sleep(10);
    end;
    Result := Calls;
  finally
    Target.Free;
    Gate.Free;
    Left.Free;
  end;
end;

procedure TAsyncLoaderTests.Async_LiveTargetIsCalledBack;
begin
  Chk.AreEqual(107, RunWithTarget(False), 'success and finally');
end;

procedure TAsyncLoaderTests.Async_FreedTargetIsNotCalledBack;
begin
  { OnFinally runs whatever became of the target (System.Async's rule); OnSuccess is the target's }
  Chk.AreEqual(100, RunWithTarget(True), 'finally alone: no success for a component that is gone');
end;

{ A library asked for by name is not taken from the current folder - the folder a file dialog was last in, a
  document's folder: a DLL of that name lying there was loaded. }
procedure TAsyncLoaderTests.DllLoader_DoesNotLookInTheCurrentFolder;
begin
  var Folder := TPath.Combine(ExtractFilePath(ParamStr(0)), 'dllprobe');
  var Name := 'lumiprobe' + GetCurrentProcessId.ToString + '.dll';
  var Before := GetCurrentDir;
  TDirectory.CreateDirectory(Folder);
  try
{$IFDEF MSWINDOWS}
    var SystemFolder: array[0..MAX_PATH] of Char;
    GetSystemDirectory(SystemFolder, MAX_PATH);
    var Real := TPath.Combine(SystemFolder, 'version.dll');
{$ELSE}
    var Real := '/lib64/libz.so.1';
{$ENDIF}
    { a real library under a name nothing else has }
    TFile.Copy(Real, TPath.Combine(Folder, Name), True);
    SetCurrentDir(Folder);

    var Module := TDllLoader.Load(Name);
    if Module <> 0 then
      FreeLibrary(Module);
    Chk.IsTrue(Module = 0, 'not found by its name alone');

    Module := TDllLoader.Load(TPath.Combine(Folder, Name));
    Chk.IsTrue(Module <> 0, 'found by its full path');
    FreeLibrary(Module);
  finally
    SetCurrentDir(Before);
    TDirectory.Delete(Folder, True);
  end;
end;

initialization
  RegisterTest(TAsyncLoaderTests);

end.
