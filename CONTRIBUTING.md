# Contributing

Found a bug or have an idea? [Open an issue](https://github.com/usmannoor90/touchsnap/issues/new). For a bug, please add your macOS version and what **About & Help → Diagnostics → Copy** gives you. Security problems go through the private form in [SECURITY.md](SECURITY.md).

Want to change the code? Send a pull request against `main`. For something bigger, open an issue first, so we can agree on it before you spend time.

- [DEVELOPERS.md](DEVELOPERS.md) explains how TouchSnap is put together and how to build it.
- Keep a pull request to one change, and write it like the code around it.
- Run `swift test`. It must pass, and your change must add no compiler warnings.
- New functionality and bug fixes come with a test in `Tests/TapwiseCoreTests/`, one that fails without your change.
- Add a line to [CHANGELOG.md](CHANGELOG.md) under `## [Unreleased]`, and update the README for anything users see.

GitHub runs the tests on several macOS versions for every pull request. What you send is published under the [MIT license](LICENSE).
