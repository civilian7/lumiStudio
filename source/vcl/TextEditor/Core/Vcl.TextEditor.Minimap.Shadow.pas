unit Vcl.TextEditor.Minimap.Shadow;

interface

{$REGION 'uses'}
uses
  Vcl.TextEditor.Shadow;
{$ENDREGION}

type
  /// <summary>Minimap edge shadow. The implementation is in the common class <see cref="TTextEditorShadow"/>; here
  ///   only the default of <c>Visible</c> is set (False: the minimap shadow is hidden by default).</summary>
  TTextEditorMinimapShadow = class(TTextEditorShadow)
  strict protected
    function DefaultVisible: Boolean; override;
  published
    property Visible default False;
  end;

implementation

function TTextEditorMinimapShadow.DefaultVisible: Boolean;
begin
  Result := False;
end;

end.
