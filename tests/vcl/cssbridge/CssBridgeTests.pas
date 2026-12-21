/// <summary>Vcl.StyleBridge: what the application's CSS says of an SC control goes over its theme style.</summary>
unit CssBridgeTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Styles,
  Vcl.Style,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Buttons;
{$ENDREGION}

type
  TCssBridgeTests = class(TTestCase)
  private
    FForm: TForm;
    FSave, FOther: TButton;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure IdRule_GoesOverTheTheme;
    procedure StateRule_ForItsState;
    procedure OwnStyle_Last;
    procedure NotSaid_ThemeKept;
    procedure SheetChange_SeenAtOnce;
  end;

implementation

type
  { ResolvedStyle is protected: what the control paints with }
  TStyleAccess = class(TCustomControl);

const
  { the application's sheet of this test (the form's sheets would need a form class of their own) }
  Sheet = ':root { --accent: #0067c0; } ' +
    '#cssSave { background-color: var(--accent); color: #ffffff; border-color: var(--accent); } ' +
    '#cssSave:hover { background-color: #102030; }';

{ $RRGGBB as a VCL TColor ($00BBGGRR) }
function AsTColor(ARgb: Cardinal): TColor;
begin
  Result := TColor(((ARgb and $FF) shl 16) or (ARgb and $FF00) or ((ARgb shr 16) and $FF));
end;

function Resolved(AButton: TButton; AState: TControlStyleState): TResolvedStyle;
begin
  Result := TStyleAccess(AButton).ResolvedStyle(AState);
end;

procedure TCssBridgeTests.SetUp;
begin
  SetAppStyleText(Sheet, 'cssbridge.css');
  FForm := TForm.Create(nil);
  FForm.Name := 'CssForm';
  FSave := TButton.Create(FForm);
  FSave.Name := 'cssSave';
  FSave.Parent := FForm;
  FOther := TButton.Create(FForm);
  FOther.Name := 'cssOther';
  FOther.Parent := FForm;
end;

procedure TCssBridgeTests.TearDown;
begin
  FForm.Free;
  SetAppStyleText('', 'cssbridge.css');
end;

procedure TCssBridgeTests.IdRule_GoesOverTheTheme;
begin
  var Style := Resolved(FSave, Vcl.Style.ssNormal);
  Chk.AreEqual(Integer(AsTColor($0067C0)), Integer(Style.Bg), 'background from var(--accent)');
  Chk.AreEqual(Integer(AsTColor($FFFFFF)), Integer(Style.Fg), 'color');
  Chk.AreEqual(Integer(AsTColor($0067C0)), Integer(Style.BorderColor), 'border-color');
end;

procedure TCssBridgeTests.StateRule_ForItsState;
begin
  Chk.AreEqual(Integer(AsTColor($102030)), Integer(Resolved(FSave, Vcl.Style.ssHover).Bg), ':hover');
  Chk.AreEqual(Integer(AsTColor($0067C0)), Integer(Resolved(FSave, Vcl.Style.ssNormal).Bg), 'not hovered');
end;

procedure TCssBridgeTests.OwnStyle_Last;
begin
  FSave.Style := 'background-color: #c42b1c; border-radius: 0px';
  var Style := Resolved(FSave, Vcl.Style.ssNormal);
  Chk.AreEqual(Integer(AsTColor($C42B1C)), Integer(Style.Bg), 'the own Style over the sheet');
  Chk.AreEqual(0, Style.Radius, 'border-radius');
end;

procedure TCssBridgeTests.NotSaid_ThemeKept;
begin
  { nothing names cssOther: the theme's (and the default sheet's) values are not taken over }
  var Style := Resolved(FOther, Vcl.Style.ssNormal);
  Chk.IsTrue(Style.Bg <> AsTColor($0067C0), 'no background of the id rule');
  Chk.IsTrue(Style.Radius < 0, 'no radius said');
end;

procedure TCssBridgeTests.SheetChange_SeenAtOnce;
begin
  Chk.AreEqual(Integer(AsTColor($0067C0)), Integer(Resolved(FSave, Vcl.Style.ssNormal).Bg), 'before');
  SetAppStyleText(StringReplace(Sheet, '#0067c0', '#c42b1c', []), 'cssbridge.css');
  Chk.AreEqual(Integer(AsTColor($C42B1C)), Integer(Resolved(FSave, Vcl.Style.ssNormal).Bg), 'the cached style is stale');
end;

initialization
  RegisterTest(TCssBridgeTests);

end.
