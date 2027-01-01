unit LumiFileChange;

{ Files written, moved and deleted as one step, for the commands that change a project's sources: all of it is done, or
  the files are as they were. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Generics.Collections;
{$ENDREGION}

type
  { What is to be done is collected, nothing is touched before Apply:
      var Change := autofree TFileChange.Create;
      Change.WriteText(UnitFile, Text);
      Change.Move(OldName, NewName);
      Change.Apply; }
  TFileChange = class
  private
    FWrites: TArray<TPair<string, TBytes>>;
    FMoves: TArray<TPair<string, string>>;
    FDeletes: TArray<string>;
    procedure Check;
  public
    { AFile with these bytes; made when it is not there, its folder too }
    procedure Write(const AFile: string; const ABytes: TBytes);
    { AFile with AText in UTF-8, as TFile.WriteAllText writes a new source }
    procedure WriteText(const AFile, AText: string);
    { after the writes: a file written under its old name is moved with its new text }
    procedure Move(const AFrom, ATo: string);
    procedure Delete(const AFile: string);
    { Does it all. Raises, every file put back as it was, when one is read-only, held by another program or cannot be
      written; the message names a file that could not be put back }
    procedure Apply;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.AtomicFile;
{$ENDREGION}

type
  { a step that is done, with what it takes to undo it }
  TDoneKind = (dkMade, dkChanged, dkMoved, dkDeleted);
  TDone = record
    Kind: TDoneKind;
    Name, Target: string;
    Old: TBytes;
  end;

procedure TFileChange.Write(const AFile: string; const ABytes: TBytes);
begin
  FWrites := FWrites + [TPair<string, TBytes>.Create(AFile, ABytes)];
end;

procedure TFileChange.WriteText(const AFile, AText: string);
begin
  Write(AFile, TEncoding.UTF8.GetPreamble + TEncoding.UTF8.GetBytes(AText));
end;

procedure TFileChange.Move(const AFrom, ATo: string);
begin
  FMoves := FMoves + [TPair<string, string>.Create(AFrom, ATo)];
end;

procedure TFileChange.Delete(const AFile: string);
begin
  FDeletes := FDeletes + [AFile];
end;

{ what can be told before the first file is touched }
procedure TFileChange.Check;
begin
  var Touched: TArray<string> := nil;
  for var Item in FWrites do
    Touched := Touched + [Item.Key];
  for var Item in FMoves do
  begin
    Touched := Touched + [Item.Key];
    if FileExists(Item.Value) then
      raise Exception.Create(Item.Value + ' is there already');
  end;
  for var FileName in Touched + FDeletes do
    if FileExists(FileName) and FileIsReadOnly(FileName) then
      raise Exception.Create(FileName + ' is read-only: nothing was changed');
end;

procedure TFileChange.Apply;
begin
  Check;
  var Done: TArray<TDone> := nil;
  var Step := Default(TDone);
  try
    for var Item in FWrites do
    begin
      Step := Default(TDone);
      Step.Name := Item.Key;
      Step.Kind := if FileExists(Item.Key) then dkChanged else dkMade;
      if Step.Kind = dkChanged then
        Step.Old := TFile.ReadAllBytes(Item.Key);
      TAtomicFile.WriteAllBytes(Item.Key, Item.Value);
      Done := Done + [Step];
    end;
    for var Item in FMoves do
    begin
      Step := Default(TDone);
      Step.Name := Item.Key;
      Step.Kind := dkMoved;
      Step.Target := Item.Value;
      TFile.Move(Item.Key, Item.Value);
      Done := Done + [Step];
    end;
    for var FileName in FDeletes do
    begin
      Step := Default(TDone);
      Step.Name := FileName;
      Step.Kind := dkDeleted;
      Step.Old := TFile.ReadAllBytes(FileName);
      TFile.Delete(FileName);
      Done := Done + [Step];
    end;
  except
    on E: Exception do
    begin
      var Lost := '';
      for var I := High(Done) downto 0 do
        try
          match Done[I].Kind of
            dkMade: TFile.Delete(Done[I].Name);
            dkMoved: TFile.Move(Done[I].Target, Done[I].Name);
            _: TAtomicFile.WriteAllBytes(Done[I].Name, Done[I].Old);
          end;
        except
          Lost := Lost + sLineBreak + 'not put back: ' + Done[I].Name;
        end;
      raise Exception.Create(Step.Name + ' cannot be changed (' + E.Message + ')' +
        (if Lost = '' then ': nothing was changed' else Lost));
    end;
  end;
end;

end.
