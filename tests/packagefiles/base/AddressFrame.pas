unit AddressFrame;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Frame,
  Vcl.Memo,
  Vcl.Base.StdCtrls;
{$ENDREGION}

type
  TAddressFrame = class(TFrame)
    FrameLogo: TImage;
    FrameNote: TMemo;
  end;

implementation

{$R *.form}

end.
