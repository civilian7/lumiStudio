/// <summary>
///   Shell contracts that need controls: view factories, sidebar panes, settings pages, web screen service.
/// </summary>
/// <remarks>
///   <para>Part of the vclshell package. An add-on that builds no UI requires only appshell without this unit.</para>
///   <para>A view factory holds only a class reference and creates when the shell calls. So an add-on does not create
///   controls in advance to hand over; the shell creates them when it first shows the pane (lazy).</para>
///   <para>Warning: the factory object is in this BPL, but what decides unloading is <b>the BPL containing the class
///   to create</b> (<c>IModuleOwned</c>). That way screen registrations are removed together when the add-on BPL is
///   unloaded.</para>
///   <para>Warning: version rule: published GUIDs and method order are not changed. To extend, make <c>I…2</c>.</para>
/// </remarks>
unit AppShell.Api.Vcl;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Vcl.WinControls,
  Vcl.WinForms,
  System.Value,
  AppShell.Api.Contrib,
  AppShell.Api.Services,
  AppShell.Api.Screens;
{$ENDREGION}

type
  /// <summary>Creates the view of a pane, page or screen.</summary>
  IViewFactory = interface
    ['{722C04EA-703A-4B90-BF1E-58877E82CA4A}']
    /// <summary>Creates the view and places it on the parent.</summary>
    /// <param name="AOwner">Owner (responsible for freeing). If nil, whoever placed it on the parent frees it.</param>
    /// <param name="AParent">Parent to place it on. If nil, not placed.</param>
    /// <returns>The created view (frame, form, control). A form fills the parent without a border.</returns>
    function  CreateView(AOwner: TComponent; AParent: TWinControl): TWinControl;
    /// <summary>Class to create.</summary>
    function  ViewClass: TWinControlClass;
  end;

  /// <summary>
  ///   Default factory that creates a view from a class reference. Also used as a native factory of the screen
  ///   registry.
  /// </summary>
  TViewFactory = class(TInterfacedObject, IViewFactory, INativeScreenFactory, IModuleOwned)
  strict private
    FClass: TWinControlClass;
    class procedure Prepare(AView: TWinControl); static;
  public
    /// <summary>Creates the factory.</summary>
    /// <param name="AClass">Class to create (<c>TFrame</c>, <c>TForm</c> or a control descendant).</param>
    constructor Create(AClass: TWinControlClass);
    /// <summary>Makes a view factory from a class.</summary>
    class function FromClass(AClass: TWinControlClass): IViewFactory; static;
    /// <summary>Makes a native factory for the screen registry from a class.</summary>
    class function ScreenFactory(AClass: TWinControlClass): INativeScreenFactory; static;

    /// <summary>Creates the view and places it on the parent (<c>IViewFactory</c>).</summary>
    function  CreateView(AOwner: TComponent; AParent: TWinControl): TWinControl;
    /// <summary>Class to create.</summary>
    function  ViewClass: TWinControlClass;
    /// <summary>Creates the screen without owner and parent (<c>INativeScreenFactory</c>). The host places it.</summary>
    function  CreateInstance(const ACode: string; const AParams: IValue): IScreenInstance;
    /// <summary>Module containing the class to create.</summary>
    function  OwnerModule: HMODULE;
  end;

  /// <summary>Sidebar panes.</summary>
  ISidebarServices = interface
    ['{C1CEB3B8-24B2-4416-82C1-EBF2B2D0407C}']
    /// <summary>Adds a pane. The view is created when the pane is first shown.</summary>
    function  AddPage(const APage: TPageDef; const AFactory: IViewFactory): IContribution;
    /// <summary>Shows the pane (expands it if collapsed).</summary>
    procedure Show(const APageId: string);
    /// <summary>Hides the pane.</summary>
    procedure Hide(const APageId: string);
    /// <summary>Hides it if shown, and shows it if hidden.</summary>
    procedure TogglePage(const APageId: string);
    /// <summary>Whether the pane is visible.</summary>
    function  IsVisible(const APageId: string): Boolean;
    /// <summary>Pane IDs.</summary>
    function  Pages: TArray<string>;
  end;

  /// <summary>Pages of the settings window.</summary>
  ISettingsPageServices = interface
    ['{4D9BB061-BA11-4F83-B675-1A8008224FDD}']
    /// <summary>Adds a page to the settings window (<c>APage.Area</c> is not used).</summary>
    function  AddPage(const APage: TPageDef; const AFactory: IViewFactory): IContribution;
  end;

  /// <summary>Handles one web bridge op: when an add-on adds bridge functionality.</summary>
  /// <remarks>Warning: the shell calls it after finishing the origin and permission checks. Do not put tokens in the
  /// response.</remarks>
  IWebOpHandler = interface
    ['{9E9C6BBA-6975-4DA1-B63F-2B5729E202F9}']
    /// <summary>Handles the op and returns the result. On failure, raise an exception (the shell turns it into an error
/// response).</summary>
    /// <param name="AOp">Op name.</param>
    /// <param name="AArgs">Arguments.</param>
    /// <param name="AScreenCode">Code of the calling web screen.</param>
    /// <param name="AOrigin">Origin of the document that sent the message (within the allowed origins).</param>
    function  Handle(const AOp: string; const AArgs: IValue; const AScreenCode, AOrigin: string): IValue;
  end;

  /// <summary>Receives changes of web screens.</summary>
  IWebScreenNotifier = interface(INotifier)
    ['{D112BC13-D6B4-4654-8428-F0D22A2D7AEC}']
    /// <summary>The web screen has loaded the whole document.</summary>
    procedure WebScreenLoaded(AInstanceId: Integer; const AUrl: string);
    /// <summary>The web screen's authentication expired (after trying one renewal).</summary>
    procedure AuthExpired(AInstanceId: Integer);
  end;

  /// <summary>Web screens.</summary>
  IWebScreenServices = interface
    ['{E32AD11D-2839-4F1F-BD3E-999881D104AB}']
    /// <summary>Adds a web screen definition to the screen registry.</summary>
    function  Register(const ADef: TWebScreenDef): IContribution;
    /// <summary>Opens a web screen by address without a code and returns the instance ID. 0 if it could not
/// open.</summary>
    /// <param name="AUrl">Address.</param>
    /// <param name="ATitle">Tab title.</param>
    /// <param name="AOrigins">Allowed origins. If empty, the one origin of the address.</param>
    function  OpenUrlScreen(const AUrl, ATitle: string; const AOrigins: TArray<string>): Integer;
    /// <summary>Adds a bridge op. If the same op exists, the later one wins.</summary>
    function  AddBridgeOp(const AOp: string; const AHandler: IWebOpHandler): IContribution;
    /// <summary>Subscribes to notifications and returns the number.</summary>
    function  AddNotifier(const ANotifier: IWebScreenNotifier): Integer;
    /// <summary>Releases the subscription of that number.</summary>
    procedure RemoveNotifier(AIndex: Integer);
  end;

/// <summary>The control holding the screen token. nil if it is not a control.</summary>
function ScreenControl(const AInstance: IScreenInstance): TWinControl;

resourcestring
  SShellApiVclText1 = 'Shell: 뷰 클래스가 nil 이다';

implementation

{$REGION 'uses'}
uses
  System.Embeddable,
  System.Lang;
{$ENDREGION}

type
  TFormAccess = class(TCustomWinForm);

function ScreenControl(const AInstance: IScreenInstance): TWinControl;
begin
  Result := nil;
  if (AInstance <> nil) and (AInstance.Instance is TWinControl) then
  begin
    Result := TWinControl(AInstance.Instance);
  end;
end;

{$REGION 'TViewFactory'}

constructor TViewFactory.Create(AClass: TWinControlClass);
begin
  if AClass = nil then
  begin
    raise EArgumentNilException.Create(SRes(@SShellApiVclText1));
  end;

  inherited Create;
  FClass := AClass;
end;

class function TViewFactory.FromClass(AClass: TWinControlClass): IViewFactory;
begin
  Result := TViewFactory.Create(AClass);
end;

class function TViewFactory.ScreenFactory(AClass: TWinControlClass): INativeScreenFactory;
begin
  Result := TViewFactory.Create(AClass);
end;

class procedure TViewFactory.Prepare(AView: TWinControl);
begin
  // 주의: 폼은 얹기 전에 창의 모양을 걷는다 — 얹은 뒤 바꾸면 창 핸들을 다시 만들어 자식(WebView 등)이 흔들린다.
  if AView is TCustomWinForm then
  begin
    TFormAccess(AView).BorderStyle := bsNone;
  end;

  { 주의: BorderStyle 만으로는 부족하다 — SC 폼(TForm)은 CreateParams 에서 캡션·시스템 메뉴를 스스로 붙여,
    얹힌 화면에 제목 줄과 테두리가 그대로 남는다. 얹힌 모드(IEmbeddable)로 바꿔 「창」이 아니라 순수한 그릇으로 둔다. }
  var LEmbeddable: IEmbeddable;
  if Supports(AView, IEmbeddable, LEmbeddable) then
  begin
    LEmbeddable.SetEmbedded(True);
  end;

  AView.Align := alClient;
end;

function TViewFactory.CreateView(AOwner: TComponent; AParent: TWinControl): TWinControl;
begin
  Result := FClass.Create(AOwner);
  try
    Prepare(Result);
    if AParent <> nil then
    begin
      Result.Parent := AParent;
      Result.Visible := True;
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TViewFactory.ViewClass: TWinControlClass;
begin
  Result := FClass;
end;

function TViewFactory.CreateInstance(const ACode: string; const AParams: IValue): IScreenInstance;
begin
  var LView := FClass.Create(nil);
  try
    Prepare(LView);
  except
    LView.Free;
    raise;
  end;

  Result := TScreenInstance.Create(ACode, LView);
end;

function TViewFactory.OwnerModule: HMODULE;
begin
  Result := FindClassHInstance(FClass);
end;

{$ENDREGION}

var
  ApiVclResStrings: array[0..0] of TResStringItem;

initialization
  ApiVclResStrings[0].Res := @SShellApiVclText1; ApiVclResStrings[0].Name := 'SShellApiVclText1';
  RegisterLangStrings('AppShell.Api.Vcl', ApiVclResStrings);

finalization
  UnregisterLangStrings(ApiVclResStrings);

end.
