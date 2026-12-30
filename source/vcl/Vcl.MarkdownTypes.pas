unit Vcl.MarkdownTypes;

// One <c>markdown format kind</c>: used <c>together</c> by the WYSIWYG editor and the source editor.
//
// Warning: <c>there is only one reason this unit is separate: it pulls in no resources.</c>
//   <c>Vcl.MarkdownEditor.pas</c> has the whole web bundle embedded (2.1MB with <c>{$R}</c>).
//   If <c>TextEditor.SCMarkdownSource</c> and apps put that unit in <c>uses</c> <c>for this one enumeration</c>,
//   even the smart linker cannot drop the resource: a program that never creates the WYSIWYG editor would
//   <c>carry 2.1MB</c>.
//
// Warning: so this unit has <c>neither resources nor dependencies</c>. If you want to add something here,
//   first ask "does it pull in <c>{$R}</c> or a heavy unit?": if it does, this unit's reason to exist is gone.

interface

type
  /// <summary>Markdown format kinds: bold, heading, list, quote and the like.</summary>
  /// <remarks>Warning: <c>two screens look at the same list</c>: the WYSIWYG (<c>TMarkdownEditor</c>) and the source
  ///   editor (<c>TMarkdownSourceEditor</c>). Adding one means looking at both.</remarks>
  TMarkdownFormat = (
    mdfBold,
    mdfItalic,
    mdfStrike,
    mdfParagraph,
    mdfH1,
    mdfH2,
    mdfH3,
    mdfH4,
    mdfH5,
    mdfH6,
    mdfBulletList,
    mdfOrderedList,
    mdfTaskList,
    mdfLink,
    mdfCode,
    mdfCodeBlock,
    mdfQuote,
    mdfHorizontalRule
  );

  /// <summary><see cref="TMarkdownFormat"/> to the protocol's <c>format</c> string.</summary>
  TMarkdownFormatHelper = record helper for TMarkdownFormat
    /// <summary>Returns the protocol <c>format</c> value for a markdown format. Returns an empty string for an undefined
/// format value.</summary>
    function ToString: string;
  end;

implementation

{$REGION 'TMarkdownFormatHelper'}

function TMarkdownFormatHelper.ToString: string;
begin
  case Self of
    mdfBold: Result := 'bold';
    mdfItalic: Result := 'italic';
    mdfStrike: Result := 'strike';
    mdfParagraph: Result := 'paragraph';
    mdfH1: Result := 'h1';
    mdfH2: Result := 'h2';
    mdfH3: Result := 'h3';
    mdfH4: Result := 'h4';
    mdfH5: Result := 'h5';
    mdfH6: Result := 'h6';
    mdfBulletList: Result := 'ul';
    mdfOrderedList: Result := 'ol';
    mdfTaskList: Result := 'tasklist';
    mdfLink: Result := 'link';
    mdfCode: Result := 'code';
    mdfCodeBlock: Result := 'codeblock';
    mdfQuote: Result := 'quote';
    mdfHorizontalRule: Result := 'hr';
  else
    Result := '';
  end;
end;

{$ENDREGION}

end.
