{ The keys are Ctrl+Alt+Shift with F13 and F14, which no keyboard of today has: they are registered for the moment of a
  test. Nothing is typed: a registration is asked of Windows by registering the same key once more (it is refused while
  somebody has it), and a press is the WM_HOTKEY that Windows would post. }
unit GlobalHotKeysTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.ActnList,
  Vcl.Menus,
  Vcl.Forms,
  Vcl.KeyCaptureEdit,
  Vcl.GlobalHotKeys,
  PortedMain;
{$ENDREGION}

type
  TGlobalHotKeysTests = class(TTestCase)
  private
    FKeys: TGlobalHotKeys;
    FKeptException: TExceptionEvent;
    FLog: string;
    FModal: TForm;
    procedure Say(const AText: string);
    procedure Press(const AName: string);
    procedure ItemExecuted(ASender: TObject);
    procedure ActionExecuted(ASender: TObject);
    procedure ActionOff(ASender: TObject);
    procedure CommonExecuted(ASender: TObject; AItem: TGlobalHotKeyItem; var AHandled: Boolean);
    procedure CommonHandled(ASender: TObject; AItem: TGlobalHotKeyItem; var AHandled: Boolean);
    procedure CommonRemoves(ASender: TObject; AItem: TGlobalHotKeyItem; var AHandled: Boolean);
    procedure Refused(ASender: TObject; AItem: TGlobalHotKeyItem);
    procedure RefusedAndFreed(ASender: TObject; AItem: TGlobalHotKeyItem);
    procedure Reported(ASender: TObject; AError: Exception);
    procedure PressWhenShown(ASender: TObject);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Add_RegistersAndRemoveReleases;
    procedure Add_WindowsValuesAndText;
    procedure Add_SameNameReleasesTheOldKey;
    procedure Add_KeyInUse_SaysSo;
    procedure Add_UnknownKey_SaysSo;
    procedure Clear_EmptiesAndReleases;
    procedure Free_Releases;
    procedure Failure_IsToldOnce;
    procedure Failure_HandlerFreesTheComponent;
    procedure Retry_AfterTheKeyIsFree;
    procedure ActiveAndEnabled_TurnItOnAndOff;
    procedure Swap_TwoItemsKeys;
    procedure DesignTime_RegistersNothing;
    procedure Loaded_RegistersWhatWasStreamed;
    procedure KeyText_ThereAndBack;
    procedure Press_RunsOneOfThem;
    procedure Press_CommonEventFirst;
    procedure Press_DisabledActionRunsNothing;
    procedure Press_FreedActionIsLeftOut;
    procedure Press_OfTheOldKeyIsDropped;
    procedure Handler_RemovesItsItem;
    procedure Handler_ClearsAll;
    procedure Handler_FreesTheComponent;
    procedure Handler_RaisesToTheApplication;
    procedure Handler_IsNotEnteredTwice;
    procedure Modal_IsNoObstacle;
    procedure CaptureEdit_GivesTheKeyAndGetsTheResult;
    procedure Instance_IsOne;
    procedure PortedForm_OnlyTheNamesChanged;
    procedure MenuText_PauseAndScrollLock;
  end;

implementation

const
  ODD_MODIFIERS = MOD_CTRL or MOD_ALT or MOD_SHIFT;
  ODD_TEXT = 'Ctrl+Shift+Alt+';
  { a registration of the thread, beside the component's window }
  PROBE_ID = 9999;

type
  { SetDesigning is protected }
  TDesignedHotKeys = class(TGlobalHotKeys)
  public
    procedure BeDesigned;
  end;

procedure TDesignedHotKeys.BeDesigned;
begin
  SetDesigning(True);
end;

{ Windows refuses a combination that is registered, by whomever }
function IsTaken(AKey: Cardinal): Boolean;
begin
  Result := not RegisterHotKey(0, PROBE_ID, ODD_MODIFIERS, AKey);
  if not Result then
    UnregisterHotKey(0, PROBE_ID);
end;

function OddKey(AKey: Word): TShortCut;
begin
  Result := TShortCut(AKey or scCtrl or scAlt or scShift);
end;

procedure TGlobalHotKeysTests.SetUp;
begin
  inherited SetUp;

  FLog := '';
  FKeptException := Application.OnException;
  Application.OnException := Reported;
  FKeys := TGlobalHotKeys.Create(nil);
end;

procedure TGlobalHotKeysTests.TearDown;
begin
  FreeAndNil(FKeys);
  Application.OnException := FKeptException;

  inherited TearDown;
end;

procedure TGlobalHotKeysTests.Say(const AText: string);
begin
  FLog := FLog + AText + ' ';
end;

{ what Windows posts when the item's key is pressed }
procedure TGlobalHotKeysTests.Press(const AName: string);
begin
  var Item := FKeys.Find(AName);
  Chk.IsTrue(Item.Registered, AName + ' is registered');
  SendMessage(FKeys.Handle, WM_HOTKEY, Item.HotKeyId, ODD_MODIFIERS or ((Item.ShortCut and $FF) shl 16));
end;

procedure TGlobalHotKeysTests.ItemExecuted(ASender: TObject);
begin
  Say('item:' + TGlobalHotKeyItem(ASender).Name);
end;

procedure TGlobalHotKeysTests.ActionExecuted(ASender: TObject);
begin
  Say('action');
end;

procedure TGlobalHotKeysTests.ActionOff(ASender: TObject);
begin
  TAction(ASender).Enabled := False;
end;

procedure TGlobalHotKeysTests.CommonExecuted(ASender: TObject; AItem: TGlobalHotKeyItem; var AHandled: Boolean);
begin
  Say('all:' + AItem.Name);
end;

procedure TGlobalHotKeysTests.CommonHandled(ASender: TObject; AItem: TGlobalHotKeyItem; var AHandled: Boolean);
begin
  Say('taken:' + AItem.Name);
  AHandled := True;
end;

procedure TGlobalHotKeysTests.CommonRemoves(ASender: TObject; AItem: TGlobalHotKeyItem; var AHandled: Boolean);
begin
  Say('removed');
  FKeys.Remove(AItem.Name);
end;

procedure TGlobalHotKeysTests.Refused(ASender: TObject; AItem: TGlobalHotKeyItem);
begin
  Say('refused:' + AItem.Name);
end;

procedure TGlobalHotKeysTests.RefusedAndFreed(ASender: TObject; AItem: TGlobalHotKeyItem);
begin
  Say('refused:' + AItem.Name);
  FreeAndNil(FKeys);
end;

procedure TGlobalHotKeysTests.Reported(ASender: TObject; AError: Exception);
begin
  Say(string(AError.ClassName) + ':' + AError.Message);
end;

procedure TGlobalHotKeysTests.PressWhenShown(ASender: TObject);
begin
  var Item := FKeys.Find('close');
  PostMessage(FKeys.Handle, WM_HOTKEY, Item.HotKeyId, ODD_MODIFIERS or (VK_F13 shl 16));
end;

procedure TGlobalHotKeysTests.Add_RegistersAndRemoveReleases;
begin
  Chk.IsFalse(IsTaken(VK_F13), 'free before');
  Chk.IsTrue(FKeys.Add('one', OddKey(VK_F13), procedure begin Say('one'); end), 'Add');
  Chk.IsTrue(IsTaken(VK_F13), 'registered');
  Chk.AreEqual(1, FKeys.Count);
  Chk.AreEqual('', FKeys.Find('one').ErrorText);
  Press('ONE');
  Chk.AreEqual('one ', FLog);

  Chk.IsFalse(FKeys.Remove('two'), 'no such name');
  Chk.IsTrue(FKeys.Remove('One'), 'Remove');
  Chk.AreEqual(0, FKeys.Count);
  Chk.IsFalse(IsTaken(VK_F13), 'released');
end;

procedure TGlobalHotKeysTests.Add_WindowsValuesAndText;
begin
  Chk.IsTrue(FKeys.Add('values', MOD_ALT or MOD_CTRL or MOD_SHIFT, VK_F13, procedure begin Say('values'); end), 'values');
  Chk.IsTrue(FKeys.Add('text', 'Alt+Shift+Ctrl+F14', procedure begin Say('text'); end), 'text');
  Chk.IsTrue(IsTaken(VK_F13), 'the first');
  Chk.IsTrue(IsTaken(VK_F14), 'the second');
  Chk.AreEqual(ODD_TEXT + 'F13', FKeys.Find('values').KeyText);
  Chk.IsFalse(FKeys.Find('text').WinKey, 'no Win key');

  Press('text');
  Press('values');
  Chk.AreEqual('text values ', FLog);
end;

procedure TGlobalHotKeysTests.Add_SameNameReleasesTheOldKey;
begin
  FKeys.Add('one', OddKey(VK_F13), procedure begin Say('old'); end);
  Chk.IsTrue(FKeys.Add('ONE', OddKey(VK_F14), procedure begin Say('new'); end), 'again');
  Chk.AreEqual(1, FKeys.Count);
  Chk.IsFalse(IsTaken(VK_F13), 'the old key is free');
  Chk.IsTrue(IsTaken(VK_F14), 'the new one is not');
  Press('one');
  Chk.AreEqual('new ', FLog);
end;

procedure TGlobalHotKeysTests.Add_KeyInUse_SaysSo;
begin
  var Other := autofree TGlobalHotKeys.Create(nil);
  Chk.IsTrue(Other.Add('first', OddKey(VK_F13), nil), 'the first has it');

  Chk.IsFalse(FKeys.Add('second', OddKey(VK_F13), nil), 'the second does not get it');
  var Item := FKeys.Find('second');
  Chk.IsNotNull(Item, 'the item stays');
  Chk.IsTrue(Item.Status = ghInUse, 'its status');
  Chk.IsFalse(Item.Registered, 'Registered');
  Chk.AreEqual(Integer(ERROR_HOTKEY_ALREADY_REGISTERED), Integer(Item.ErrorCode), 'ErrorCode');
  Chk.AreNotEqual('', Item.ErrorText, 'ErrorText');

  { the refused one releases nothing of the first's }
  FKeys.Clear;
  Chk.IsTrue(IsTaken(VK_F13), 'still the first''s');
end;

procedure TGlobalHotKeysTests.Add_UnknownKey_SaysSo;
begin
  Chk.IsFalse(FKeys.Add('odd', 'Ctrl+Nonsense', nil), 'unknown text');
  var Item := FKeys.Find('odd');
  Chk.IsTrue(Item.Status = ghFailed, 'its status');
  Chk.Contains(Item.ErrorText, 'Ctrl+Nonsense');
  Chk.AreEqual('Ctrl+Nonsense', Item.KeyText);
  Chk.IsFalse(FKeys.Add('zero', MOD_CTRL, 0, nil), 'no key');

  Chk.IsTrue(FKeys.Add('odd', OddKey(VK_F13), nil), 'mended');
  Chk.AreEqual('', Item.ErrorText);
end;

procedure TGlobalHotKeysTests.Clear_EmptiesAndReleases;
begin
  FKeys.Add('one', OddKey(VK_F13), nil);
  FKeys.Add('two', OddKey(VK_F14), nil);
  FKeys.Clear;
  Chk.AreEqual(0, FKeys.Count);
  Chk.IsFalse(IsTaken(VK_F13) or IsTaken(VK_F14), 'both are free');
  Chk.IsTrue(FKeys.Add('one', OddKey(VK_F14), nil), 'the names and the keys can be used again');
end;

procedure TGlobalHotKeysTests.Free_Releases;
begin
  FKeys.Add('one', OddKey(VK_F13), nil);
  FreeAndNil(FKeys);
  Chk.IsFalse(IsTaken(VK_F13), 'released');
end;

procedure TGlobalHotKeysTests.Failure_IsToldOnce;
begin
  var Other := autofree TGlobalHotKeys.Create(nil);
  Other.Add('first', OddKey(VK_F13), nil);

  FKeys.OnRegisterFailed := Refused;
  FKeys.Add('second', OddKey(VK_F13), nil);
  Chk.AreEqual('refused:second ', FLog);

  { another item changes: the refused one is tried again, without a word }
  FKeys.Add('third', OddKey(VK_F14), nil);
  Chk.AreEqual('refused:second ', FLog);

  { turned on again it is told anew }
  FKeys.Active := False;
  Chk.IsTrue(FKeys.Find('second').Status = ghNone, 'nothing asked for');
  FKeys.Active := True;
  Chk.AreEqual('refused:second refused:second ', FLog);
end;

procedure TGlobalHotKeysTests.Failure_HandlerFreesTheComponent;
begin
  var Other := autofree TGlobalHotKeys.Create(nil);
  Other.Add('first', OddKey(VK_F13), nil);

  FKeys.OnRegisterFailed := RefusedAndFreed;
  Chk.IsFalse(FKeys.Add('second', OddKey(VK_F13), nil), 'Add comes back');
  Chk.IsNull(FKeys);
  Chk.AreEqual('refused:second ', FLog);
end;

procedure TGlobalHotKeysTests.Retry_AfterTheKeyIsFree;
begin
  var Other := autofree TGlobalHotKeys.Create(nil);
  Other.Add('first', OddKey(VK_F13), nil);
  FKeys.Add('second', OddKey(VK_F13), nil);
  Chk.IsFalse(FKeys.Retry, 'still taken');

  Other.Clear;
  Chk.IsTrue(FKeys.Retry, 'free now');
  Chk.IsTrue(FKeys.Find('second').Registered, 'registered');
end;

procedure TGlobalHotKeysTests.ActiveAndEnabled_TurnItOnAndOff;
begin
  FKeys.Active := False;
  Chk.IsTrue(FKeys.Add('one', OddKey(VK_F13), nil), 'nothing failed');
  Chk.IsFalse(IsTaken(VK_F13), 'not active');
  FKeys.Active := True;
  Chk.IsTrue(IsTaken(VK_F13), 'active');

  FKeys.Find('one').Enabled := False;
  Chk.IsFalse(IsTaken(VK_F13), 'the item is off');
  FKeys.Find('one').Enabled := True;
  Chk.IsTrue(IsTaken(VK_F13), 'and on');
end;

procedure TGlobalHotKeysTests.Swap_TwoItemsKeys;
begin
  FKeys.OnRegisterFailed := Refused;
  FKeys.Add('one', OddKey(VK_F13), procedure begin Say('one'); end);
  FKeys.Add('two', OddKey(VK_F14), procedure begin Say('two'); end);

  FKeys.Items.BeginUpdate;
  try
    FKeys.Find('one').ShortCut := OddKey(VK_F14);
    FKeys.Find('two').ShortCut := OddKey(VK_F13);
  finally
    FKeys.Items.EndUpdate;
  end;

  Press('one');
  Press('two');
  Chk.AreEqual('one two ', FLog);
end;

procedure TGlobalHotKeysTests.DesignTime_RegistersNothing;
begin
  var Designed := autofree TDesignedHotKeys.Create(nil);
  Designed.BeDesigned;
  Designed.Add('one', OddKey(VK_F13), nil);
  Chk.IsFalse(IsTaken(VK_F13), 'not registered');
  Chk.IsTrue(Designed.Find('one').Status = ghNone, 'and no failure');
end;

procedure TGlobalHotKeysTests.Loaded_RegistersWhatWasStreamed;
begin
  var Stream := autofree TMemoryStream.Create;
  FKeys.Add('one', OddKey(VK_F13), nil);
  FKeys.Find('one').Repeats := True;
  FKeys.Items.Add.Name := 'without a key';
  Stream.WriteComponent(FKeys);
  FreeAndNil(FKeys);
  Chk.IsFalse(IsTaken(VK_F13), 'the written one is gone');

  FKeys := TGlobalHotKeys.Create(nil);
  FKeys.OnRegisterFailed := Refused;
  Stream.Position := 0;
  Stream.ReadComponent(FKeys);
  Chk.AreEqual(2, FKeys.Count);
  Chk.IsTrue(FKeys.Find('one').Registered, 'registered when loaded');
  Chk.IsTrue(FKeys.Find('one').Repeats, 'Repeats');
  Chk.IsTrue(IsTaken(VK_F13), 'with Windows');
  Chk.AreEqual('', FLog, 'an item without a key is no failure');
end;

procedure TGlobalHotKeysTests.KeyText_ThereAndBack;
begin
  FKeys.Active := False;
  var Item := FKeys.Items.Add;
  { as TKeyCaptureEdit writes them }
  for var Text in ['Ctrl+Shift+PageDown', 'Pause', 'ScrollLock', 'Alt+Ins', 'Ctrl+Num+', 'Ctrl+-', 'Ctrl+=', 'Ctrl+`',
    'Shift+Backspace', 'Win+Ctrl+K', 'Win+F1'] do
  begin
    Item.KeyText := Text;
    Chk.AreNotEqual(0, Item.ShortCut, Text);
    Chk.AreEqual(Text, Item.KeyText);
    Chk.AreEqual(Text.StartsWith('Win+'), Item.WinKey, Text);
  end;

  { a menu's spelling, and any order }
  Item.KeyText := 'shift+win+ctrl+PgDn';
  Chk.AreEqual('Win+Ctrl+Shift+PageDown', Item.KeyText);
  Item.KeyText := '';
  Chk.AreEqual(0, Item.ShortCut);
end;

procedure TGlobalHotKeysTests.Press_RunsOneOfThem;
begin
  var Doing := autofree TAction.Create(nil);
  Doing.OnExecute := ActionExecuted;
  FKeys.Add('one', OddKey(VK_F13), nil);
  var Item := FKeys.Find('one');

  Item.Action := Doing;
  Press('one');
  Item.OnExecute := ItemExecuted;
  Press('one');
  Item.Handler := procedure begin Say('handler'); end;
  Press('one');
  Chk.AreEqual('action item:one handler ', FLog);
end;

procedure TGlobalHotKeysTests.Press_CommonEventFirst;
begin
  FKeys.Add('one', OddKey(VK_F13), procedure begin Say('one'); end);
  FKeys.OnExecute := CommonExecuted;
  Press('one');
  FKeys.OnExecute := CommonHandled;
  Press('one');
  FKeys.OnExecute := CommonRemoves;
  Press('one');
  Chk.AreEqual('all:one one taken:one removed ', FLog);
  Chk.AreEqual(0, FKeys.Count);
end;

procedure TGlobalHotKeysTests.Press_DisabledActionRunsNothing;
begin
  var Doing := autofree TAction.Create(nil);
  Doing.OnExecute := ActionExecuted;
  Doing.Enabled := False;
  FKeys.Add('one', OddKey(VK_F13), nil);
  FKeys.Find('one').Action := Doing;
  Press('one');
  Chk.AreEqual('', FLog, 'disabled');

  Doing.Enabled := True;
  Press('one');
  Chk.AreEqual('action ', FLog, 'enabled');

  Doing.OnUpdate := ActionOff;
  Press('one');
  Chk.AreEqual('action ', FLog, 'its OnUpdate says no');
end;

procedure TGlobalHotKeysTests.Press_FreedActionIsLeftOut;
begin
  var Doing := TAction.Create(nil);
  Doing.Enabled := False;
  FKeys.Add('one', OddKey(VK_F13), nil);
  var Item := FKeys.Find('one');
  Item.Action := Doing;
  Item.OnExecute := ItemExecuted;
  Doing.Free;
  Chk.IsNull(Item.Action);
  Press('one');
  Chk.AreEqual('item:one ', FLog);
end;

procedure TGlobalHotKeysTests.Press_OfTheOldKeyIsDropped;
begin
  FKeys.Add('one', OddKey(VK_F13), procedure begin Say('one'); end);
  var Id := FKeys.Find('one').HotKeyId;
  PostMessage(FKeys.Handle, WM_HOTKEY, Id, ODD_MODIFIERS or (VK_F13 shl 16));
  FKeys.Find('one').ShortCut := OddKey(VK_F14);
  Application.ProcessMessages;
  Chk.AreEqual('', FLog, 'the key was changed');

  PostMessage(FKeys.Handle, WM_HOTKEY, Id, ODD_MODIFIERS or (VK_F14 shl 16));
  FKeys.Remove('one');
  Application.ProcessMessages;
  Chk.AreEqual('', FLog, 'the item was removed');
end;

procedure TGlobalHotKeysTests.Handler_RemovesItsItem;
begin
  FKeys.Add('one', OddKey(VK_F13),
    procedure
    begin
      FKeys.Remove('one');
      Say('after');
    end);
  Press('one');
  Chk.AreEqual('after ', FLog);
  Chk.AreEqual(0, FKeys.Count);
  Chk.IsFalse(IsTaken(VK_F13), 'released');
end;

procedure TGlobalHotKeysTests.Handler_ClearsAll;
begin
  FKeys.Add('one', OddKey(VK_F13),
    procedure
    begin
      FKeys.Clear;
      FKeys.Add('one', OddKey(VK_F14), procedure begin Say('second'); end);
      Say('after');
    end);
  Press('one');
  Press('one');
  Chk.AreEqual('after second ', FLog);
end;

procedure TGlobalHotKeysTests.Handler_FreesTheComponent;
begin
  FKeys.Add('one', OddKey(VK_F13),
    procedure
    begin
      FreeAndNil(FKeys);
      Say('after');
    end);
  Press('one');
  Chk.AreEqual('after ', FLog);
  Chk.IsNull(FKeys);
  Chk.IsFalse(IsTaken(VK_F13), 'released');
end;

procedure TGlobalHotKeysTests.Handler_RaisesToTheApplication;
begin
  FKeys.Add('one', OddKey(VK_F13), procedure begin raise EConvertError.Create('told'); end);
  Press('one');
  Press('one');
  Chk.AreEqual('EConvertError:told EConvertError:told ', FLog, 'told, and pressed again');
end;

procedure TGlobalHotKeysTests.Handler_IsNotEnteredTwice;
begin
  FKeys.Add('two', OddKey(VK_F14), procedure begin Say('two'); end);
  FKeys.Add('one', OddKey(VK_F13),
    procedure
    begin
      Say('in');
      Press('one');
      Press('two');
      Say('out');
    end);
  Press('one');
  Chk.AreEqual('in two out ', FLog, 'the same is dropped, another is not');
  Press('one');
  Chk.AreEqual('in two out in two out ', FLog, 'and it runs again afterwards');
end;

procedure TGlobalHotKeysTests.Modal_IsNoObstacle;
begin
  FModal := TForm.CreateNew(nil);
  try
    FKeys.Add('close', OddKey(VK_F13),
      procedure
      begin
        Say('pressed');
        FModal.ModalResult := mrOk;
      end);
    FModal.OnShow := PressWhenShown;
    Chk.AreEqual(mrOk, FModal.ShowModal);
    Chk.AreEqual('pressed ', FLog);
  finally
    FreeAndNil(FModal);
  end;
end;

procedure TGlobalHotKeysTests.CaptureEdit_GivesTheKeyAndGetsTheResult;
begin
  var Other := autofree TGlobalHotKeys.Create(nil);
  Other.Add('first', OddKey(VK_F14), nil);

  var Host := autofree TForm.CreateNew(nil);
  var Box := TKeyCaptureEdit.Create(Host);
  Box.Parent := Host;
  var Item := FKeys.Items.Add;
  Item.Name := 'one';

  Item.ShowIn(Box);
  Chk.AreEqual('', Box.Shortcut);
  Chk.IsTrue(Box.Status = ksNone, 'no key, no badge');

  Box.Shortcut := ODD_TEXT + 'F13';
  Chk.IsTrue(Item.ApplyFrom(Box), 'a free key');
  Chk.IsTrue(Box.Status = ksRegistered, 'registered');
  Chk.IsTrue(IsTaken(VK_F13), 'with Windows');

  Box.Shortcut := ODD_TEXT + 'F14';
  Chk.IsFalse(Item.ApplyFrom(Box), 'a taken key');
  Chk.IsTrue(Box.Status = ksUnregistered, 'not registered');
  Chk.IsFalse(IsTaken(VK_F13), 'the former key is free');

  Box.Shortcut := '';
  Chk.IsTrue(Item.ApplyFrom(Box), 'cleared');
  Chk.IsTrue(Box.Status = ksNone, 'no badge');
end;

procedure TGlobalHotKeysTests.Instance_IsOne;
begin
  var Shared := TGlobalHotKeys.Instance;
  Chk.IsTrue(Shared = TGlobalHotKeys.Instance, 'the same');
  Chk.IsTrue(Shared.Add('one', ODD_MODIFIERS, VK_F13, nil), 'registers');
  Shared.Free;
  Chk.IsFalse(IsTaken(VK_F13), 'freed');
  Chk.AreEqual(0, TGlobalHotKeys.Instance.Count, 'a new one');
end;

{ a form written for the original component (TGlobalHotKey.Instance): its uses clause and the class name were changed }
procedure TGlobalHotKeysTests.PortedForm_OnlyTheNamesChanged;
begin
  Shown := '';
  var Main := autofree TfrmMain.Create(nil);
  var Shared := TGlobalHotKeys.Instance;
  try
    Chk.AreEqual(3, Shared.Count);
    for var I := 0 to Shared.Count - 1 do
      Chk.IsTrue(Shared.Items[I].Registered, Shared.Items[I].Name);

    SendMessage(Shared.Handle, WM_HOTKEY, Shared.Find('핫키1').HotKeyId, MOD_NONE or (VK_F13 shl 16));
    SendMessage(Shared.Handle, WM_HOTKEY, Shared.Find('핫키2').HotKeyId, MOD_ALT or (VK_F13 shl 16));
    SendMessage(Shared.Handle, WM_HOTKEY, Shared.Find('핫키3').HotKeyId, (MOD_ALT or MOD_CTRL) or (VK_F13 shl 16));
    Chk.AreEqual('F13 눌림;Alt+F13 눌림;Alt+Ctrl+F13 눌림;', Shown);
  finally
    Shared.Clear;
  end;
end;

{ the Object Inspector's ShortCut takes and shows these }
procedure TGlobalHotKeysTests.MenuText_PauseAndScrollLock;
begin
  Chk.AreEqual(VK_PAUSE, TextToShortCut('Pause'));
  Chk.AreEqual(Integer(scCtrl or VK_SCROLL), TextToShortCut('Ctrl+ScrollLock'));
  Chk.AreEqual('Pause', ShortCutToText(VK_PAUSE));
  Chk.AreEqual('Ctrl+ScrollLock', ShortCutToText(scCtrl or VK_SCROLL));
end;

initialization
  RegisterTest(TGlobalHotKeysTests);
end.
