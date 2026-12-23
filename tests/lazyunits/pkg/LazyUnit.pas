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

initialization
  WriteLn('loaded ', Answer);

finalization
  WriteLn('unloaded ', Answer);

end.
