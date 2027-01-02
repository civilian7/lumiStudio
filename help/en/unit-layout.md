# Connect a program, unit and form

The .lumiproj selects a main program. That program creates the form. Its .pas unit declares the class and implements methods, while .form stores components, properties and event bindings. Press F12 to switch views.

[![Button1Click in the Structure pane and the matching implementation in FlowApp.](assets/handler.png)](assets/handler.png)

*Button1Click in the Structure pane and the matching implementation in FlowApp.*

Find Button1Click in TForm1 and then TForm1.Button1Click below implementation. The resource directive connects the form. Bind OnClick to the method for it to run. Edit1.Text reads the input and Self.Caption updates the form. See the [button exercise](button-event.md).

Put units needed by public declarations in the interface uses clause. Implementation-only dependencies can stay in implementation. Break circular interfaces by moving common types to a separate unit. Use uses export sparingly to re-export the named units.
