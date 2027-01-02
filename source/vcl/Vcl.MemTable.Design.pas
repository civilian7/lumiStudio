unit Vcl.MemTable.Design;

{ TMemoryTable's component editor, in the design package dclvcldb: the field definitions' one, then the screen wizard's
  and the field list's verbs (Vcl.Db.Design). A unit of its own: the helpers of Vcl.Designer.Editors' uses are not
  Vcl.Db.Design's. }

interface

{$REGION 'uses'}
uses
  Vcl.Designer.Editors;
{$ENDREGION}

type
  TMemTableEditor = class(TFieldDefsEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

implementation

{$REGION 'uses'}
uses
  Data.DB,
  Vcl.FieldDefs.Design,
  Vcl.Db.Design;
{$ENDREGION}

function TMemTableEditor.GetVerbCount: Integer;
begin
  Result := inherited GetVerbCount + DataSetVerbCount;
end;

function TMemTableEditor.GetVerb(AIndex: Integer): string;
begin
  var Own := inherited GetVerbCount;
  Result := if AIndex < Own then inherited GetVerb(AIndex) else DataSetVerbName(AIndex - Own);
end;

function TMemTableEditor.GetVerbIcon(AIndex: Integer): string;
begin
  var Own := inherited GetVerbCount;
  Result := if AIndex < Own then inherited GetVerbIcon(AIndex) else DataSetVerbIcon(AIndex - Own);
end;

procedure TMemTableEditor.ExecuteVerb(AIndex: Integer);
begin
  var Own := inherited GetVerbCount;
  if AIndex = 0 then
    EditFieldDefs(Designer, TDataSet(Component))
  else if AIndex < Own then
    inherited ExecuteVerb(AIndex)
  else
    ExecuteDataSetVerb(Designer, TDataSet(Component), AIndex - Own);
end;

end.
