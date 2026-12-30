(******************************************************************************
  Vcl.MenuForms: the common path by which menu actions <c>show</c> a form.

  Deciding modeless/modal, bringing forward a form already open from the same menu, freeing on close and passing the
  clicked item's information to the form are kept in one place (shared by the package and built-in forms of
  <c>Vcl.MenuActions</c> and the browser window of <c>Vcl.MenuWebAction</c>).

  Free keys of an item: <c>"mode"</c>: <c>modeless</c> (default) / <c>modal</c> · <c>"title"</c>: window title ·
  <c>"multiple"</c>: if true, opens again even if already open.
*****************************************************************************)
unit Vcl.MenuForms;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Winapi.Windows,   { Warning: there is a TMenuInfo here too: Vcl.MenuManager must come later for ours to be used }
  Vcl.WinForms,
  Vcl.MenuManager;
{$ENDREGION}

resourcestring
  SMenuFormsModeFormat = '메뉴 "%s": 알 수 없는 mode "%s" (modeless, modal).';

type
  /// <summary>
  ///   A form opened from a menu that implements this receives the clicked item's information just before showing: this
  ///   is how a form reads its parameters from the free keys of the item JSON.
  /// </summary>
  IMenuTarget = interface
    ['{8A3D5E1C-6B72-4F09-9C4A-2E7B1D0F5A63}']
    /// <summary>Just before the form is shown. <paramref name="AInfo"/> is valid only until the menu definition is
/// reread, so copy values to keep them.</summary>
    procedure MenuOpened(const AInfo: TMenuInfo);
  end;

  /// <summary>Common helper by which menus show forms. A static class: do not create it.</summary>
  TMenuForms = class sealed
  strict private
    class var FOpen: TObjectDictionary<string, TComponent>;
    class constructor Create;
    class destructor Destroy;
  public
    /// <summary>Whether the <c>mode</c> of this item is modal (otherwise modeless). An unknown value raises an
/// exception.</summary>
    class function IsModal(const AInfo: TMenuInfo): Boolean; static;
    /// <summary>
    ///   If a modeless form is already open from the same menu, brings it forward and returns True (if <c>multiple</c>
    ///   or modal, does nothing and returns False).
    /// </summary>
    class function BringExisting(const AInfo: TMenuInfo): Boolean; static;
    /// <summary>Gives the form its title (<c>title</c>) and, if it is an <see cref="IMenuTarget"/>, passes the item
/// information.</summary>
    class procedure Prepare(const AInfo: TMenuInfo; AForm: TWinForm); static;
    /// <summary>
    ///   Shows the form. If modal, waits until closed and frees it. A modeless one is recorded (for reuse from the same
    ///   menu) and made to free itself on close (if the form already set <c>OnClose</c>, that decision is followed).
    ///   This call takes ownership of <paramref name="AForm"/>.
    /// </summary>
    class procedure Present(const AInfo: TMenuInfo; AForm: TWinForm); static;
    /// <summary>Removes the record when the form goes away (internal: removes only the stale record).</summary>
    class procedure Forget(const AKey: string; AWatch: TObject); static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Vcl.Base.Forms;
{$ENDREGION}

type
  { 띄워 둔 폼을 메뉴 ID 로 기억한다 — 폼이 사라지면 알아서 빠진다. }
  TOpenFormWatch = class(TComponent)
  strict private
    FForm: TWinForm;
    FKey: string;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor Create(const AKey: string; AForm: TWinForm); reintroduce;
    property Form: TWinForm read FForm;
  end;

  { 닫으면 해제 — 모델리스 폼의 OnClose. 상태가 없어 하나를 나눠 쓴다. }
  TFormCloser = class
  public
    procedure Closing(ASender: TObject; var AAction: TCloseAction);
  end;

var
  GCloser: TFormCloser;

procedure TFormCloser.Closing(ASender: TObject; var AAction: TCloseAction);
begin
  AAction := caFree;
end;

constructor TOpenFormWatch.Create(const AKey: string; AForm: TWinForm);
begin
  inherited Create(nil);

  FKey := AKey;
  FForm := AForm;
  AForm.FreeNotification(Self);
end;

procedure TOpenFormWatch.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited Notification(AComponent, AOperation);

  if (AOperation = opRemove) and (AComponent = FForm) then
  begin
    FForm := nil;
    { 자기를 사전에서 빼면 해제되므로 알림 안에서 하지 않고 미룬다. }
    var LKey := FKey;
    var LSelf: TObject := Self;
    TThread.ForceQueue(nil,
      procedure
      begin
        TMenuForms.Forget(LKey, LSelf);
      end);
  end;
end;

{$REGION 'TMenuForms'}

class constructor TMenuForms.Create;
begin
  FOpen := TObjectDictionary<string, TComponent>.Create([doOwnsValues]);
end;

class destructor TMenuForms.Destroy;
begin
  FreeAndNil(FOpen);
end;

class function TMenuForms.IsModal(const AInfo: TMenuInfo): Boolean;
begin
  var LMode := LowerCase(AInfo.Str('mode', 'modeless'));
  Result := LMode = 'modal';
  if not Result and (LMode <> 'modeless') then
  begin
    raise EMenuError.Create(SRes(@SMenuFormsModeFormat, [AInfo.Id, AInfo.Str('mode')]));
  end;
end;

class function TMenuForms.BringExisting(const AInfo: TMenuInfo): Boolean;
var
  LWatch: TComponent;
begin
  Result := False;
  if AInfo.Bool('multiple') or IsModal(AInfo) then
  begin
    Exit;
  end;

  if FOpen.TryGetValue(LowerCase(AInfo.Id), LWatch) and (TOpenFormWatch(LWatch).Form <> nil) then
  begin
    var LForm := TOpenFormWatch(LWatch).Form;
    if IsIconic(LForm.Handle) then
    begin
      ShowWindow(LForm.Handle, SW_RESTORE);
    end;

    SetForegroundWindow(LForm.Handle);
    Result := True;
  end;
end;

class procedure TMenuForms.Forget(const AKey: string; AWatch: TObject);
var
  LWatch: TComponent;
begin
  { 같은 키로 새 폼이 이미 들어왔다면 그 기록은 두고, 낡은 기록만 뺀다. }
  if (FOpen <> nil) and FOpen.TryGetValue(LowerCase(AKey), LWatch) and (TObject(LWatch) = AWatch) then
  begin
    FOpen.Remove(LowerCase(AKey));
  end;
end;

class procedure TMenuForms.Prepare(const AInfo: TMenuInfo; AForm: TWinForm);
var
  LTarget: IMenuTarget;
begin
  var LTitle := AInfo.Str('title');
  if LTitle <> '' then
  begin
    AForm.Caption := LTitle;
  end;

  if Supports(AForm, IMenuTarget, LTarget) then
  begin
    LTarget.MenuOpened(AInfo);
  end;
end;

class procedure TMenuForms.Present(const AInfo: TMenuInfo; AForm: TWinForm);
begin
  var LModal: Boolean;
  try
    LModal := IsModal(AInfo);
  except
    AForm.Free;
    raise;
  end;

  Prepare(AInfo, AForm);
  if LModal then
  begin
    try
      AForm.ShowModal;
    finally
      AForm.Free;
    end;
    Exit;
  end;

  if not Assigned(AForm.OnClose) then
  begin
    AForm.OnClose := GCloser.Closing;
  end;

  if not AInfo.Bool('multiple') then
  begin
    FOpen.AddOrSetValue(LowerCase(AInfo.Id), TOpenFormWatch.Create(AInfo.Id, AForm));
  end;

  AForm.Show;
end;
{$ENDREGION}

initialization
  GCloser := TFormCloser.Create;

finalization
  FreeAndNil(GCloser);

end.
