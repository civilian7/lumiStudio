{ a program's base form: every form that extends it is filled in with the keyboard }
unit KeyBaseForm;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Edit,
  Vcl.Forms;
{$ENDREGION}

type
  TKeyBaseForm = class(TForm)
  published
    CodeEdit: TEdit;
  end;

implementation

{$R *.form}

end.
