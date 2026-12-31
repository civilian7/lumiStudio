{ Buttons on a form of class Vcl.Base.Forms.TForm (programs made with an earlier template have one) do what they do on a
  Vcl.Forms.TForm: ModalResult, Enter for the default button, Esc for the cancel button, the check of typed input. }
unit BaseFormTests;

interface

uses
  System.Classes, Winapi.Windows, Winapi.Messages, fpcunit, testregistry, TestChk, Vcl.Controls, Vcl.Edit, Vcl.Buttons,
  Vcl.Base.Forms, Vcl.Forms;

type
  TBaseFormTests = class(TTestCase)
  private
    FForm: Vcl.Base.Forms.TForm;
    FEdit: TEdit;
    FOK, FCancel: TButton;
    FKey: Word;
    FClicked: string;
    procedure Make(AClass: TComponentClass);
    procedure Clicked(ASender: TObject);
    procedure PressKey;
    function Modal(AClass: TComponentClass; AKey: Word): Integer;
    procedure Click_GivesModalResult(AClass: TComponentClass);
    procedure Keys_PressTheButtons(AClass: TComponentClass);
  protected
    procedure TearDown; override;
  published
    procedure Base_Click;
    procedure Base_Keys;
    procedure Base_EnterWithoutModal;
    procedure Vcl_Click;
    procedure Vcl_Keys;
  end;

implementation

type
  TVclForm = class(Vcl.Forms.TForm)
  public
    constructor Create(AOwner: TComponent); override;
  end;

constructor TVclForm.Create(AOwner: TComponent);
begin
  CreateNew(AOwner);
end;

procedure TBaseFormTests.Make(AClass: TComponentClass);
begin
  FForm.Free;
  FForm := Vcl.Base.Forms.TForm(AClass.Create(nil));
  FForm.SetBounds(-4000, 100, 400, 200);
  FEdit := TEdit.Create(FForm);
  FEdit.Parent := FForm;
  FEdit.SetBounds(10, 10, 100, 26);
  FOK := TButton.Create(FForm);
  FOK.Parent := FForm;
  FOK.SetBounds(10, 100, 80, 28);
  FOK.Default := True;
  FOK.ModalResult := mrOk;
  FOK.OnClick := Clicked;
  FCancel := TButton.Create(FForm);
  FCancel.Parent := FForm;
  FCancel.SetBounds(100, 100, 80, 28);
  FCancel.Cancel := True;
  FCancel.ModalResult := mrNo;
  FCancel.OnClick := Clicked;
  FClicked := '';
end;

procedure TBaseFormTests.Clicked(ASender: TObject);
begin
  FClicked := FClicked + (if ASender = FOK then 'ok ' else 'cancel ');
end;

procedure TBaseFormTests.TearDown;
begin
  FForm.Free;
  FForm := nil;
end;

procedure TBaseFormTests.PressKey;
begin
  FEdit.SetFocus;
  SendMessage(FForm.Handle, WM_KEYDOWN, FKey, 0);
  { nothing took the key: end the loop so that the test goes on }
  if FForm.ModalResult = 0 then
    FForm.ModalResult := mrAbort;
end;

function TBaseFormTests.Modal(AClass: TComponentClass; AKey: Word): Integer;
begin
  Make(AClass);
  FKey := AKey;
  Vcl.Base.Forms.Queue(PressKey);
  Result := FForm.ShowModal;
end;

procedure TBaseFormTests.Click_GivesModalResult(AClass: TComponentClass);
begin
  Make(AClass);
  FCancel.Click;
  Chk.AreEqual(mrNo, FForm.ModalResult, 'cancel');
  FOK.Click;
  Chk.AreEqual(mrOk, FForm.ModalResult, 'ok');
end;

procedure TBaseFormTests.Keys_PressTheButtons(AClass: TComponentClass);
begin
  Chk.AreEqual(mrOk, Modal(AClass, VK_RETURN), 'Enter');
  Chk.AreEqual('ok ', FClicked, 'Enter presses the default button');
  Chk.AreEqual(mrNo, Modal(AClass, VK_ESCAPE), 'Esc');
  Chk.AreEqual('cancel ', FClicked, 'Esc presses the cancel button');
end;

procedure TBaseFormTests.Base_Click;
begin
  Click_GivesModalResult(Vcl.Base.Forms.TForm);
end;

procedure TBaseFormTests.Base_Keys;
begin
  Keys_PressTheButtons(Vcl.Base.Forms.TForm);
end;

procedure TBaseFormTests.Base_EnterWithoutModal;
begin
  Make(Vcl.Base.Forms.TForm);
  FForm.Show;
  FEdit.SetFocus;
  SendMessage(FForm.Handle, WM_KEYDOWN, VK_RETURN, 0);
  Chk.AreEqual('ok ', FClicked);
end;

procedure TBaseFormTests.Vcl_Click;
begin
  Click_GivesModalResult(TVclForm);
end;

procedure TBaseFormTests.Vcl_Keys;
begin
  Keys_PressTheButtons(TVclForm);
end;

initialization
  RegisterTest(TBaseFormTests);

end.
