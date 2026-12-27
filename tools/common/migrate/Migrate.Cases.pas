unit Migrate.Cases;

{ every case lumi migrate knows, by the unit that registers it: a new one is named here, and nowhere else }

interface

implementation

{$REGION 'uses'}
uses
  Migrate.Objects.Menu, Migrate.Objects.ToolBar,
  Migrate.Source.MenuItem, Migrate.Source.ProgramBody, Migrate.Source.WinControl, Migrate.Source.OldDirectives,
  Migrate.Source.StyleHook, Migrate.Source.MdiClient, Migrate.Source.BevelKind, Migrate.Source.VclStyles, Migrate.Source.DelphiSpelling;
{$ENDREGION}

end.
