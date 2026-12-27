{ Pictures drawn in memory by threads that never asked for COM: reports and charts are made by workers. }
unit BitmapThreadTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.UITypes,
  Winapi.Windows,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Graphics,
  Vcl.Canvas,
  Vcl.Direct2D,
  Vcl.Wic;
{$ENDREGION}

type
  TBitmapThreadTests = class(TTestCase)
  published
    /// <summary>Every thread's PNG is the main thread's, byte for byte, and no two canvases share a number.</summary>
    procedure Workers_DrawWhatTheMainThreadDraws;
    procedure Workers_DecodeAndEncode;
  end;

implementation

const
  WorkerCount = 8;
  RoundCount = 20;

type
  TWork = reference to procedure(AIndex: Integer);

  TWorker = class(TThread)
  private
    FFailure: string;
    FIndex: Integer;
    FStart: TEvent;
    FWork: TWork;
  protected
    procedure Execute; override;
  end;

procedure TWorker.Execute;
begin
  FStart.WaitFor(INFINITE);
  try
    for var Round := 1 to RoundCount do
      FWork(FIndex);
  except
    on E: Exception do
      FFailure := E.ClassName + ': ' + E.Message;
  end;
end;

{ all at once; the first thread's failure, or nothing }
function RunTogether(const AWork: TWork): string;
begin
  Result := '';
  var Start := TEvent.Create(nil, True, False, '');
  var Workers: TArray<TWorker>;
  SetLength(Workers, WorkerCount);
  try
    for var I := 0 to High(Workers) do
    begin
      Workers[I] := TWorker.Create(True);
      Workers[I].FIndex := I;
      Workers[I].FStart := Start;
      Workers[I].FWork := AWork;
      Workers[I].Start;
    end;

    Start.SetEvent;
    for var I := 0 to High(Workers) do
    begin
      Workers[I].WaitFor;
      if (Result = '') and (Workers[I].FFailure <> '') then
        Result := Workers[I].FFailure;
    end;
  finally
    for var I := 0 to High(Workers) do
      Workers[I].Free;
    Start.Free;
  end;
end;

function DrawnPng(out AId: Cardinal): TBytes;
begin
  var Canvas := TD2DBitmapCanvas.Create(120, 40);
  try
    AId := Canvas.Id;
    if not Canvas.BeginDraw then
      raise Exception.Create('BeginDraw');

    Canvas.Clear(clWhite);
    Canvas.FillRect(Rect(4, 4, 60, 30), clNavy);
    Canvas.DrawText('가나 Ab', 64, 8, clBlack);
    Canvas.EndDraw;
    Result := Canvas.ToPngBytes;
  finally
    Canvas.Free;
  end;
end;

procedure TBitmapThreadTests.Workers_DrawWhatTheMainThreadDraws;
begin
  var Wanted: TBytes;
  var Ids: array[0..WorkerCount * RoundCount] of Cardinal;
  var IdCount := 0;
  Wanted := DrawnPng(Ids[0]);
  Chk.IsTrue(Length(Wanted) > 100, 'the main thread draws');

  var Failure := RunTogether(
    procedure(AIndex: Integer)
    begin
      var Id: Cardinal;
      var Drawn := DrawnPng(Id);
      Ids[AtomicIncrement(IdCount)] := Id;
      if (Length(Drawn) <> Length(Wanted)) or not CompareMem(Drawn, Wanted, Length(Wanted)) then
        raise Exception.Create('another picture');
    end);

  Chk.AreEqual('', Failure);
  Chk.AreEqual(WorkerCount * RoundCount, IdCount);
  for var I := 1 to IdCount do
  begin
    for var J := 0 to I - 1 do
    begin
      if Ids[I] = Ids[J] then
        Fail(Format('two canvases have the number %d', [Ids[I]]));
    end;
  end;
end;

procedure TBitmapThreadTests.Workers_DecodeAndEncode;
begin
  var Id: Cardinal;
  var Png := DrawnPng(Id);
  Chk.AreEqual('', RunTogether(
    procedure(AIndex: Integer)
    begin
      var Bitmap := TWic.LoadFromBytes(Png);
      try
        if (Bitmap = nil) or (Bitmap.Width <> 120) or (Bitmap.Height <> 40) then
          raise Exception.Create('not decoded');
      finally
        Bitmap.Free;
      end;
    end));
end;

initialization
  RegisterTest(TBitmapThreadTests);

end.
