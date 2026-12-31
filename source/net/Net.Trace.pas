{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       Observability: W3C Trace Context (traceparent parsing/generation/propagation)                 }
{                                                                              }
{******************************************************************************}
unit Net.Trace;

{
  Handling of the traceparent header of W3C Trace Context (https://www.w3.org/TR/trace-context/).
    traceparent = <version=00>-<trace-id:32hex>-<parent-id:16hex>-<flags:2hex>

  Propagation model: the server keeps the trace-id of the incoming traceparent and makes a new span-id to create a
  child span (FromIncoming). If there is no incoming header or it is invalid, a new root (NewRoot).
  Span export (OTLP) is out of scope: the focus is context propagation/correlation.
}

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>W3C trace context (one span). Propagate Traceparent as a header on downstream calls.</summary>
  TTraceContext = record
    TraceId: string;    // 32 hex (lower case)
    ParentId: string;   // 16 hex: the parent (incoming) span. '' if root
    SpanId: string;     // 16 hex: this span
    Sampled: Boolean;
    /// <summary>Builds the traceparent string ("00-trace-span-flags").</summary>
    function Traceparent: string;
    /// <summary>Whether it is a valid context (trace/span length and hex).</summary>
    function IsValid: Boolean;
    /// <summary>A new root context (new trace-id + span-id).</summary>
    class function NewRoot(const ASampled: Boolean = True): TTraceContext; static;
    /// <summary>Parses a traceparent header (IsValid=False on failure).</summary>
    class function Parse(const AHeader: string): TTraceContext; static;
    /// <summary>Creates a child span from an incoming header. If valid keeps the trace-id with a new span, otherwise a new root.</summary>
    class function FromIncoming(const AHeader: string): TTraceContext; static;
  end;

/// <summary>Lower-case hex of ALen random bytes (e.g. 16→32 digits). For generating trace/span ids.</summary>
function NewHexId(const AByteLen: Integer): string;

implementation

{$REGION 'helpers'}
function BytesToHex(const ABytes: TBytes): string;
const
  HEX: array[0..15] of Char = '0123456789abcdef';
var
  I: Integer;
begin
  SetLength(Result, Length(ABytes) * 2);
  for I := 0 to High(ABytes) do
  begin
    Result[I * 2 + 1] := HEX[ABytes[I] shr 4];
    Result[I * 2 + 2] := HEX[ABytes[I] and $0F];
  end;
end;

function NewHexId(const AByteLen: Integer): string;
var
  LBytes: TBytes;
  LGuid: TGUID;
  LOff, LCopy: Integer;
begin
  SetLength(LBytes, AByteLen);
  LOff := 0;
  // GUID(16B 난수)를 이어붙여 원하는 바이트 수를 채운다
  while (LOff < AByteLen) do
  begin
    LGuid := TGUID.NewGuid;
    LCopy := AByteLen - LOff;
    if (LCopy > SizeOf(LGuid)) then LCopy := SizeOf(LGuid);
    Move(LGuid, LBytes[LOff], LCopy);
    Inc(LOff, LCopy);
  end;
  Result := BytesToHex(LBytes);
end;

function IsHex(const AStr: string; const ALen: Integer): Boolean;
var
  C: Char;
begin
  if (Length(AStr) <> ALen) then Exit(False);
  for C in AStr do
    if not (CharInSet(C, ['0'..'9', 'a'..'f', 'A'..'F'])) then Exit(False);
  Result := True;
end;

function IsAllZero(const AStr: string): Boolean;
var
  C: Char;
begin
  for C in AStr do
    if (C <> '0') then Exit(False);
  Result := True;
end;
{$ENDREGION}

{$REGION 'TTraceContext'}
function TTraceContext.Traceparent: string;
begin
  if Sampled then
    Result := '00-' + TraceId + '-' + SpanId + '-01'
  else
    Result := '00-' + TraceId + '-' + SpanId + '-00';
end;

function TTraceContext.IsValid: Boolean;
begin
  Result := IsHex(TraceId, 32) and not IsAllZero(TraceId)
    and IsHex(SpanId, 16) and not IsAllZero(SpanId);
end;

class function TTraceContext.NewRoot(const ASampled: Boolean): TTraceContext;
begin
  Result.TraceId := NewHexId(16);   // 16B → 32 hex
  Result.ParentId := '';
  Result.SpanId := NewHexId(8);     // 8B → 16 hex
  Result.Sampled := ASampled;
end;

class function TTraceContext.Parse(const AHeader: string): TTraceContext;
var
  LParts: TArray<string>;
  LFlags: Integer;
begin
  Result := Default(TTraceContext);
  if (AHeader = '') then Exit;

  LParts := AHeader.Split(['-']);
  if (Length(LParts) < 4) then Exit;
  if (LParts[0] <> '00') then Exit;            // version 00 만 지원
  if not IsHex(LParts[1], 32) or IsAllZero(LParts[1]) then Exit;
  if not IsHex(LParts[2], 16) or IsAllZero(LParts[2]) then Exit;
  if not IsHex(LParts[3], 2) then Exit;

  Result.TraceId := LParts[1].ToLower;
  // 수신 traceparent 의 span-id 만 보존. ParentId 는 의미상 미정(우리는 root 가 아니지만
  // 수신단에서는 alias 없음). FromIncoming 이 LIn.SpanId 를 새 컨텍스트의 ParentId 로
  // 사용. Parse 결과만 직접 보는 호출자가 ParentId 와 SpanId 가 같은 값으로 채워진
  // 것으로 오해하던 버그 차단.
  Result.ParentId := '';
  Result.SpanId := LParts[2].ToLower;
  LFlags := StrToIntDef('$' + LParts[3], 0);
  Result.Sampled := (LFlags and $01) <> 0;
end;

class function TTraceContext.FromIncoming(const AHeader: string): TTraceContext;
var
  LIn: TTraceContext;
begin
  LIn := Parse(AHeader);
  if LIn.IsValid then
  begin
    // 하위 span: trace-id 유지, 상위=수신 span, 새 span-id 발급
    Result.TraceId := LIn.TraceId;
    Result.ParentId := LIn.SpanId;
    Result.SpanId := NewHexId(8);
    Result.Sampled := LIn.Sampled;
  end
  else
    Result := NewRoot(True);
end;
{$ENDREGION}

end.
