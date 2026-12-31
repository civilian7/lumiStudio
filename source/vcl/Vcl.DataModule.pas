/// <summary>
///   Data module base supporting link communication. Registers with TLinkManager automatically on creation, and
///   handles requests from other forms/data modules by registering command handlers with AddCommand.
/// </summary>
unit Vcl.DataModule;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Link;
{$ENDREGION}

type
  /// <summary>
  ///   Data module implementing ILinkable. LinkName is the class name without the 'T' prefix
  ///   (e.g. TdmOrder -> dmOrder). Called from elsewhere with TLinkManager.Send('dmOrder', ...).
  /// </summary>
  TLinkDataModule = class(TDataModule, ILinkable)
  strict private
    FDispatcher: TLinkDispatcher;
    FGroupName: string;

    function  GetGroupName: string;
    procedure SetGroupName(const AValue: string);
  protected
    /// <summary>ILinkable.GetLinkName. By default the class name minus 'T'. Override if needed.</summary>
    function  GetLinkName: string; virtual;
    /// <summary>Distributes a received link to the registered command handlers. Call inherited when overriding.</summary>
    procedure LinkExecute(const ALink: ILink); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Registers a command handler.</summary>
    procedure AddCommand(const ACommand: string; const AProc: TLinkProc);

    /// <summary>Target identification name.</summary>
    property LinkName: string read GetLinkName;
  published
    /// <summary>Broadcast group name.</summary>
    property GroupName: string read GetGroupName write SetGroupName;
  end;

  /// <summary>Type that references TLinkDataModule or a subclass of it.</summary>
  TLinkDataModuleClass = class of TLinkDataModule;

implementation

{$REGION 'TLinkDataModule'}

constructor TLinkDataModule.Create(AOwner: TComponent);
begin
  inherited;

  FDispatcher := TLinkDispatcher.Create;

  if not (csDesigning in ComponentState) then
    TLinkManager.Register(Self);
end;

destructor TLinkDataModule.Destroy;
begin
  { 만든 뒤에 디자인 상태가 된 모듈도 생성자에서 등록되어 있다 — 상태를 묻지 않고 뺀다 }
  TLinkManager.Unregister(Self);

  FDispatcher.Free;

  inherited;
end;

procedure TLinkDataModule.AddCommand(const ACommand: string; const AProc: TLinkProc);
begin
  FDispatcher.Add(ACommand, AProc);
end;

procedure TLinkDataModule.LinkExecute(const ALink: ILink);
begin
  FDispatcher.Execute(ALink);
end;

function TLinkDataModule.GetGroupName: string;
begin
  Result := FGroupName;
end;

function TLinkDataModule.GetLinkName: string;
begin
  Result := ClassName.Substring(1);
end;

procedure TLinkDataModule.SetGroupName(const AValue: string);
begin
  FGroupName := AValue;
end;

{$ENDREGION}

end.
