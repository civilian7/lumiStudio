unit Vcl.TextEditor.Scroll.Shadow;

interface

{$REGION 'uses'}
uses
  Vcl.TextEditor.Shadow;
{$ENDREGION}

type
  /// <summary>Horizontal scroll edge shadow. The implementation is in the common class <see cref="TTextEditorShadow"/>;
  ///   here only the default of <c>Visible</c> is set (True: the scroll shadow is shown by default).</summary>
  TTextEditorScrollShadow = class(TTextEditorShadow)
  published
    property Visible default True;
  end;

implementation

end.
