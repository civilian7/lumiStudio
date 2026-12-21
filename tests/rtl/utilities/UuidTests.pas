/// <summary>System.Uuid: UUIDv7 (RFC 9562) - its version and variant, the time in front, the order it is made in.</summary>
unit UuidTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.DateUtils,
  System.Generics.Collections,
  fpcunit,
  testregistry,
  TestChk,
  System.Uuid;
{$ENDREGION}

type
  TUuidTests = class(TTestCase)
  published
    procedure Text_VersionAndVariant;
    procedure Time_IsNowInUnixMs;
    procedure Order_StrictlyIncreasing;
    procedure Many_AllDifferent;
  end;

implementation

procedure TUuidTests.Text_VersionAndVariant;
begin
  var Text := TUuid.NewV7String;
  Chk.AreEqual(36, Length(Text), 'xxxxxxxx-xxxx-7xxx-yxxx-xxxxxxxxxxxx');
  Chk.AreEqual(Text.ToLower, Text, 'lowercase');
  Chk.AreEqual('7', Text[15], 'version 7');
  Chk.IsTrue(CharInSet(Text[20], ['8', '9', 'a', 'b']), 'variant 10xx: ' + Text);
end;

procedure TUuidTests.Time_IsNowInUnixMs;
begin
  var Text := TUuid.NewV7String;
  var Ms := StrToInt64('$' + Copy(Text, 1, 8) + Copy(Text, 10, 4));
  var NowMs := DateTimeToUnix(TTimeZone.Local.ToUniversalTime(Now)) * 1000;
  Chk.IsTrue(Abs(Ms - NowMs) < 5000, Format('the first 48 bits are now in Unix ms: %d, %d', [Ms, NowMs]));
end;

procedure TUuidTests.Order_StrictlyIncreasing;
begin
  var Previous := TUuid.NewV7String;
  for var I := 1 to 10000 do
  begin
    var Next := TUuid.NewV7String;
    Chk.IsTrue(CompareStr(Previous, Next) < 0, 'made later, sorts later: ' + Previous + ' ' + Next);
    Previous := Next;
  end;
end;

procedure TUuidTests.Many_AllDifferent;
begin
  var Seen := THashSet<string>.Create;
  try
    for var I := 1 to 20000 do
      Chk.IsTrue(Seen.Add(TUuid.NewV7String), 'a repeat');
  finally
    Seen.Free;
  end;
end;

initialization
  RegisterTest(TUuidTests);

end.
