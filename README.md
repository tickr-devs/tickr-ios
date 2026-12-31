# tickr-ios

The Tickr operator apps: macOS, iOS and iPadOS, one SwiftUI codebase with the shared package
`apps/shared` (TickrKit, TickrDesign). Split from tickr-devs/Tickr on 2026-11-27.

- Rules for contributors and agents: [`CLAUDE.md`](CLAUDE.md)
- Design system: [`docs/design-system.md`](docs/design-system.md)
- Apps: [`apps/macos/README.md`](apps/macos/README.md), [`apps/ios/README.md`](apps/ios/README.md),
  [`apps/shared/README.md`](apps/shared/README.md)

## Xcode

`open Tickr.xcworkspace` opens both apps and the shared package. Copy your git-ignored
`apps/Config/Team.xcconfig` (signing team) from the old checkout.

## The API contract

The apps are built against the contract of [tickr-bot](https://github.com/tickr-devs/tickr-bot):
`src/tickr/api/schema/`, `tests/api/fixtures/` (decoded by the Swift tests and previews),
`contract/codes.json` (what the bot sends, checked by `tests/test_api_codes.py`) and the demo day.
tickr-bot's `contract-sync` workflow opens a pull request here when it changes.

## Checks

- `swift-rules` (every pull request): conflict markers, Swift code rules, SwiftLint and the
  Python tests in `tests/` (`uv run --no-project --with pytest==9.1.1 pytest -q tests`).
- `apps-queue`: builds and tests both apps on one machine in the merge queue, before anything lands;
  entries that wait together share one build, made on the last of them (`queue_group.py`); when
  GitHub gives no machine within five and a half minutes, Xcode Cloud builds too (`first_mac.py`,
  `ci_scripts`) and the first answer decides;
  `macos-app`, `ios-app`: the same steps nightly, or by hand on a GitHub machine only;
  `ui-tests`, `layout-sweep`: by label or nightly.
- `branch-tests`: the same steps by hand on a branch before review (Actions > Run workflow), on a GitHub
  machine or, when there is none, in Xcode Cloud (`branch_mac.py`). Of the 25 free hours a month at
  Xcode Cloud branches get at most 120 builds, about 14 hours; the merge queue has the rest.
- `mac-machine`: asks again for a macOS machine when GitHub gave one of these jobs none, or too late for
  the merge queue's limit, and stops queue runs whose entry is gone. On main it waits until the merge
  queue is empty and leaves the matter to a newer run that builds main (`no_machine.py`).
- `ci-alert`: opens an issue when a run on main fails, or when it still has no machine after the last
  request, and closes it at the next passing run.
- `nightly-gives-way`: a nightly or weekly run waits until the merge queue is empty.

## Releases

Actions > release > Run workflow tags main with the next semver and opens a GitHub Release.

## License

All rights reserved; see [LICENSE](LICENSE).
