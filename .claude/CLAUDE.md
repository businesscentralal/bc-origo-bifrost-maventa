# Extension: Bifrost Maventa

## Customer
Bifröst (Origo) / AppSource

## Prefix
(none - objects use raw names with the mandatory `ori` suffix inside the `Origo.Bifrost.Maventa` namespace)

## Namespace
Origo.Bifrost.Maventa (tests: Origo.Bifrost.Maventa.Test)

## Object ID Range
App:   10075920-10075984
Tests: 99600-99699

Allocated objects (record every new id here):

| Type | ID | Name |
|---|---|---|
| Codeunit | 10075920 | Maventa Registration ori |
| Codeunit | 10075921 | Maventa App Status ori |
| Permission set | 10075920 | BIFROST MAV ori |
| Permission set | 10075921 | BIFROST MAVFull ori |
| Permission set | 10075922 | BIFROST MAVRead ori |
| Permission set extension | 10075923 | Maventa Full Role ori |
| Permission set extension | 10075924 | Maventa Read Role ori |
| Test codeunit | 99600 | Maventa Scaffold Tst ori |
| Test permission set | 99601 | Maventa Test ori |

The test permission set 99601 was ruled on 16.12.2026 (issue #1). Its name is "Maventa Test ori" because permission set names are limited to 20 characters.

The set includes `Extension Management - Read` (Architect ruling 16.12.2026, extends the 16.12.2026 ruling on issue #1 for this one set): the restricted tests need the indirect read on NAV App Installed App. It is test-only, read-only and grants no Maventa or customer-data rights. No other Microsoft set is added.

## Product Scope
- Message types for the Maventa REST API (https://documentation.maventa.com/api-specification/rest-api/getting-started/).
- Message types only. This app publishes no API pages or API queries.
- Every write to Maventa needs its own approval path, and posting stays with Business Central's own gates.
- Test calls go to the Maventa test environment only (`https://ax-stage.maventa.com`), and only when an issue says so.
  Unit tests never call Maventa and never need credentials.
- Credentials are stored through Foundation's secret management, never in a table field, a log or a test file.

## Setup Notifications
Setup notifications live **only** on Bifröst Foundation's `Setup ori` page. This app never raises a `Notification` of its own.
It makes itself known to Foundation by subscribing to `App Registry ori.OnRegisterApps` and calling `AddApp` with this
app's module id, its display name and its setup page id (`0` while the app has no setup page). Follow
`app/src/Common/DimensionsRegistration.Codeunit.al` in Bifrost Dimensions.

## Target BC Version
28.x (application 28.0.0.0, platform 28.0.0.0, runtime 17.0)

## Source Control
Platform: GitHub
Organization: businesscentralal
Repository: bc-origo-bifrost-maventa
Default branch: main

## Dependencies
- Bifrost Foundation (`7505e808-6e52-4b96-a328-82573391297a`, 28.0.24.0, the live AppSource version)
- No other app. Never add a dependency on Bifrost Iceland DocEx: it has its own, separate connection.

## Naming Rules
- Every object carries the `ori` suffix (AppSource mandatory affix), max 30 characters.
- The brand name "Bifrost" lives in the namespace, the app name ("Bifrost Maventa"), the permission sets and
  user-facing captions - never as an object-name prefix.
- Message type names have three parts: `Maventa.Entity.Action`.
- Icelandic captions use "Bifröst".

## Development Standards

This project follows the **Origo BC Development Standards** (https://github.com/OrigoSoftwareSolutions/bc-dev-standards).

Before writing any AL code, load the relevant skills: `origo-bc-al-coding-standards`, `origo-bc-test-writer`, `origo-bc-documentation-writer`.

Key rules always in effect:
- Namespace `Origo.Bifrost.Maventa` at the top of every app file (`Origo.Bifrost.Maventa.Test` in tests)
- XML documentation on every object and non-local procedure
- Bilingual captions (en-US + is-IS) on all user-facing text
- `SetLoadFields` where it pays (loops over wide tables); never omit a field that is read later
- `Format(guid, 0, 4)` for GUIDs, `Format(value, 0, 9)` / `Evaluate(var, text, 9)` for culture-invariant serialization
- Never use `Format()` / `Evaluate()` on enum values - use `.Names()`, `.Ordinals()`, `.AsInteger()`, `.FromInteger()`
- Implementation = code + tests + documentation (the contract chapters of `Msg Contract ori`)

## Development Environment
- Compile locally with alc.exe + CodeCop/UICop/AppSourceCop; AL-Go CI is the gate for AppSource affix rules (AS0011).
- `app/AppSourceCop.json` sets `mandatoryAffixes`/`mandatorySuffix` to `ori` and the supported countries.
- Reference implementation: Bifrost Dimensions (businesscentralal/bc-origo-bifrost-dimensions).

## Message Type Conventions
- One enum extension of Foundation's `Message Type ori` with one value per type, named `Domain.Entity.Action`. These
  keys are the published external API contract and must never be renamed or removed.
- Each type has an Impl codeunit implementing `Msg Interface ori`, `Msg Discovery ori` and `Msg Contract ori`, with
  `TableNo = "Message Argument ori"` and an `OnRun` that runs its own write, as in Bifrost Dimensions.
- Errors are returned as `status = Error` with a helpful message; never let an unhandled exception reach the API.

## Test App Rules
- The test app uses Bifröst Foundation's public API only. Run message types through the public `Dispatcher ori`.

