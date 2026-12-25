program Shop;
uses Forms, Main in 'Main.pas' {MainForm};
begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); MainForm.Tell; end.
