unit Migrate.Objects.ClientData;

{ TClientDataSet, TDataSetProvider and the query behind it, on one form: here the data set in memory has the query as its
  UpdateDataSet, and there is no provider. With a server between them it is DataSnap, which is only told }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils, LumiDfm, Migrate.Objects;
{$ENDREGION}

type
  TClientDataCase = class(TObjectCase)
  private
    { the place on the form of the provider's query; -1: no provider of the form's, or none with a query }
    function QueryBehind(ATable, AForm: TDfmObject; AContext: TFormContext; out AProvider: Integer): Integer;
  public
    function Takes(AForm: TDfmObject; AContext: TFormContext): Boolean; override;
    procedure Convert(AForm: TDfmObject; AContext: TFormContext); override;
  end;

function PlaceOf(AForm: TDfmObject; AName: TDfmValue): Integer;
begin
  if Assigned(AName) then
    for var I := 0 to AForm.Children.Count - 1 do
      if SameText(AForm.Children[I].Name, AName.Text) then
        Exit(I);
  Result := -1;
end;

procedure TakeAway(AObject: TDfmObject; const AName: string);
begin
  for var I := AObject.Properties.Count - 1 downto 0 do
    if SameText(AObject.Properties[I].Name, AName) then
      AObject.Properties.Delete(I);
end;

function TClientDataCase.QueryBehind(ATable, AForm: TDfmObject; AContext: TFormContext; out AProvider: Integer): Integer;
begin
  Result := -1;
  AProvider := -1;
  if (ATable.Kind <> doObject) or not AContext.Descends(ATable.TypeName, 'TClientDataSet') or Assigned(ATable.Find('RemoteServer')) or
    Assigned(ATable.Find('ConnectionBroker')) then
    Exit;
  AProvider := PlaceOf(AForm, ATable.Find('ProviderName'));
  if (AProvider < 0) or not AContext.Descends(AForm.Children[AProvider].TypeName, 'TDataSetProvider') then
    Exit;
  Result := PlaceOf(AForm, AForm.Children[AProvider].Find('DataSet'));
  if (Result >= 0) and not IsIn(AContext.Becomes(AForm.Children[Result].TypeName), ['TQuery', 'TTable']) then
    Result := -1;
end;

function TClientDataCase.Takes(AForm: TDfmObject; AContext: TFormContext): Boolean;
begin
  var Provider: Integer;
  for var Child in AForm.Children do
    if QueryBehind(Child, AForm, AContext, Provider) >= 0 then
      Exit(True);
  Result := False;
end;

procedure TClientDataCase.Convert(AForm: TDfmObject; AContext: TFormContext);
begin
  for var Table in AForm.Children do
  begin
    var Provider: Integer;
    var Place := QueryBehind(Table, AForm, AContext, Provider);
    if Place < 0 then
      Continue;
    var Query := AForm.Children[Place];
    TakeAway(Table, 'ProviderName');
    Table.Properties.Add(TDfmProperty.Create('UpdateDataSet', TDfmValue.Create(dvName, Query.Name), Table.Line));
    AContext.FillFrom(Table.Name, Query.Name);
    AContext.Speak(Table.Name);
    var Active := Table.Find('Active');
    if Assigned(Active) and Active.IsWord('True') then
    begin
      TakeAway(Table, 'Active');
      AContext.ToDo(Table.Line, 'TClientDataSet.Active', 'open it in code: ' + Query.Name + '.Open; ' + Table.Name + '.Data := ' + Query.Name + '.Data; ' + Query.Name + '.Close');
    end;
    if SameText(AContext.Becomes(Query.TypeName), 'TQuery') then
    begin
      AContext.Speak(Query.Name);
      AContext.ToDo(Query.Line, Query.TypeName, 'ApplyUpdates of ' + Table.Name + ' saves with it: give it TableName and KeyFields');
    end;
  end;
  { a provider that did no more than this is gone; one with events or options is told as it is written }
  for var I := AForm.Children.Count - 1 downto 0 do
  begin
    var Provider := AForm.Children[I];
    if (Provider.Kind <> doObject) or not AContext.Descends(Provider.TypeName, 'TDataSetProvider') or (PlaceOf(AForm, Provider.Find('DataSet')) < 0) then
      Continue;
    var IsPlain := True;
    for var Item in Provider.Properties do
      IsPlain := IsPlain and IsIn(Item.Name, ['DataSet', 'Left', 'Top']);
    if IsPlain then
      AForm.Children.Delete(I);
  end;
end;

initialization
  RegisterObject(omForm, 200, TClientDataCase.Create);
end.
