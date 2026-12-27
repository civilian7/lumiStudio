unit BenchHttpProtocol;

{ THROWAWAY: just enough HTTP/1.1 to measure the transport. Requests without a body, split or pipelined over reads as
  they come. The real parser is Net.Http.Wire's task and shares nothing with this. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Net.Types,
  Net.Protocol;
{$ENDREGION}

type
  /// <summary>머리 하나마다 nkProtocol 통지 하나(Data = 빈 줄까지의 머리).</summary>
  TBenchHttpProtocol = class(TNetProtocol)
  strict private
    { the start of a head whose end has not come yet }
    FHeld: TBytes;
  public
    procedure Received(AData: PByte; ACount: Integer; var AOutput: TNetOutput); override;
  end;

implementation

const
  MaxHead = 16384;

{ the position after the empty line, or -1 }
function EndOfHead(AData: PByte; AStart, ACount: Integer): Integer;
begin
  var Position := AStart + 3;
  while Position < ACount do
  begin
    if (AData[Position] = 10) and (AData[Position - 1] = 13) and (AData[Position - 2] = 10)
      and (AData[Position - 3] = 13) then
      Exit(Position + 1);
    Inc(Position);
  end;
  Result := -1;
end;

procedure TBenchHttpProtocol.Received(AData: PByte; ACount: Integer; var AOutput: TNetOutput);
begin
  if Length(FHeld) > 0 then
  begin
    var Old := Length(FHeld);
    SetLength(FHeld, Old + ACount);
    Move(AData^, FHeld[Old], ACount);
    AData := @FHeld[0];
    ACount := Old + ACount;
  end;

  var Start := 0;
  while Start < ACount do
  begin
    var Finish := EndOfHead(AData, Start, ACount);
    if Finish < 0 then
      Break;

    var Head: TBytes;
    SetLength(Head, Finish - Start);
    Move(AData[Start], Head[0], Finish - Start);
    AOutput.Emit(TNetNotice.Create(nkProtocol, Head));
    Start := Finish;
  end;

  if ACount - Start > MaxHead then
  begin
    AOutput.Fail(nfTooLarge, 'request head too large');
    Exit;
  end;

  var Rest: TBytes := nil;
  if Start < ACount then
  begin
    SetLength(Rest, ACount - Start);
    Move(AData[Start], Rest[0], ACount - Start);
  end;
  FHeld := Rest;
end;

end.
