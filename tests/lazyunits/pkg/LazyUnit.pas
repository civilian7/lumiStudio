/// <summary>Uses units of the RTL package whose state their initialization makes.</summary>
unit LazyUnit;

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Rtti,
  System.NetEncoding;
{$ENDREGION}

{ the RTTI pool is an object System.Rtti makes when it starts and frees when it ends; the Base64 alphabet is filled
  when System.NetEncoding starts }
function Answer: string;
begin
  var Context := TRttiContext.Create;
  Result := Context.GetType(TStringBuilder).Name + ' ' + TNetEncoding.Base64.Encode('beacon');
  Context.Free;
end;

{ thread variables of a package loaded while the program runs: each has a place of its own (they had none - all were
  the program's first thread variable) }
threadvar
  First: Integer;
  Second: Integer;
  Words: string;

{ added with AddExitProc: it runs when the package goes, not at the program's end into an image that is gone }
procedure AtExit;
begin
  WriteLn('exit procedure');
end;

initialization
  WriteLn('loaded ', Answer);
  First := 1;
  Second := 2;
  Words := 'kept';
  WriteLn('thread variables ', First, ' ', Second, ' ', Words, ' ', Pointer(@First) <> Pointer(@InOutRes));
  AddExitProc(@AtExit);

finalization
  WriteLn('unloaded ', Answer);

end.
