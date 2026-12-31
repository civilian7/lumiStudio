program comptest;
{ the package compress on Linux without lumicompress: deflate by System.ZLib, on every core, the rest is refused; ZIP's
  AES from many threads }
uses
  cthreads, cwstring, System.SysUtils, System.Classes, System.Crypt, System.ZLib, System.Compress, System.Compress.Codec, System.Compress.Workers,
  System.Compress.ReadAhead, System.Compress.Lzma2, System.Compress.Blocks, System.Compress.StreamPacker, System.Compress.ZipCrypto, System.VirtualFiles.Archive;
var
  Failures, Bad: Integer;
procedure Check(ACondition: Boolean; const AName: string);
begin
  if ACondition then WriteLn('ok ', AName) else begin Inc(Failures); WriteLn('FAIL ', AName); end;
end;
function Same(const A, B: TBytes): Boolean;
begin
  Result := (Length(A) = Length(B)) and ((A = nil) or CompareMem(@A[0], @B[0], Length(A)));
end;
begin
  var Data := TEncoding.UTF8.GetBytes(StringOfChar('가', 100000) + 'end');
  for var A in [caZlib, caGzip, caDeflate] do
  begin
    var P := TCompress.CompressRaw(Data, A); Check((Length(P) < Length(Data)) and Same(TCompress.DecompressRaw(P, A), Data), 'deflate ' + Ord(A).ToString);
  end;
  Check(not HasZstd and not HasLzma2, 'the library is not there');
  try TCompress.Compress(Data, caZstd); Check(False, 'zstd'); except on E: ECompressError do Check(True, 'zstd: ' + E.Message); end;
  try TLzma2Plan.Make(5, 0, 1000000); Check(False, 'lzma2'); except on E: ECompressError do Check(True, 'lzma2: ' + E.Message); end;
  { codec in steps }
  var S, T: z_stream; var O: TBytes; SetLength(O, Length(Data)); Check(StartDeflate(S, 6) = Z_OK, 'start');
  S.next_in := @Data[0]; S.avail_in := Length(Data); S.next_out := @O[0]; S.avail_out := Length(O); Check(StepDeflate(S, Z_FINISH) = Z_STREAM_END, 'deflate in steps');
  var B: TBytes; SetLength(B, Length(Data)); Check(StartInflate(T) = Z_OK, 'start'); T.next_in := @O[0]; T.avail_in := S.total_out; T.next_out := @B[0]; T.avail_out := Length(B);
  Check((StepInflate(T, Z_FINISH) = Z_STREAM_END) and Same(B, Data), 'inflate in steps'); EndDeflate(S); EndInflate(T);
  { AES at once }
  var Threads: TArray<TThread> := nil;
  for var I := 1 to 8 do
  begin
    var Th := TThread.CreateAnonymousThread(procedure begin
      for var K := 1 to 3 do for var J := 1 to 20 do
      begin
        var Salt := TZipAes.RandomSalt(K); var D := Copy(Data); var E := TZipAes.Create(TEncoding.UTF8.GetBytes('pass'), Salt, K); E.Encrypt(@D[0], Length(D)); var C := E.Code;
        var U := TZipAes.Create(TEncoding.UTF8.GetBytes('pass'), Salt, K); if Same(D, Data) or (E.Verifier <> U.Verifier) then AtomicIncrement(Bad);
        U.Decrypt(@D[0], Length(D)); if not Same(D, Data) or not Same(U.Code, C) then AtomicIncrement(Bad); E.Free; U.Free;
      end; end);
    Th.FreeOnTerminate := False; Th.Start; Threads := Threads + [Th];
  end;
  for var Th in Threads do begin Th.WaitFor; Check(Th.FatalException = nil, 'thread'); Th.Free; end;
  Check(Bad = 0, 'AES in eight threads'); Check(not Same(TZipAes.RandomSalt(3), TZipAes.RandomSalt(3)), 'salts differ');
  WriteLn('failures ', Failures); if Failures > 0 then Halt(1);
end.
