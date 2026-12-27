unit Migrate.Source.PackageFiles;

{ 'Reports.bpl': the file of a package ends in .fpl here. Names that come from data, a server's or an .ini file's, stay }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils, Insight.Lexer, Migrate.Sources;
{$ENDREGION}

type
  TPackageFilesCase = class(TSourceCase)
  public
    procedure Convert(ASource: TSourceText); override;
  end;

procedure TPackageFilesCase.Convert(ASource: TSourceText);
begin
  var Tokens := ASource.Tokens;
  var IsTold := False;
  for var I := 0 to High(Tokens) do
  begin
    if Tokens[I].Kind <> tkString then
      Continue;
    var Text := Tokens[I].Text;
    var Place := Pos('.bpl', LowerCase(Text));
    while Place > 0 do
    begin
      { the quote, a bracket, a bar, a semicolon: not .bplist }
      if (Place + 4 > Length(Text)) or not CharInSet(Text[Place + 4], ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
        Text[Place + 1] := if Text[Place + 1] = 'b' then 'f' else 'F';
      Place := Pos('.bpl', LowerCase(Text), Place + 4);
    end;
    if Text = Tokens[I].Text then
      Continue;
    ASource.Edit(I, I, Text);
    if not IsTold then
      ASource.Check(I, '.bpl', 'a package''s file ends in .fpl here: see to such names in the program''s data, too');
    IsTold := True;
  end;
end;

initialization
  RegisterSource(smMembers, 140, TPackageFilesCase.Create);
end.
