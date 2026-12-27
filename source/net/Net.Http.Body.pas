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
  /// <summary>다음 조각을 준다. 거짓이거나 빈 조각이면 끝이다.</summary>
  TPieceSource = reference to function(out APiece: TBytes): Boolean;

  /// <summary>보낼 본문. 길이를 모르면 조각마다 chunk 로 싸서 준다.</summary>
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
    /// <summary>스트림의 지금 자리부터. ASize 가 음수면 끝까지이고, 크기를 물을 수 없는 스트림이면 길이를 모르는
    /// 본문이 된다. AOwned 면 함께 해제한다(만들다가 예외가 나도).</summary>
    constructor Create(AStream: TStream; AOwned: Boolean; ASize: Int64 = -1); overload;
    /// <summary>첫 조각을 여기서 받아 본다. 없으면 Size 가 0 이다.</summary>
    constructor Create(const ASource: TPieceSource); overload;
    destructor Destroy; override;
    /// <summary>다음 조각을 전선의 모양으로. 모두 준 뒤에는 거짓. 정한 길이보다 일찍 끝나면 예외.</summary>
    function Next(out APiece: TBytes): Boolean;
    /// <summary>처음부터 다시 줄 수 있게 한다. 못 하면 거짓.</summary>
    function Rewind: Boolean;
    /// <summary>한 번 보낸 뒤 다시 보낼 수 있는가(아직 아무것도 주지 않았으면 늘 그렇다).</summary>
    function CanRewind: Boolean;
    /// <summary>길이. 모르면 -1.</summary>
    property Size: Int64 read FSize;
    /// <summary>준 본문 바이트(chunk 의 틀은 빼고).</summary>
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
