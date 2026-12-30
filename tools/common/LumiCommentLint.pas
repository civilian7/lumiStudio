unit LumiCommentLint;

{ lumi lint --comments: declarations of a unit's interface that an agent (lumi api) finds nothing about. Asked for
  by name, never part of the build: most code has none to begin with. }

interface

type
  TCommentFinding = record
    Line, Column: Integer;
    Message: string;
  end;

{ the types, routines and public or published members of AText's interface without a comment, or with one that only
  repeats the name. Not reported: what a form's designer makes, constructors and destructors, overrides, and a
  declaration right under a commented one (one comment for a group) }
function MissingComments(const AText: string): TArray<TCommentFinding>;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, Insight.Outline, Insight.Docs;
{$ENDREGION}

function LettersOf(const AText: string): string;
begin
  Result := '';
  for var C in AText.ToLower do
    if CharInSet(C, ['a'..'z', '0'..'9']) or (C > #127) then
      Result := Result + C;
end;

function MissingComments(const AText: string): TArray<TCommentFinding>;
var
  Lines: TArray<string>;
  Found: TArray<TCommentFinding>;
  InterfaceEnd: Integer;

  procedure Report(ANode: TOutlineNode; const AMessage: string);
  begin
    var Finding: TCommentFinding;
    Finding.Line := ANode.Line;
    Finding.Column := ANode.Column;
    Finding.Message := AMessage;
    Found := Found + [Finding];
  end;

  { True: ANode has a comment, its own or the one of the group above it; one that only repeats the name is reported }
  function Covered(ANode: TOutlineNode; var AGroupEnd: Integer): Boolean;
  begin
    var Comment := DeclarationComment(Lines, ANode.Line);
    var Trailing := False;
    if (ANode.Line >= 1) and (ANode.Line <= Length(Lines)) then
      Trailing := Lines[ANode.Line - 1].Contains('//') or Lines[ANode.Line - 1].TrimRight.EndsWith('}');
    Result := (Comment <> '') or Trailing or (AGroupEnd = ANode.Line - 1);
    if Result then
      AGroupEnd := if ANode.EndLine > ANode.Line then ANode.EndLine else ANode.Line;
    if Comment <> '' then
    begin
      var Said := LettersOf(Comment);
      var Name := LettersOf(ANode.Name);
      if (Said = Name) or (Said = 'the' + Name) or (Name.StartsWith('t') and (Said = Copy(Name, 2, MaxInt))) then
        Report(ANode, 'the comment of ' + ANode.Name + ' only repeats the name: say what it does or returns');
    end;
  end;

  procedure Members(AType: TOutlineNode);
  begin
    var Head := AType.Detail.ToLower.Replace(' ', '');
    var IsDesigned := Head.Contains('class(') and (Head.Contains('form)') or Head.Contains('frame)') or
      Head.Contains('datamodule)') or Head.Contains('(tform,') or Head.Contains('(tframe,'));
    var GroupEnd := -1;
    for var I := 0 to AType.Count - 1 do
    begin
      var Member := AType[I];
      if not (Member.Kind in [okMethod, okProperty]) then
        Continue;
      if not (Member.Visibility in [vNone, vPublic, vPublished]) then
        Continue;
      var Detail := Member.Detail.ToLower;
      { an event handler the designer made, and what it made in the default section }
      if IsDesigned and ((Member.Visibility <> vPublic) or Detail.Replace(' ', '').Contains('(sender:tobject')) then
        Continue;
      { directives are not part of the detail: they are on the line }
      var Line := if (Member.Line >= 1) and (Member.Line <= Length(Lines)) then Lines[Member.Line - 1].ToLower else '';
      if SameText(Member.Name, 'Create') or SameText(Member.Name, 'Destroy') or Line.Contains('override;') then
        Continue;
      { property Align; - the one above has said it }
      if (Member.Kind = okProperty) and (Trim(Detail.Replace(';', '')) = '') then
        Continue;
      if not Covered(Member, GroupEnd) then
        Report(Member, AType.Name + '.' + Member.Name + ' has no comment');
    end;
  end;

begin
  Found := nil;
  Lines := AText.Replace(#13#10, #10).Split([#10]);
  InterfaceEnd := 0;
  for var I := 0 to High(Lines) do
    if SameText(Trim(Lines[I]), 'implementation') then
    begin
      InterfaceEnd := I + 1;
      Break;
    end;
  { a program or a package has no interface to say anything about }
  if InterfaceEnd = 0 then
    Exit(nil);

  var Outline := autofree ParseOutline(AText);
  for var Node in Outline.Types do
    if (Node.Line < InterfaceEnd) and (Node.Kind in [okClass, okRecord, okInterface]) then
    begin
      { a forward declaration says nothing and needs nothing }
      if Node.Count = 0 then
        Continue;
      var GroupEnd := -1;
      if not Covered(Node, GroupEnd) then
        Report(Node, Node.Name + ' has no comment');
      Members(Node);
    end;

  var GroupEnd := -1;
  for var I := 0 to Outline.Root.Count - 1 do
  begin
    var Node := Outline.Root[I];
    if (Node.Kind = okRoutine) and (Node.Line < InterfaceEnd) and not Covered(Node, GroupEnd) then
      Report(Node, Node.Name + ' has no comment');
  end;
  Result := Found;
end;

end.
