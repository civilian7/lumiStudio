unit BaseForm;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Forms,
  Vcl.Memo,
  Vcl.Base.StdCtrls;
{$ENDREGION}

type
  TBaseForm = class(TForm)
    BaseLogo: TImage;
    BaseNote: TMemo;
  end;

implementation

{$R *.form}

end.
