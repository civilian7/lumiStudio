# Choose and arrange components

Open a form and press Ctrl+Alt+P. Pick TLabel for instructions, TEdit for a line of text, TButton for an action and TCheckBox for a yes/no choice. Use TPanel or TGroupBox to keep related controls together.

1. Place a panel first. Place the label, edit and button inside it.
2. Check their parent under View > Structure. Move the panel and verify they move together.
3. Set the label Caption to Name and point FocusControl at the edit. Put the edit before the button under Edit > Tab Order.
4. Run and press Tab in the edit. Focus should move to the button. If the edit fails to stretch with the form, check the parent panel’s anchors too.

[![Select Edit1 and move it above Button1 with the up arrow.](assets/tab-order.png)](assets/tab-order.png)

*Select Edit1 and move it above Button1 with the up arrow.*

See [form layout](form-designer.md) and [binding a grid](database.md).
