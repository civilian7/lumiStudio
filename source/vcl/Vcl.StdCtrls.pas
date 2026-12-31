unit Vcl.StdCtrls;

{ What the platform's units use from Vcl.StdCtrls, on the platform (FPC only; the port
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
  { TScrollBar.OnScroll (Vcl.RangeControls) }
  TScrollCode = System.UITypes.TScrollCode;
const
  scLineUp = System.UITypes.scLineUp;
  scLineDown = System.UITypes.scLineDown;
  scPageUp = System.UITypes.scPageUp;
  scPageDown = System.UITypes.scPageDown;
  scPosition = System.UITypes.scPosition;
  scTrack = System.UITypes.scTrack;
  scTop = System.UITypes.scTop;
  scBottom = System.UITypes.scBottom;
  scEndScroll = System.UITypes.scEndScroll;
type
  TScrollEvent = procedure(Sender: TObject; ScrollCode: TScrollCode; var ScrollPos: Integer) of object;

implementation

end.
