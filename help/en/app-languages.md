# Applications in several languages

Declare the application's texts as `resourcestring` and keep one `.lang` file per language. Tools > Language Editor translates the IDE's own texts, not your application's. The files in the toolchain's `msg` folder are the compiler's error and warning messages; applications do not use them.

## Steps

1. Declare the texts shown on screen as `resourcestring` in a unit's **interface** section, with the word `resourcestring` on a line of its own.
2. Choose **Project > Languages > Add** and enter a language code (`en`, `ko`, `ja` and so on). This makes `data\lang\<code>\<project>.lang` and `ProjectLanguages.pas`, which registers the texts.
3. Translate what follows `=` in the `.lang` file. An empty value shows the text in the source. Write a line break as `\n`.
4. Read a text in code with `SRes(@SName)`. The bare name gives the text in the source.
5. After adding or changing texts, run **Project > Languages > Update Language Files**. Lines you have translated stay as they are.

## Example

```pascal
interface

uses
  System.Lang, Vcl.Forms, Vcl.Labels;

resourcestring
  SCaption = 'Language demo';
  SGreeting = 'Hello, %s';

type
  TMainForm = class(TForm)
    Greeting: TLabel;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
  private
    FObserver: Integer;
    procedure ApplyTexts;
  end;

implementation

{$R *.form}

procedure TMainForm.FormCreate(Sender: TObject);
begin
  FObserver := RegisterLanguageObserver(ApplyTexts);
  ChangeLanguage(ResolveLanguage('auto'));
  ApplyTexts;
end;

procedure TMainForm.FormDestroy(Sender: TObject);
begin
  UnregisterLanguageObserver(FObserver);
end;

procedure TMainForm.ApplyTexts;
begin
  Caption := SRes(@SCaption);
  Greeting.Caption := SRes(@SGreeting, ['Kim']);
end;
```

`data\lang\ko\LangDemo.lang`:

```
@lang=한국어
MainUnit.SCaption=언어 데모
MainUnit.SGreeting=안녕하세요, %s
```

`ResolveLanguage('auto')` returns `ko` when the Windows display language is Korean and `en` otherwise. For another language pass its code, as in `ChangeLanguage('ja')`; `AvailableLanguages` lists the languages that have files.

## Watch out for

- Texts written in a form file (`.form`), such as `Caption`, are not translated by themselves. Set them in code, as `ApplyTexts` does.
- A `resourcestring` in the **implementation** section does not go into the language files. Refactor > Extract Resource String declares it there, so move the declaration to the interface before updating.
- Many of the control library's texts are Korean in the source. To show them in English, copy `bin\data\lang\en.lang` of the lumiStudio installation to `data\lang\en\lumi.lang` in your project.
- When only a `.lang` file changed, `lumi build` considers the program up to date and does not copy it. Run `lumi rebuild`.
- The program reads `data\lang` beside the executable. Ship that folder with it.
