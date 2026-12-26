unit Migrate.Objects.ToolBar;

{ what a tool bar of Delphi's says for its buttons, which here have it themselves: the pictures, the size, and no text
  without ShowCaptions }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils, LumiDfm, Migrate.Objects;
{$ENDREGION}

type
  TToolBarCase = class(TObjectCase)
  public
    function Takes(ABar: TDfmObject; AForm: TFormContext): Boolean; override;
    procedure Convert(ABar: TDfmObject; AForm: TFormContext); override;
  end;

function TToolBarCase.Takes(ABar: TDfmObject; AForm: TFormContext): Boolean;
begin
  Result := (ABar.Kind <> doInherited) and SameText(ABar.TypeName, 'TToolBar');
end;

procedure TToolBarCase.Convert(ABar: TDfmObject; AForm: TFormContext);

  function TextOf(AObject: TDfmObject; const AName, ADefault: string): string;
  begin
    var Value := AObject.Find(AName);
    Result := if Assigned(Value) then Value.Text else ADefault;
  end;

begin
  var Images := TextOf(ABar, 'Images', '');
  var Shows := SameText(TextOf(ABar, 'ShowCaptions', 'False'), 'True');
  for var Child in ABar.Children do
  begin
    if not SameText(Child.TypeName, 'TToolButton') or (Child.Kind = doInherited) then
      Continue;
    var Style := TextOf(Child, 'Style', 'tbsButton');
    var IsGap := SameText(Style, 'tbsSeparator') or SameText(Style, 'tbsDivider');
    if not Shows or IsGap then
      for var I := Child.Properties.Count - 1 downto 0 do
        if SameText(Child.Properties[I].Name, 'Caption') or (IsGap and SameText(Child.Properties[I].Name, 'ImageIndex')) then
        begin
          Child.Properties.Delete(I);
          Inc(AForm.Dropped);
        end;
    if (Images <> '') and not IsGap and Assigned(Child.Find('ImageIndex')) then
      Child.Properties.Insert(0, TDfmProperty.Create('Images', TDfmValue.Create(dvName, Images), Child.Line));
    if Child.Find('Height') = nil then
      Child.Properties.Insert(0, TDfmProperty.Create('Height', TDfmValue.Create(dvNumber, TextOf(ABar, 'ButtonHeight', '22')), Child.Line));
    { a width the text decides is the button's to find }
    if not Shows and not SameText(TextOf(Child, 'AutoSize', 'False'), 'True') then
    begin
      if Child.Find('Width') = nil then
        Child.Properties.Insert(0, TDfmProperty.Create('Width', TDfmValue.Create(dvNumber, TextOf(ABar, 'ButtonWidth', '23')), Child.Line));
      Child.Properties.Add(TDfmProperty.Create('AutoFit', TDfmValue.Create(dvName, 'False'), Child.Line));
    end;
  end;
end;

initialization
  RegisterObject(omObject, 100, TToolBarCase.Create);
end.
