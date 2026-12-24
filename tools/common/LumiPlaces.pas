unit LumiPlaces;

{ Where the library's packages are loaded: each has a place of its own in memory (its image base), or Windows moves it
  at every start. The places are chosen by hand, in the platform and in the repositories added to it; this finds the
  two that meet, and a free one. }

interface

type
  TPackagePlace = record
    Name: string;
    { the file that says so: an added package's, empty for the platform's own }
    Source: string;
    First, Size: UInt64;
    function Behind: UInt64;
  end;

  TPlaceClash = record
    { Later is the one to move: an added package before the platform's, else the one named later }
    Later, Earlier: TPackagePlace;
  end;

const
  { the least a package is taken to need, when its size is not known: it was never built }
  UNKNOWN_SIZE = $100000;
  { free places are looked for in steps of this, and so much is free there }
  PLACE_STEP = $1000000;
  FIRST_PLACE = $120000000;
  { behind it are the design-time packages, from 180000000 up }
  LAST_PLACE = $17F000000;

function PackagePlace(const AName, ABase, ASource: string; ASize: UInt64): TPackagePlace;
function PlaceClashes(const APlaces: TArray<TPackagePlace>): TArray<TPlaceClash>;
{ 0 when there is none }
function FreePlace(const APlaces: TArray<TPackagePlace>): UInt64;

implementation

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

function TPackagePlace.Behind: UInt64;
begin
  Result := First + Size;
end;

function PackagePlace(const AName, ABase, ASource: string; ASize: UInt64): TPackagePlace;
begin
  Result.Name := AName;
  Result.Source := ASource;
  Result.First := UInt64(StrToInt64('$' + ABase));
  Result.Size := if ASize = 0 then UInt64(UNKNOWN_SIZE) else ASize;
end;

function PlaceClashes(const APlaces: TArray<TPackagePlace>): TArray<TPlaceClash>;
begin
  Result := nil;
  for var I := 1 to High(APlaces) do
    for var J := 0 to I - 1 do
      if (APlaces[I].First < APlaces[J].Behind) and (APlaces[J].First < APlaces[I].Behind) then
      begin
        var Clash: TPlaceClash;
        Clash.Later := APlaces[I];
        Clash.Earlier := APlaces[J];
        if (Clash.Later.Source = '') and (Clash.Earlier.Source <> '') then
        begin
          Clash.Later := APlaces[J];
          Clash.Earlier := APlaces[I];
        end;
        Result := Result + [Clash];
      end;
end;

function FreePlace(const APlaces: TArray<TPackagePlace>): UInt64;
begin
  Result := FIRST_PLACE;
  while Result <= LAST_PLACE do
  begin
    var Taken := False;
    for var Place in APlaces do
      if (Result < Place.Behind) and (Place.First < Result + PLACE_STEP) then
        Taken := True;
    if not Taken then
      Exit;
    Inc(Result, PLACE_STEP);
  end;
  Result := 0;
end;

end.
