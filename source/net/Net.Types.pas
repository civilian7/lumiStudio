unit Net.Types;

{ The values every network unit shares: failures, addresses, the answer of a send. Knows no OS. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>Kind of failure. nfInvalid means the request itself was wrong (address, method, header, unreadable body):
  /// retrying gives the same.</summary>
  TNetFailure = (nfNone, nfDns, nfRefused, nfUnreachable, nfTimeout, nfTls, nfProxy, nfClosed, nfProtocol, nfTooLarge,
    nfBusy, nfCancelled, nfInvalid);

  /// <summary>One failure: kind, readable text, original OS number. If the kind is nfNone it is not a failure.</summary>
  TNetError = record
    Kind: TNetFailure;
    Code: Integer;
    Text: string;
    class function None: TNetError; static;
    class function Make(AKind: TNetFailure; const AText: string; ACode: Integer = 0): TNetError; static;
    function Ok: Boolean;
  end;

  ENetError = class(Exception);

  /// <summary>Answer of a send. srQueued: taken. srFull: the backlog is at its limit (OnWritable comes). srClosed: closed.</summary>
  TSendResult = (srQueued, srFull, srClosed);

  TNetFamily = (nfaNone, nfaIpv4, nfaIpv6);

  /// <summary>Numeric address and port. Bytes are in network order, the port in this machine's order.</summary>
  TNetAddress = record
    Family: TNetFamily;
    Port: Word;
    Scope: Cardinal;
    Bytes: array[0..15] of Byte;
    /// <summary>Reads only numeric notation addresses. Names are not resolved.</summary>
    class function TryParse(const AText: string; APort: Word; out AAddress: TNetAddress): Boolean; static;
    class function Any(AFamily: TNetFamily; APort: Word): TNetAddress; static;
    function IsLoopback: Boolean;
    /// <summary>Address text (without port and brackets).</summary>
    function HostText: string;
  end;

implementation

{ TNetError }

class function TNetError.None: TNetError;
begin
  Result.Kind := nfNone;
  Result.Code := 0;
  Result.Text := '';
end;

class function TNetError.Make(AKind: TNetFailure; const AText: string; ACode: Integer): TNetError;
begin
  Result.Kind := AKind;
  Result.Code := ACode;
  Result.Text := AText;
end;

function TNetError.Ok: Boolean;
begin
  Result := Kind = nfNone;
end;

{ address text }

function ParseIpv4(const AText: string; ATarget: PByte): Boolean;
begin
  Result := False;
  var Parts := AText.Split(['.']);
  if Length(Parts) <> 4 then
    Exit;

  for var I := 0 to 3 do
  begin
    if (Length(Parts[I]) < 1) or (Length(Parts[I]) > 3) then
      Exit;

    var Value := 0;
    for var Digit in Parts[I] do
    begin
      if (Digit < '0') or (Digit > '9') then
        Exit;
      Value := Value * 10 + Ord(Digit) - Ord('0');
    end;

    if Value > 255 then
      Exit;
    ATarget[I] := Byte(Value);
  end;
  Result := True;
end;

{ hexadecimal groups separated by colons; the last one may be a dotted IPv4 address (RFC 4291, 2.2) }
function ParseGroups(const AText: string; ATarget: PByte; ARoom: Integer; out AUsed: Integer): Boolean;
begin
  AUsed := 0;
  if AText = '' then
    Exit(True);

  Result := False;
  var Parts := AText.Split([':']);
  for var I := 0 to High(Parts) do
  begin
    if (I = High(Parts)) and (Pos('.', Parts[I]) > 0) then
    begin
      if (AUsed + 4 > ARoom) or not ParseIpv4(Parts[I], ATarget + AUsed) then
        Exit;
      Inc(AUsed, 4);
      Exit(True);
    end;

    var Value := 0;
    if (Length(Parts[I]) < 1) or (Length(Parts[I]) > 4) or (AUsed + 2 > ARoom)
      or not TryStrToInt('$' + Parts[I], Value) then
      Exit;
    ATarget[AUsed] := Byte(Value shr 8);
    ATarget[AUsed + 1] := Byte(Value);
    Inc(AUsed, 2);
  end;
  Result := True;
end;

function ParseIpv6(const AText: string; ATarget: PByte): Boolean;
var
  Tail: array[0..15] of Byte;
  HeadUsed, TailUsed: Integer;
begin
  FillChar(ATarget^, 16, 0);
  var Gap := Pos('::', AText);
  if Gap = 0 then
    Exit(ParseGroups(AText, ATarget, 16, HeadUsed) and (HeadUsed = 16));

  Result := ParseGroups(Copy(AText, 1, Gap - 1), ATarget, 14, HeadUsed)
    and ParseGroups(Copy(AText, Gap + 2, MaxInt), @Tail[0], 14 - HeadUsed, TailUsed);
  if Result and (TailUsed > 0) then
    Move(Tail[0], ATarget[16 - TailUsed], TailUsed);
end;

{ TNetAddress }

class function TNetAddress.TryParse(const AText: string; APort: Word; out AAddress: TNetAddress): Boolean;
begin
  AAddress := Any(nfaIpv4, APort);
  if ParseIpv4(AText, @AAddress.Bytes[0]) then
    Exit(True);

  AAddress := Any(nfaIpv6, APort);
  Result := (Pos(':', AText) > 0) and ParseIpv6(AText, @AAddress.Bytes[0]);
  if not Result then
    AAddress := Any(nfaNone, 0);
end;

class function TNetAddress.Any(AFamily: TNetFamily; APort: Word): TNetAddress;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Family := AFamily;
  Result.Port := APort;
end;

function TNetAddress.IsLoopback: Boolean;
begin
  if Family = nfaIpv4 then
    Exit(Bytes[0] = 127);

  Result := (Family = nfaIpv6) and (Bytes[15] = 1);
  for var I := 0 to 14 do
    Result := Result and (Bytes[I] = 0);
end;

function TNetAddress.HostText: string;
begin
  Result := '';
  if Family = nfaIpv4 then
    Exit(Format('%d.%d.%d.%d', [Bytes[0], Bytes[1], Bytes[2], Bytes[3]]));
  if Family = nfaNone then
    Exit;

  { RFC 5952: the longest run of two or more zero groups becomes "::" }
  var BestStart := -1;
  var BestCount := 1;
  var Start := 0;
  while Start < 8 do
  begin
    var Count := 0;
    while (Start + Count < 8) and (Bytes[(Start + Count) * 2] = 0) and (Bytes[(Start + Count) * 2 + 1] = 0) do
      Inc(Count);
    if Count > BestCount then
    begin
      BestStart := Start;
      BestCount := Count;
    end;
    Inc(Start, Count + 1);
  end;

  var Group := 0;
  while Group < 8 do
    if Group = BestStart then
    begin
      Result := Result + '::';
      Inc(Group, BestCount);
    end
    else
    begin
      if (Result <> '') and not Result.EndsWith(':') then
        Result := Result + ':';
      Result := Result + LowerCase(IntToHex(Bytes[Group * 2] * 256 + Bytes[Group * 2 + 1], 1));
      Inc(Group);
    end;
end;

end.
