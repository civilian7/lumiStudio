program FramelessSizeApp;

{ A frameless form's size from its form file is the size of its content: the caption bar the form puts inside its
  client is added on top. A size set in code is kept as it is. One line per check, "ok" or "FAIL"; exit code 1
  when one fails.
  CaptionBarHeight, from the file or in code, is the height of the bar itself, and is what is added to the size. }

{$APPTYPE GUI}

uses
  SysUtils, Classes, Vcl.Base.Forms, Vcl.FormFile, Vcl.FormFile.Check, Vcl.Forms;

type
  { the file sets Width and Height }
  TSizedForm = class(TFramelessForm)
  end;

  { the file sets the caption bar's height too }
  TTallForm = class(TFramelessForm)
  end;

  { the file sets only the caption }
  TCaptionOnlyForm = class(TFramelessForm)
  end;

var
  Failed: Integer;
  Report: TStringList;

procedure Check(const AName: string; AOk: Boolean; const ADetail: string);
begin
  if AOk then
    Report.Add('ok ' + AName)
  else
  begin
    Report.Add('FAIL ' + AName + ': ' + ADetail);
    Inc(Failed);
  end;
end;

begin
  RegisterForms([TSizedForm, TTallForm, TCaptionOnlyForm]);
  RegisterFormText(TSizedForm, 'format 1' + sLineBreak + 'form Sized: TSizedForm {' + sLineBreak +
    '  Width = 400' + sLineBreak + '  Height = 300' + sLineBreak + '}', 'Sized.form');
  RegisterFormText(TTallForm, 'format 1' + sLineBreak + 'form Tall: TTallForm {' + sLineBreak +
    '  Width = 400' + sLineBreak + '  Height = 300' + sLineBreak + '  CaptionBarHeight = 48' + sLineBreak + '}', 'Tall.form');
  RegisterFormText(TCaptionOnlyForm, 'format 1' + sLineBreak + 'form CaptionOnly: TCaptionOnlyForm {' + sLineBreak +
    '  Caption = "x"' + sLineBreak + '}', 'CaptionOnly.form');
  { lumi build checks the registered forms through this }
  if HandleFormCheck then
    Exit;
  Report := TStringList.Create;
  try
    Application.Initialize;
    Application.Unattended := True;
    var Sized := TSizedForm.Create(nil);
    var Tall := TTallForm.Create(nil);
    var CaptionOnly := TCaptionOnlyForm.Create(nil);
    var Default := TFramelessForm.Create(nil);
    try
      Check('size from file: caption bar added', Sized.Height = 300 + Sized.CaptionBarHeight,
        FloatToStr(Sized.Height) + ' + ' + IntToStr(Sized.CaptionBarHeight));
      Check('size from file: width kept', Sized.Width = 400, FloatToStr(Sized.Width));
      Check('no size in file: kept', CaptionOnly.Height = Default.Height,
        FloatToStr(CaptionOnly.Height) + ' <> ' + FloatToStr(Default.Height));

      { the ratio, not the pixels: the form may already be scaled for its monitor }
      Check('bar height from file', Round(Tall.CaptionBarHeight * 34 / Default.CaptionBarHeight) = 48,
        IntToStr(Tall.CaptionBarHeight));
      Check('bar height from file: the bar itself', Tall.CaptionBar.Height = Tall.CaptionBarHeight,
        FloatToStr(Tall.CaptionBar.Height));
      Check('bar height from file: added to the size', Tall.Height = 300 + Tall.CaptionBarHeight, FloatToStr(Tall.Height));

      Default.Show;
      Application.ProcessMessages;
      var OldHeight := Default.Height;
      Default.CaptionBarHeight := 60;
      Application.ProcessMessages;
      Check('bar height in code: the bar itself', Default.CaptionBar.Height = 60, FloatToStr(Default.CaptionBar.Height));
      Check('bar height in code: its buttons', Default.CaptionBar.BtnClose.Height = 60,
        FloatToStr(Default.CaptionBar.BtnClose.Height));
      Check('bar height in code: the window kept', Default.Height = OldHeight, FloatToStr(Default.Height));
    finally
      Default.Free;
      CaptionOnly.Free;
      Tall.Free;
      Sized.Free;
    end;
  except
    on E: Exception do
    begin
      Report.Add('FAIL exception: ' + E.ClassName + ': ' + E.Message);
      Inc(Failed);
    end;
  end;
  if ParamCount > 0 then
    Report.SaveToFile(ParamStr(1));
  ExitCode := if Failed > 0 then 1 else 0;
end.
