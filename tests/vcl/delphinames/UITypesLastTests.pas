unit UITypesLastTests;

{ The enumerations Delphi has in System.UITypes and names again in the VCL units, used by a unit where System.UITypes
  comes last: its names are the ones meant, and the controls' properties take them. }

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Edit,
  Vcl.Panel,
  Vcl.Dialogs,
  Vcl.Printers,
  fpcunit,
  testregistry,
  TestChk,
  System.UITypes;
{$ENDREGION}

type
  { protected in the base, as in Delphi: a control sets it for itself }
  TFlatPanel = class(TPanel)
  public
    constructor Create(AOwner: TComponent); override;
    property BevelKind;
  end;

  TUITypesLastTests = class(TTestCase)
  published
    procedure OneTypeUnderBothNames;
    procedure DrawFocusRect_TwiceIsGone;
  end;

implementation

constructor TFlatPanel.Create(AOwner: TComponent);
begin
  inherited;
  BevelKind := bkFlat;
end;

procedure TUITypesLastTests.OneTypeUnderBothNames;
begin
  var Form := TForm.CreateNew(nil);
  try
    var Edit := TEdit.Create(Form);
    Edit.Parent := Form;
    var Mode: TDragMode := dmAutomatic;
    Edit.DragMode := Mode;
    Edit.DragKind := dkDrag;
    var Edges: TAnchors := [akRight, akBottom];
    Edit.Anchors := Edges;
    Chk.IsTrue(Edit.DragMode = Vcl.Controls.dmAutomatic, 'the drag mode');
    Chk.IsTrue(Edit.Anchors = [Vcl.Controls.akRight, Vcl.Controls.akBottom], 'the anchors');
    var Panel := TFlatPanel.Create(Form);
    Panel.Parent := Form;
    Chk.IsTrue(Panel.BevelKind = TBevelKind.bkFlat, 'the bevel');
    var Dialog := TOpenDialog.Create(Form);
    Dialog.Options := [ofFileMustExist, ofHideReadOnly];
    Chk.IsTrue(Vcl.Dialogs.ofFileMustExist in Dialog.Options, 'the options of a dialog');
    var Can: Vcl.Printers.TPrinterCapabilities := [pcCopies];
    Chk.IsTrue(pcCopies in Can, 'the printer');
  finally
    Form.Free;
  end;
end;

procedure TUITypesLastTests.DrawFocusRect_TwiceIsGone;

  function Painted(ABitmap: TBitmap): Integer;
  begin
    Result := 0;
    for var I := 0 to ABitmap.Height - 1 do
      for var J := 0 to ABitmap.Width - 1 do
        if ABitmap.Canvas.Pixels[J, I] <> clWhite then
          Inc(Result);
  end;

begin
  var Bitmap := TBitmap.Create;
  try
    Bitmap.PixelFormat := pf24bit;
    Bitmap.SetSize(20, 12);
    Bitmap.Canvas.Brush.Color := clWhite;
    Bitmap.Canvas.FillRect(TRect.Create(0, 0, 20, 12));
    var Frame := TRect.Create(2, 2, 18, 10);
    Bitmap.Canvas.DrawFocusRect(Frame);
    Chk.IsTrue(Painted(Bitmap) > 10, 'the frame is drawn');
    Chk.IsTrue(Bitmap.Canvas.Pixels[9, 6] = clWhite, 'not its inside');
    Bitmap.Canvas.DrawFocusRect(Frame);
    Chk.AreEqual(0, Painted(Bitmap), 'the second one takes it away');
  finally
    Bitmap.Free;
  end;
end;

initialization
  RegisterTest(TUITypesLastTests);

end.
