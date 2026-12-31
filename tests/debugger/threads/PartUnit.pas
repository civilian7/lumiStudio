unit PartUnit;

interface

function Joined(const AText: string; ACount: Integer): string;

implementation

function Joined(const AText: string; ACount: Integer): string;
begin
  Result := '';
  for var I := 1 to ACount do
    Result := Result + AText;
end;

end.
