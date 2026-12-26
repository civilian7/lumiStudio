unit DelphiDBCheckBox;

{ Delphi's TDBCheckBox for a converted project: OnClick, or the action, comes when Checked or State changes in code as
  well, not when the record does. A unit apart from DelphiCheckBox: this one needs the data controls. lumi migrate puts it
  into the project; it is the project's from then on. }

interface

uses
  System.Classes, Vcl.Controls, Vcl.DataControls;

type
  TDelphiDBCheckBox = class(TDbCheckBox)
  private
    FClicksDisabled: Boolean;
  protected
    function CheckedChanged: Boolean; override;
    procedure ActionChange(Sender: TObject; CheckDefaults: Boolean); override;
    procedure ShowFieldValue; override;
    { True: a change in code is no click }
    property ClicksDisabled: Boolean read FClicksDisabled write FClicksDisabled;
  public
    { OnClick, of one that is disabled too }
    procedure Click; override;
  end;

implementation

uses
  Vcl.FormFile;

function TDelphiDBCheckBox.CheckedChanged: Boolean;
begin
  { the click is told here or not at all: a press does not add one }
  Result := True;
  if (ComponentState * [csLoading, csDesigning] = []) and not IsSetByFormFile(Self) and not FClicksDisabled then
    Click;
end;

procedure TDelphiDBCheckBox.ActionChange(Sender: TObject; CheckDefaults: Boolean);
begin
  var WasDisabled := FClicksDisabled;
  FClicksDisabled := True;
  try
    inherited;
  finally
    FClicksDisabled := WasDisabled;
  end;
end;

procedure TDelphiDBCheckBox.ShowFieldValue;
begin
  var WasDisabled := FClicksDisabled;
  FClicksDisabled := True;
  try
    inherited;
  finally
    FClicksDisabled := WasDisabled;
  end;
end;

procedure TDelphiDBCheckBox.Click;
begin
  DispatchControlClick(Self, OnClick);
end;

initialization
  RegisterFormClasses([TDelphiDBCheckBox], 'Delphi');

end.
