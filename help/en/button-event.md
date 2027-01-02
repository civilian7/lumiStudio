# Handle a button click

Start with the [blank form](first-project.md). In the Tool Palette (Ctrl+Alt+P), pick TEdit and click the form. Place a TButton next to it. Select the button and press F11. Leave Name as Button1 and set Caption to Hello. Check that the edit is named Edit1.

Double-click the button. Insert only these lines between begin and end in Button1Click.

```pascal
  var Who := Edit1.Text;
  Caption := 'Hello ' + Who;
```

[![Button1Click in the Structure pane and the matching implementation in FlowApp.](assets/handler.png)](assets/handler.png)

*Button1Click in the Structure pane and the matching implementation in FlowApp.*

Save all (Ctrl+Shift+S) and run without debugging (Ctrl+Shift+F9). Replace the input with Mina and click Hello. The window title should become Hello Mina. Button1.Caption would change the button instead. If nothing happens check the OnClick binding, then [debug the handler](debugging.md).

[![After clicking Hello the window title reads Hello Mina.](assets/hello.png)](assets/hello.png)

*After clicking Hello the window title reads Hello Mina.*
