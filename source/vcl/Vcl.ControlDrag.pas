unit Vcl.ControlDrag;

{ A control dragged onto another with the mouse: from the press that BeginDrag was called for to the drop. The controls are
  told in TControl.DragStep. Vcl.WinControls passes this unit on, and is not used here: Vcl.Base.Controls uses this unit,
  and a helper of a unit used further down is in scope there too (TControlHelper would make its coordinates whole). }

interface

uses
  Winapi.Windows, Winapi.Messages, SysUtils, Classes, Types, System.UITypes, Vcl.Base.Controls;

{ the control being dragged, or nil (a press that has not moved far enough is none yet) }
function DragSource: Vcl.Base.Controls.TControl;
{ the platform control under a screen point (Delphi's FindVCLWindow), or nil }
function FindVCLWindow(const APos: TPoint): Vcl.Base.Controls.TControl;
{ BeginDrag's work }
procedure StartDrag(AControl: Vcl.Base.Controls.TControl; ACursor: TCursor; AImmediate: Boolean; AThreshold: Integer);
{ the end of the drag: dropped on what is under the pointer when that accepts it, else cancelled }
procedure FinishDrag(ADrop: Boolean);
{ Delphi's: cancel the drag, if there is one }
procedure CancelDrag;

var
  { Mouse.DragThreshold (Delphi's default) }
  DragDistance: Integer = 5;

implementation

var
  { the control pressed, its window, where (screen pixels) and how far the mouse has to go }
  DragControl: Vcl.Base.Controls.TControl;
  DragWindow: Vcl.Base.Controls.TWinControl;
  DragFrom, DragAt: TPoint;
  DragNeeds: Integer;
  DragShape: TCursor;
  { it has gone that far }
  DragRuns: Boolean;
  { what the targets are given: DragControl, or OnStartDrag's object }
  DragWhat: TObject;
  DragTarget: Vcl.Base.Controls.TControl;
  DragAccepted: Boolean;
  { the control an ending drag began on, while its target handles the drop (which may free it) }
  DragEnding: Vcl.Base.Controls.TControl;

function FindVCLWindow(const APos: TPoint): Vcl.Base.Controls.TControl;
var
  ClassName: array[0..63] of WideChar;
begin
  Result := nil;
  var Window := WindowFromPoint(APos);
  var ProcessId: DWORD := 0;
  GetWindowThreadProcessId(Window, @ProcessId);
  if (Window = 0) or (ProcessId <> GetCurrentProcessId) or (GetClassNameW(Window, @ClassName[0], Length(ClassName)) = 0) then
    Exit;
  { only our own windows keep an object in GWLP_USERDATA }
  var Name := string(PWideChar(@ClassName[0]));
  var Owner := TObject(GetWindowLongPtrW(Window, GWLP_USERDATA));
  if (Name = UtilityWindowClass) and (Owner is Vcl.Base.Controls.TSurfaceControl) then
    Exit(Vcl.Base.Controls.TSurfaceControl(Owner));
  if (Name <> 'UIForm') or not (Owner is Vcl.Base.Controls.TControl) then
    Exit;
  { a platform form: the deepest control under the point }
  var Current := Vcl.Base.Controls.TControl(Owner);
  var Local := Current.PointFromScreen(APos);
  repeat
    var Found: Vcl.Base.Controls.TControl := nil;
    for var Index := Current.ChildCount - 1 downto 0 do
    begin
      var Child := Current.Children[Index];
      if Child.Visible and Bounds(Round(Child.Left), Round(Child.Top), Round(Child.Width), Round(Child.Height)).Contains(Local) then
      begin
        Found := Child;
        Local := Point(Local.X - Round(Child.Left), Local.Y - Round(Child.Top));
        Break;
      end;
    end;
    if Assigned(Found) then
      Current := Found;
  until not Assigned(Found);
  Result := Current;
end;

function DragSource: Vcl.Base.Controls.TControl;
begin
  Result := if DragRuns then DragControl else nil;
end;

{ nothing is dragged any more }
procedure ForgetDrag;
begin
  DragControl := nil;
  DragWindow := nil;
  DragWhat := nil;
  DragTarget := nil;
  DragAccepted := False;
  DragRuns := False;
  DragMessage := nil;
end;

procedure DragGone(AControl: Vcl.Base.Controls.TControl);
begin
  if AControl = DragEnding then
    DragEnding := nil;
  if AControl = DragTarget then
  begin
    DragTarget := nil;
    DragAccepted := False;
  end;
  if (AControl = DragControl) or (AControl = DragWindow) then
    ForgetDrag;
end;

{ ATarget's answer to a step at the pointer. Its handler may free controls and end the drag }
function TellTarget(ATarget: Vcl.Base.Controls.TControl; AStep: TDragStep): Boolean;
begin
  var Place := ATarget.PointFromScreen(DragAt);
  var What := DragWhat;
  Result := ATarget.DragStep(AStep, What, Place.X, Place.Y);
end;

procedure ShowDragCursor;
begin
  var Shape := CursorHandle(if DragAccepted then DragShape else crNoDrop);
  { a cursor of the application's own is not in this table }
  if Shape = 0 then
    Shape := CursorHandle(crDrag);
  Winapi.Windows.SetCursor(Shape);
end;

procedure DragTo(const APoint: TPoint);
begin
  DragAt := APoint;
  var Under := FindVCLWindow(APoint);
  var Step := dsMove;
  if Under <> DragTarget then
  begin
    var Left := DragTarget;
    DragTarget := nil;
    DragAccepted := False;
    if Assigned(Left) then
    begin
      TellTarget(Left, dsLeave);
      if not DragRuns then
        Exit;
      { its handler may have changed what is there }
      Under := FindVCLWindow(APoint);
    end;
    DragTarget := Under;
    Step := dsEnter;
  end;
  if Assigned(DragTarget) then
  begin
    var Accepted := TellTarget(DragTarget, Step);
    if not DragRuns then
      Exit;
    DragAccepted := Accepted and Assigned(DragTarget);
  end;
  ShowDragCursor;
end;

procedure RunDrag;
begin
  DragRuns := True;
  DragWhat := DragControl;
  var Place := DragControl.PointFromScreen(DragFrom);
  var What := DragWhat;
  DragControl.DragStep(dsStart, What, Place.X, Place.Y);
  if not DragRuns then
    Exit;
  DragWhat := What;
  { the control may have let the mouse go when it was told }
  DragControl.MouseCapture := True;
end;

procedure FinishDrag(ADrop: Boolean);
begin
  if not Assigned(DragControl) then
    Exit;
  var Source := DragControl;
  var Target := DragTarget;
  var What := DragWhat;
  var Ran := DragRuns;
  var Dropped := ADrop and Ran and DragAccepted and Assigned(Target);
  { the target hears that it is over, before a drop too (Delphi's): what it showed for the drag is put away there }
  if Assigned(Target) then
  begin
    TellTarget(Target, dsLeave);
    if DragControl <> Source then
      Exit;
    { the handler may have freed it }
    Target := DragTarget;
    DragTarget := nil;
    if not Assigned(Target) then
      Dropped := False;
    if not Dropped then
      Target := nil;
  end;
  { nothing is dragged while the handlers run: they may show a dialog, or begin another drag }
  ForgetDrag;
  DragEnding := Source;
  if Ran then
    Source.MouseCapture := False;
  var Place := Point(0, 0);
  if Dropped then
  begin
    Place := Target.PointFromScreen(DragAt);
    Target.DragStep(dsDrop, What, Place.X, Place.Y);
  end
  else if Assigned(DragEnding) then
  begin
    var Nowhere: TObject := nil;
    Source.DragStep(dsCancel, Nowhere, 0, 0);
  end;
  if Ran and Assigned(DragEnding) then
  begin
    var Where: TObject := if Dropped then Target else nil;
    Source.DragStep(dsEnd, Where, Place.X, Place.Y);
  end;
  DragEnding := nil;
end;

procedure CancelDrag;
begin
  FinishDrag(False);
end;

function MessageOfDrag(AWindow: Vcl.Base.Controls.TWinControl; AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM;
  out AResult: LRESULT): Boolean;

  function PointerPlace: TPoint;
  begin
    Result := Point(SmallInt(LoWord(ALParam)), SmallInt(HiWord(ALParam)));
    Winapi.Windows.ClientToScreen(AWindow.Handle, Result);
  end;

begin
  AResult := 0;
  Result := False;
  case AMsg of
    WM_MOUSEMOVE:
      if AWindow = DragWindow then
      begin
        { the button was released where the window did not hear of it }
        if AWParam and MK_LBUTTON = 0 then
        begin
          FinishDrag(False);
          Exit;
        end;
        var Place := PointerPlace;
        if not DragRuns then
        begin
          if (Abs(Place.X - DragFrom.X) < DragNeeds) and (Abs(Place.Y - DragFrom.Y) < DragNeeds) then
            Exit;
          RunDrag;
        end;
        if DragRuns then
          DragTo(Place);
        Result := True;
      end;
    WM_LBUTTONUP:
      if AWindow = DragWindow then
      begin
        Result := DragRuns;
        if DragRuns then
          DragTo(PointerPlace);
        FinishDrag(True);
      end;
    { another button while dragging is not for the control }
    WM_RBUTTONDOWN, WM_RBUTTONUP, WM_MBUTTONDOWN, WM_MBUTTONUP:
      Result := DragRuns and (AWindow = DragWindow);
    WM_CAPTURECHANGED:
      if (AWindow = DragWindow) and (HWND(ALParam) <> AWindow.Handle) then
        FinishDrag(False);
    WM_KEYDOWN, WM_KEYUP, WM_CHAR:
      if DragRuns then
      begin
        if (AMsg = WM_KEYDOWN) and (AWParam = VK_ESCAPE) then
          FinishDrag(False)
        else if AMsg <> WM_CHAR then
          { Ctrl may mean copy: the target answers again }
          DragTo(DragAt);
        Result := True;
      end;
    WM_SETCURSOR:
      if DragRuns then
      begin
        ShowDragCursor;
        AResult := 1;
        Result := True;
      end;
  end;
end;

procedure StartDrag(AControl: Vcl.Base.Controls.TControl; ACursor: TCursor; AImmediate: Boolean; AThreshold: Integer);
begin
  if Assigned(DragControl) then
    Exit;
  var Window := AControl.WindowControl;
  if not Assigned(Window) or (Window.Handle = 0) then
    Exit;
  DragControl := AControl;
  DragWindow := Window;
  DragShape := ACursor;
  DragNeeds := if AThreshold < 0 then DragDistance else AThreshold;
  DragFrom := MouseMessagePoint;
  DragAt := DragFrom;
  DragControlGone := DragGone;
  DragMessage := MessageOfDrag;
  if AImmediate then
    RunDrag;
end;

end.
