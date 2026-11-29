# Contributing to Chucker Flutter Plus

Thanks for considering a contribution. Bug reports, documentation improvements,
and code changes are welcome.

## Before you start

- Check the [issue tracker](https://github.com/mohammed28ali/chucker_flutter_plus/issues)
  for existing reports or proposals.
- For a substantial change, open an issue first to discuss the approach.
- Keep changes focused and update documentation when behavior or public APIs
  change.

## Development setup

The package requires Flutter 3.44 or later and Dart 3.13.2 or later. Clone the
repository and fetch dependencies:

```sh
git clone https://github.com/mohammed28ali/chucker_flutter_plus.git
cd chucker_flutter_plus
flutter pub get
```

## Checks

Before submitting a change, format the Dart code, run static analysis, and run
the test suite:

```sh
dart format .
flutter analyze
flutter test
```

If a change affects the example app, also run its checks from the `example/`
directory:

```sh
cd example
flutter pub get
flutter analyze
```

## Code and tests

- Follow the existing Dart style and Flutter lints.
- Add or update tests for behavior changes and bug fixes.
- Keep public API changes deliberate and document new configuration options or
  usage requirements.
- Avoid including credentials, personal data, or real network payloads in code,
  tests, and issue reports.

## Pull requests

Please include a clear summary of the change, its motivation, and the checks you
ran. Link related issues and include screenshots when a UI change is easier to
review visually. Keep each pull request focused; call out any known limitations
or follow-up work.

## Reporting security issues

Do not publish exploitable security details in a public issue. Contact the
maintainers privately through the repository's GitHub profile or security
reporting channel.
