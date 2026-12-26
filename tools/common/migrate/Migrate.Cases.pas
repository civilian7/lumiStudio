unit Migrate.Cases;

{ every case lumi migrate knows, by the unit that registers it: a new one is named here, and nowhere else }

interface

implementation

{$REGION 'uses'}
uses
  Migrate.Repair.ShownProperty, Migrate.Repair.BorderStyle, Migrate.Repair.Transparent, Migrate.Repair.MissingSemicolon, Migrate.Repair.NothingToOverride,
  Migrate.Repair.MediumOwner, Migrate.Repair.SimpleCombo, Migrate.Repair.TypePointer, Migrate.Repair.FreeUntyped, Migrate.Repair.InheritedAbstract, Migrate.Repair.FlatButton,
  Migrate.Repair.WideAssembler,
  Migrate.Objects.Menu, Migrate.Objects.ToolBar,
  Migrate.Source.MenuItem, Migrate.Source.ProgramBody, Migrate.Source.WinControl, Migrate.Source.OldDirectives,
  Migrate.Source.StyleHook, Migrate.Source.DelphiSpelling;
{$ENDREGION}

end.
