unit Lumi;

{ The platform in one name: `uses Lumi;` (or .lumiproj "uses": ["Lumi"],
  which gives it to every unit of a project) brings forms, controls, styles,
  settings, the command line and the data-aware grid. The units stay reachable by
  their own names (Vcl.Base.Forms.TForm) and can be used one by one as well.

  Internal units (Vcl.Automation, System.TypInfoExt, the Windows API) are not passed on:
  name them when you need them. }

interface

uses export
  Vcl.Styles,
  Vcl.Base.Graphics,
  Vcl.Base.Controls,
  Vcl.Base.Forms,
  Vcl.Base.StdCtrls,
  { the standard controls (the platform's, the controls package): Label, Edit, Memo, Button, CheckBox, RadioButton,
    GroupBox, Panel, ListBox, ComboBox, Grid }
  Vcl.Labels,
  Vcl.Edit,
  Vcl.Memo,
  Vcl.Buttons,
  Vcl.CheckControls,
  Vcl.Panel,
  Vcl.ListBox,
  Vcl.ComboBox,
  Vcl.Grid,
  Vcl.FormFile,
  System.Settings,
  System.CommandLine,
  Data.DB,
  Vcl.DBGrids;

implementation

end.
