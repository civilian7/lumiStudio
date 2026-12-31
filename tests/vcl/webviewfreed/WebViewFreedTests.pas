unit WebViewFreedTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  fpcunit,
  testregistry,
  TestChk,
  FreedMemory,
  Vcl.Forms,
  Vcl.Controls,
  Vcl.Edge;
{$ENDREGION}

type
  TWebViewFreedTests = class(TTestCase)
  private
    FForm: TForm;
    FReady: Boolean;
    function NewView: TWebView;
    procedure Ready(Sender: TObject);
    procedure Wait(AMilliseconds: Integer; AForReady: Boolean);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    { the browser came to a view that was gone: an access violation in whatever ran the message loop then (2026-12-28) }
    procedure Freed_BeforeItIsReady;
    { its window went after the lists it clears: they were used once more (2026-12-28) }
    procedure Freed_UsesNoListThatIsGone;
  end;

implementation

{ what the library written in C++ freed is given away again and filled: the browser that comes later finds no view in it }
procedure FillNativeHeap(var ABlocks: TArray<Pointer>);
const
  Smallest = 512;
  Largest = 4096;
  OfEach = 40;
begin
  for var Size := Smallest div 16 to Largest div 16 do
    for var I := 1 to OfEach do
    begin
      var Block := HeapAlloc(GetProcessHeap, 0, Size * 16);
      FillChar(Block^, Size * 16, $F0);
      ABlocks := ABlocks + [Block];
    end;
end;

procedure TWebViewFreedTests.SetUp;
begin
  FReady := False;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 300);
end;

procedure TWebViewFreedTests.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TWebViewFreedTests.Ready(Sender: TObject);
begin
  FReady := True;
end;

function TWebViewFreedTests.NewView: TWebView;
begin
  Result := TWebView.Create(FForm);
  Result.UserDataFolder := ExtractFilePath(ParamStr(0)) + 'webview-data';
  Result.OnReady := Ready;
  Result.Align := alClient;
  Result.Parent := FForm;
  FForm.Show;
end;

procedure TWebViewFreedTests.Wait(AMilliseconds: Integer; AForReady: Boolean);
begin
  var Started := GetTickCount64;
  while (GetTickCount64 - Started < AMilliseconds) and not (AForReady and FReady) do
  begin
    Application.ProcessMessages;
    Sleep(5);
  end;
end;

procedure TWebViewFreedTests.Freed_BeforeItIsReady;
begin
  if not TWebView.IsRuntimeInstalled then
    Ignore('no WebView2 runtime');
  { the first one waits for the browser's process, the others for a view in it }
  var Blocks: TArray<Pointer> := nil;
  var FreedEarly := 0;
  try
    for var I := 1 to 3 do
    begin
      var View := NewView;
      View.HandleNeeded;
      Application.ProcessMessages;
      { on a busy machine a view in the running browser can be ready at once: that round shows nothing }
      var WasReady := FReady;
      View.Free;
      FReady := False;
      if not WasReady then
        Inc(FreedEarly);
      FillNativeHeap(Blocks);
      Wait(1500, False);
      Chk.IsFalse(FReady, 'nobody is told');
    end;
    Chk.IsTrue(FreedEarly > 0, 'one freed before it is ready');
    { and the next one comes as ever }
    NewView;
    Wait(20000, True);
    Chk.IsTrue(FReady, 'the next view');
  finally
    for var Block in Blocks do
      HeapFree(GetProcessHeap, 0, Block);
  end;
end;

procedure TWebViewFreedTests.Freed_UsesNoListThatIsGone;
begin
  var View := NewView;
  View.HandleNeeded;
  FillFreed;
  try
    View.Free;
  finally
    EndFillFreed;
  end;
  Chk.AreEqual(0, FForm.ControlCount);
end;

initialization
  RegisterTest(TWebViewFreedTests);
end.
