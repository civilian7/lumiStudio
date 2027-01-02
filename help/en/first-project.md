# Create and run your first project

Build a Windows app without writing code. Its window is called a **form**. You will see the same blank form in the designer and in a separate window when the app runs.

## Create the project

Save your work and choose a location where you can create folders.

1. Choose **File > New > Windows VCL Application**. The **New Project** dialog opens.
2. Enter `HelloLumi` in **Name**.
3. In **Location**, select the parent folder. For example, selecting `D:\Work` sets **Folder** to `D:\Work\HelloLumi`. lumiStudio creates the last folder for you.
4. Leave the other settings unchanged and click **OK**. The project opens with a blank form in the designer.

[![The designer shows a sample button B1. A new form starts empty. The Tool Palette is at the lower right.](assets/blank-form.png)](assets/blank-form.png)

*The designer shows a sample button B1. A new form starts empty. The Tool Palette is at the lower right.*

## Run the app

1. Choose **Run > Run Without Debugging** (default **Ctrl+Shift+F9**). lumiStudio builds the project and starts the app if the build succeeds.
2. Drag the new window by its title bar. Only the running window should move. The form stays in place in the designer.
3. Click **×** in the running window to close the app. You can continue editing the form in the designer.

## Troubleshooting

- **Invalid name.** Try a name starting with a letter, such as `HelloLumi2`, without spaces or hyphens.
- **Folder already exists.** Even an empty folder counts. Keep the existing folder and change the name or location. Check **Folder** again.
- **Build failed.** Check the first error in the build output. Resolve it and press **Ctrl+Shift+F9** again.

Next, see [Laying out the fields of a form](fields.md).

- [Handle a button click](button-event.md)
