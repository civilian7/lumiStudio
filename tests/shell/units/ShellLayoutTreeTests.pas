unit ShellLayoutTreeTests;

{ AppShell.LayoutTree 픽스처 — 넣기·나누기·빼기와 정리·옮기기·합치기·JSON 왕복, 깨진 JSON 은 기본 나무. }

interface

{$REGION 'uses'}
uses
  fpcunit,
  testregistry,
  ShellAssert;
{$ENDREGION}

type
  TShellLayoutTreeTests = class(TTestCase)
  published
    procedure Default_IsOneEmptyGroup;
    procedure Insert_ToActiveGroupAndRejectsDuplicate;
    procedure Split_SameDirectionFlattens;
    procedure Split_OtherDirectionNests;
    procedure Split_RejectsOnlyTabOfSameGroup;
    procedure Remove_CleansEmptyGroupsAndSplits;
    procedure Move_EmptiedGroupDisappears;
    procedure Move_ReordersInsideGroup;
    procedure Merge_CenterAndSide;
    procedure Json_RoundTrip;
    procedure Json_InvalidFallsBackToDefault;
    procedure DropZone_EdgesAndCenter;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.Math,
  AppShell.LayoutTree;
{$ENDREGION}

function Joined(const AItems: TArray<string>): string;
begin
  Result := string.Join(',', AItems);
end;

{ 나무를 짧은 글로 — 그룹은 [탭들], 분할은 h(…)/v(…). 비율은 빼고 모양만 본다. }
function Shape(ANode: TLayoutNode): string;
begin
  if ANode.Kind = slnGroup then
  begin
    Result := '[';
    for var I := 0 to ANode.TabCount - 1 do
    begin
      if I > 0 then
      begin
        Result := Result + ',';
      end;
      Result := Result + ANode.Tab(I);
    end;
    Exit(Result + ']');
  end;

  if ANode.Direction = sldHorizontal then
  begin
    Result := 'h(';
  end
  else
  begin
    Result := 'v(';
  end;

  for var I := 0 to ANode.ChildCount - 1 do
  begin
    if I > 0 then
    begin
      Result := Result + ' ';
    end;
    Result := Result + Shape(ANode.Child(I));
  end;

  Result := Result + ')';
end;

function RatioSum(ANode: TLayoutNode): Double;
begin
  Result := 0;
  for var I := 0 to ANode.ChildCount - 1 do
  begin
    Result := Result + ANode.Ratio(I);
  end;
end;

procedure TShellLayoutTreeTests.Default_IsOneEmptyGroup;
begin
  var LTree := TLayoutTree.Create;
  try
    Assert.AreEqual(1, LTree.GroupCount);
    Assert.AreEqual(0, LTree.TabCount);
    Assert.AreEqual('[]', Shape(LTree.Root));
    Assert.IsFalse(LTree.Remove('none'), '없는 탭은 빼지 못한다');
    Assert.AreEqual(1, LTree.GroupCount, '마지막 그룹은 비어도 남는다');
  finally
    LTree.Free;
  end;
end;

procedure TShellLayoutTreeTests.Insert_ToActiveGroupAndRejectsDuplicate;
begin
  var LTree := TLayoutTree.Create;
  try
    Assert.IsTrue(LTree.Insert('a'));
    Assert.IsTrue(LTree.Insert('c'));
    Assert.IsTrue(LTree.Insert('b', 0, 1), '자리를 주면 그 자리에 끼운다');
    Assert.AreEqual('[a,b,c]', Shape(LTree.Root));
    Assert.AreEqual('b', LTree.ActiveTab(LTree.ActiveGroupId), '넣은 탭이 활성이 된다');
    Assert.IsFalse(LTree.Insert('a'), '이미 있는 탭은 넣지 않는다');
    Assert.IsFalse(LTree.Insert(''), '빈 키는 넣지 않는다');
    Assert.IsFalse(LTree.Insert('z', 99), '없는 그룹에는 넣지 못한다');
  finally
    LTree.Free;
  end;
end;

procedure TShellLayoutTreeTests.Split_SameDirectionFlattens;
begin
  var LTree := TLayoutTree.Create;
  try
    LTree.Insert('a');
    LTree.Insert('b');
    var LFirst := LTree.GroupIds[0];
    var LSecond := LTree.Split(LFirst, slsRight, 'b');
    Assert.IsTrue(LSecond > 0);
    Assert.AreEqual('h([a] [b])', Shape(LTree.Root), '탭을 옆 그룹으로 떼어 낸다');

    var LThird := LTree.Split(LSecond, slsRight, 'c');
    Assert.AreEqual('h([a] [b] [c])', Shape(LTree.Root), '같은 방향은 분할 하나로 편다');
    Assert.AreEqual(0.5, LTree.Root.Ratio(0), 1e-9, '나눈 그룹의 몫만 반으로 준다');
    Assert.AreEqual(0.25, LTree.Root.Ratio(1), 1e-9);
    Assert.AreEqual(0.25, LTree.Root.Ratio(2), 1e-9);
    Assert.AreEqual(LThird, LTree.ActiveGroupId, '새 그룹이 활성이 된다');

    LTree.Split(LFirst, slsLeft, 'z');
    Assert.AreEqual('h([z] [a] [b] [c])', Shape(LTree.Root));
    Assert.AreEqual(1.0, RatioSum(LTree.Root), 1e-9);
  finally
    LTree.Free;
  end;
end;

procedure TShellLayoutTreeTests.Split_OtherDirectionNests;
begin
  var LTree := TLayoutTree.Create;
  try
    LTree.Insert('a');
    var LRight := LTree.Split(LTree.GroupIds[0], slsRight, 'b');
    LTree.Split(LRight, slsBottom, 'c');
    Assert.AreEqual('h([a] v([b] [c]))', Shape(LTree.Root));

    LTree.Split(LRight, slsTop, 'd');
    Assert.AreEqual('h([a] v([d] [b] [c]))', Shape(LTree.Root), '같은 방향 부모가 있으면 그 안에 끼운다');
  finally
    LTree.Free;
  end;
end;

procedure TShellLayoutTreeTests.Split_RejectsOnlyTabOfSameGroup;
begin
  var LTree := TLayoutTree.Create;
  try
    LTree.Insert('a');
    Assert.AreEqual(0, LTree.Split(LTree.GroupIds[0], slsRight, 'a'), '하나뿐인 탭으로 제 그룹을 나누지 않는다');
    Assert.AreEqual(0, LTree.Split(99, slsRight, 'x'), '없는 그룹');
    Assert.AreEqual('[a]', Shape(LTree.Root));

    // 빈 나무를 나누면 그 그룹에 넣는다.
    var LEmpty := TLayoutTree.Create;
    try
      var LId := LEmpty.GroupIds[0];
      Assert.AreEqual(LId, LEmpty.Split(LId, slsRight, 'x'));
      Assert.AreEqual('[x]', Shape(LEmpty.Root));
    finally
      LEmpty.Free;
    end;
  finally
    LTree.Free;
  end;
end;

procedure TShellLayoutTreeTests.Remove_CleansEmptyGroupsAndSplits;
begin
  var LTree := TLayoutTree.Create;
  try
    LTree.Insert('a');
    var LRight := LTree.Split(LTree.GroupIds[0], slsRight, 'b');
    LTree.Split(LRight, slsBottom, 'c');
    Assert.AreEqual('h([a] v([b] [c]))', Shape(LTree.Root));

    Assert.IsTrue(LTree.Remove('c'));
    Assert.AreEqual('h([a] [b])', Shape(LTree.Root), '자식이 하나 남은 분할은 그 자식으로 바뀐다');
    Assert.AreEqual(1.0, RatioSum(LTree.Root), 1e-9, '남은 몫을 다시 1 로 맞춘다');

    Assert.IsTrue(LTree.Remove('a'));
    Assert.AreEqual('[b]', Shape(LTree.Root));
    Assert.IsTrue(LTree.Remove('b'));
    Assert.AreEqual('[]', Shape(LTree.Root), '마지막 그룹은 빈 채로 남는다');
    Assert.AreEqual(1, LTree.GroupCount);
  finally
    LTree.Free;
  end;
end;

procedure TShellLayoutTreeTests.Move_EmptiedGroupDisappears;
begin
  var LTree := TLayoutTree.Create;
  try
    LTree.Insert('a');
    LTree.Insert('b');
    var LLeft := LTree.GroupIds[0];
    var LRight := LTree.Split(LLeft, slsRight, 'b');
    LTree.Split(LRight, slsBottom, 'c');

    Assert.IsTrue(LTree.Move('c', LLeft, 0));
    Assert.AreEqual('h([c,a] [b])', Shape(LTree.Root), '빈 그룹과 외자식 분할이 정리된다');
    Assert.AreEqual(LLeft, LTree.GroupOf('c'));
    Assert.AreEqual('c', LTree.ActiveTab(LLeft), '옮긴 탭이 활성이 된다');
    Assert.IsFalse(LTree.Move('zz', LLeft), '없는 탭');
    Assert.IsFalse(LTree.Move('a', 999), '없는 그룹');
  finally
    LTree.Free;
  end;
end;

procedure TShellLayoutTreeTests.Move_ReordersInsideGroup;
begin
  var LTree := TLayoutTree.Create;
  try
    LTree.Insert('a');
    LTree.Insert('b');
    LTree.Insert('c');
    var LId := LTree.GroupIds[0];
    Assert.IsTrue(LTree.Move('a', LId, 2));
    Assert.AreEqual('b,c,a', Joined(LTree.Tabs(LId)));

    Assert.IsTrue(LTree.SetActive('c'));
    LTree.Remove('c');
    Assert.AreEqual('a', LTree.ActiveTab(LId), '활성 탭을 빼면 그 자리의 탭이 활성이 된다');
  finally
    LTree.Free;
  end;
end;

procedure TShellLayoutTreeTests.Merge_CenterAndSide;
begin
  var LMain := TLayoutTree.Create;
  var LFloat := TLayoutTree.Create;
  try
    LMain.Insert('m1');
    LFloat.Insert('f1');
    LFloat.Split(LFloat.GroupIds[0], slsRight, 'f2');
    LFloat.Insert('f3', LFloat.GroupIds[0]);

    Assert.IsTrue(LMain.Merge(LFloat, LMain.GroupIds[0], sdzRight));
    Assert.AreEqual('h([m1] [f1,f3] [f2])', Shape(LMain.Root), '가장자리면 나무째 붙이고 같은 방향은 편다');
    Assert.AreEqual(0, LFloat.TabCount, '붙인 쪽은 기본 나무가 된다');
    Assert.AreEqual(3, Integer(Length(LMain.GroupIds)));
    Assert.AreEqual(1.0, RatioSum(LMain.Root), 1e-9);

    LFloat.Insert('g1');
    LFloat.Insert('g2');
    Assert.IsTrue(LMain.Merge(LFloat, LMain.GroupIds[0], sdzCenter));
    Assert.AreEqual('m1,g1,g2', Joined(LMain.Tabs(LMain.GroupIds[0])), '가운데면 그 그룹의 탭으로');

    LFloat.Insert('m1');
    Assert.IsFalse(LMain.Merge(LFloat, LMain.GroupIds[0], sdzLeft), '같은 탭이 양쪽에 있으면 붙이지 않는다');
    Assert.AreEqual(1, LFloat.TabCount, '실패하면 붙일 쪽은 그대로');
    LFloat.Clear;
    Assert.IsFalse(LMain.Merge(LFloat, LMain.GroupIds[0], sdzLeft), '빈 나무는 붙이지 않는다');
  finally
    LFloat.Free;
    LMain.Free;
  end;
end;

procedure TShellLayoutTreeTests.Json_RoundTrip;
begin
  var LTree := TLayoutTree.Create;
  var LCopy := TLayoutTree.Create;
  try
    LTree.Insert('s:OR0100#a');
    LTree.Insert('s:BI0001#b');
    var LRight := LTree.Split(LTree.GroupIds[0], slsRight, 's:X#c');
    LTree.Split(LRight, slsBottom, 's:Y#d');
    LTree.SetActive('s:OR0100#a');

    var LJson := LTree.ToJson;
    Assert.IsTrue(LCopy.FromJson(LJson), LJson);
    Assert.AreEqual(LJson, LCopy.ToJson, '읽고 다시 쓰면 같은 글이 나온다');
    Assert.AreEqual(Shape(LTree.Root), Shape(LCopy.Root));
    Assert.AreEqual('s:OR0100#a', LCopy.ActiveTab(LCopy.GroupIds[0]), '그룹의 활성 탭도 따라온다');

    Assert.IsTrue(LCopy.FromJson('{"split":"h","ratios":[3,1],"children":[{"group":["a"],"active":0},' +
      '{"split":"h","ratios":[1,1],"children":[{"group":["b"]},{"group":["c"],"active":7}]}]}'));
    Assert.AreEqual('h([a] [b] [c])', Shape(LCopy.Root), '읽을 때도 같은 방향을 편다');
    Assert.AreEqual(0.75, LCopy.Root.Ratio(0), 1e-9, '비율은 합이 1 이 되게 맞춘다');
    Assert.AreEqual(0.125, LCopy.Root.Ratio(1), 1e-9);
    Assert.AreEqual('c', LCopy.ActiveTab(LCopy.GroupIds[2]), '범위 밖 활성 번호는 첫 탭');
  finally
    LCopy.Free;
    LTree.Free;
  end;
end;

procedure TShellLayoutTreeTests.Json_InvalidFallsBackToDefault;
const
  BAD: array[0..8] of string = (
    'garbage',
    '',
    '[]',
    '{"group":"a"}',
    '{"group":["a","a"]}',
    '{"group":[1]}',
    '{"split":"x","children":[{"group":["a"]}]}',
    '{"split":"h","children":[]}',
    '{"split":"h","children":[{"group":["a"]},{"nothing":1}]}'
  );
begin
  var LTree := TLayoutTree.Create;
  try
    for var LText in BAD do
    begin
      LTree.Insert('keep');
      Assert.IsFalse(LTree.FromJson(LText), LText);
      Assert.AreEqual('[]', Shape(LTree.Root), '틀리면 기본 나무: ' + LText);
    end;

    // 비율이 틀리면 버리지 않고 고르게 나눈다.
    Assert.IsTrue(LTree.FromJson('{"split":"v","ratios":["x",-1],"children":[{"group":["a"]},{"group":["b"]}]}'));
    Assert.AreEqual(0.5, LTree.Root.Ratio(0), 1e-9);

    // 너무 깊은 나무는 받지 않는다.
    var LDeep := '{"group":["leaf"]}';
    for var I := 1 to LAYOUT_MAX_DEPTH + 2 do
    begin
      LDeep := Format('{"split":"h","children":[%s,{"group":["t%d"]}]}', [LDeep, I]);
    end;
    Assert.IsFalse(LTree.FromJson(LDeep));
    Assert.AreEqual(0, LTree.TabCount);
  finally
    LTree.Free;
  end;
end;

procedure TShellLayoutTreeTests.DropZone_EdgesAndCenter;
var
  LSide: TLayoutSide;
begin
  var LBody := TRect.Create(0, 0, 400, 200);
  Assert.AreEqual(Ord(sdzCenter), Ord(LayoutDropZoneAt(LBody, Point(200, 100))));
  Assert.AreEqual(Ord(sdzLeft), Ord(LayoutDropZoneAt(LBody, Point(10, 100))));
  Assert.AreEqual(Ord(sdzBottom), Ord(LayoutDropZoneAt(LBody, Point(200, 190))));
  Assert.AreEqual(Ord(sdzNone), Ord(LayoutDropZoneAt(LBody, Point(500, 100))));
  Assert.IsTrue(LayoutDropZoneSide(sdzTop, LSide));
  Assert.AreEqual(Ord(slsTop), Ord(LSide));
  Assert.IsFalse(LayoutDropZoneSide(sdzCenter, LSide));
  Assert.AreEqual(200, LayoutDropPreview(LBody, sdzRight).Left);
end;

initialization
  RegisterTest(TShellLayoutTreeTests);

end.
