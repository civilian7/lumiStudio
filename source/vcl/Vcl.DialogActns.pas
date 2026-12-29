/// <summary>
///   대화상자 액션 — 그림 열기·저장, 색, 글꼴, 인쇄. 고른 것은 액션의 속성에 들어가고 <c>OnAccept</c> 가 불린다.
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
  /// <summary>대화상자 명령. 폼 파일에 이름이 저장되므로 끝에만 더한다.</summary>
  TDialogCommand = (dgNone, dgOpenPicture, dgSavePicture, dgColor, dgFont, dgPrint);

  /// <summary>대화상자를 띄우는 액션.</summary>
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
    /// <summary>명령의 기본 캡션.</summary>
    class function CommandCaption(ACommand: TDialogCommand): string; static;
    /// <summary>명령의 기본 아이콘.</summary>
    class function CommandIcon(ACommand: TDialogCommand): string; static;
    /// <summary>액션을 만들어 버튼·메뉴 항목에 잇는다.</summary>
    class function Bind(AClient: TObject; ACommand: TDialogCommand): TDialogAction; static;
    /// <summary>인쇄 대화상자에서 고른 범위·매수. 고른 프린터는 <c>Printer</c> 에 들어간다. 인쇄는 <c>OnAccept</c> 에서 한다.</summary>
    property PrintResult: TPrintResult read FPrintResult;
  published
    /// <summary>대화상자 명령. 고르면 캡션·힌트·아이콘이 비어 있거나 기본값일 때 채워진다.</summary>
    property Command: TDialogCommand read FCommand write SetCommand default dgNone;
    /// <summary>처음 색이자 고른 색.</summary>
    property Color: TColor read FColor write FColor default clBlack;
    /// <summary>그림의 처음 파일이자 고른 파일.</summary>
    property FileName: string read FFileName write FFileName;
    /// <summary>처음 글꼴이자 고른 글꼴.</summary>
    property Font: TFont read FFont write SetFont;
    /// <summary>인쇄할 문서의 쪽 수. 모르면 0.</summary>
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
