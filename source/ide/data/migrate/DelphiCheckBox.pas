unit DelphiCheckBox;

{ Delphi's TCheckBox and TRadioButton for a converted project: OnClick, or the action, comes whenever the value changes,
  in code too. The platform's come only at a press. A radio button tells it when it goes on, and the others are off by
  then. Nothing comes while a form is read - Delphi's do it there in a form that inherits, before the form is complete -
  nor when the action or ClicksDisabled is what changes them. lumi migrate puts the unit into the project; it is the
  project's from then on. }

interface

uses
  System.Classes, Vcl.Controls, Vcl.CheckControls;

type
  TDelphiCheckBox = class(TCheckBox)
  private
    FClicksDisabled: Boolean;
  protected
    function CheckedChanged: Boolean; override;
    procedure ActionChange(Sender: TObject; CheckDefaults: Boolean); override;
    { True: a change in code is no click }
    property ClicksDisabled: Boolean read FClicksDisabled write FClicksDisabled;
  public
    { OnClick, of one that is disabled too }
    procedure Click; override;
  end;

  TDelphiRadioButton = class(TRadioButton)
  private
    FClicksDisabled: Boolean;
    procedure UncheckOtherActions;
  protected
    function CheckedChanged: Boolean; override;
    procedure ActionChange(Sender: TObject; CheckDefaults: Boolean); override;
    { True: a change in code is no click }
    property ClicksDisabled: Boolean read FClicksDisabled write FClicksDisabled;
  public
    { OnClick, of one that is disabled too }
    procedure Click; override;
  end;

implementation

uses
  Vcl.ActnList, Vcl.FormFile;

{ TDelphiCheckBox }

function TDelphiCheckBox.CheckedChanged: Boolean;
begin
  { the click is told here or not at all: a press does not add one }
  Result := True;
  if (ComponentState * [csLoading, csDesigning] = []) and not IsSetByFormFile(Self) and not FClicksDisabled then
    Click;
end;

procedure TDelphiCheckBox.ActionChange(Sender: TObject; CheckDefaults: Boolean);
begin
  var WasDisabled := FClicksDisabled;
  FClicksDisabled := True;
  try
    inherited;
  finally
    FClicksDisabled := WasDisabled;
  end;
end;

procedure TDelphiCheckBox.Click;
begin
  DispatchControlClick(Self, OnClick);
end;

{ TDelphiRadioButton }

function TDelphiRadioButton.CheckedChanged: Boolean;
begin
  Result := True;
  if not Checked or (ComponentState * [csLoading, csDesigning] <> []) or IsSetByFormFile(Self) then
    Exit;

  UncheckOtherActions;
  if not FClicksDisabled then
    Click;
end;

{ an action that checks itself goes off with its button; else the next click would switch it off instead of on }
procedure TDelphiRadioButton.UncheckOtherActions;
begin
  if Parent = nil then
    Exit;
  for var I := 0 to Parent.ControlCount - 1 do
  begin
    var Other := Parent.Controls[I];
    if (Other = Self) or not (Other is TRadioButton) or (TRadioButton(Other).GroupIndex <> GroupIndex) or
      (Other.Action = Action) or not (Other.Action is TCustomAction) then
      Continue;
    var OtherAction := TCustomAction(Other.Action);
    if OtherAction.AutoCheck then
      OtherAction.Checked := False;
  end;
end;

procedure TDelphiRadioButton.ActionChange(Sender: TObject; CheckDefaults: Boolean);
begin
  var WasDisabled := FClicksDisabled;
  FClicksDisabled := True;
  try
    inherited;
  finally
    FClicksDisabled := WasDisabled;
  end;
end;

procedure TDelphiRadioButton.Click;
begin
  DispatchControlClick(Self, OnClick);
end;

initialization
  RegisterFormClasses([TDelphiCheckBox, TDelphiRadioButton], 'Delphi');

end.
