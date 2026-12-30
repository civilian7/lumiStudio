unit Vcl.TextEditor.JsonHelper;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.Json,
  Vcl.TextEditor.Consts;
{$ENDREGION}

type
  /// <summary>A helper adding editor-specific conversions to System.Json values.
  ///   The library itself is unified on core\System.Json alone, and only domain-specific extensions such as
  ///   VCL color conversion remain as a thin helper like this
  ///   (System.Json does not depend on the VCL, so color conversion is not put there).</summary>
  TTextEditorJsonValueHelper = record helper for TJsonDataValueHelper
    /// <summary>Converts a JSON string value into a color. The system default color if the value is empty.</summary>
    /// <returns>The converted color. <c>TColors.SysDefault</c> for an empty value.</returns>
    function ToColor: TColor;
    /// <summary>Converts a JSON value into an integer. Returns the default if it cannot be read as a number.</summary>
    /// <param name="ADefault">Value used when the conversion fails.</param>
    function ToInt(const ADefault: Integer): Integer;
    /// <summary>Gathers each character of a JSON string into a character set (for delimiter and symbol
///   definitions).</summary>
    function ToSet: TTextEditorCharSet;
    /// <summary>Returns the JSON string value. The default if empty.</summary>
    /// <param name="ADefault">String used when the value is empty.</param>
    function ToStr(const ADefault: string): string;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  Vcl.Graphics;
{$ENDREGION}

function TTextEditorJsonValueHelper.ToColor: TColor;
begin
  if string(Self).Trim.IsEmpty then
  begin
    Result := TColors.SysDefault;
  end
  else
  begin
    Result := Vcl.Graphics.StringToColor(Self);
  end;
end;

function TTextEditorJsonValueHelper.ToInt(const ADefault: Integer): Integer;
var
  LErrorCode: Integer;
begin
  Val(string(Self), Result, LErrorCode);

  if LErrorCode <> 0 then
  begin
    Result := ADefault;
  end;
end;

function TTextEditorJsonValueHelper.ToSet: TTextEditorCharSet;
begin
  Result := [];

  for var LIndex := 1 to Length(string(Self)) do
  begin
    Result := Result + [string(Self)[LIndex]];
  end;
end;

function TTextEditorJsonValueHelper.ToStr(const ADefault: string): string;
begin
  if string(Self).Trim.IsEmpty then
  begin
    Result := ADefault;
  end
  else
  begin
    Result := Self;
  end;
end;

end.
