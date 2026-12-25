{ asked of Delphi by lumi migrate: what a library without a source declares. Its functions outside of classes and its
  constants cannot be asked for: add those the application uses }
unit VendorBox;

interface

uses
  VendorBase,
  System.Classes,
  Vcl.ExtCtrls,
  System.UITypes;

type
  TVendorColumn = class;
  TVendorGrid = class;
  TVendorAsk = procedure(Sender: TObject; var AText: string; AKind: TVendorKind) of object;
  TVendorGridClass = class of TVendorGrid;
  TVendorColumn = class(TCollectionItem)
  public
    constructor Create(ACollection: TCollection); override;
  published
    property Title: string read FTitle write FTitle;
    property Width: Integer read FWidth write FWidth default 60;
  end;
  TVendorGrid = class(TCustomPanel)
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Load(const AName: string; ACount: Integer); overload;
    procedure Load(const ARows: array of TVendorRow); overload;
    function Rows: TVendorRows;
    class function Version: string; static;
    property Mark: TColor read FMark write FMark;
    property Cells[ACol: Integer; ARow: Integer]: string read GetCells write SetCells; default;
  published
    property Align default alNone;
    property Caption;
    property Color default 65535;
    property Kinds: TVendorKinds read FKinds write FKinds default [vkPlain,vkDate];
    property MaxLen: Integer read FMaxLen write FMaxLen default 7;
    property OnAsk: TVendorAsk read FOnAsk write FOnAsk;
    property OnClick;
  end;

implementation

end.
