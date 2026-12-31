/// <summary>Contract of things that can sit inside another control and act as a container rather than a window.</summary>
/// <remarks>
///   <para>Code that takes a form and places it, such as a workspace or sidebar, does not know the control packages
///   (<c>FBAppShell.Api.Vcl</c> deals only with VCL base classes). So it says "switch to embedded mode" through this
///   interface instead of the form's concrete class.</para>
///   <para>Embedded mode: pure child content with no OS caption, border or system menu, which does not do window
///   behaviors such as moving, resizing or activating.</para>
/// </remarks>
unit System.Embeddable;

interface

type
  /// <summary>A view that can switch to embedded mode (e.g. <c>TForm</c>).</summary>
  IEmbeddable = interface
    ['{5B0E7C3A-9D41-4F26-8A1E-3C7D2B6F9A54}']
    /// <summary>
    ///   Turns embedded mode on or off. When on, it becomes pure child content without caption or border.
    /// </summary>
    /// <remarks>Warning: call it before placing on the parent; if the handle already exists, the window is
    /// recreated and its children (WebView etc.) are disturbed.</remarks>
    procedure SetEmbedded(const AValue: Boolean);
  end;

implementation

end.
