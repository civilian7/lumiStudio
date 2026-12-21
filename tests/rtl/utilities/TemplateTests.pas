/// <summary>System.Template: the Mustache and Handlebars-style template engine over System.Json.</summary>
unit TemplateTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.IOUtils,
  System.Json,
  fpcunit,
  testregistry,
  TestChk,
  System.Template;
{$ENDREGION}

type
  TTemplateTests = class(TTestCase)
  published
    procedure Variables_EscapedAndRaw;
    procedure Sections_LoopObjectInverted;
    procedure Handlebars_IfElseEach;
    procedure DottedPath_AndIndex;
    procedure Partial_Registered;
    procedure Layout_FromViewsDir;
    procedure Unclosed_ReadLeniently;
  end;

implementation

function Render(const ATemplate, AJson: string): string;
begin
  var Engine := TTemplate.Create;
  try
    Engine.SetDataFromJson(AJson);
    Result := Engine.Render(ATemplate);
  finally
    Engine.Free;
  end;
end;

procedure TTemplateTests.Variables_EscapedAndRaw;
begin
  Chk.AreEqual('&lt;b&gt; <b> <b>', Render('{{x}} {{{x}}} {{& x}}', '{"x":"<b>"}'));
  Chk.AreEqual('[]', Render('[{{missing}}]', '{}'), 'missing: empty');
  Chk.AreEqual('ab', Render('a{{! a comment }}b', '{}'));
end;

procedure TTemplateTests.Sections_LoopObjectInverted;
begin
  Chk.AreEqual('1,2,', Render('{{#items}}{{n}},{{/items}}', '{"items":[{"n":1},{"n":2}]}'), 'an array loops');
  Chk.AreEqual('Kim', Render('{{#person}}{{name}}{{/person}}', '{"person":{"name":"Kim"}}'), 'an object is entered');
  Chk.AreEqual('none', Render('{{^items}}none{{/items}}', '{"items":[]}'), 'inverted: empty array');
  Chk.AreEqual('', Render('{{#flag}}yes{{/flag}}', '{"flag":false}'));
  Chk.AreEqual('a b ', Render('{{#list}}{{.}} {{/list}}', '{"list":["a","b"]}'), '{{.}}: the current scalar');
end;

procedure TTemplateTests.Handlebars_IfElseEach;
begin
  Chk.AreEqual('on', Render('{{#if on}}on{{else}}off{{/if}}', '{"on":true}'));
  Chk.AreEqual('off', Render('{{#if on}}on{{else}}off{{/if}}', '{"on":false}'));
  Chk.AreEqual('not', Render('{{#if !on}}not{{/if}}', '{"on":false}'));
  Chk.AreEqual('x', Render('{{#unless on}}x{{/unless}}', '{}'));
  Chk.AreEqual('ab', Render('{{#each list}}{{.}}{{/each}}', '{"list":["a","b"]}'));
end;

procedure TTemplateTests.DottedPath_AndIndex;
begin
  Chk.AreEqual('Seoul', Render('{{a.b.c}}', '{"a":{"b":{"c":"Seoul"}}}'));
  Chk.AreEqual('0:x 1:y ', Render('{{#each list}}{{@index}}:{{.}} {{/each}}', '{"list":["x","y"]}'));
end;

procedure TTemplateTests.Partial_Registered;
begin
  var Engine := TTemplate.Create;
  try
    Engine.RegisterPartial('greet', 'Hi {{name}}');
    Engine.SetVar('name', 'Lee');
    Chk.AreEqual('<Hi Lee>', Engine.Render('<{{> greet}}>'));
  finally
    Engine.Free;
  end;
end;

procedure TTemplateTests.Layout_FromViewsDir;
begin
  var Views := TPath.Combine(ExtractFilePath(ParamStr(0)), 'template-views');
  TDirectory.CreateDirectory(Views);
  try
    TFile.WriteAllText(TPath.Combine(Views, 'layout.html'), '<main>{{{body}}}</main>');
    TFile.WriteAllText(TPath.Combine(Views, 'page.html'), 'page {{n}}');
    var Engine := TTemplate.Create;
    try
      Engine.ViewsDir := Views;
      var Data := TJsonObject.Parse('{"n":3}') as TJsonObject;
      try
        Chk.AreEqual('<main>page 3</main>', Engine.RenderFileWithLayout('layout', 'page', Data));
      finally
        Data.Free;
      end;
    finally
      Engine.Free;
    end;
  finally
    TDirectory.Delete(Views, True);
  end;
end;

procedure TTemplateTests.Unclosed_ReadLeniently;
begin
  Chk.AreEqual('ab', Render('{{#items}}{{.}}', '{"items":["a","b"]}'), 'an unclosed block closes at the end');
  Chk.AreEqual('x', Render('x{{/stray}}', '{}'), 'a stray closing tag is ignored');
end;

initialization
  RegisterTest(TTemplateTests);

end.
