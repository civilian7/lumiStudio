/// <summary>
///   Fluent API for building controls in code - starts with <see cref="TUI"/> and continues with
///   <see cref="TFluent{T}"/>.
/// </summary>
/// <remarks>
///   <code>
///   FBtnOk := TUI.Add&lt;TButton&gt;(LFooter, 'btnOk')
///     .Text(SRes(@SOk))
///     .Bounds(0, 0, 96, 28)
///     .OnClick(procedure(Sender: TObject) begin ModalResult := mrOk; end);
///   </code>
///   <para>Only members that every <c>TControl</c> has are here. For type-specific properties use the original name
///   inside <c>Apply</c>, or by name as <c>Prop('Kind', 'bkOk')</c>. With <c>Apply</c> the compiler catches a wrong
///   name; by name an exception is raised at run time.</para>
///   <para>Components not visible on screen (timers, datasets ...) start with <see cref="TUI.New"/>. For existing
///   components use <c>SetProperty</c>, <c>GetProperty</c> and <c>SetEvent</c> of <see cref="TComponentAccess"/>
///   directly.</para>
///   <para>Assigning a lambda to an event directly (<c>Button1.OnClick := procedure(Sender: TObject) begin …
///   end;</c>) works when the lambda captures nothing outside <c>Self</c>. A lambda that captures local variables is
///   hooked with <c>On…</c> or <c>SetEvent</c> here or <c>MapEvent</c> - the component holds the lambda and releases
///   it with itself.</para>
///   <para>Warning: generic methods cannot use local symbols of the implementation (E2506). So the actual work is done
///   by <see cref="TFluentCore"/> and the generic side only forwards.</para>
/// </remarks>
unit Vcl.Fluent;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Rtti,
  System.Json,
  Vcl.WinControls,
  Vcl.ControlEvents,
  Vcl.Forms;
{$ENDREGION}

type
  /// <summary>Lambda that accepts any event. Arguments come in order (the first is <c>Sender</c>).</summary>
  /// <remarks>For a <c>var</c> argument, putting a new value into <c>AArgs[I]</c> returns it to the caller of the
  /// event.</remarks>
  TEventArgsProc = reference to procedure(const AArgs: TArray<TValue>);

  /// <summary>Handles the properties and events of every component by name. Available when this unit is in
/// uses.</summary>
  /// <remarks>
  ///   Names are joined with dots to go inside (<c>Font.Size</c>). Case is ignored. A missing name, an unsuitable
  ///   value or a read-only one raises <c>EPropertyError</c> - nothing passes silently.
  ///   <para>Names are checked at run time. Where the name is known in advance, <c>Button1.Caption := …</c> is
  ///   better.</para>
  /// </remarks>
  TComponentAccess = class helper for TComponent
  public
    /// <summary>Sets a value into a property.</summary>
    /// <param name="AName">Property name. Can be joined like <c>Font.Size</c>.</param>
    /// <param name="AValue">
    ///   Value. Enumerations may be given as names (<c>'alTop'</c>), sets as <c>'[akLeft,akTop]'</c>, colors as text
    ///   such as <c>'clRed'</c>. Text given to a list (<c>TStrings</c>) is one item per line. Integers are not turned
    ///   into text, nor text into integers.
    /// </param>
    /// <returns>Itself - to chain calls.</returns>
    /// <exception cref="EPropertyError">When the name does not exist, the value does not fit, or it is read
    /// only.</exception>
    /// <example>
    ///   <code>
    ///   Edit1.SetProperty('Text', '서울').SetProperty('Font.Size', 11).SetProperty('Align', 'alTop');
    ///   </code>
    /// </example>
    function SetProperty(const AName: string; const AValue: TValue): TComponent; overload;
    /// <summary>Sets with the type stated: <c>SetProperty&lt;TAlign&gt;('Align', alTop)</c>.</summary>
    function SetProperty<V>(const AName: string; const AValue: V): TComponent; overload;
    /// <summary>Sets several at once, alternating names and values:
/// <c>SetProperties(['Caption', '확인', 'Width', 96])</c>.</summary>
    function SetProperties(const APairs: array of const): TComponent; overload;
    /// <summary>Sets several at once from a JSON object. If even one is wrong, nothing is changed.</summary>
    /// <param name="AJson">
    ///   JSON object of names and values. Inner objects are written as objects or names joined with dots. Sets and
    ///   lists are arrays; a collection (<c>Columns</c>) is an array of objects - existing items are deleted and
    ///   refilled.
    /// </param>
    /// <returns>Itself - to chain calls.</returns>
    /// <exception cref="EPropertyError">When the name does not exist, the value does not fit, or it is read
    /// only.</exception>
    /// <exception cref="EArgumentException">When it is not a JSON object.</exception>
    /// <remarks>Warning: the inside of collection items is checked while being put in. If it is wrong there, the
    /// preceding ones are already changed. Events cannot be set.</remarks>
    /// <example>
    ///   <code>
    ///   Edit1.SetProperties('{"Text": "서울", "Align": "alTop", "Font": {"Size": 12, "Style": ["fsBold"]}}');
    ///   </code>
    /// </example>
    function SetProperties(const AJson: string): TComponent; overload;
    /// <summary>Sets several at once from an already read JSON object. The caller frees the object.</summary>
    function SetProperties(AJson: TJsonObject): TComponent; overload;
    /// <summary>Value of a property.</summary>
    /// <exception cref="EPropertyError">When there is no such name.</exception>
    function GetProperty(const AName: string): TValue; overload;
    /// <summary>Reads with the type stated: <c>GetProperty&lt;Integer&gt;('Width')</c>.</summary>
    /// <exception cref="EPropertyError">When there is no such name or the type does not match.</exception>
    function GetProperty<V>(const AName: string): V; overload;
    /// <summary>Reads all published properties as JSON. Giving the result to <c>SetProperties</c> yields the same
/// state.</summary>
    /// <returns>
    ///   JSON object of names and values. Inner objects such as fonts are objects, sets and lists are arrays, and
    ///   collections are arrays of objects. <c>Name</c>, events, references to other components, read-only ones and
    ///   records are left out. Values inherited from the parent or style (<c>ShowHint</c> of a control with
    ///   <c>ParentShowHint</c> on) are also left out, as in a form file - they are read if you name them.
    /// </returns>
    /// <example>
    ///   <code>
    ///   Button2.SetProperties(Button1.GetProperties);
    ///   </code>
    /// </example>
    function GetProperties: string; overload;
    /// <summary>Reads only the ones listed: <c>GetProperties(['Text', 'Font.Size'])</c>. Read-only ones work
/// too.</summary>
    /// <exception cref="EPropertyError">When there is no such name or the value cannot be written as JSON (event,
    /// component).</exception>
    function GetProperties(const ANames: array of string): string; overload;
    /// <summary>Adds all published properties to <c>AInto</c>. The object belongs to the caller.</summary>
    function GetProperties(AInto: TJsonObject): TComponent; overload;
    /// <summary>Whether there is a property with that name.</summary>
    function HasProperty(const AName: string): Boolean;
    /// <summary>Hooks a lambda to an event by name. It may capture local variables, and the lambda is released together
/// with this component.</summary>
    /// <param name="AName">Event name (<c>'OnClick'</c>).</param>
    /// <param name="AProc">Lambda to call. Its arguments must match the event. <see cref="TEventArgsProc"/> fits all
    /// events.</param>
    /// <returns>Itself - to chain calls.</returns>
    /// <exception cref="EPropertyError">When there is no such event or the lambda's arguments differ.</exception>
    /// <remarks>Warning: replaces the handler already hooked. Do not use where it is rehooked over and over (the
    /// hooked lambdas stay until the component is released).</remarks>
    function SetEvent(const AName: string; const AProc: TNotifyProc): TComponent; overload;
    function SetEvent(const AName: string; const AProc: TKeyEventProc): TComponent; overload;
    function SetEvent(const AName: string; const AProc: TKeyPressProc): TComponent; overload;
    function SetEvent(const AName: string; const AProc: TMouseProc): TComponent; overload;
    function SetEvent(const AName: string; const AProc: TMouseMoveProc): TComponent; overload;
    function SetEvent(const AName: string; const AProc: TIndexProc): TComponent; overload;
    function SetEvent(const AName: string; const AProc: TD2DPaintProc): TComponent; overload;
    function SetEvent(const AName: string; const AProc: TEventArgsProc): TComponent; overload;
    /// <summary>Clears the event.</summary>
    function ClearEvent(const AName: string): TComponent;
  end;

  /// <summary>
  ///   Configures one control by chaining. It is a record, so there is nothing to free.
  /// </summary>
  /// <remarks>
  ///   Warning: <c>var X := TUI.Add&lt;TButton&gt;(…)…</c> receives this record, not the control - state the type
  ///   (<c>var X: TButton := …</c>), assign to a field, or end with <c>.Control</c>.
  ///   Where the type is fixed, <c>Implicit</c> converts it to the control.
  /// </remarks>
  TFluent<T: TControl> = record
  private
    FControl: T;
  public
    /// <summary>Control name (UIA AutomationId). Raises an exception if it duplicates under the same owner.</summary>
    function Name(const AValue: string): TFluent<T>;
    /// <summary>Displayed text. For platform controls the control decides the proper place (<c>Caption</c> or <c>Text</c>);
/// for VCL controls it is <c>Text</c>.</summary>
    /// <remarks>Warning: raises an exception for a platform control that takes no text - so it is not silently
    /// empty.</remarks>
    function Text(const AValue: string): TFluent<T>;
    /// <summary>Balloon hint. Also turns on <c>ShowHint</c>.</summary>
    function Hint(const AValue: string): TFluent<T>;
    /// <summary>Alignment. Siblings with the same alignment stack from the edge inward in the order called.</summary>
    /// <remarks>
    ///   Warning: the VCL orders same-aligned controls by current position, and a freshly created control is at (0, 0),
    ///   so it cuts to the front. So before aligning it is moved past the existing siblings - downward for
    ///   <c>alTop</c>, right for <c>alLeft</c>, up for <c>alBottom</c>, left for <c>alRight</c>.
    /// </remarks>
    function Align(AValue: TAlign): TFluent<T>;
    /// <summary>Position and size - scales 96 DPI logical values to this control's DPI.</summary>
    /// <remarks>Warning: call after <c>Parent</c> is set. Without it, computed at 96 DPI.</remarks>
    function Bounds(AX, AY, AW, AH: Integer): TFluent<T>;
    /// <summary>Size only - 96 DPI logical values. The position is left as is.</summary>
    function Size(AW, AH: Integer): TFluent<T>;
    /// <summary>Outer margins - 96 DPI logical values. Also turns on <c>AlignWithMargins</c>.</summary>
    function Margins(ALeft, ATop, ARight, ABottom: Integer): TFluent<T>;
    /// <summary>Enabled.</summary>
    function Enabled(AValue: Boolean): TFluent<T>;
    /// <summary>Visible.</summary>
    function Visible(AValue: Boolean): TFluent<T>;

    /// <summary>Click lambda - the adapter's owner is this control, so it is released with the control.</summary>
    /// <remarks>Warning: occupies the slot. Hooking twice keeps only the later one, and a form file handler is
    /// displaced too.</remarks>
    function OnClick(const AProc: TNotifyProc): TFluent<T>; overload;
    /// <summary>Click handler (method).</summary>
    function OnClick(const AEvent: TNotifyEvent): TFluent<T>; overload;
    /// <summary>Double click lambda. Same rules as <see cref="OnClick"/>.</summary>
    function OnDblClick(const AProc: TNotifyProc): TFluent<T>; overload;
    /// <summary>Double click handler (method).</summary>
    function OnDblClick(const AEvent: TNotifyEvent): TFluent<T>; overload;

    /// <summary>When a key is pressed.</summary>
    function OnKeyDown(const AProc: TKeyEventProc): TFluent<T>;
    /// <summary>When a key is released.</summary>
    function OnKeyUp(const AProc: TKeyEventProc): TFluent<T>;
    /// <summary>When a character comes in.</summary>
    function OnKeyPress(const AProc: TKeyPressProc): TFluent<T>;
    /// <summary>When a mouse button is pressed.</summary>
    function OnMouseDown(const AProc: TMouseProc): TFluent<T>;
    /// <summary>When a mouse button is released.</summary>
    function OnMouseUp(const AProc: TMouseProc): TFluent<T>;
    /// <summary>When the mouse moves.</summary>
    function OnMouseMove(const AProc: TMouseMoveProc): TFluent<T>;
    /// <summary>When focus is received.</summary>
    function OnEnter(const AProc: TNotifyProc): TFluent<T>;
    /// <summary>When focus is lost.</summary>
    function OnExit(const AProc: TNotifyProc): TFluent<T>;
    /// <summary>When the value changes. Raises an exception for a control without <c>OnChange</c>.</summary>
    function OnChange(const AProc: TNotifyProc): TFluent<T>;

    /// <summary>Sets a property value by name. See <see cref="TComponentAccess.SetProperty"/>.</summary>
    function Prop(const AName: string; const AValue: TValue): TFluent<T>; overload;
    /// <summary>Sets with the type stated - enumeration, set or record value:
/// <c>Prop&lt;TAlign&gt;('Align', alTop)</c>.</summary>
    function Prop<V>(const AName: string; const AValue: V): TFluent<T>; overload;
    /// <summary>Several at once, alternating names and values: <c>Props(['Caption', '확인', 'Width', 96])</c>.</summary>
    function Props(const APairs: array of const): TFluent<T>; overload;
    /// <summary>Several at once from a JSON object: <c>Props('{"Width": 96}')</c>. See
/// <see cref="TComponentAccess.SetProperties"/>.</summary>
    function Props(const AJson: string): TFluent<T>; overload;
    /// <summary>Hooks a lambda to an event by name. See <see cref="TComponentAccess.SetEvent"/>.</summary>
    function &On(const AName: string; const AProc: TNotifyProc): TFluent<T>; overload;
    function &On(const AName: string; const AProc: TKeyEventProc): TFluent<T>; overload;
    function &On(const AName: string; const AProc: TKeyPressProc): TFluent<T>; overload;
    function &On(const AName: string; const AProc: TMouseProc): TFluent<T>; overload;
    function &On(const AName: string; const AProc: TMouseMoveProc): TFluent<T>; overload;
    function &On(const AName: string; const AProc: TIndexProc): TFluent<T>; overload;
    function &On(const AName: string; const AProc: TD2DPaintProc): TFluent<T>; overload;
    function &On(const AName: string; const AProc: TEventArgsProc): TFluent<T>; overload;
    /// <summary>Keeps it in a variable and continues chaining.</summary>
    function Keep(out AVariable: T): TFluent<T>;

    /// <summary>Everything else - passes the typed control to a lambda.</summary>
    function Apply(const AProc: TProc<T>): TFluent<T>;

    /// <summary>Creates a child and returns the child.</summary>
    /// <remarks>Warning: <c>EInvalidCast</c> if this control is not a <c>TWinControl</c>.</remarks>
    function Add<C: TControl>(const AName: string = ''): TFluent<C>; overload;
    /// <summary>Creates a child, passes it to a configuration lambda and returns this control - to add siblings in a
/// chain.</summary>
    /// <remarks>
    ///   The lambda receives the control itself (the language forbids declaring a callback that takes a record -
    ///   E2086). To chain inside it, use <c>TUI.Wrap&lt;TButton&gt;(C)</c>.
    /// </remarks>
    function Add<C: TControl>(const AConfigure: TProc<C>): TFluent<T>; overload;
    /// <summary>Creates and configures a child with a name. Same as the version above.</summary>
    function Add<C: TControl>(const AName: string; const AConfigure: TProc<C>): TFluent<T>; overload;

    /// <summary>Converts to the control where the type is fixed.</summary>
    class operator Implicit(const AValue: TFluent<T>): T;
    /// <summary>The wrapped control.</summary>
    property Control: T read FControl;
  end;

  /// <summary>Configures a component not visible on screen by chaining. Starts with <see cref="TUI.New"/>.</summary>
  TFluentPart<T: TComponent> = record
  private
    FPart: T;
  public
    /// <summary>Component name.</summary>
    function Name(const AValue: string): TFluentPart<T>;
    /// <summary>Sets a property value by name. See <see cref="TComponentAccess.SetProperty"/>.</summary>
    function Prop(const AName: string; const AValue: TValue): TFluentPart<T>; overload;
    /// <summary>Sets with the type stated - enumeration, set or record value:
/// <c>Prop&lt;TAlign&gt;('Align', alTop)</c>.</summary>
    function Prop<V>(const AName: string; const AValue: V): TFluentPart<T>; overload;
    /// <summary>Several at once, alternating names and values: <c>Props(['Caption', '확인', 'Width', 96])</c>.</summary>
    function Props(const APairs: array of const): TFluentPart<T>; overload;
    /// <summary>Several at once from a JSON object: <c>Props('{"Width": 96}')</c>. See
/// <see cref="TComponentAccess.SetProperties"/>.</summary>
    function Props(const AJson: string): TFluentPart<T>; overload;
    /// <summary>Hooks a lambda to an event by name. See <see cref="TComponentAccess.SetEvent"/>.</summary>
    function &On(const AName: string; const AProc: TNotifyProc): TFluentPart<T>; overload;
    function &On(const AName: string; const AProc: TKeyEventProc): TFluentPart<T>; overload;
    function &On(const AName: string; const AProc: TKeyPressProc): TFluentPart<T>; overload;
    function &On(const AName: string; const AProc: TMouseProc): TFluentPart<T>; overload;
    function &On(const AName: string; const AProc: TMouseMoveProc): TFluentPart<T>; overload;
    function &On(const AName: string; const AProc: TIndexProc): TFluentPart<T>; overload;
    function &On(const AName: string; const AProc: TD2DPaintProc): TFluentPart<T>; overload;
    function &On(const AName: string; const AProc: TEventArgsProc): TFluentPart<T>; overload;
    /// <summary>Keeps it in a variable and continues chaining.</summary>
    function Keep(out AVariable: T): TFluentPart<T>;
    /// <summary>Passes the typed component to a lambda.</summary>
    function Apply(const AProc: TProc<T>): TFluentPart<T>;
    /// <summary>Converts to the component where the type is fixed.</summary>
    class operator Implicit(const AValue: TFluentPart<T>): T;
    /// <summary>The wrapped component.</summary>
    property Part: T read FPart;
  end;

  /// <summary>Entry point of the fluent chaining.</summary>
  TUI = record
    /// <summary>Creates, puts on <c>AParent</c> and wraps. The owner is also <c>AParent</c> (same as
/// <c>AddControl</c>).</summary>
    /// <param name="AParent">Parent and owner.</param>
    /// <param name="AName">Control name. Empty means unnamed.</param>
    class function Add<T: TControl>(AParent: TWinControl; const AName: string = ''): TFluent<T>; static;
    /// <summary>Creates and wraps a component not visible on screen:
/// <c>TUI.New&lt;TTimer&gt;(Self).Prop('Interval', 500)</c>.</summary>
    /// <param name="AOwner">Owner.</param>
    /// <param name="AName">Component name. Empty means unnamed.</param>
    class function New<T: TComponent>(AOwner: TComponent; const AName: string = ''): TFluentPart<T>; static;
    /// <summary>Creates a form without a form file. <c>Show</c> or <c>ShowModal</c> makes it visible.</summary>
    /// <param name="ACaption">Title.</param>
    /// <param name="AWidth">Client width - 96 DPI logical value.</param>
    /// <param name="AHeight">Client height - 96 DPI logical value.</param>
    /// <param name="AOwner">Owner. If nil the caller frees it.</param>
    class function Form(const ACaption: string; AWidth, AHeight: Integer; AOwner: TComponent = nil): TFluent<TForm>; static;
    /// <summary>Creates the app's main form without a form file. The first form created becomes the main form. Then
/// <c>Application.Run</c>.</summary>
    class function MainForm(const ACaption: string; AWidth, AHeight: Integer): TFluent<TForm>; static;
    /// <summary>Wraps an existing control: <c>TUI.Wrap&lt;TButton&gt;(Button1)</c>.</summary>
    class function Wrap<T: TControl>(AControl: T): TFluent<T>; static;
  end;

  /// <summary>Internal - called by <see cref="TFluent{T}"/>. Do not use directly.</summary>
  TFluentCore = record
    class function CreateChild(AClass: TControlClass; AParent: TWinControl; const AName: string): TControl; static;
    class function AsParent(AControl: TControl): TWinControl; static;
    class procedure SetText(AControl: TControl; const AValue: string); static;
    class procedure SetHint(AControl: TControl; const AValue: string); static;
    class procedure SetAlign(AControl: TControl; AValue: TAlign); static;
    class procedure SetBounds(AControl: TControl; AX, AY, AW, AH: Integer); static;
    class procedure SetSize(AControl: TControl; AW, AH: Integer); static;
    class procedure SetMargins(AControl: TControl; ALeft, ATop, ARight, ABottom: Integer); static;
    class procedure SetOnClick(AControl: TControl; const AEvent: TNotifyEvent); static;
    class procedure SetOnDblClick(AControl: TControl; const AEvent: TNotifyEvent); static;
    class procedure SetFormSize(AForm: TForm; const ACaption: string; AWidth, AHeight: Integer); static;
    class procedure WrongType(AComponent: TComponent; const AName: string); static;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.TypInfo,
  System.Lang,
  Vcl.Graphics,
  Vcl.Controls;
{$ENDREGION}

type
  { TControl 의 protected Text·OnClick·OnDblClick 에 닿는다. }
  TFluentControlAccess = class(TControl);

{ 96DPI 논리값을 컨트롤의 DPI 로. }
function ScaleFor(AControl: TControl; AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, AControl.CurrentPPI, 96);
end;

{$REGION 'properties and events by name'}

type
  { a lambda behind any event: a piece of code made for the event's signature }
  TArgsAdapter = class(TComponent)
  public
    Proc: TEventArgsProc;
    Code: TMethodImplementation;
    Running: Integer;
    destructor Destroy; override;
    procedure Call(const AArgs: TArray<TValue>);
  end;

var
  { of adapters freed while their code was on the stack }
  LateCode: TArray<TMethodImplementation>;

destructor TArgsAdapter.Destroy;
begin
  if Running > 0 then
    LateCode := LateCode + [Code]
  else
    Code.Free;
  inherited;
end;

procedure TArgsAdapter.Call(const AArgs: TArray<TValue>);
begin
  var LProc := Proc;
  LProc(AArgs);
end;

procedure Refuse(const AText, AName: string);
begin
  raise EPropertyError.CreateFmt(AText, [AName]);
end;

{ the object that has the last name of the path, and that property; nil when there is none and AMust is off }
function FindProperty(AObject: TObject; const APath: string; AMust: Boolean; out AHolder: TObject): TRttiProperty;
begin
  Result := nil;
  AHolder := AObject;
  var LContext := TRttiContext.Create;
  var LNames := APath.Split(['.']);
  for var I := 0 to High(LNames) do
  begin
    Result := LContext.GetType(AHolder.ClassType).GetProperty(LNames[I]);
    if Result = nil then
    begin
      if AMust then
        Refuse(SLangDef('fluent.noproperty', '없는 프로퍼티입니다: %s'), AHolder.ClassName + '.' + LNames[I]);
      Exit;
    end;
    if I < High(LNames) then
    begin
      var LNext: TObject := nil;
      if Result.IsReadable and (Result.PropertyType.TypeKind = tkClass) then
        LNext := Result.GetValue(AHolder).AsObject;
      if LNext = nil then
      begin
        if AMust then
          Refuse(SLangDef('fluent.noobject', '안에 객체가 없는 프로퍼티입니다: %s'), AHolder.ClassName + '.' + LNames[I]);
        Exit(nil);
      end;
      AHolder := LNext;
    end;
  end;
end;

{ AValue as AType takes it; False when it does not fit }
function Fitting(const AValue: TValue; AType: PTypeInfo; out AFit: TValue): Boolean;
begin
  if AValue.TypeInfo = AType then
  begin
    AFit := AValue;
    Exit(True);
  end;
  if AValue.Kind in [tkUString, tkLString, tkAString, tkSString, tkWString] then
  begin
    var LText := AValue.AsString;
    case AType^.Kind of
      tkEnumeration, tkBool:
        begin
          var LOrdinal := GetEnumValue(AType, LText);
          Result := LOrdinal >= 0;
          if Result then
            AFit := TValue.FromOrdinal(AType, LOrdinal);
          Exit;
        end;
      tkSet:
        try
          var LSet := StringToSet(AType, LText);
          TValue.Make(@LSet, AType, AFit);
          Exit(True);
        except
          on EPropertyError do
            Exit(False);
        end;
      tkInteger:
        begin
          var LColor: TColor;
          Result := (AType = TypeInfo(TColor)) and TryStringToColor(LText, LColor);
          if Result then
            AFit := TValue.FromOrdinal(AType, LColor)
          else
          begin
            { crHandPoint and the like }
            var LFind := FindIdentToInt(AType);
            var LNumber: LongInt;
            Result := Assigned(LFind) and LFind(LText, LNumber);
            if Result then
              AFit := TValue.FromOrdinal(AType, LNumber);
          end;
          Exit;
        end;
      tkInt64, tkQWord, tkFloat:
        Exit(False);
      tkChar, tkWChar:
        begin
          Result := Length(LText) = 1;
          if Result then
            AFit := TValue.FromOrdinal(AType, Ord(LText[1]));
          Exit;
        end;
    end;
  end;
  { a number that is no whole one, or too large, does not become an Integer }
  if (AType^.Kind = tkInteger) and (AValue.Kind in [tkInteger, tkInt64, tkQWord]) then
  begin
    var LData := GetTypeData(AType);
    var LWide := AValue.AsInt64;
    Result := if LData^.OrdType = otULong then (LWide >= 0) and (LWide <= High(Cardinal))
      else (LWide >= LData^.MinValue) and (LWide <= LData^.MaxValue);
    if Result then
      AFit := TValue.FromOrdinal(AType, LWide);
    Exit;
  end;
  Result := (AType^.Kind <> tkInteger) and (AType^.Kind <> tkEnumeration) and AValue.TryCast(AType, AFit);
end;

{ ACheckOnly: refuses what does not fit and changes nothing }
procedure PutProperty(AObject: TObject; const AName: string; const AValue: TValue; ACheckOnly: Boolean = False);
begin
  var LHolder: TObject;
  var LProp := FindProperty(AObject, AName, True, LHolder);
  if (LProp.PropertyType.TypeKind = tkClass) and (AValue.Kind in [tkUString, tkLString, tkAString, tkSString, tkWString]) then
  begin
    var LList := LProp.GetValue(LHolder).AsObject;
    if LList is TStrings then
    begin
      if ACheckOnly then
        Exit;
      TStrings(LList).Text := AValue.AsString;
      Exit;
    end;
    { a list of items that takes a list of texts (TListBox.Items) }
    if LList is TCollection then
    begin
      var LTexts := autofree TStringList.Create;
      LTexts.Text := AValue.AsString;
      if ACheckOnly then
        Exit;
      try
        TCollection(LList).Assign(LTexts);
        Exit;
      except
        on EConvertError do
          { it does not: refused below };
      end;
    end;
  end;
  if not LProp.IsWritable then
    Refuse(SLangDef('fluent.readonly', '읽기 전용 프로퍼티입니다: %s'), LHolder.ClassName + '.' + LProp.Name);
  var LFit: TValue;
  if not Fitting(AValue, LProp.PropertyType.Handle, LFit) then
    Refuse(SLangDef('fluent.wrongvalue', '값이 프로퍼티의 타입에 맞지 않습니다: %s'), LHolder.ClassName + '.' + LProp.Name + ' (' +
      LProp.PropertyType.Name + ') = ' + AValue.ToString);
  if not ACheckOnly then
    LProp.SetValue(LHolder, LFit);
end;

procedure PutJson(AObject: TObject; AJson: TJsonObject; ACheckOnly: Boolean); forward;

procedure NoJson;
begin
  raise EArgumentException.Create(SLangDef('fluent.nojson', 'JSON 객체여야 합니다'));
end;

{ a set (["akLeft", "akTop"]), a list of texts, the items of a collection }
procedure PutArray(AObject: TObject; const AName: string; AJson: TJsonArray; ACheckOnly: Boolean);
begin
  var LHolder: TObject;
  var LProp := FindProperty(AObject, AName, True, LHolder);
  var LAreTexts := True;
  var LAreObjects := AJson.Count > 0;
  for var I := 0 to AJson.Count - 1 do
  begin
    LAreTexts := LAreTexts and (AJson.Types[I] = jdtString);
    LAreObjects := LAreObjects and (AJson.Types[I] = jdtObject);
  end;
  var LList: TObject := nil;
  if LProp.IsReadable and (LProp.PropertyType.TypeKind = tkClass) then
    LList := LProp.GetValue(LHolder).AsObject;

  if (LList is TCollection) and (LAreObjects or (AJson.Count = 0)) then
  begin
    if ACheckOnly then
      Exit;
    var LItems := TCollection(LList);
    LItems.BeginUpdate;
    try
      LItems.Clear;
      for var I := 0 to AJson.Count - 1 do
        PutJson(LItems.Add, AJson.O[I], False);
    finally
      LItems.EndUpdate;
    end;
    Exit;
  end;

  if LAreTexts and ((LProp.PropertyType.TypeKind = tkSet) or (LList is TStrings) or (LList is TCollection)) then
  begin
    var LText := '';
    for var I := 0 to AJson.Count - 1 do
      if LProp.PropertyType.TypeKind = tkSet then
        LText := LText + (if I = 0 then '' else ',') + AJson.S[I]
      else
        LText := LText + AJson.S[I] + sLineBreak;
    if LProp.PropertyType.TypeKind = tkSet then
      LText := '[' + LText + ']';
    PutProperty(AObject, AName, LText, ACheckOnly);
    Exit;
  end;
  Refuse(SLangDef('fluent.wrongvalue', '값이 프로퍼티의 타입에 맞지 않습니다: %s'), LHolder.ClassName + '.' + LProp.Name + ' (' +
    LProp.PropertyType.Name + ') = ' + AJson.ToJSON(True));
end;

procedure PutJson(AObject: TObject; AJson: TJsonObject; ACheckOnly: Boolean);
begin
  for var I := 0 to AJson.Count - 1 do
  begin
    var LName := AJson.Names[I];
    var LItem := AJson.Items[I];
    case LItem^.Typ of
      jdtObject:
        begin
          var LHolder: TObject;
          var LProp := FindProperty(AObject, LName, True, LHolder);
          var LInner: TObject := nil;
          if LProp.IsReadable and (LProp.PropertyType.TypeKind = tkClass) then
            LInner := LProp.GetValue(LHolder).AsObject;
          if LInner = nil then
            Refuse(SLangDef('fluent.noobject', '안에 객체가 없는 프로퍼티입니다: %s'), LHolder.ClassName + '.' + LProp.Name);
          PutJson(LInner, LItem^.ObjectValue, ACheckOnly);
        end;
      jdtArray: PutArray(AObject, LName, LItem^.ArrayValue, ACheckOnly);
      jdtString: PutProperty(AObject, LName, LItem^.Value, ACheckOnly);
      jdtInt: PutProperty(AObject, LName, LItem^.IntValue, ACheckOnly);
      jdtLong: PutProperty(AObject, LName, LItem^.LongValue, ACheckOnly);
      jdtULong: PutProperty(AObject, LName, LItem^.ULongValue, ACheckOnly);
      jdtFloat: PutProperty(AObject, LName, LItem^.FloatValue, ACheckOnly);
      jdtBool: PutProperty(AObject, LName, LItem^.BoolValue, ACheckOnly);
    else
      Refuse(SLangDef('fluent.wrongvalue', '값이 프로퍼티의 타입에 맞지 않습니다: %s'), AObject.ClassName + '.' + LName + ' = null');
    end;
  end;
end;

function TakeProperty(AObject: TObject; const AName: string): TValue;
begin
  var LHolder: TObject;
  var LProp := FindProperty(AObject, AName, True, LHolder);
  if not LProp.IsReadable then
    Refuse(SLangDef('fluent.writeonly', '읽을 수 없는 프로퍼티입니다: %s'), LHolder.ClassName + '.' + LProp.Name);
  Result := LProp.GetValue(LHolder);
end;

procedure PutProperties(AObject: TObject; const APairs: array of const);
begin
  if Odd(Length(APairs)) then
    raise EArgumentException.Create(SLangDef('fluent.pairs', '이름과 값을 짝으로 적어야 합니다'));
  var I := 0;
  while I < High(APairs) do
  begin
    PutProperty(AObject, TValue.FromVarRec(APairs[I]).AsString, TValue.FromVarRec(APairs[I + 1]));
    Inc(I, 2);
  end;
end;

{ ---- to JSON: what PutJson takes back ---- }

procedure TakeJson(AObject: TObject; AInto: TJsonObject; const ASkip: string); forward;

{ False: JSON has no way to write it, or PutJson none to take it back }
function TakeInto(AHolder: TObject; AProp: TRttiProperty; const AKey: string; AInto: TJsonObject): Boolean;
begin
  Result := True;
  var LType := AProp.PropertyType.Handle;
  var LValue := AProp.GetValue(AHolder);
  case LType^.Kind of
    tkUString, tkLString, tkAString, tkSString, tkWString, tkChar, tkWChar:
      AInto.S[AKey] := LValue.ToString;
    tkBool:
      AInto.B[AKey] := LValue.AsOrdinal <> 0;
    tkEnumeration:
      if LType = TypeInfo(Boolean) then
        AInto.B[AKey] := LValue.AsBoolean
      else
        AInto.S[AKey] := GetEnumName(LType, LValue.AsOrdinal);
    tkInteger:
      begin
        var LText: string;
        var LNumber := LValue.AsOrdinal;
        var LFind := FindIntToIdent(LType);
        if (LType = TypeInfo(TColor)) and ColorToIdent(LNumber, LText) then
          AInto.S[AKey] := LText
        else if (LType <> TypeInfo(TColor)) and Assigned(LFind) and LFind(LNumber, LText) then
          AInto.S[AKey] := LText
        else
          AInto.L[AKey] := LNumber;
      end;
    tkInt64:
      AInto.L[AKey] := LValue.AsInt64;
    tkQWord:
      AInto.U[AKey] := LValue.AsUInt64;
    tkFloat:
      AInto.F[AKey] := LValue.AsExtended;
    tkSet:
      begin
        var LList := AInto.A[AKey];
        var LText := SetToString(LType, LValue.GetReferenceToRawData, False);
        if LText <> '' then
          for var LOne in LText.Split([',']) do
            LList.Add(LOne);
      end;
    tkClass:
      begin
        var LInner := LValue.AsObject;
        if LInner is TStrings then
        begin
          var LList := AInto.A[AKey];
          for var I := 0 to TStrings(LInner).Count - 1 do
            LList.Add(TStrings(LInner)[I]);
        end
        else if LInner is TCollection then
        begin
          var LList := AInto.A[AKey];
          for var I := 0 to TCollection(LInner).Count - 1 do
            TakeJson(TCollection(LInner).Items[I], LList.AddObject, '');
        end
        else if (LInner is TPersistent) and not (LInner is TComponent) then
          TakeJson(LInner, AInto.O[AKey], '')
        else
          Result := False;
      end;
  else
    Result := False;
  end;
end;

procedure TakeJson(AObject: TObject; AInto: TJsonObject; const ASkip: string);
begin
  var LContext := TRttiContext.Create;
  for var LProp in LContext.GetType(AObject.ClassType).GetProperties do
  begin
    if (LProp.Visibility <> mvPublished) or not LProp.IsReadable or AInto.Contains(LProp.Name) or SameText(LProp.Name, ASkip) then
      Continue;
    { ShowHint while ParentShowHint is on, a colour from the style: what a form file leaves out too. Setting it would
      make it the control's own }
    var LInfo := GetPropInfo(AObject, LProp.Name);
    if (LInfo <> nil) and not IsStoredProp(AObject, LInfo) then
      Continue;
    { a read-only one is of use only for what is inside it }
    if LProp.IsWritable or (LProp.PropertyType.TypeKind = tkClass) then
      TakeInto(AObject, LProp, LProp.Name, AInto);
  end;
end;

{ the event called AName }
function FindEvent(AObject: TObject; const AName: string; out AHolder: TObject): TRttiProperty;
begin
  Result := FindProperty(AObject, AName, True, AHolder);
  if (Result.PropertyType.TypeKind <> tkMethod) or not Result.IsWritable then
    Refuse(SLangDef('fluent.noevent', '이벤트가 아닙니다: %s'), AHolder.ClassName + '.' + Result.Name);
end;

procedure PutMethod(AHolder: TObject; AProp: TRttiProperty; const AMethod: TMethod);
begin
  var LMethod := AMethod;
  var LValue: TValue;
  TValue.Make(@LMethod, AProp.PropertyType.Handle, LValue);
  AProp.SetValue(AHolder, LValue);
end;

{ the same parameters, whatever the types of the events are called }
function SameSignature(AOne, ATwo: TRttiType): Boolean;
begin
  if AOne.Handle = ATwo.Handle then
    Exit(True);
  var LOne := TRttiInvokableType(AOne).GetParameters;
  var LTwo := TRttiInvokableType(ATwo).GetParameters;
  Result := (Length(LOne) = Length(LTwo)) and (TRttiInvokableType(AOne).ReturnType = nil) and
    (TRttiInvokableType(ATwo).ReturnType = nil);
  for var I := 0 to High(LOne) do
    Result := Result and Assigned(LOne[I].ParamType) and Assigned(LTwo[I].ParamType) and
      (LOne[I].ParamType.Handle = LTwo[I].ParamType.Handle) and
      (LOne[I].Flags * [pfVar, pfOut] = LTwo[I].Flags * [pfVar, pfOut]);
end;

{ AType: what MapEvent made AMethod of }
procedure CheckEvent(AObject: TObject; const AName: string; AType: PTypeInfo);
begin
  var LHolder: TObject;
  var LProp := FindEvent(AObject, AName, LHolder);
  var LContext := TRttiContext.Create;
  if not SameSignature(LProp.PropertyType, LContext.GetType(AType)) then
    Refuse(SLangDef('fluent.wronglambda', '람다의 인자가 이벤트와 다릅니다: %s'), LHolder.ClassName + '.' + LProp.Name + ' (' +
      LProp.PropertyType.Name + ')');
end;

procedure PutEvent(AObject: TObject; const AName: string; const AMethod: TMethod);
begin
  var LHolder: TObject;
  var LProp := FindEvent(AObject, AName, LHolder);
  PutMethod(LHolder, LProp, AMethod);
end;

{ AAdapter: a parameter, so that the code made here keeps it }
function CodeFor(AAdapter: TArgsAdapter; AType: TRttiInvokableType): TMethodImplementation;
begin
  Result := AType.CreateImplementation(nil,
    procedure(AUserData: Pointer; const AArgs: TArray<TValue>; out AResult: TValue)
    begin
      { the first is the method's own Self }
      var LArgs := Copy(AArgs, 1, MaxInt);
      Inc(AAdapter.Running);
      try
        AAdapter.Call(LArgs);
      finally
        Dec(AAdapter.Running);
      end;
      for var I := 0 to High(LArgs) do
        AArgs[I + 1] := LArgs[I];
    end);
end;

{$ENDREGION}

{$REGION 'TComponentAccess'}

function TComponentAccess.SetProperty(const AName: string; const AValue: TValue): TComponent;
begin
  PutProperty(Self, AName, AValue);
  Result := Self;
end;

function TComponentAccess.SetProperty<V>(const AName: string; const AValue: V): TComponent;
begin
  Result := SetProperty(AName, TValue.From<V>(AValue));
end;

function TComponentAccess.SetProperties(const APairs: array of const): TComponent;
begin
  PutProperties(Self, APairs);
  Result := Self;
end;

function TComponentAccess.SetProperties(AJson: TJsonObject): TComponent;
begin
  if AJson = nil then
    NoJson;
  PutJson(Self, AJson, True);
  PutJson(Self, AJson, False);
  Result := Self;
end;

function TComponentAccess.SetProperties(const AJson: string): TComponent;
begin
  var LParsed: TJsonBaseObject := nil;
  try
    try
      LParsed := TJsonBaseObject.Parse(AJson);
    except
      on EJsonParserException do
        NoJson;
    end;
    if not (LParsed is TJsonObject) then
      NoJson;
    Result := SetProperties(TJsonObject(LParsed));
  finally
    LParsed.Free;
  end;
end;

function TComponentAccess.GetProperty(const AName: string): TValue;
begin
  Result := TakeProperty(Self, AName);
end;

function TComponentAccess.GetProperty<V>(const AName: string): V;
begin
  if not GetProperty(AName).TryAsType<V>(Result) then
    TFluentCore.WrongType(Self, AName);
end;

function TComponentAccess.GetProperties(AInto: TJsonObject): TComponent;
begin
  TakeJson(Self, AInto, 'Name');
  Result := Self;
end;

function TComponentAccess.GetProperties: string;
begin
  var LJson := autofree TJsonObject.Create;
  GetProperties(LJson);
  Result := LJson.ToJSON(True);
end;

function TComponentAccess.GetProperties(const ANames: array of string): string;
begin
  var LJson := autofree TJsonObject.Create;
  for var I := 0 to High(ANames) do
  begin
    var LHolder: TObject;
    var LProp := FindProperty(Self, ANames[I], True, LHolder);
    if not LProp.IsReadable then
      Refuse(SLangDef('fluent.writeonly', '읽을 수 없는 프로퍼티입니다: %s'), LHolder.ClassName + '.' + LProp.Name);
    if not TakeInto(LHolder, LProp, ANames[I], LJson) then
      Refuse(SLangDef('fluent.notjson', 'JSON 으로 적을 수 없는 프로퍼티입니다: %s'), LHolder.ClassName + '.' + LProp.Name);
  end;
  Result := LJson.ToJSON(True);
end;

function TComponentAccess.HasProperty(const AName: string): Boolean;
begin
  var LHolder: TObject;
  Result := Assigned(FindProperty(Self, AName, False, LHolder));
end;

function TComponentAccess.SetEvent(const AName: string; const AProc: TNotifyProc): TComponent;
begin
  CheckEvent(Self, AName, TypeInfo(TNotifyEvent));
  var LEvent := MapEvent(Self, AProc);
  PutEvent(Self, AName, TMethod(LEvent));
  Result := Self;
end;

function TComponentAccess.SetEvent(const AName: string; const AProc: TKeyEventProc): TComponent;
begin
  CheckEvent(Self, AName, TypeInfo(TKeyEvent));
  var LEvent := MapEvent(Self, AProc);
  PutEvent(Self, AName, TMethod(LEvent));
  Result := Self;
end;

function TComponentAccess.SetEvent(const AName: string; const AProc: TKeyPressProc): TComponent;
begin
  CheckEvent(Self, AName, TypeInfo(TKeyPressEvent));
  var LEvent := MapEvent(Self, AProc);
  PutEvent(Self, AName, TMethod(LEvent));
  Result := Self;
end;

function TComponentAccess.SetEvent(const AName: string; const AProc: TMouseProc): TComponent;
begin
  CheckEvent(Self, AName, TypeInfo(TMouseEvent));
  var LEvent := MapEvent(Self, AProc);
  PutEvent(Self, AName, TMethod(LEvent));
  Result := Self;
end;

function TComponentAccess.SetEvent(const AName: string; const AProc: TMouseMoveProc): TComponent;
begin
  CheckEvent(Self, AName, TypeInfo(TMouseMoveEvent));
  var LEvent := MapEvent(Self, AProc);
  PutEvent(Self, AName, TMethod(LEvent));
  Result := Self;
end;

function TComponentAccess.SetEvent(const AName: string; const AProc: TIndexProc): TComponent;
begin
  CheckEvent(Self, AName, TypeInfo(TIndexEvent));
  var LEvent := MapEvent(Self, AProc);
  PutEvent(Self, AName, TMethod(LEvent));
  Result := Self;
end;

function TComponentAccess.SetEvent(const AName: string; const AProc: TD2DPaintProc): TComponent;
begin
  CheckEvent(Self, AName, TypeInfo(TD2DPaintEvent));
  var LEvent := MapEvent(Self, AProc);
  PutEvent(Self, AName, TMethod(LEvent));
  Result := Self;
end;

function TComponentAccess.SetEvent(const AName: string; const AProc: TEventArgsProc): TComponent;
begin
  Result := Self;
  if not Assigned(AProc) then
    Exit(ClearEvent(AName));
  var LHolder: TObject;
  var LProp := FindEvent(Self, AName, LHolder);
  var LAdapter := TArgsAdapter.Create(Self);
  try
    LAdapter.Proc := AProc;
    LAdapter.Code := CodeFor(LAdapter, TRttiInvokableType(LProp.PropertyType));
  except
    LAdapter.Free;
    raise;
  end;
  var LMethod: TMethod;
  LMethod.Code := LAdapter.Code.CodeAddress;
  LMethod.Data := LAdapter;
  PutMethod(LHolder, LProp, LMethod);
end;

function TComponentAccess.ClearEvent(const AName: string): TComponent;
begin
  PutEvent(Self, AName, Default(TMethod));
  Result := Self;
end;

{$ENDREGION}

{$REGION 'TFluentCore'}

class procedure TFluentCore.WrongType(AComponent: TComponent; const AName: string);
begin
  Refuse(SLangDef('fluent.wrongread', '프로퍼티를 그 타입으로 읽을 수 없습니다: %s'), AComponent.ClassName + '.' + AName);
end;

class procedure TFluentCore.SetFormSize(AForm: TForm; const ACaption: string; AWidth, AHeight: Integer);
begin
  AForm.Caption := ACaption;
  AForm.ClientWidth := ScaleFor(AForm, AWidth);
  AForm.ClientHeight := ScaleFor(AForm, AHeight);
end;

class function TFluentCore.CreateChild(AClass: TControlClass; AParent: TWinControl;
  const AName: string): TControl;
begin
  Result := AClass.Create(AParent);
  try
    if AName <> '' then
    begin
      { 이름 충돌은 화면에 붙기 전에 드러나는 편이 낫다 — Parent 보다 먼저 건다. }
      Result.Name := AName;
    end;

    Result.Parent := AParent;
    { 주의: VCL 이 이름을 캡션에 베껴 넣는다 — 이름과 같은 캡션만 지운다. }
    ApplyDisplayText(Result, '');
  except
    Result.Free;
    raise;
  end;
end;

class function TFluentCore.AsParent(AControl: TControl): TWinControl;
begin
  Result := AControl as TWinControl;
end;

class procedure TFluentCore.SetText(AControl: TControl; const AValue: string);
begin
  if (AControl is TCustomControl) or (AControl is TGraphicControl) then
  begin
    ApplyDisplayText(AControl, AValue);
    Exit;
  end;

  TFluentControlAccess(AControl).Text := AValue;
end;

class procedure TFluentCore.SetHint(AControl: TControl; const AValue: string);
begin
  AControl.Hint := AValue;
  AControl.ShowHint := AValue <> '';
end;

class procedure TFluentCore.SetAlign(AControl: TControl; AValue: TAlign);
begin
  var LParent := AControl.Parent;
  if Assigned(LParent) and (AControl.Align <> AValue) then
  begin
    { 같은 정렬의 형제 너머로 — 부모의 크기 밖이면 어느 형제보다도 뒤(안쪽)다. }
    case AValue of
      alTop:
        AControl.Top := LParent.ClientHeight + AControl.Height;
      alBottom:
        AControl.Top := -AControl.Height - LParent.ClientHeight;
      alLeft:
        AControl.Left := LParent.ClientWidth + AControl.Width;
      alRight:
        AControl.Left := -AControl.Width - LParent.ClientWidth;
    end;
  end;

  AControl.Align := AValue;
end;

class procedure TFluentCore.SetBounds(AControl: TControl; AX, AY, AW, AH: Integer);
begin
  AControl.SetBounds(ScaleFor(AControl, AX), ScaleFor(AControl, AY), ScaleFor(AControl, AW),
    ScaleFor(AControl, AH));
end;

class procedure TFluentCore.SetSize(AControl: TControl; AW, AH: Integer);
begin
  AControl.SetBounds(AControl.Left, AControl.Top, ScaleFor(AControl, AW), ScaleFor(AControl, AH));
end;

class procedure TFluentCore.SetMargins(AControl: TControl; ALeft, ATop, ARight, ABottom: Integer);
begin
  AControl.Margins.SetBounds(ScaleFor(AControl, ALeft), ScaleFor(AControl, ATop), ScaleFor(AControl, ARight),
    ScaleFor(AControl, ABottom));
  AControl.AlignWithMargins := True;
end;

{ 가장 아래 클래스가 선언한 그 이름의 TNotifyEvent 프로퍼티에 건다. 찾았으면 True.
  주의: SC 컨트롤 여럿(TButton·TLabel·체크 컨트롤 …)이 OnClick·OnDblClick 을 <자기 필드>로 다시 선언한다 —
    TControl 의 필드에 걸면 컴파일도 되고 예외도 없는데 눌러도 아무 일이 없다. }
function SetDeclaredEvent(AControl: TControl; const AName: string; const AEvent: TNotifyEvent): Boolean;
begin
  var LContext := TRttiContext.Create;
  var LProp := LContext.GetType(AControl.ClassType).GetProperty(AName);
  Result := Assigned(LProp) and LProp.IsWritable and (LProp.PropertyType.Handle = TypeInfo(TNotifyEvent));
  if Result then
  begin
    LProp.SetValue(AControl, TValue.From<TNotifyEvent>(AEvent));
  end;
end;

class procedure TFluentCore.SetOnClick(AControl: TControl; const AEvent: TNotifyEvent);
begin
  if not SetDeclaredEvent(AControl, 'OnClick', AEvent) then
  begin
    TFluentControlAccess(AControl).OnClick := AEvent;
  end;
end;

class procedure TFluentCore.SetOnDblClick(AControl: TControl; const AEvent: TNotifyEvent);
begin
  if not SetDeclaredEvent(AControl, 'OnDblClick', AEvent) then
  begin
    TFluentControlAccess(AControl).OnDblClick := AEvent;
  end;
end;

{$ENDREGION}

{$REGION 'TFluent<T>'}

function TFluent<T>.Name(const AValue: string): TFluent<T>;
begin
  FControl.Name := AValue;
  Result := Self;
end;

function TFluent<T>.Text(const AValue: string): TFluent<T>;
begin
  TFluentCore.SetText(FControl, AValue);
  Result := Self;
end;

function TFluent<T>.Hint(const AValue: string): TFluent<T>;
begin
  TFluentCore.SetHint(FControl, AValue);
  Result := Self;
end;

function TFluent<T>.Align(AValue: TAlign): TFluent<T>;
begin
  TFluentCore.SetAlign(FControl, AValue);
  Result := Self;
end;

function TFluent<T>.Bounds(AX, AY, AW, AH: Integer): TFluent<T>;
begin
  TFluentCore.SetBounds(FControl, AX, AY, AW, AH);
  Result := Self;
end;

function TFluent<T>.Size(AW, AH: Integer): TFluent<T>;
begin
  TFluentCore.SetSize(FControl, AW, AH);
  Result := Self;
end;

function TFluent<T>.Margins(ALeft, ATop, ARight, ABottom: Integer): TFluent<T>;
begin
  TFluentCore.SetMargins(FControl, ALeft, ATop, ARight, ABottom);
  Result := Self;
end;

function TFluent<T>.Enabled(AValue: Boolean): TFluent<T>;
begin
  FControl.Enabled := AValue;
  Result := Self;
end;

function TFluent<T>.Visible(AValue: Boolean): TFluent<T>;
begin
  FControl.Visible := AValue;
  Result := Self;
end;

function TFluent<T>.OnClick(const AProc: TNotifyProc): TFluent<T>;
begin
  TFluentCore.SetOnClick(FControl, MapEvent(FControl, AProc));
  Result := Self;
end;

function TFluent<T>.OnClick(const AEvent: TNotifyEvent): TFluent<T>;
begin
  TFluentCore.SetOnClick(FControl, AEvent);
  Result := Self;
end;

function TFluent<T>.OnDblClick(const AProc: TNotifyProc): TFluent<T>;
begin
  TFluentCore.SetOnDblClick(FControl, MapEvent(FControl, AProc));
  Result := Self;
end;

function TFluent<T>.OnDblClick(const AEvent: TNotifyEvent): TFluent<T>;
begin
  TFluentCore.SetOnDblClick(FControl, AEvent);
  Result := Self;
end;

function TFluent<T>.Prop(const AName: string; const AValue: TValue): TFluent<T>;
begin
  FControl.SetProperty(AName, AValue);
  Result := Self;
end;

function TFluent<T>.Prop<V>(const AName: string; const AValue: V): TFluent<T>;
begin
  FControl.SetProperty(AName, TValue.From<V>(AValue));
  Result := Self;
end;

function TFluent<T>.Props(const APairs: array of const): TFluent<T>;
begin
  FControl.SetProperties(APairs);
  Result := Self;
end;

function TFluent<T>.Props(const AJson: string): TFluent<T>;
begin
  FControl.SetProperties(AJson);
  Result := Self;
end;

function TFluent<T>.Keep(out AVariable: T): TFluent<T>;
begin
  AVariable := FControl;
  Result := Self;
end;

function TFluent<T>.&On(const AName: string; const AProc: TNotifyProc): TFluent<T>;
begin
  FControl.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluent<T>.&On(const AName: string; const AProc: TKeyEventProc): TFluent<T>;
begin
  FControl.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluent<T>.&On(const AName: string; const AProc: TKeyPressProc): TFluent<T>;
begin
  FControl.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluent<T>.&On(const AName: string; const AProc: TMouseProc): TFluent<T>;
begin
  FControl.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluent<T>.&On(const AName: string; const AProc: TMouseMoveProc): TFluent<T>;
begin
  FControl.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluent<T>.&On(const AName: string; const AProc: TIndexProc): TFluent<T>;
begin
  FControl.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluent<T>.&On(const AName: string; const AProc: TD2DPaintProc): TFluent<T>;
begin
  FControl.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluent<T>.&On(const AName: string; const AProc: TEventArgsProc): TFluent<T>;
begin
  FControl.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluent<T>.OnKeyDown(const AProc: TKeyEventProc): TFluent<T>;
begin
  FControl.SetEvent('OnKeyDown', AProc);
  Result := Self;
end;

function TFluent<T>.OnKeyUp(const AProc: TKeyEventProc): TFluent<T>;
begin
  FControl.SetEvent('OnKeyUp', AProc);
  Result := Self;
end;

function TFluent<T>.OnKeyPress(const AProc: TKeyPressProc): TFluent<T>;
begin
  FControl.SetEvent('OnKeyPress', AProc);
  Result := Self;
end;

function TFluent<T>.OnMouseDown(const AProc: TMouseProc): TFluent<T>;
begin
  FControl.SetEvent('OnMouseDown', AProc);
  Result := Self;
end;

function TFluent<T>.OnMouseUp(const AProc: TMouseProc): TFluent<T>;
begin
  FControl.SetEvent('OnMouseUp', AProc);
  Result := Self;
end;

function TFluent<T>.OnMouseMove(const AProc: TMouseMoveProc): TFluent<T>;
begin
  FControl.SetEvent('OnMouseMove', AProc);
  Result := Self;
end;

function TFluent<T>.OnEnter(const AProc: TNotifyProc): TFluent<T>;
begin
  FControl.SetEvent('OnEnter', AProc);
  Result := Self;
end;

function TFluent<T>.OnExit(const AProc: TNotifyProc): TFluent<T>;
begin
  FControl.SetEvent('OnExit', AProc);
  Result := Self;
end;

function TFluent<T>.OnChange(const AProc: TNotifyProc): TFluent<T>;
begin
  FControl.SetEvent('OnChange', AProc);
  Result := Self;
end;

function TFluent<T>.Apply(const AProc: TProc<T>): TFluent<T>;
begin
  AProc(FControl);
  Result := Self;
end;

function TFluent<T>.Add<C>(const AName: string): TFluent<C>;
begin
  Result := TUI.Add<C>(TFluentCore.AsParent(FControl), AName);
end;

function TFluent<T>.Add<C>(const AConfigure: TProc<C>): TFluent<T>;
begin
  AConfigure(TUI.Add<C>(TFluentCore.AsParent(FControl)).Control);
  Result := Self;
end;

function TFluent<T>.Add<C>(const AName: string; const AConfigure: TProc<C>): TFluent<T>;
begin
  AConfigure(TUI.Add<C>(TFluentCore.AsParent(FControl), AName).Control);
  Result := Self;
end;

class operator TFluent<T>.Implicit(const AValue: TFluent<T>): T;
begin
  Result := AValue.FControl;
end;

{$ENDREGION}

{$REGION 'TFluentPart<T>'}

function TFluentPart<T>.Name(const AValue: string): TFluentPart<T>;
begin
  FPart.Name := AValue;
  Result := Self;
end;

function TFluentPart<T>.Prop(const AName: string; const AValue: TValue): TFluentPart<T>;
begin
  FPart.SetProperty(AName, AValue);
  Result := Self;
end;

function TFluentPart<T>.Prop<V>(const AName: string; const AValue: V): TFluentPart<T>;
begin
  FPart.SetProperty(AName, TValue.From<V>(AValue));
  Result := Self;
end;

function TFluentPart<T>.Props(const APairs: array of const): TFluentPart<T>;
begin
  FPart.SetProperties(APairs);
  Result := Self;
end;

function TFluentPart<T>.Props(const AJson: string): TFluentPart<T>;
begin
  FPart.SetProperties(AJson);
  Result := Self;
end;

function TFluentPart<T>.Keep(out AVariable: T): TFluentPart<T>;
begin
  AVariable := FPart;
  Result := Self;
end;

function TFluentPart<T>.&On(const AName: string; const AProc: TNotifyProc): TFluentPart<T>;
begin
  FPart.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluentPart<T>.&On(const AName: string; const AProc: TKeyEventProc): TFluentPart<T>;
begin
  FPart.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluentPart<T>.&On(const AName: string; const AProc: TKeyPressProc): TFluentPart<T>;
begin
  FPart.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluentPart<T>.&On(const AName: string; const AProc: TMouseProc): TFluentPart<T>;
begin
  FPart.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluentPart<T>.&On(const AName: string; const AProc: TMouseMoveProc): TFluentPart<T>;
begin
  FPart.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluentPart<T>.&On(const AName: string; const AProc: TIndexProc): TFluentPart<T>;
begin
  FPart.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluentPart<T>.&On(const AName: string; const AProc: TD2DPaintProc): TFluentPart<T>;
begin
  FPart.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluentPart<T>.&On(const AName: string; const AProc: TEventArgsProc): TFluentPart<T>;
begin
  FPart.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluentPart<T>.Apply(const AProc: TProc<T>): TFluentPart<T>;
begin
  AProc(FPart);
  Result := Self;
end;

class operator TFluentPart<T>.Implicit(const AValue: TFluentPart<T>): T;
begin
  Result := AValue.FPart;
end;

{$ENDREGION}

{$REGION 'TUI'}

class function TUI.New<T>(AOwner: TComponent; const AName: string): TFluentPart<T>;
begin
  Result.FPart := T(TComponentClass(T).Create(AOwner));
  if AName <> '' then
    Result.FPart.Name := AName;
end;

class function TUI.Form(const ACaption: string; AWidth, AHeight: Integer; AOwner: TComponent): TFluent<TForm>;
begin
  Result.FControl := TForm.CreateNew(AOwner);
  TFluentCore.SetFormSize(Result.FControl, ACaption, AWidth, AHeight);
end;

class function TUI.MainForm(const ACaption: string; AWidth, AHeight: Integer): TFluent<TForm>;
begin
  var LForm: TForm;
  Application.CreateForm(TForm, LForm);
  Result.FControl := LForm;
  TFluentCore.SetFormSize(LForm, ACaption, AWidth, AHeight);
end;

class function TUI.Add<T>(AParent: TWinControl; const AName: string): TFluent<T>;
begin
  Result.FControl := T(TFluentCore.CreateChild(TControlClass(T), AParent, AName));
end;

class function TUI.Wrap<T>(AControl: T): TFluent<T>;
begin
  Result.FControl := AControl;
end;

{$ENDREGION}

initialization

finalization
  for var I := 0 to High(LateCode) do
    LateCode[I].Free;

end.
