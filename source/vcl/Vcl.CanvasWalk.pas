unit Vcl.CanvasWalk;

{ What the window that paints its controls one after another tells about its frame, so that a Canvas that draws with GDI
  need not read the frame for each control (Vcl.CanvasFrame does the reading). Only the thread that holds UILock paints a
  window. A thread that draws on something else may set FrameTouched too: the frame is read once more then, no harm. }

interface

var
  { the ID2D1RenderTarget the controls are painted on now; nil: none }
  FrameWalked: Pointer = nil;
  { another number for each frame }
  FrameWalk: Integer = 0;
  { False: nothing was drawn with Direct2D since the control being painted began. Whoever draws on a frame or gives its
    render target out sets it }
  FrameTouched: Boolean = True;
  { something read from the frame is kept: FrameDrawn has to be told of each control that has drawn }
  FrameKept: Boolean = False;
  { the control at AOriginX, AOriginY under ATarget's transform has drawn }
  FrameDrawn: procedure(const ATarget: IUnknown; AOriginX, AOriginY, AWidth, AHeight: Single) = nil;
  { what was read is no longer what the frame shows }
  ForgetFrame: procedure = nil;
  { the frame is done: nothing of it is kept }
  FrameWalkEnds: procedure = nil;

{ ATarget's controls are painted from now on. Gives back the target that was painted, for EndFrameWalk: a window can be
  painted while a control of another one paints }
function BeginFrameWalk(const ATarget: IUnknown): Pointer;
procedure EndFrameWalk(AOuter: Pointer);

implementation

procedure Change(ATarget: Pointer);
begin
  if Assigned(FrameWalkEnds) then
    FrameWalkEnds;
  FrameWalked := ATarget;
  Inc(FrameWalk);
  FrameTouched := True;
end;

function BeginFrameWalk(const ATarget: IUnknown): Pointer;
begin
  Result := FrameWalked;
  Change(Pointer(ATarget));
end;

procedure EndFrameWalk(AOuter: Pointer);
begin
  Change(AOuter);
end;

end.
