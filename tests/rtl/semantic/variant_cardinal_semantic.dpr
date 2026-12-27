program variant_cardinal_semantic;

{ dvl-0061: Delphi converts Variant and OleVariant to Cardinal through the
  unsigned varLongWord domain.  Going through VarToInt first incorrectly
  raises above High(Integer).  Floating values are rounded, and a negative
  value in the range of an Integer keeps its bits, as in Delphi.
  Not as in Delphi: a value of more than 32 bits raises EVariantOverflowError.
  Delphi keeps its low 32 bits (4294967296 is 0); losing a value without a word
  is not what the platform wants (tests\rtl\variantrange). }

{$APPTYPE CONSOLE}

{$ifdef FPC}
{$mode delphi}{$H+}
{$endif FPC}

{$Q-}{$R-}

uses
  {$ifdef FPC}
  mormot.core.fpcx64mm,
  {$ifdef UNIX}
  cthreads,
  {$endif UNIX}
  {$endif FPC}
  SysUtils, Variants;

procedure CheckVariant(const Name: string; const V: Variant;
  Expected: Cardinal);
var
  Actual: Cardinal;
begin
  try
    Actual := V;
  except
    on E: Exception do
      raise Exception.CreateFmt('%s raised %s: %s',
        [Name, E.ClassName, E.Message]);
  end;
  If Actual <> Expected then
    raise Exception.CreateFmt('%s: %u expected %u',
      [Name, UInt64(Actual), UInt64(Expected)]);
end;

procedure CheckOleVariant(const Name: string; const V: OleVariant;
  Expected: Cardinal);
var
  Actual: Cardinal;
begin
  try
    Actual := V;
  except
    on E: Exception do
      raise Exception.CreateFmt('%s raised %s: %s',
        [Name, E.ClassName, E.Message]);
  end;
  If Actual <> Expected then
    raise Exception.CreateFmt('%s: %u expected %u',
      [Name, UInt64(Actual), UInt64(Expected)]);
end;

procedure CheckTooLong(const Name: string; const V: Variant);
var
  O: OleVariant;
  Actual: Cardinal;
  Rejected: Boolean;
begin
  Rejected := False;
  try
    Actual := V;
  except
    on EVariantOverflowError do
      Rejected := True;
  end;
  If not Rejected then
    raise Exception.CreateFmt('%s became %u', [Name, UInt64(Actual)]);

  O := V;
  Rejected := False;
  try
    Actual := O;
  except
    on EVariantOverflowError do
      Rejected := True;
  end;
  If not Rejected then
    raise Exception.CreateFmt('ole %s became %u', [Name, UInt64(Actual)]);
end;

procedure CheckVariantMatrix;
var
  V: Variant;
begin
  V := Cardinal(0);             CheckVariant('v dword 0', V, 0);
  V := Cardinal($7fffffff);     CheckVariant('v signed max', V, $7fffffff);
  V := Cardinal($80000000);     CheckVariant('v signed edge', V, $80000000);
  V := Cardinal($fffffff0);     CheckVariant('v high', V, $fffffff0);
  V := Cardinal($ffffffff);     CheckVariant('v max', V, $ffffffff);
  V := Integer(-1);             CheckVariant('v integer -1', V, $ffffffff);
  V := Int64(-1);               CheckVariant('v int64 -1', V, $ffffffff);
  V := Int64($80000000);        CheckVariant('v int64 edge', V, $80000000);
  V := Int64($ffffffff);        CheckVariant('v int64 max', V, $ffffffff);
  V := Int64($100000000);       CheckTooLong('v int64 modulo', V);
  V := UInt64($ffffffff);       CheckVariant('v qword max', V, $ffffffff);
  V := UInt64($100000000);      CheckTooLong('v qword modulo', V);
  V := Double(4294967295.0);    CheckVariant('v double max', V, $ffffffff);
  V := Double(4294967296.0);    CheckTooLong('v double modulo', V);
  V := Double(-1.0);            CheckVariant('v double -1', V, $ffffffff);
  V := Double(1.5);             CheckVariant('v double round', V, 2);
  V := '4294967295';            CheckVariant('v string max', V, $ffffffff);
  V := '4294967296';            CheckTooLong('v string modulo', V);
  V := '-1';                    CheckVariant('v string -1', V, $ffffffff);
  V := '-2147483649';           CheckTooLong('v string below int32', V);
  V := '18446744073709551615';  CheckTooLong('v string qword max', V);
  V := '1.5';                   CheckVariant('v string round', V, 2);
  V := '-1.5';                  CheckVariant('v string negative round', V, $fffffffe);
end;

procedure CheckOleVariantMatrix;
var
  V: OleVariant;
begin
  V := Cardinal($80000000);     CheckOleVariant('ole signed edge', V, $80000000);
  V := Cardinal($ffffffff);     CheckOleVariant('ole max', V, $ffffffff);
  V := Int64(-1);               CheckOleVariant('ole int64 -1', V, $ffffffff);
  V := Double(4294967295.0);    CheckOleVariant('ole double max', V, $ffffffff);
  V := Double(1.5);             CheckOleVariant('ole double round', V, 2);
  V := '4294967295';            CheckOleVariant('ole string max', V, $ffffffff);
end;

procedure CheckDecoratedCarriers;
var
  A, V: Variant;
  O: OleVariant;
  Actual, Raw: Cardinal;
  Rejected: Boolean;
begin
  Raw := $f1234567;
  TVarData(V).VType := varLongWord or varByRef;
  TVarData(V).VPointer := @Raw;
  Actual := V;
  If Actual <> Raw then
    raise Exception.Create('variant byref cardinal');
  Raw := $89abcdef;
  Actual := V;
  If Actual <> Raw then
    raise Exception.Create('variant changing byref cardinal');
  TVarData(V).VType := varEmpty;

  Raw := $fedcba98;
  TVarData(O).VType := varLongWord or varByRef;
  TVarData(O).VPointer := @Raw;
  Actual := O;
  If Actual <> Raw then
    raise Exception.Create('olevariant byref cardinal');
  TVarData(O).VType := varEmpty;

  A := VarArrayCreate([0, 0], varLongWord);
  A[0] := Cardinal(7);
  Rejected := False;
  try
    Actual := A;
  except
    on EVariantError do
      Rejected := True;
  end;
  If not Rejected then
    raise Exception.Create('variant array accepted as cardinal');

  O := A;
  Rejected := False;
  try
    Actual := O;
  except
    on EVariantError do
      Rejected := True;
  end;
  If not Rejected then
    raise Exception.Create('olevariant array accepted as cardinal');
  VarClear(O);
  VarClear(A);
end;

begin
  try
    CheckVariantMatrix;
    CheckOleVariantMatrix;
    CheckDecoratedCarriers;
    WriteLn('VARIANT_CARDINAL_OK');
  except
    on E: Exception do begin
      WriteLn('VARIANT_CARDINAL_FAIL ', E.ClassName, ': ', E.Message);
      Halt(1);
    end;
  end;
end.
