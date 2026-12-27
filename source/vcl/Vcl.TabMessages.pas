unit Vcl.TabMessages;

{ TCM_HITTEST for the tab controls that draw themselves (TCustomTabControl, TPageControl): which tab a point is on - code
  written for the VCL asks it of the control's Handle, there being no method for it in Delphi's TTabControl of old. The
  answer is TabAtPos's. The other TCM_ messages are not answered: the tabs, the chosen one and their rectangles are
  properties. }

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.Messages;
{$ENDREGION}

type
  ITabMessageTarget = interface
    ['{7B9F0D52-1E6C-4A38-8C57-2D4F6B0A9E13}']
    { the tab at a place of the control's; -1: none }
    function TabAtPos(AX, AY: Integer): Integer;
  end;

{ True: the message was TCM_HITTEST and AMessage.Result is the tab, -1 when the point is on none. }
function HandleTabMessage(const ATarget: ITabMessageTarget; var AMessage: TMessage): Boolean;

implementation

{$REGION 'uses'}
uses
  Winapi.CommCtrl;
{$ENDREGION}

type
  PHitTest = ^TCHITTESTINFO;

function HandleTabMessage(const ATarget: ITabMessageTarget; var AMessage: TMessage): Boolean;
begin
  Result := AMessage.Msg = TCM_HITTEST;
  if not Result then
    Exit;

  AMessage.Result := -1;
  if AMessage.LParam = 0 then
    Exit;

  var Asked := PHitTest(AMessage.LParam);
  AMessage.Result := ATarget.TabAtPos(Asked.pt.X, Asked.pt.Y);
  Asked.flags := if AMessage.Result < 0 then TCHT_NOWHERE else TCHT_ONITEM;
end;

end.
