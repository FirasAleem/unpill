# Translating Unpill

All of Unpill's text is in one folder per language. English is `en.lproj`, Spanish is `es.lproj`
and so on. A new language is one more folder with the same two files.

## Correcting a language

Most languages are machine translated, and the first lines of the file say so. If you speak one of
them, change whatever reads wrong on the right of the `=` in its `Localizable.strings`, then
continue with step 4 below. Fixing a single line helps too. If you have read the whole file, change
the note at the top as well. An issue with the better wording is just as good as a pull request.

## Adding a language

1. Copy `en.lproj` to a folder named after your language, for example `es.lproj` for Spanish,
   `pt-BR.lproj` for Brazilian Portuguese or `zh-Hans.lproj` for Simplified Chinese.
2. In `Localizable.strings` and `InfoPlist.strings`, translate the text on the right of each `=`.
   Leave the left side as it is: it is how Unpill finds the line.
3. Some lines contain `%@`. That is where the name of an app goes, so keep it in the translation.
4. Check your work. This fails with a list if a line is missing, empty or has lost its `%@`:

   ```sh
   ./scripts/test.sh
   ```

5. Look at it. This makes Unpill use your language without changing the language of your Mac:

   ```sh
   defaults write com.firas.unpill AppleLanguages -array es
   ./build.sh install
   ```

   To go back to the language of your Mac, run `defaults delete com.firas.unpill AppleLanguages`
   and open Unpill again.

6. Open a pull request with your folder.

A line you leave out is shown in English, so the test asks for all of them.

## Adding a text to the app

Every text is a case of `Strings` in `Sources/Strings.swift`, and its English wording is also its
key. Add the case, add the same line to `en.lproj/Localizable.strings`, and use it as
`Strings.yourCase.text`. The test fails if the two lists differ, or if a text is written straight
into the interface code. Other languages then need the new line too.

Two texts depend on each other: the note under Open at Login names the menu item Only Restart When I
Ask, and the test checks that it does so word for word in every language.

In Arabic and Hebrew the invisible characters U+2068 and U+2069 around `%@` keep an app name that
ends in a symbol, such as Disney+, in the right order. Leave them there.

## Why not a String Catalog

Compiling a `.xcstrings` file needs `xcstringstool`, which only comes with the full Xcode. Unpill
builds with the Command Line Tools alone, and plain `.strings` files need no tool at all.
