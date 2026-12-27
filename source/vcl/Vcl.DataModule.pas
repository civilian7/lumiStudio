/// <summary>
///   링크 통신을 지원하는 데이터모듈 베이스. 생성 시 TLinkManager 에 자동 등록되고,
///   AddCommand 로 명령 핸들러를 등록해 다른 폼/데이터모듈의 요청을 처리합니다.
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
  ///   ILinkable 을 구현하는 데이터모듈. LinkName 은 클래스명에서 'T' 접두어를 뺀 값입니다
  ///   (예: TdmOrder -> dmOrder). 다른 곳에서 TLinkManager.Send('dmOrder', ...) 로 호출.
  /// </summary>
  TLinkDataModule = class(TDataModule, ILinkable)
  strict private
    FDispatcher: TLinkDispatcher;
    FGroupName: string;

    function  GetGroupName: string;
    procedure SetGroupName(const AValue: string);
  protected
    /// <summary>ILinkable.GetLinkName. 기본은 클래스명 - 'T'. 필요 시 오버라이드.</summary>
    function  GetLinkName: string; virtual;
    /// <summary>수신한 링크를 등록된 명령 핸들러로 분배합니다. 오버라이드 시 inherited 호출.</summary>
    procedure LinkExecute(const ALink: ILink); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>명령 핸들러를 등록합니다.</summary>
    procedure AddCommand(const ACommand: string; const AProc: TLinkProc);

    /// <summary>대상 식별 이름.</summary>
    property LinkName: string read GetLinkName;
  published
    /// <summary>브로드캐스트 그룹 이름.</summary>
    property GroupName: string read GetGroupName write SetGroupName;
  end;

  /// <summary>TLinkDataModule 또는 그 하위 클래스를 참조하는 형식입니다.</summary>
  TLinkDataModuleClass = class of TLinkDataModule;

implementation

{$REGION 'TLinkDataModule'}

constructor TLinkDataModule.Create(AOwner: TComponent);
begin
  inherited;

  FDispatcher := TLinkDispatcher.Create;
  FGroupName := '';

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
