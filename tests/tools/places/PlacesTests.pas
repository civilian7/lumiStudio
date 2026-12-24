unit PlacesTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  fpcunit,
  testregistry,
  TestChk,
  LumiPlaces;
{$ENDREGION}

type
  TPlacesTests = class(TTestCase)
  published
    procedure SamePlace;
    procedure ReachesIntoTheNext;
    procedure BesideIsNoClash;
    procedure TheAddedOneMoves;
    procedure FreeOne;
  end;

implementation

procedure TPlacesTests.SamePlace;
begin
  var Clashes := PlaceClashes([PackagePlace('one', '146000000', '', 0), PackagePlace('two', '147000000', '', 0),
    PackagePlace('three', '146000000', '', 0)]);
  Chk.AreEqual(1, Length(Clashes), 'one clash');
  Chk.AreEqual('three', Clashes[0].Later.Name, 'the one named later');
  Chk.AreEqual('one', Clashes[0].Earlier.Name, 'the one that has it');
end;

procedure TPlacesTests.ReachesIntoTheNext;
begin
  Chk.AreEqual(1, Length(PlaceClashes([PackagePlace('big', '146000000', '', $1000001), PackagePlace('next', '147000000', '', 0)])),
    'a package that has grown');
end;

procedure TPlacesTests.BesideIsNoClash;
begin
  Chk.AreEqual(0, Length(PlaceClashes([PackagePlace('full', '146000000', '', $1000000), PackagePlace('next', '147000000', '', 0)])),
    'up to the next one');
end;

procedure TPlacesTests.TheAddedOneMoves;
begin
  var Clashes := PlaceClashes([PackagePlace('added', '146000000', 'E:\other\added.fpk', 0), PackagePlace('own', '146000000', '', 0)]);
  Chk.AreEqual('added', Clashes[0].Later.Name, 'of another repository');
  Chk.AreEqual('E:\other\added.fpk', Clashes[0].Later.Source, 'where it says so');
end;

procedure TPlacesTests.FreeOne;
begin
  Chk.AreEqual('120000000', IntToHex(FreePlace(nil), 9), 'nothing there');
  Chk.AreEqual('123000000', IntToHex(FreePlace([PackagePlace('one', '120000000', '', $1000001),
    PackagePlace('half', '122800000', '', 0)]), 9), 'behind a big one and a half step');
  Chk.AreEqual('0', IntToHex(FreePlace([PackagePlace('all', '120000000', '', $60000000)]), 1), 'none left');
end;

initialization
  RegisterTest(TPlacesTests);

end.
