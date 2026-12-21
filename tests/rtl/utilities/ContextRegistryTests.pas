/// <summary>System.ContextRegistry: objects found by their interface's GUID, the same for the program and every
/// package (SC's tests).</summary>
unit ContextRegistryTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  fpcunit,
  testregistry,
  TestChk,
  System.ContextRegistry;
{$ENDREGION}

type
  TContextRegistryTests = class(TTestCase)
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure RegisterThenGet_ReturnsSameInstance;
    procedure TryGet_NotRegistered_False;
    procedure Get_NotRegistered_Raises;
    procedure Register_Twice_Overwrites;
    procedure Unregister_RemovesAndReleases;
    procedure UnregisterInstance_OtherInstance_KeepsEntry;
    procedure PurgeModule_RemovesThatModuleOnly;
    procedure NoGuidInterface_Raises;
  end;

implementation

type
  IFoo = interface
    ['{0B7E1A54-5D1C-4C2E-8E61-6B7A0E2B9C11}']
    function Name: string;
  end;

  IBar = interface
    ['{5F2A9C3D-7E14-4B6A-9C2D-1A3B5C7D9E22}']
  end;

  INoGuid = interface
  end;

  TFoo = class(TInterfacedObject, IFoo, IBar)
  private
    FName: string;
  public
    class var Destroyed: Integer;
    constructor Create(const AName: string);
    destructor Destroy; override;
    function Name: string;
  end;

constructor TFoo.Create(const AName: string);
begin
  inherited Create;
  FName := AName;
end;

destructor TFoo.Destroy;
begin
  Inc(Destroyed);
  inherited;
end;

function TFoo.Name: string;
begin
  Result := FName;
end;

procedure TContextRegistryTests.SetUp;
begin
  TFoo.Destroyed := 0;
  TContextRegistry.PurgeModule(HInstance);
end;

procedure TContextRegistryTests.TearDown;
begin
  TContextRegistry.PurgeModule(HInstance);
end;

procedure TContextRegistryTests.RegisterThenGet_ReturnsSameInstance;
begin
  TContextRegistry.Register<IFoo>(TFoo.Create('a'));
  Chk.AreEqual('a', TContextRegistry.Get<IFoo>.Name);
  Chk.IsTrue(TContextRegistry.Contains(IFoo));
end;

procedure TContextRegistryTests.TryGet_NotRegistered_False;
var
  Foo: IFoo;
begin
  Chk.IsFalse(TContextRegistry.TryGet<IFoo>(Foo));
  Chk.IsTrue(Foo = nil);
end;

procedure TContextRegistryTests.Get_NotRegistered_Raises;
begin
  Chk.WillRaise(
    procedure
    begin
      TContextRegistry.Get<IFoo>;
    end, EContextError);
end;

procedure TContextRegistryTests.Register_Twice_Overwrites;
begin
  TContextRegistry.Register<IFoo>(TFoo.Create('a'));
  TContextRegistry.Register<IFoo>(TFoo.Create('b'));
  Chk.AreEqual('b', TContextRegistry.Get<IFoo>.Name);
  Chk.AreEqual(1, TFoo.Destroyed, 'the one overwritten is released');
end;

procedure TContextRegistryTests.Unregister_RemovesAndReleases;
begin
  TContextRegistry.Register<IFoo>(TFoo.Create('a'));
  TContextRegistry.Unregister<IFoo>;
  Chk.IsFalse(TContextRegistry.Contains(IFoo));
  Chk.AreEqual(1, TFoo.Destroyed, 'unregistering releases the reference');
end;

procedure TContextRegistryTests.UnregisterInstance_OtherInstance_KeepsEntry;
begin
  var Old: IFoo := TFoo.Create('old');
  TContextRegistry.Register<IFoo>(Old);
  TContextRegistry.Register<IFoo>(TFoo.Create('new'));
  TContextRegistry.UnregisterInstance(IFoo, Old);
  Chk.AreEqual('new', TContextRegistry.Get<IFoo>.Name, 'a registration another instance overwrote is kept');
end;

procedure TContextRegistryTests.PurgeModule_RemovesThatModuleOnly;
begin
  TContextRegistry.Register<IFoo>(TFoo.Create('a'));
  TContextRegistry.Register<IBar>(TFoo.Create('b'));
  Chk.AreEqual(0, TContextRegistry.PurgeModule(HMODULE(1)));
  Chk.AreEqual(2, TContextRegistry.PurgeModule(HInstance));
  Chk.AreEqual(0, TContextRegistry.Count);
  Chk.AreEqual(2, TFoo.Destroyed);
end;

procedure TContextRegistryTests.NoGuidInterface_Raises;
begin
  Chk.WillRaise(
    procedure
    begin
      TContextRegistry.GuidOf<INoGuid>;
    end, EContextError);
end;

initialization
  RegisterTest(TContextRegistryTests);

end.
