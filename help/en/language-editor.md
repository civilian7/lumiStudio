# Language Editor

Tools > Language Editor translates the IDE's texts into another language. The IDE does not have to be rebuilt.

## Make a language

1. Click **New Language** and enter a language code (`fr`, `de`, `zh-tw` and so on) and the language's name.
2. Select a text in the list and type the translation in the box below. You can also double-click the translation cell and type there.
3. **Save** writes the file. **Apply** saves and then switches the IDE to the language.

Texts you have not translated appear in English, or in Korean when there is no English.

You can change the Korean and English texts in the same way. Clearing a translation brings back the original text.

## Problems

| Problem | Meaning |
|---|---|
| Placeholders differ from the original | The number or type of `%s`, `%d` and so on is different. The IDE shows the English until it is corrected |
| Line breaks differ | The translation has more or fewer lines than the original |
| Spaces at the ends differ | The spaces before or after the text differ from the original |
| Access key missing or doubled | The original marks a key with `&`, and the translation has none or several |
| Access key used twice in the menu | Two items of one menu use the same key |
| Key not in the IDE | This version of the IDE does not use the text |

## Files

Translations are kept in `%LOCALAPPDATA%\Lumi\lumiStudio\lang\<code>\<code>.lang`. Use **Export** and **Import** to share them.

## Switch languages

The IDE comes in Korean, English, Japanese, Chinese (Simplified), Spanish, Portuguese (Brazil), Turkish, Polish and Russian. Except for Korean and English most of it is machine translation, so some texts may read oddly: the language editor corrects them on the spot.

At the first start the IDE takes the Windows display language, or English when it has no such language. Choose another in Tools > Options, or use the language button in the title bar.

## Command line and plugins

The `translation.*` methods do the same things. `translation.texts` reads the texts to translate and `translation.setTexts` sets many at once.

[![Select an entry above and compare source and translation below.](assets/translation.png)](assets/translation.png)

*Select an entry above and compare source and translation below.*
