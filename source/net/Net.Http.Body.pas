unit Net.Http.Body;

{ The body of a request as pieces ready for the wire, wherever it comes from. One thread at a time. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Net.Types;
{$ENDREGION}

type
  /// <summary>Gives the next piece. False or an empty piece means the end.</summary>
  TPieceSource = reference to function(out APiece: TBytes): Boolean;

  /// <summary>The body to send. If the length is unknown, each piece is wrapped as a chunk.</summary>
  TRequestBody = class
  strict private
    const
      PieceBytes = 64 * 1024;
    var
      FBytes: TBytes;
      FStream: TStream;
      FOwned: Boolean;
      FStart: Int64;
      FSource: TPieceSource;
      FFirst: TBytes;
      FHasFirst: Boolean;
      FSize: Int64;
      FCanRewind: Boolean;
      { bytes given out, and whether everything was }
      FGiven: Int64;
      FEnded: Boolean;
    function NextOfSource: TBytes;
  public
    constructor Create(const ABytes: TBytes); overload;
    /// <summary>From the current position of the stream. If ASize is negative it goes to the end, and for a stream whose
    /// size cannot be queried it becomes a body of unknown length. With AOwned it is freed together (even if an
    /// exception is raised during creation).</summary>
    constructor Create(AStream: TStream; AOwned: Boolean; ASize: Int64 = -1); overload;
    /// <summary>Takes the first piece here. If there is none, Size is 0.</summary>
    constructor Create(const ASource: TPieceSource); overload;
    destructor Destroy; override;
    /// <summary>The next piece in its wire form. False after everything has been given. Raises if it ends earlier than the
/// stated length.</summary>
    function Next(out APiece: TBytes): Boolean;
    /// <summary>Makes it possible to give it again from the start. False if it cannot.</summary>
    function Rewind: Boolean;
    /// <summary>Whether it can be sent again after being sent once (always so if nothing has been given yet).</summary>
    function CanRewind: Boolean;
    /// <summary>Length. -1 if unknown.</summary>
    property Size: Int64 read FSize;
    /// <summary>Body bytes given (excluding the chunk framing).</summary>
    property Given: Int64 read FGiven;
  end;

implementation

{$REGION 'uses'}
uses
  Net.Http.Wire;
{$ENDREGION}

constructor TRequestBody.Create(const ABytes: TBytes);
begin
  inherited Create;
  FBytes := ABytes;
  FSize := Length(ABytes);
  FCanRewind := True;
end;

constructor TRequestBody.Create(AStream: TStream; AOwned: Boolean; ASize: Int64);
begin
  inherited Create;
  { first, so that the destructor finds them when something below raises }
  FStream := AStream;
  FOwned := AOwned;
  FSize := ASize;
  FCanRewind := True;
  try
    FStart := FStream.Position;
    if ASize < 0 then
      FSize := FStream.Size - FStart;
  except
    { a pipe, or something that unpacks }
    on Exception do
      FCanRewind := False;
  end;
  if FSize < 0 then
    FSize := -1;
end;

constructor TRequestBody.Create(const ASource: TPieceSource);
begin
  inherited Create;
  FSource := ASource;
  FSize := -1;
  if ASource(FFirst) and (FFirst <> nil) then
    FHasFirst := True
  else
    FSize := 0;
end;

destructor TRequestBody.Destroy;
begin
  if FOwned then
    FStream.Free;
  inherited;
end;

function TRequestBody.CanRewind: Boolean;
begin
  Result := FCanRewind or (FGiven = 0) and not FEnded;
end;

function TRequestBody.Rewind: Boolean;
begin
  Result := CanRewind;
  if not Result or ((FGiven = 0) and not FEnded) then
    Exit;
  if FStream <> nil then
    FStream.Position := FStart;
  FGiven := 0;
  FEnded := False;
end;

function TRequestBody.NextOfSource: TBytes;
begin
  Result := nil;
  if FHasFirst then
  begin
    Result := FFirst;
    FFirst := nil;
    FHasFirst := False;
  end
  else if not FSource(Result) then
    Result := nil;
end;

function TRequestBody.Next(out APiece: TBytes): Boolean;
begin
  APiece := nil;
  Result := False;
  if FEnded or (FSize = FGiven) then
    Exit;

  var Wanted := Int64(PieceBytes);
  if (FSize >= 0) and (FSize - FGiven < Wanted) then
    Wanted := FSize - FGiven;
  if Assigned(FSource) then
    APiece := NextOfSource
  else if FStream <> nil then
  begin
    SetLength(APiece, Integer(Wanted));
    var Count := FStream.Read(APiece[0], Integer(Wanted));
    if Count < 0 then
      Count := 0;
    SetLength(APiece, Count);
  end
  else if Wanted = Length(FBytes) then
    APiece := FBytes
  else
    APiece := Copy(FBytes, Integer(FGiven), Integer(Wanted));

  Result := True;
  Inc(FGiven, Length(APiece));
  if FSize >= 0 then
  begin
    if APiece = nil then
      raise ENetError.CreateFmt('the body ended after %d of %d bytes', [FGiven, FSize]);
  end
  else if APiece = nil then
  begin
    FEnded := True;
    APiece := BuildLastChunk;
  end
  else
  begin
    { a variable of its own: the result may be built in place }
    var Plain := APiece;
    APiece := BuildChunk(@Plain[0], Length(Plain));
  end;
end;

end.
