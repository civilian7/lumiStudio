unit DemoVisit;

{ A screen of the demo: a form. }

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Forms,
  Vcl.Labels;
{$ENDREGION}

type
  { a form as a screen: its caption is the tab's }
  TVisitScreen = class(TForm)
    TitleLabel: TLabel;
  end;

implementation

{$R *.form}

end.
