# Help with Brinkpad

Everyone can work on Brinkpad. Fix something, add something, translate it, or just say what doesn't work.

- **A bug or a small fix:** send a pull request right away.
- **Something bigger:** [open an issue](https://github.com/liborvyleta/Brinkpad/issues/new/choose) first, so we agree on it before you spend your time.

## Build it

You need Xcode 26 or later. Fork the repository, then:

```sh
git clone https://github.com/YOUR-NAME/Brinkpad.git
cd Brinkpad
swift test
scripts/build.sh --install
```

The last line replaces the Brinkpad in your Applications folder and opens it. If you have no Apple certificate, macOS forgets the Accessibility permission with every build, so allow it again when you need it.

## AI is welcome

Use any AI tool you like. It doesn't count against your change, the main thing is that the work moves on.

- Say in the issue or pull request which tool you used and for what.
- Try the result on your own Mac before you send it.
- The author of a commit is the person who sends it, so leave the tool out of the authors.

## Where to start

- **Languages.** To add one, copy `Resources/de.lproj`, translate the right side of each line and add the language to `CFBundleLocalizations` in `Resources/Info.plist`. Better wording in the current ones helps too.
- **Meeting apps.** Teams, Zoom, Google Meet and FaceTime work. Others can be added in `Sources/BrinkpadCore/MeetingShortcut.swift`.
- **Other hardware.** Try Brinkpad with a Magic Trackpad, an Intel Mac or an external display and report what doesn't work.

## Good to know

- Brinkpad is for macOS only. A version for Windows or Linux isn't planned.
- It stays small and private: no tracking, no accounts, no other packages.
- Logic that needs no trackpad belongs in `Sources/BrinkpadCore`, with a test.
- New text in the app needs a line in every language in `Resources`.
- Add only code and pictures you may share. Your change will be released under the [MIT License](../LICENSE).
- Please keep to the [code of conduct](CODE_OF_CONDUCT.md).
