unit Vcl.FontTypes;

// Common enumerations and event signatures of the font format controls.
// Shared by Vcl.Bar and the new font controls (Vcl.FontComboBox/Vcl.FontStyleGroup).

interface

{$REGION 'uses'}
uses
  System.UITypes;   // TColor
{$ENDREGION}

type
  /// <summary>Font style attribute (multi toggle target).</summary>
  TFontFeature = (
    ffBold,
    ffItalic,
    ffUnderline,
    ffStrikeout,
    ffSuperscript,
    ffSubscript
  );
  /// <summary>Set of font style attributes that can be applied together, such as bold and italic.</summary>
  TFontFeatures = set of TFontFeature;

  /// <summary>Record helper that returns the localized display name of a font style attribute.</summary>
  TFontFeatureHelper = record helper for TFontFeature
    /// <summary>Returns the Korean display name of the attribute.</summary>
    function ToString: string;
  end;

  /// <summary>Which color is targeted (text color or background color).</summary>
  TColorKind = (
    ckForeground,
    ckBackground
  );

  /// <summary>Font name change event.</summary>
  TFontNameEvent = procedure(Sender: TObject; const AName: string) of object;
  /// <summary>Font size change event.</summary>
  TFontSizeEvent = procedure(Sender: TObject; ASize: Double) of object;
  /// <summary>Font attribute toggle event.</summary>
  TFontFeatureEvent = procedure(Sender: TObject; AFeature: TFontFeature; AOn: Boolean) of object;
  /// <summary>Text color or background color change event.</summary>
  TFontColorEvent = procedure(Sender: TObject; AKind: TColorKind; AColor: TColor) of object;

implementation

{$REGION 'uses'}
uses
  System.Lang;   { SLang — 스타일 이름은 폰트 도구모음에 그대로 보인다(A 경로) }
{$ENDREGION}

{ TFontFeatureHelper }

function TFontFeatureHelper.ToString: string;
begin
  case Self of
    ffBold:
      Result := SLang('font.style.bold');
    ffItalic:
      Result := SLang('font.style.italic');
    ffUnderline:
      Result := SLang('font.style.underline');
    ffStrikeout:
      Result := SLang('font.style.strikeout');
    ffSuperscript:
      Result := SLang('font.style.superscript');
    ffSubscript:
      Result := SLang('font.style.subscript');
  else
    Result := '';
  end;
end;

end.
