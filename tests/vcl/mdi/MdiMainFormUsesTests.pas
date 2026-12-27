/// <summary>Application.MainForm.MDIChildCount where Vcl.Forms is not the last unit named.</summary>
unit MdiMainFormUsesTests;

interface

function MainFormChildCount: Integer;

implementation

{$REGION 'uses'}
uses
  Vcl.Forms,
  Vcl.Controls,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Base.Forms;
{$ENDREGION}

function MainFormChildCount: Integer;
begin
  Result := Application.MainForm.MDIChildCount;
end;

end.
