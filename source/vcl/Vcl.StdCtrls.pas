unit Vcl.StdCtrls;

{ What SC's units use from Vcl.StdCtrls, on the platform (FPC only; the port
  build aliases Vcl.StdCtrls to this unit). The platform's TLabel, TButton and
  TEdit, and the VCL's enumerations SC's own controls are declared with. }

interface

uses
  System.UITypes, export Vcl.Base.StdCtrls;

type
  TCheckBoxState = (cbUnchecked, cbChecked, cbGrayed);
  TScrollStyle = System.UITypes.TScrollStyle;
const
  ssNone = System.UITypes.ssNone;
  ssHorizontal = System.UITypes.ssHorizontal;
  ssVertical = System.UITypes.ssVertical;
  ssBoth = System.UITypes.ssBoth;
type
  TEditCharCase = System.UITypes.TEditCharCase;
const
  ecNormal = System.UITypes.ecNormal;
  ecUpperCase = System.UITypes.ecUpperCase;
  ecLowerCase = System.UITypes.ecLowerCase;
type
  TTextLayout = (tlTop, tlCenter, tlBottom);
  TListBoxStyle = (lbStandard, lbOwnerDrawFixed, lbOwnerDrawVariable, lbVirtual, lbVirtualOwnerDraw);
  TButtonStyle = (bsPushButton, bsCommandLink, bsSplitButton);

implementation

end.
