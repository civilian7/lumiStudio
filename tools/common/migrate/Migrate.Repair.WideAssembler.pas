unit Migrate.Repair.WideAssembler;

{ two functions for wide text that old libraries carry in assembler of 32 bits: the same in Pascal }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.RegularExpressions, Migrate.Repairs;
{$ENDREGION}

type
  TWideAssemblerRepair = class(TLineRepair)
  public
    function Takes(ABlamed: TBlamedLine): Boolean; override;
    function Repair(ABlamed: TBlamedLine): Boolean; override;
  end;

const
  { on one line: those behind it keep their numbers. A search for #0 finds the end, as the original does }
  ScanBody = 'begin while (Str^ <> Chr) and (Str^ <> #0) do Inc(Str); if Str^ = Chr then Result := Str else Result := nil; end;';
  PosBody = 'var A, B: PWideChar; begin Result := nil; if (Str = nil) or (SubStr = nil) or (SubStr^ = #0) then Exit; ' +
    'while Str^ <> #0 do begin A := Str; B := SubStr; while (B^ <> #0) and (A^ = B^) do begin Inc(A); Inc(B); end; ' +
    'if B^ = #0 then begin Result := Str; Exit; end; Inc(Str); end; end;';

function TWideAssemblerRepair.Takes(ABlamed: TBlamedLine): Boolean;
begin
  Result := Pos('(8007)', ABlamed.Text) > 0;
end;

function TWideAssemblerRepair.Repair(ABlamed: TBlamedLine): Boolean;
begin
  Result := False;
  var First := ABlamed.At;
  while (First > 0) and not TRegEx.IsMatch(ABlamed.Lines[First], '^\s*asm\b', [roIgnoreCase]) do
    Dec(First);
  var Head := First - 1;
  while (Head > 0) and not TRegEx.IsMatch(ABlamed.Lines[Head], '^\s*(function|procedure)\b', [roIgnoreCase]) do
    Dec(Head);
  if Head < 0 then
    Exit;
  var Body := '';
  if TRegEx.IsMatch(ABlamed.Lines[Head], '^\s*function\s+StrScanW\s*\(\s*Str\s*:\s*PWideChar\s*;\s*Chr\s*:\s*WideChar\s*\)\s*:\s*PWideChar\s*;', [roIgnoreCase]) then
    Body := ScanBody
  else if TRegEx.IsMatch(ABlamed.Lines[Head], '^\s*function\s+StrPosW\s*\(\s*Str\s*,\s*SubStr\s*:\s*PWideChar\s*\)\s*:\s*PWideChar\s*;', [roIgnoreCase]) then
    Body := PosBody;
  if Body = '' then
    Exit;
  var Last := First;
  while (Last < ABlamed.Lines.Count) and not TRegEx.IsMatch(ABlamed.Lines[Last], '^\s*end\s*;', [roIgnoreCase]) do
    Inc(Last);
  if (Last >= ABlamed.Lines.Count) or (ABlamed.At > Last) then
    Exit;
  ABlamed.Lines[First] := Body;
  for var I := First + 1 to Last do
    ABlamed.Lines[I] := '';
  Result := True;
end;

initialization
  RegisterRepair(1200, TWideAssemblerRepair.Create);
end.
