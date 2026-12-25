# Translating Unpill

All of Unpill's text is in one folder per language. English is `en.lproj`, and it is the only
language so far. A new language is one more folder with the same two files.

1. Copy `en.lproj` to a folder named after your language, for example `es.lproj` for Spanish,
   `pt-BR.lproj` for Brazilian Portuguese or `zh-Hans.lproj` for Simplified Chinese.
2. In `Localizable.strings` and `InfoPlist.strings`, translate the text on the right of each `=`.
   Leave the left side as it is: it is how Unpill finds the line.
3. Two lines contain `%@`. That is where the name of an app goes, so keep it in the translation.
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

## Why not a String Catalog

Compiling a `.xcstrings` file needs `xcstringstool`, which only comes with the full Xcode. Unpill
builds with the Command Line Tools alone, and plain `.strings` files need no tool at all.
