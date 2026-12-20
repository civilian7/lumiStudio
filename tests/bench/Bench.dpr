program Bench;

{ Run-time benchmarks of generated code: the same source built by Delphi (dcc64) and by the platform toolchain
  at each optimization level (run.py). One test a run: Bench <name> prints "<name> <ms> <checksum>"; the checksum
  keeps the work from being optimized away and must agree between the builds. Bench without arguments lists the
  tests. Plain Delphi code: no platform extensions, Double declared where Delphi would infer Currency. }

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  System.Classes,
  System.Diagnostics,
  System.Generics.Collections,
  System.Generics.Defaults;

type
  TShape = class
    function Area: Double; virtual; abstract;
  end;

  TSquare = class(TShape)
    Side: Double;
    function Area: Double; override;
  end;

  TCircle = class(TShape)
    Radius: Double;
    function Area: Double; override;
  end;

  TNode = class
    Value: Integer;
    Next: TNode;
  end;

  TWorker = class(TThread)
  protected
    procedure Execute; override;
  public
    Sum: Int64;
  end;

  TTestProc = function: Int64;

  TTest = record
    Name: string;
    Proc: TTestProc;
  end;

function TSquare.Area: Double;
begin
  Result := Side * Side;
end;

function TCircle.Area: Double;
begin
  Result := 3.14159 * Radius * Radius;
end;

procedure TWorker.Execute;
var
  I: Integer;
  S: Int64;
begin
  S := 0;
  for I := 1 to 20000000 do
    S := S + (I xor (I shr 3));
  Sum := S;
end;

var
  Seed: Cardinal;

{ the same numbers under every compiler (Random differs between RTLs) }
function NextRandom(ARange: Integer): Integer;
begin
  Seed := Seed * 1664525 + 1013904223;
  Result := Integer((UInt64(Seed) * UInt64(ARange)) shr 32);
end;

{ library-level work }

function StringConcat: Int64;
var
  S: string;
  I, J: Integer;
begin
  Result := 0;
  for J := 1 to 20 do
  begin
    S := '';
    for I := 1 to 200000 do
      S := S + 'ab';
    Result := Result + Length(S);
  end;
end;

function IntToStrFormat: Int64;
var
  I: Integer;
  S: string;
begin
  Result := 0;
  for I := 1 to 1000000 do
  begin
    S := IntToStr(I) + Format('%d-%s', [I, 'x']);
    Result := Result + Length(S);
  end;
end;

function ReplacePos: Int64;
var
  S, T: string;
  I: Integer;
begin
  S := '';
  for I := 1 to 2000 do
    S := S + 'hello world, ';
  Result := 0;
  for I := 1 to 200 do
  begin
    T := StringReplace(S, 'world', 'there', [rfReplaceAll]);
    Result := Result + Pos('there, hello', T) + Length(T);
  end;
end;

function DictStrings: Int64;
var
  Dict: TDictionary<string, Integer>;
  I, V: Integer;
begin
  Dict := TDictionary<string, Integer>.Create;
  try
    for I := 1 to 300000 do
      Dict.Add('key' + IntToStr(I), I);
    Result := 0;
    for I := 1 to 300000 do
      if Dict.TryGetValue('key' + IntToStr(I), V) then
        Result := Result + V;
  finally
    Dict.Free;
  end;
end;

function ListAddSort: Int64;
var
  List: TList<Integer>;
  I: Integer;
begin
  List := TList<Integer>.Create;
  try
    Seed := 1;
    for I := 1 to 2000000 do
      List.Add(NextRandom(1000000));
    List.Sort;
    Result := List[0] + List[List.Count div 2] + List[List.Count - 1];
  finally
    List.Free;
  end;
end;

function StringListSort: Int64;
var
  List: TStringList;
  I: Integer;
begin
  List := TStringList.Create;
  try
    Seed := 1;
    for I := 1 to 300000 do
      List.Add(IntToStr(NextRandom(100000000)));
    List.Sort;
    Result := Length(List[0]) + Length(List[List.Count - 1]) + List.Count;
  finally
    List.Free;
  end;
end;

function ObjectsNewFree: Int64;
var
  Head, Node: TNode;
  I, J: Integer;
begin
  Result := 0;
  for J := 1 to 10 do
  begin
    Head := nil;
    for I := 1 to 300000 do
    begin
      Node := TNode.Create;
      Node.Value := I;
      Node.Next := Head;
      Head := Node;
    end;
    while Head <> nil do
    begin
      Node := Head.Next;
      Result := Result + Head.Value;
      Head.Free;
      Head := Node;
    end;
  end;
end;

function Threads8: Int64;
var
  Workers: array[0..7] of TWorker;
  I: Integer;
begin
  for I := 0 to 7 do
    Workers[I] := TWorker.Create(False);
  Result := 0;
  for I := 0 to 7 do
  begin
    Workers[I].WaitFor;
    Result := Result + Workers[I].Sum;
    Workers[I].Free;
  end;
end;

{ code generation }

function IntSieve: Int64;
var
  Flags: array of Boolean;
  I, J, N, Pass: Integer;
begin
  N := 5000000;
  Result := 0;
  for Pass := 1 to 3 do
  begin
    SetLength(Flags, 0);
    SetLength(Flags, N + 1);
    for I := 2 to N do
      if not Flags[I] then
      begin
        Inc(Result);
        J := I + I;
        while J <= N do
        begin
          Flags[J] := True;
          Inc(J, I);
        end;
      end;
  end;
end;

function FloatMandelbrot: Int64;
var
  X, Y, K: Integer;
  Cr, Ci, Zr, Zi, T: Double;
begin
  Result := 0;
  for Y := 0 to 399 do
    for X := 0 to 399 do
    begin
      Cr := X / 200.0 - 1.5;
      Ci := Y / 200.0 - 1.0;
      Zr := 0;
      Zi := 0;
      K := 0;
      while (K < 200) and (Zr * Zr + Zi * Zi < 4.0) do
      begin
        T := Zr * Zr - Zi * Zi + Cr;
        Zi := 2.0 * Zr * Zi + Ci;
        Zr := T;
        Inc(K);
      end;
      Result := Result + K;
    end;
end;

function ArraySumInt: Int64;
var
  A: array of Integer;
  I, Pass: Integer;
begin
  SetLength(A, 1000000);
  for I := 0 to High(A) do
    A[I] := I and 1023;
  Result := 0;
  for Pass := 1 to 300 do
    for I := 0 to High(A) do
      Result := Result + A[I];
end;

function ArraySumDouble: Int64;
var
  A: array of Double;
  I, Pass: Integer;
  S: Double;
begin
  SetLength(A, 1000000);
  for I := 0 to High(A) do
    A[I] := (I and 1023) * 0.5;
  S := 0;
  for Pass := 1 to 200 do
    for I := 0 to High(A) do
      S := S + A[I];
  Result := Round(S);
end;

function ArrayFill: Int64;
var
  A: array of Integer;
  I, Pass: Integer;
begin
  SetLength(A, 1000000);
  for Pass := 1 to 300 do
    for I := 0 to High(A) do
      A[I] := I * I + Pass;
  Result := A[12345] + A[High(A)];
end;

function VirtualCalls: Int64;
var
  Shapes: array[0..999] of TShape;
  I, Pass: Integer;
  S: Double;
begin
  for I := 0 to High(Shapes) do
    if Odd(I) then
    begin
      Shapes[I] := TSquare.Create;
      TSquare(Shapes[I]).Side := I * 0.001;
    end
    else
    begin
      Shapes[I] := TCircle.Create;
      TCircle(Shapes[I]).Radius := I * 0.001;
    end;
  S := 0;
  for Pass := 1 to 50000 do
    for I := 0 to High(Shapes) do
      S := S + Shapes[I].Area;
  for I := 0 to High(Shapes) do
    Shapes[I].Free;
  Result := Round(S);
end;

function DivMod: Int64;
var
  I, D: Integer;
begin
  Result := 0;
  D := 7;
  for I := 1 to 100000000 do
    Result := Result + (I div D) + (I mod D) + (I div 10) + (I mod 10);
end;

function ShortCompare: Int64;
const
  Names: array[0..7] of string = ('id', 'name', 'price', 'qty', 'total', 'date', 'note', 'state');
var
  Keys: array[0..7] of string;
  I, J, K, N, Pass: Integer;
  P, Q: PChar;
begin
  for I := 0 to 7 do
    Keys[I] := Copy(Names[I], 1, MaxInt);
  Result := 0;
  for Pass := 1 to 3000000 do
    for J := 0 to 7 do
    begin
      P := PChar(Keys[J]);
      Q := PChar(Names[(J + Pass) and 7]);
      N := Length(Keys[J]);
      K := 0;
      while (K < N) and (P[K] = Q[K]) do
        Inc(K);
      Result := Result + K;
    end;
end;

function GenericListIndex: Int64;
var
  List: TList<Integer>;
  I, Pass: Integer;
begin
  List := TList<Integer>.Create;
  try
    for I := 0 to 999999 do
      List.Add(I and 1023);
    Result := 0;
    for Pass := 1 to 100 do
      for I := 0 to List.Count - 1 do
        Result := Result + List[I];
  finally
    List.Free;
  end;
end;

function DekkerProduct: Int64;
const
  Split = 134217729.0;
var
  A, B, Hi, Lo, T, Ah, Al, Bh, Bl, S: Double;
  I: Integer;
begin
  A := 1.0045;
  B := 1.0000001;
  S := 0;
  for I := 1 to 30000000 do
  begin
    Hi := A * B;
    T := Split * A;
    Ah := T - (T - A);
    Al := A - Ah;
    T := Split * B;
    Bh := T - (T - B);
    Bl := B - Bh;
    Lo := ((Ah * Bh - Hi) + Ah * Bl + Al * Bh) + Al * Bl;
    S := S + Lo * 1e20;
    A := A + 1e-12;
  end;
  Result := Round(S);
end;

const
  Tests: array[0..17] of TTest = (
    (Name: 'string-concat'; Proc: StringConcat),
    (Name: 'inttostr-format'; Proc: IntToStrFormat),
    (Name: 'replace-pos'; Proc: ReplacePos),
    (Name: 'dict-strings'; Proc: DictStrings),
    (Name: 'list-add-sort'; Proc: ListAddSort),
    (Name: 'stringlist-sort'; Proc: StringListSort),
    (Name: 'objects-new-free'; Proc: ObjectsNewFree),
    (Name: 'threads-8'; Proc: Threads8),
    (Name: 'int-sieve'; Proc: IntSieve),
    (Name: 'float-mandelbrot'; Proc: FloatMandelbrot),
    (Name: 'array-sum-int'; Proc: ArraySumInt),
    (Name: 'array-sum-double'; Proc: ArraySumDouble),
    (Name: 'array-fill'; Proc: ArrayFill),
    (Name: 'virtual-calls'; Proc: VirtualCalls),
    (Name: 'div-mod'; Proc: DivMod),
    (Name: 'short-compare'; Proc: ShortCompare),
    (Name: 'generic-list-index'; Proc: GenericListIndex),
    (Name: 'dekker-product'; Proc: DekkerProduct));

var
  I: Integer;
  Watch: TStopwatch;
  Checksum: Int64;
begin
  if ParamCount = 0 then
  begin
    for I := 0 to High(Tests) do
      Writeln(Tests[I].Name);
    Exit;
  end;
  for I := 0 to High(Tests) do
    if (Tests[I].Name = ParamStr(1)) then
    begin
      Watch := TStopwatch.StartNew;
      Checksum := Tests[I].Proc();
      Watch.Stop;
      Writeln(Tests[I].Name, ' ', Watch.ElapsedMilliseconds, ' ', Checksum);
      Exit;
    end;
  Writeln('unknown test: ', ParamStr(1));
  ExitCode := 1;
end.
