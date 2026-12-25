unit VendorBox;
interface
uses System.Classes, System.SysUtils, Winapi.Windows, Vcl.Controls, Vcl.Graphics, Vcl.ExtCtrls, VendorBase;
type
  TVendorGrid = class;
  TVendorGridClass = class of TVendorGrid;
  TVendorAsk = procedure(Sender: TObject; var AText: string; AKind: TVendorKind) of object;
  TVendorColumn = class(TCollectionItem)
  private
    FTitle: string; FWidth: Integer;
  public
    constructor Create(ACollection: TCollection); override;
  published
    property Title: string read FTitle write FTitle;
    property Width: Integer read FWidth write FWidth default 60;
  end;
  TVendorGrid = class(TCustomPanel)
  private
    FKinds: TVendorKinds; FMaxLen: Integer; FOnAsk: TVendorAsk; FMark: TColor; FCells: TStringList;
    function GetCell(ACol, ARow: Integer): string;
    procedure SetCell(ACol, ARow: Integer; const AValue: string);
  protected
    procedure Paint; override;
    procedure DoAsk(var AText: string); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Load(const AName: string; ACount: Integer = 3); overload;
    procedure Load(const ARows: array of TVendorRow); overload;
    function Rows: TVendorRows;
    class function Version: string; static;
    property Mark: TColor read FMark write FMark;
    property Cells[ACol, ARow: Integer]: string read GetCell write SetCell; default;
  published
    property Align;
    property Caption;
    property Color default clYellow;
    property Kinds: TVendorKinds read FKinds write FKinds default [vkPlain, vkDate];
    property MaxLen: Integer read FMaxLen write FMaxLen default 7;
    property OnAsk: TVendorAsk read FOnAsk write FOnAsk;
    property OnClick;
  end;
implementation
constructor TVendorColumn.Create(ACollection: TCollection); begin inherited; FWidth := 60; end;
constructor TVendorGrid.Create(AOwner: TComponent); begin inherited; FMaxLen := 7; Color := clYellow; FKinds := [vkPlain, vkDate]; end;
destructor TVendorGrid.Destroy; begin inherited; end;
function TVendorGrid.GetCell(ACol, ARow: Integer): string; begin Result := ''; end;
procedure TVendorGrid.SetCell(ACol, ARow: Integer; const AValue: string); begin end;
procedure TVendorGrid.Paint; begin inherited; end;
procedure TVendorGrid.DoAsk(var AText: string); begin end;
procedure TVendorGrid.Load(const AName: string; ACount: Integer); begin end;
procedure TVendorGrid.Load(const ARows: array of TVendorRow); begin end;
function TVendorGrid.Rows: TVendorRows; begin Result := nil; end;
class function TVendorGrid.Version: string; begin Result := '1'; end;
end.
