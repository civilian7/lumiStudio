unit Vcl.Base.ExtCtrls;

{ Frame and Data Module (Delphi's Vcl.Forms ones): classes of their own with a .form file. The panel is the
  standard one (Vcl.Panel's TPanel, in the controls package). }

interface

uses
  SysUtils, Classes, Vcl.Styles, Vcl.Base.Graphics, Vcl.Base.Controls, System.Async, Vcl.UiThread;

type
  { Frame: a part of a form made once and placed on many (Delphi's TFrame) - a class of its own with its
    .form file, which is applied as it is created, as a form's is. Placed on a form, its components are
    its own (owned by it), not the form's. CSS: type selector Frame. }
  TFrame = class(TControl)
  private
    FUiCalls: TUiCalls;
  protected
    procedure Paint(ACanvas: TCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { UI work from any thread, tied to this frame's life (Vcl.UiThread): a value wanted back from the UI -
      RunOnUiAndWait, else RunOnUi; long work - RunInBackground (its AWork may use the frame: freed, it waits for it) }
    procedure RunOnUi(const AProc: TProc);
    function RunOnUiAndWait<T>(const AFunc: TFunc<T>; const ADefault: T): T;
    procedure RunInBackground(const AWork: TProc<ICancellationToken>; const ADone: TProc = nil;
      const AError: TProc<Exception> = nil);
    function AcceptsControls: Boolean; override;
    function AutomationKind: TAutomationKind; override;
  end;

  { Data Module: non-visual components (connections, timers, actions) made once, apart from the forms (Delphi's
    TDataModule) - a class of its own with its .form file, applied as it is created; Width and Height are the
    designer's (its surface's size), nothing shows. No controls on it. }
  TDataModule = class(Classes.TDataModule)
  public
    { with or without a form file (Delphi's own, System.Classes', wants one) }
    constructor Create(AOwner: TComponent); override;
    constructor CreateNew(AOwner: TComponent; CreateMode: Integer = 0); override;
  published
    property Width default 320;
    property Height default 240;
  end;

implementation

uses
  Vcl.FormFile;

function TFrame.AcceptsControls: Boolean;
begin
  Result := True;
end;

procedure TFrame.Paint(ACanvas: TCanvas);
begin
  ACanvas.PaintBox(0, 0, Width, Height, ComputedStyle);
end;

constructor TFrame.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FUiCalls := TUiCalls.Create(ClassName);
  SetBounds(0, 0, 320, 240);
  { its .form file, if one is registered for its class: here, so an application's constructor finds the controls after
    inherited, as in Delphi }
  LoadRegisteredForm(Self);
end;

destructor TFrame.Destroy;
begin
  if Assigned(FUiCalls) then
    FUiCalls.Shutdown;
  FreeAndNil(FUiCalls);
  inherited Destroy;
end;

procedure TFrame.RunOnUi(const AProc: TProc);
begin
  FUiCalls.RunOnUi(AProc);
end;

function TFrame.RunOnUiAndWait<T>(const AFunc: TFunc<T>; const ADefault: T): T;
begin
  Result := FUiCalls.RunOnUiAndWait<T>(AFunc, ADefault);
end;

procedure TFrame.RunInBackground(const AWork: TProc<ICancellationToken>; const ADone: TProc;
  const AError: TProc<Exception>);
begin
  FUiCalls.RunInBackground(AWork, ADone, AError);
end;

constructor TDataModule.Create(AOwner: TComponent);
begin
  if FormMakingPrototype or HasFormFile(ClassType) then
    inherited Create(AOwner)
  else
    CreateNew(AOwner);
end;

constructor TDataModule.CreateNew(AOwner: TComponent; CreateMode: Integer);
begin
  inherited CreateNew(AOwner, CreateMode);
  Width := 320;
  Height := 240;
end;

function TFrame.AutomationKind: TAutomationKind; begin Result := akPane; end;

initialization
  RegisterFormClasses([TFrame, TDataModule]);
  RegisterFrameBase(TFrame);

end.
