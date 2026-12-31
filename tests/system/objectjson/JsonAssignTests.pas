unit JsonAssignTests;

{ System.Json: a value of a document assigned to another place of the same document. The place it is read from moves when an
  object takes one more name, and is gone when what holds it is replaced. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Json,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TJsonAssignTests = class(TTestCase)
  published
    procedure NewName_FromTheSameObject;
    procedure NewName_FromAMissingOne;
    procedure OwnContent_InPlaceOfItsHolder;
    procedure Path_ThatMakesNames;
    procedure ItSelf_Stays;
  end;

implementation

procedure TJsonAssignTests.NewName_FromTheSameObject;
begin
  { every size at which an object may take more room }
  for var Size := 1 to 100 do
  begin
    var Doc := autofree TJsonObject.Create;
    for var I := 1 to Size do
      Doc.S['name' + IntToStr(I)] := 'value ' + IntToStr(I);
    Doc.Values['first'] := Doc.Values['name1'];
    Doc.Values['last'] := Doc.Values['name' + IntToStr(Size)];
    Chk.AreEqual('value 1', Doc.S['first'], Format('the first of %d', [Size]));
    Chk.AreEqual('value ' + IntToStr(Size), Doc.S['last'], Format('the last of %d', [Size]));
    Chk.AreEqual('value 1', Doc.S['name1'], Format('the first of %d stays', [Size]));
  end;

  var Deep := autofree TJsonBaseObject.Parse('{"list": [1, {"a": "b"}], "n": 1, "m": 2, "o": 3}') as TJsonObject;
  Deep.Values['copy'] := Deep.Values['list'];
  Chk.AreEqual('b', Deep.A['copy'].O[1].S['a'], 'an array');
  Deep.A['copy'].O[1].S['a'] := 'c';
  Chk.AreEqual('b', Deep.A['list'].O[1].S['a'], 'an array is copied');
end;

procedure TJsonAssignTests.NewName_FromAMissingOne;
begin
  for var Size := 0 to 40 do
  begin
    var Doc := autofree TJsonObject.Create;
    for var I := 1 to Size do
      Doc.I['name' + IntToStr(I)] := I;
    Doc.Values['new'] := Doc.Values['missing'];
    Chk.IsTrue(Doc.Contains('new') and Doc.IsNull('new'), Format('null in %d', [Size]));
  end;
end;

procedure TJsonAssignTests.OwnContent_InPlaceOfItsHolder;
begin
  var Doc := autofree TJsonBaseObject.Parse('{"a": {"x": {"text": "inner"}}, "b": [["one", "two"], 2]}') as TJsonObject;
  Doc.Values['a'] := Doc.O['a'].Values['x'];
  Doc.Values['b'] := Doc.A['b'].Values[0];
  Chk.AreEqual('{"a":{"text":"inner"},"b":["one","two"]}', Doc.ToJSON, 'the content in place of what held it');
end;

procedure TJsonAssignTests.Path_ThatMakesNames;
begin
  for var Size := 1 to 40 do
  begin
    var Doc := autofree TJsonObject.Create;
    for var I := 1 to Size do
      Doc.S['name' + IntToStr(I)] := 'value ' + IntToStr(I);
    Doc.Path['made.on.the.way'] := Doc.Values['name1'];
    Chk.AreEqual('value 1', Doc.O['made'].O['on'].O['the'].S['way'], Format('of %d', [Size]));
  end;
end;

procedure TJsonAssignTests.ItSelf_Stays;
begin
  var Doc := autofree TJsonBaseObject.Parse('{"a": "text", "b": {"c": [1, 2]}}') as TJsonObject;
  Doc.Values['a'] := Doc.Values['a'];
  Doc.Values['b'] := Doc.Values['b'];
  Doc.Path['b.c'] := Doc.Path['b.c'];
  Chk.AreEqual('{"a":"text","b":{"c":[1,2]}}', Doc.ToJSON, 'nothing changed');
end;

initialization
  RegisterTest(TJsonAssignTests);
end.
