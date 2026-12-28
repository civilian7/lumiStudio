unit Launcher.TitlePart;

{ What an application puts into the title bar of its window: the chip of the program (Launcher.Chip), the buttons of
  the language and the theme (Launcher.TitleTools). Such a part takes no focus, as the window's own buttons, and a
  title bar gives the mouse only to controls that take it: anywhere else it moves the window. So the part asks the
  window to answer for its place as for the client area. }

interface

{$REGION 'uses'}
uses
  System.Classes,
  Winapi.Windows,
  Vcl.Controls;
{$ENDREGION}

type
  TTitlePart = class(TCustomControl)
  private
    { the window whose title bar gives it the mouse (HookWindow) }
    FHooked: HWND;
  protected
    /// <summary>Makes the window of the part answer a hit test over the part (IsAt) as for its client area. Called
    ///   when the part is painted: it is painted only in a window that is there, and again in another one should the
    ///   form make its window anew.</summary>
    procedure HookWindow;
    /// <summary>Whether a place of the part (its own coordinates) takes the mouse. All of it, unless a part with
    ///   room between its buttons says otherwise: there the bar moves the window.</summary>
    function TakesMouseAt(AX, AY: Integer): Boolean; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>Whether the mouse at this place of the screen is over the part.</summary>
    function IsAt(AX, AY: Integer): Boolean;
  end;

implementation

{$REGION 'uses'}
uses
  System.Types,
  Winapi.Messages,
  Winapi.CommCtrl,
  Vcl.Forms;
{$ENDREGION}

function PartHitTest(AWindow: HWND; AMessage: UINT; AWParam: WPARAM; ALParam: LPARAM; AId: UINT_PTR;
  APart: DWORD_PTR): LRESULT; stdcall;
begin
  Result := DefSubclassProc(AWindow, AMessage, AWParam, ALParam);
  if (AMessage = WM_NCHITTEST) and (Result = HTCAPTION) and
    TTitlePart(APart).IsAt(SmallInt(LoWord(ALParam)), SmallInt(HiWord(ALParam))) then
    Result := HTCLIENT;
end;

constructor TTitlePart.Create(AOwner: TComponent);
begin
  inherited;
  { as the window's own buttons }
  TabStop := False;
end;

destructor TTitlePart.Destroy;
begin
  if FHooked <> 0 then
    RemoveWindowSubclass(FHooked, @PartHitTest, UINT_PTR(Self));
  inherited;
end;

function TTitlePart.TakesMouseAt(AX, AY: Integer): Boolean;
begin
  Result := True;
end;

function TTitlePart.IsAt(AX, AY: Integer): Boolean;
begin
  if not Visible or (Parent = nil) then
    Exit(False);
  var Spot := ScreenToClient(Point(AX, AY));
  Result := (Spot.X >= 0) and (Spot.Y >= 0) and (Spot.X < Width) and (Spot.Y < Height) and
    TakesMouseAt(Spot.X, Spot.Y);
end;

procedure TTitlePart.HookWindow;
begin
  var Form := GetParentForm(Self);
  var Window: HWND := if Form = nil then 0 else Form.Handle;
  if Window = FHooked then
    Exit;
  if FHooked <> 0 then
    RemoveWindowSubclass(FHooked, @PartHitTest, UINT_PTR(Self));
  FHooked := Window;
  if Window <> 0 then
    SetWindowSubclass(Window, @PartHitTest, UINT_PTR(Self), DWORD_PTR(Self));
end;

end.
