/// <summary>Application.LoadSettings and the end of the object it read: nothing watches an object that is gone.</summary>
unit SettingsTargetTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Settings,
  Vcl.Base.Forms,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  [Persistent('settingstarget', 1)]
  TTargetSettings = class(TPersistent)
  private
    FSize: Integer;
  published
    property Size: Integer read FSize write FSize;
  end;

  [Persistent('settingscomponent', 1)]
  TTargetComponent = class(TComponent)
  private
    FSize: Integer;
  published
    property Size: Integer read FSize write FSize;
  end;

  TSettingsTargetTests = class(TTestCase)
  published
    procedure Forget_FreesTheStore;
    procedure Forget_TakesAFreedTarget;
    procedure Forget_OfAnUnknownObject_DoesNothing;
    procedure LoadAgain_HasNewDefaults;
    procedure Component_IsForgottenWhenFreed;
  end;

implementation

type
  { tells when it is freed }
  TWatchedMigration = class(TInterfacedObject)
  public
    class var Alive: Integer;
    constructor Create;
    destructor Destroy; override;
  end;

constructor TWatchedMigration.Create;
begin
  inherited;
  Inc(Alive);
end;

destructor TWatchedMigration.Destroy;
begin
  Dec(Alive);
  inherited;
end;

{ loads ATarget with a migration that lives as long as its store does }
procedure LoadWatched(ATarget: TObject);
begin
  var Held: IInterface := TWatchedMigration.Create;
  Application.LoadSettings(ATarget,
    procedure(AFromVersion: Integer; AValues: TFlatJson)
    begin
      if Held = nil then
        AValues.Clear;
    end);
end;

procedure TSettingsTargetTests.Forget_FreesTheStore;
begin
  var Before := TWatchedMigration.Alive;
  for var I := 1 to 10 do
  begin
    var Target := autofree TTargetSettings.Create;
    LoadWatched(Target);
    Chk.IsTrue(Application.SettingsOf(Target) <> nil, 'loaded');
    Application.ForgetSettings(Target);
    Chk.IsTrue(Application.SettingsOf(Target) = nil, 'forgotten');
  end;
  Chk.AreEqual(Before, TWatchedMigration.Alive);
end;

procedure TSettingsTargetTests.Forget_TakesAFreedTarget;
begin
  var Target := TTargetSettings.Create;
  Application.LoadSettings(Target);
  var Address := Pointer(Target);
  Target.Free;
  Application.ForgetSettings(TObject(Address));
  Chk.IsTrue(Application.SettingsOf(TObject(Address)) = nil);
  Application.CheckSettingsChanged;
end;

procedure TSettingsTargetTests.Forget_OfAnUnknownObject_DoesNothing;
begin
  var Target := autofree TTargetSettings.Create;
  Application.ForgetSettings(Target);
  Application.ForgetSettings(nil);
  Chk.IsTrue(Application.SettingsOf(Target) = nil);
end;

procedure TSettingsTargetTests.LoadAgain_HasNewDefaults;
begin
  var Target := autofree TTargetSettings.Create;
  Target.Size := 1;
  Application.LoadSettings(Target);
  Application.ForgetSettings(Target);
  Target.Size := 2;
  Application.LoadSettings(Target);
  Chk.AreEqual(2, Target.Size);
  Application.ForgetSettings(Target);
end;

procedure TSettingsTargetTests.Component_IsForgottenWhenFreed;
begin
  var Before := TWatchedMigration.Alive;
  var Target := TTargetComponent.Create(nil);
  LoadWatched(Target);
  Chk.AreEqual(Before + 1, TWatchedMigration.Alive);
  Target.Free;
  Chk.AreEqual(Before, TWatchedMigration.Alive);
end;

initialization
  RegisterTest(TSettingsTargetTests);

end.
