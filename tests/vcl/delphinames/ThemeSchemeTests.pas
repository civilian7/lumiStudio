/// <summary>SetTheme and Application.ColorScheme are one choice: a theme that was set stays.</summary>
unit ThemeSchemeTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Base.Forms,
  Vcl.Styles,
  Vcl.Themes;
{$ENDREGION}

type
  TThemeSchemeTests = class(TTestCase)
  private
    FBefore: TColorScheme;
    FChanges: Integer;
    procedure Changed(Sender: TObject);
    function LoadTheme(const AName: string; ADark: Boolean; const ABackground: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure SetTheme_ChangesTheScheme;
    procedure SetTheme_StaysWhenTheStylesChange;
    procedure SetTheme_PinsAnApplicationThatFollowedWindows;
    procedure SetTheme_IsTheSameAsTheScheme;
    procedure SetTheme_TellsOnce;
    procedure OwnTheme_StaysWithItsColors;
    procedure OwnTheme_GoesWithTheOtherSide;
    procedure UnknownName_ChangesNothing;
    procedure NotFollowing_LeavesTheSchemeAlone;
  end;

implementation

procedure TThemeSchemeTests.SetUp;
begin
  FBefore := Vcl.Base.Forms.Application.ColorScheme;
  Vcl.Base.Forms.Application.ColorScheme := csLight;
  FChanges := 0;
end;

procedure TThemeSchemeTests.TearDown;
begin
  FollowPlatformTheme := True;
  Vcl.Base.Forms.Application.OnColorSchemeChanged := nil;
  SetTheme(ttLight);
  Vcl.Base.Forms.Application.ColorScheme := FBefore;
end;

procedure TThemeSchemeTests.Changed(Sender: TObject);
begin
  Inc(FChanges);
end;

function TThemeSchemeTests.LoadTheme(const AName: string; ADark: Boolean; const ABackground: string): string;
begin
  var Json := TStringStream.Create('{"name": "' + AName + '", "type": "' + (if ADark then 'dark' else 'light') +
    '", "colors": {"bg": "' + ABackground + '"}}', TEncoding.UTF8);
  try
    Result := TThemeManager.Instance.LoadFromStream(Json);
  finally
    Json.Free;
  end;
end;

procedure TThemeSchemeTests.SetTheme_ChangesTheScheme;
begin
  SetTheme(ttDark);
  Chk.IsTrue(Vcl.Base.Forms.Application.ColorScheme = csDark, 'dark');
  Chk.IsTrue(DarkScheme and IsDarkTheme);
  SetTheme(ttLight);
  Chk.IsTrue(Vcl.Base.Forms.Application.ColorScheme = csLight, 'light');
  Chk.IsFalse(DarkScheme or IsDarkTheme);
end;

procedure TThemeSchemeTests.SetTheme_StaysWhenTheStylesChange;
begin
  SetTheme(ttDark);
  Vcl.Base.Forms.Application.RestyleForms;
  Chk.IsTrue(IsDarkTheme);
end;

procedure TThemeSchemeTests.SetTheme_PinsAnApplicationThatFollowedWindows;
begin
  Vcl.Base.Forms.Application.ColorScheme := csSystem;
  var Windows := DarkScheme;
  for var Kind in [ttDark, ttLight] do
  begin
    Vcl.Base.Forms.Application.ColorScheme := csSystem;
    SetTheme(Kind);
    Chk.IsTrue(Vcl.Base.Forms.Application.ColorScheme = (if Kind = ttDark then csDark else csLight), 'pinned');
  end;
  Vcl.Base.Forms.Application.ColorScheme := csSystem;
  Chk.IsTrue(DarkScheme = Windows, 'the way back');
  Chk.IsTrue(IsDarkTheme = Windows, 'and the theme');
end;

procedure TThemeSchemeTests.SetTheme_IsTheSameAsTheScheme;
begin
  Vcl.Base.Forms.Application.ColorScheme := csDark;
  var Accent := Theme('accent');
  var Background := Theme('bg');
  Vcl.Base.Forms.Application.ColorScheme := csLight;
  SetTheme(ttDark);
  Chk.AreEqual(Integer(Accent), Integer(Theme('accent')));
  Chk.AreEqual(Integer(Background), Integer(Theme('bg')));
end;

procedure TThemeSchemeTests.SetTheme_TellsOnce;
begin
  Vcl.Base.Forms.Application.OnColorSchemeChanged := Changed;
  SetTheme(ttDark);
  Chk.AreEqual(1, FChanges);
  SetTheme(ttDark);
  Chk.AreEqual(1, FChanges, 'the same again');
end;

procedure TThemeSchemeTests.OwnTheme_StaysWithItsColors;
begin
  Chk.AreEqual('SchemeTestDark', LoadTheme('SchemeTestDark', True, '#102030'));
  SetTheme(ttLight);
  SetThemeByName('SchemeTestDark');
  Chk.IsTrue(Vcl.Base.Forms.Application.ColorScheme = csDark, 'its side');
  Vcl.Base.Forms.Application.RestyleForms;
  Chk.AreEqual('SchemeTestDark', ThemeName, 'it stays');
  Chk.AreEqual(Integer($302010), Integer(Theme('bg')), 'its own color');
end;

procedure TThemeSchemeTests.OwnTheme_GoesWithTheOtherSide;
begin
  LoadTheme('SchemeTestDark', True, '#102030');
  Vcl.Base.Forms.Application.ColorScheme := csLight;
  Chk.AreEqual('Light', ThemeName);
end;

procedure TThemeSchemeTests.UnknownName_ChangesNothing;
begin
  SetThemeByName('no such theme');
  Chk.AreEqual('Light', ThemeName);
  Chk.IsTrue(Vcl.Base.Forms.Application.ColorScheme = csLight);
end;

procedure TThemeSchemeTests.NotFollowing_LeavesTheSchemeAlone;
begin
  FollowPlatformTheme := False;
  SetTheme(ttDark);
  Chk.IsTrue(IsDarkTheme);
  Chk.IsTrue(Vcl.Base.Forms.Application.ColorScheme = csLight);
end;

initialization
  RegisterTest(TThemeSchemeTests);

end.
