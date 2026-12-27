unit Vcl.Menus;

{ Delphi's names of Vcl.Menus: the menus are Vcl.Bar's (TMenuItem, TPopupMenu, and TMenuBar for a TMainMenu - there is one
  class of each name), the shortcuts Vcl.ShortCuts', and the functions that make items in code (NewItem, NewLine ...). }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Vcl.Bar,
  export Vcl.ShortCuts;
{$ENDREGION}

type
  TMenuItem = Vcl.Bar.TMenuItem;
  TMenuItems = Vcl.Bar.TMenuItems;
  TPopupMenu = Vcl.Bar.TPopupMenu;
  TMenuBar = Vcl.Bar.TMenuBar;
  TMenuBreak = Vcl.Bar.TMenuBreak;
  TPopupAlignment = (paLeft, paRight, paCenter);

const
  mbNone = Vcl.Bar.mbNone;
  mbBreak = Vcl.Bar.mbBreak;
  mbBarBreak = Vcl.Bar.mbBarBreak;

{ An item of no menu yet: add it to one (Items.Add), which owns it from then on - before that it is the caller's to free.
  Delphi's parameters; HelpCtx is kept, as TMenuItem.HelpContext is. }
function NewItem(const ACaption: string; AShortCut: TShortCut; AChecked, AEnabled: Boolean; AOnClick: TNotifyEvent;
  AHelpCtx: THelpContext; const AName: string): TMenuItem;
{ a separator }
function NewLine: TMenuItem;
{ an item with AItems below it }
function NewSubMenu(const ACaption: string; AHelpCtx: THelpContext; const AName: string; const AItems: array of TMenuItem;
  AEnabled: Boolean = True): TMenuItem;
{ a menu bar with AItems. It is a control here: on AOwner when that is a form (or another control that holds controls), else
  its Parent is still to be set }
function NewMenu(AOwner: TComponent; const AName: string; const AItems: array of TMenuItem): TMenuBar;
{ a popup menu with AItems. Only paLeft and AAutoPopup True: a menu here opens to the right of the point it is given and
  always answers the right button of the control it is set on; EArgumentException for anything else, not another menu than
  the one asked for }
function NewPopupMenu(AOwner: TComponent; const AName: string; AAlignment: TPopupAlignment; AAutoPopup: Boolean;
  const AItems: array of TMenuItem): TPopupMenu;

implementation

{$REGION 'uses'}
uses
  Vcl.Base.Controls;
{$ENDREGION}

procedure AddItems(ATarget: TMenuItems; const AItems: array of TMenuItem);
begin
  for var Item in AItems do
    ATarget.Add(Item);
end;

function NewItem(const ACaption: string; AShortCut: TShortCut; AChecked, AEnabled: Boolean; AOnClick: TNotifyEvent;
  AHelpCtx: THelpContext; const AName: string): TMenuItem;
begin
  Result := TMenuItem.Create(nil);
  Result.Caption := ACaption;
  Result.Shortcut := ShortCutToText(AShortCut);
  Result.Checked := AChecked;
  Result.Enabled := AEnabled;
  Result.OnClick := AOnClick;
  Result.HelpContext := AHelpCtx;
  Result.Name := AName;
end;

function NewLine: TMenuItem;
begin
  Result := TMenuItem.Create(nil);
  Result.Caption := cLineCaption;
end;

function NewSubMenu(const ACaption: string; AHelpCtx: THelpContext; const AName: string; const AItems: array of TMenuItem;
  AEnabled: Boolean): TMenuItem;
begin
  Result := NewItem(ACaption, scNone, False, AEnabled, nil, AHelpCtx, AName);
  AddItems(Result.Items, AItems);
end;

function NewMenu(AOwner: TComponent; const AName: string; const AItems: array of TMenuItem): TMenuBar;
begin
  Result := TMenuBar.Create(AOwner);
  Result.Name := AName;
  if AOwner is Vcl.Base.Controls.TWinControl then
    Result.Parent := Vcl.Base.Controls.TWinControl(AOwner);
  AddItems(Result.Items, AItems);
end;

function NewPopupMenu(AOwner: TComponent; const AName: string; AAlignment: TPopupAlignment; AAutoPopup: Boolean;
  const AItems: array of TMenuItem): TPopupMenu;
begin
  if (AAlignment <> paLeft) or not AAutoPopup then
    raise EArgumentException.CreateFmt('NewPopupMenu(%s): only paLeft with AutoPopup True is supported', [AName]);

  Result := TPopupMenu.Create(AOwner);
  Result.Name := AName;
  AddItems(Result.Items, AItems);
end;

end.
