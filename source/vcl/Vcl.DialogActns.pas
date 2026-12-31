/// <summary>
///   Dialog actions — open and save picture, color, font, print. What was chosen goes into the action's properties
///   and <c>OnAccept</c> is called.
/// </summary>
unit Vcl.DialogActns;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Graphics,
  Vcl.PrintDialog,
  Vcl.StdActns;
{$ENDREGION}

type
  /// <summary>Dialog command. Its name is saved in form files, so add only at the end.</summary>
  TDialogCommand = (dgNone, dgOpenPicture, dgSavePicture, dgColor, dgFont, dgPrint);

  /// <summary>Action that shows a dialog.</summary>
  TDialogAction = class(TProgramAction)
  private
    FColor: TColor;
    FCommand: TDialogCommand;
    FFileName: string;
    FFont: TFont;
    FMaxPage: Integer;
    FPrintResult: TPrintResult;
    procedure SetCommand(AValue: TDialogCommand);
    procedure SetFont(AValue: TFont);
  protected
    function HasCommand: Boolean; override;
    function Run: Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>Default caption of the command.</summary>
    class function CommandCaption(ACommand: TDialogCommand): string; static;
    /// <summary>Default icon of the command.</summary>
    class function CommandIcon(ACommand: TDialogCommand): string; static;
    /// <summary>Creates the action and links it to a button or menu item.</summary>
    class function Bind(AClient: TObject; ACommand: TDialogCommand): TDialogAction; static;
    /// <summary>Range and copies chosen in the print dialog. The chosen printer goes into <c>Printer</c>. Printing is done in <c>OnAccept</c>.</summary>
    property PrintResult: TPrintResult read FPrintResult;
  published
    /// <summary>Dialog command. Choosing it fills in caption, hint and icon when they are empty or default.</summary>
    property Command: TDialogCommand read FCommand write SetCommand default dgNone;
    /// <summary>Initial color and chosen color.</summary>
    property Color: TColor read FColor write FColor default clBlack;
    /// <summary>Initial and chosen file of the picture.</summary>
    property FileName: string read FFileName write FFileName;
    /// <summary>Initial font and chosen font.</summary>
    property Font: TFont read FFont write SetFont;
    /// <summary>Page count of the document to print. 0 if unknown.</summary>
    property MaxPage: Integer read FMaxPage write FMaxPage default 0;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Lang,
  Vcl.ColorDialog,
  Vcl.Dialogs,
  Vcl.FontDialog;
{$ENDREGION}

class function TDialogAction.CommandCaption(ACommand: TDialogCommand): string;
begin
  case ACommand of
    dgOpenPicture: Result := SLangDef('action.dialog.openpicture', '그림 열기...');
    dgSavePicture: Result := SLangDef('action.dialog.savepicture', '그림 저장...');
    dgColor: Result := SLangDef('action.dialog.color', '색...');
    dgFont: Result := SLangDef('action.dialog.font', '글꼴...');
    dgPrint: Result := SLangDef('action.dialog.print', '인쇄...');
  else
    Result := '';
  end;
end;

class function TDialogAction.CommandIcon(ACommand: TDialogCommand): string;
const
  Icons: array[TDialogCommand] of string = ('', 'image', 'file-save', 'fill-color', 'format', 'printer');
begin
  Result := Icons[ACommand];
end;

constructor TDialogAction.Create(AOwner: TComponent);
begin
  inherited;
  FFont := TFont.Create;
end;

destructor TDialogAction.Destroy;
begin
  FreeAndNil(FFont);
  inherited;
end;

procedure TDialogAction.SetCommand(AValue: TDialogCommand);
begin
  if FCommand = AValue then
    Exit;
  var OldCaption := CommandCaption(FCommand);
  var OldIcon := CommandIcon(FCommand);
  FCommand := AValue;
  ApplyDefaultCaption(Self, OldCaption, CommandCaption(FCommand));
  ApplyDefaultIcon(Self, OldIcon, CommandIcon(FCommand));
end;

procedure TDialogAction.SetFont(AValue: TFont);
begin
  FFont.Assign(AValue);
end;

function TDialogAction.HasCommand: Boolean;
begin
  Result := FCommand <> dgNone;
end;

function TDialogAction.Run: Boolean;
begin
  Result := False;
  case FCommand of
    dgOpenPicture, dgSavePicture:
      begin
        var IsSaving := FCommand = dgSavePicture;
        var Kind := TOpenDialog;
        if IsSaving then
          Kind := TSaveDialog;
        var Dialog := Kind.Create(nil);
        try
          Dialog.Options := Dialog.Options + [ofPathMustExist];
          if IsSaving then
            Dialog.Options := Dialog.Options + [ofOverwritePrompt]
          else
            Dialog.Options := Dialog.Options + [ofFileMustExist];
          Dialog.Filter := GraphicFilter(TGraphic);
          Dialog.FileName := FFileName;
          Result := Dialog.Execute;
          if Result then
            FFileName := Dialog.FileName;
        finally
          Dialog.Free;
        end;
      end;
    dgColor: Result := TColorDialog.Execute(FColor);
    dgFont: Result := TFontDialog.Execute(FFont);
    dgPrint:
      begin
        var Answer := TPrintDialog.Execute(FMaxPage);
        Result := Answer.Confirmed;
        if Result then
          FPrintResult := Answer;
      end;
  end;
end;

class function TDialogAction.Bind(AClient: TObject; ACommand: TDialogCommand): TDialogAction;
begin
  Result := TDialogAction.Create(ActionOwner(AClient, nil));
  Result.Command := ACommand;
  LinkAction(AClient, Result);
end;

end.
