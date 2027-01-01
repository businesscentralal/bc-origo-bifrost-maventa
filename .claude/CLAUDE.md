# Extension: Bifrost Maventa

## Customer
Bifröst (Origo) / AppSource

## Prefix
(none - objects use raw names with the mandatory `ori` suffix inside the `Origo.Bifrost.Maventa` namespace)

## Namespace
Origo.Bifrost.Maventa (tests: Origo.Bifrost.Maventa.Test)

## Object ID Range
App:   10075920-10075984, 10076405-10076484, 10077806-10077884 (the last two hold field and enum value ids)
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
| Table | 10075925 | Maventa Setup ori |
| Table | 10075926 | Maventa Partner Setup ori |
| Table | 10075930 | Maventa Approval ori |
| Page | 10075933 | Maventa Setup ori |
| Page | 10075934 | Maventa Partner Setup ori |
| Page | 10075937 | Maventa Approvals ori |
| Page extension | 10075945 | Maventa Navigation ori |
| Enum | 10075946 | Maventa Environment ori |
| Enum | 10075948 | Maventa Receive Owner ori |
| Enum | 10075949 | Maventa Approval State ori |
| Codeunit | 10075951 | Maventa HTTP ori |
| Codeunit | 10075952 | Maventa Token ori |
| Codeunit | 10075953 | Maventa Approval Mgt ori |
| Codeunit | 10075954 | Maventa Setup Events ori |
| Permission set | 10075964 | MAV Admin ori (customer capability) |
| Permission set | 10075966 | MAV PtnrAdmin ori (partner capability; moved from P1a to M1a by the ruling of 17.12.2026 on issue #3) |
| Test codeunit | 99600 | Maventa Scaffold Tst ori |
| Test permission set | 99601 | Maventa Test ori |
| Test codeunit | 99602 | Mav M1a Tests ori |
| Table | 10075927 | Maventa Company Link ori |
| Permission set | 10075965 | MAV PtnrRead ori |
| Enum extension | 10075950 | Maventa Message Types ori |
| Codeunit | 10075969 | Maventa Contract Parts ori |
| Codeunit | 10076405 | Mav Conn Get Impl ori |
| Codeunit | 10076406 | Mav Vendor Link Impl ori |
| Test codeunit | 99603 | Mav M1b Tests ori |
| Codeunit | 10076413 | Mav Receivers Lookup Impl ori |
| Codeunit | 10076414 | Mav Endpoints Lookup Impl ori |
| Codeunit | 10076415 | Mav Operators List Impl ori |
| Codeunit | 10076416 | Mav Doc Validate Impl ori |
| Enum value | 10076413-10076416 | Maventa Message Types ori (Maventa.Receivers.Lookup, Maventa.Endpoints.Lookup, Maventa.Operators.List, Maventa.Document.Validate) |
| Test codeunit | 99606 | Mav M2 Tests ori |
| Page | 10075935 | Maventa Company Links ori |
| Codeunit | 10075959 | Maventa Partner Mgt ori |
| Codeunit | 10076407 | Mav PtnrCos Lookup Impl ori |
| Codeunit | 10076408 | Mav PtnrCos List Impl ori |
| Codeunit | 10076409 | Mav PtnrCo Create Impl ori |
| Codeunit | 10076410 | Mav PtnrUser Create Impl ori |
| Test codeunit | 99604 | Mav P1a Tests ori |
| Table | 10075931 | Maventa Auth Request ori |
| Page | 10075938 | Maventa Authorizations ori |
| Codeunit | 10075960 | Maventa Auth Mgt ori |
| Codeunit | 10076411 | Mav Auth Prepare Impl ori |
| Codeunit | 10076412 | Mav PtnrCo Status Impl ori |
| Enum value | 10076411-10076412 | Maventa Message Types ori (Maventa.Authorization.Prepare, Maventa.PartnerCompany.Status) |
| Test codeunit | 99605 | Mav P1b Tests ori |
| Codeunit | 10075961 | Maventa Billing Mgt ori |
| Codeunit | 10076462 | Mav BillCounts Get Impl ori |
| Page | 10075967 | Maventa Billing Counts ori (PageType Worksheet: a repeater is not supported on ListPlus, AW0008) |
| Enum value | 10076462 | Maventa Message Types ori (Maventa.BillingCounts.Get) |
| Test codeunit | 99619 | Mav P4 Tests ori |
| Test permission set | 99602 | Maventa Fixture ori |
| Test permission set | 99603 | Maventa NoAppSet ori (restricted tests without the NAV App Setting read, #13) |
| Test codeunit | 99607 | Mav HttpBlock Tests ori |

| Table | 10075928 | Maventa Exchange Entry ori |
| Page | 10075936 | Maventa Exchange Log ori |
| Enum | 10075947 | Maventa Exchange State ori |
| Codeunit | 10075955 | Maventa Send Mgt ori |
| Permission set | 10075962 | MAV Send ori |
| Codeunit / enum value | 10076417 | Mav Inv Send Impl ori / Maventa.Invoice.Send |
| Test codeunit | 99620 | Mav M3a Tests ori |
| Test codeunit | 99621 | Mav Takeover Tests ori |

The test permission set 99601 was ruled on 16.12.2026 (issue #1). Its name is "Maventa Test ori" because permission set names are limited to 20 characters.

The set includes `Extension Management - Read` (Architect ruling 16.12.2026, extends the 16.12.2026 ruling on issue #1 for this one set): the restricted tests need the indirect read on NAV App Installed App. It is test-only, read-only and grants no Maventa or customer-data rights. No other Microsoft set is added.

## Product Scope
- Message types for the Maventa REST API (https://documentation.maventa.com/api-specification/rest-api/getting-started/).
- Message types only. This app publishes no API pages or API queries.
- Every write to Maventa needs its own approval path (only webhooks are confirmed on their page instead, see below), and posting stays with Business Central's own gates.
- Test calls go to the Maventa test environment only (`https://ax-stage.maventa.com`), and only when an issue says so.
  Unit tests never call Maventa and never need credentials.
- Credentials are stored through Foundation's secret management, never in a table field, a log or a test file.

## Required reading: official Maventa skill
Before any Maventa work, read the official Maventa integration skill **v1.0.10**:
https://github.com/maventa/agent-skills/tree/fb7a8bfd50efbfaa1121926b19a1983f9fd251de
and then the live API pages it links. The issue and the Bifröst safety rules take precedence over the skill.

## Connections, secrets and HTTP (M1a, issue #3)
- Customer connections (`Maventa Setup ori`) and partner connections (`Maventa Partner Setup ori`) are separate tables.
  Secret codes: `C/<code>/USER|VENDOR|TOKEN` and `P/<code>/USER|VENDOR|TOKEN`, Company scope, in Foundation's `Secret Store ori`.
- Capabilities: `MAV Admin ori` (customer, included in `BIFROST MAVFull ori`) and `MAV PtnrAdmin ori` (partner, assigned
  explicitly, never in a customer or Foundation role). The partner capability is checked before any partner secret or HTTP.
- Test Connection requests the scope `global`. A missing requested scope or an unexplained extra scope is refused and not cached;
  an answer without `scope` counts as the requested set (RFC 6749, 5.1). The documented `global`, `company` and `eui` aliases expand to their exact grant sets (AutoXChange 0.85.760).
  The token cache is bound to company, environment, connection kind/code, credential revision and exact scope set, and renews
  60 seconds before expiry.
- Limits: timeout 30,000 ms and file 10,485,760 bytes are defaults and upper caps (zero, negative and higher are refused); a call
  is capped at 26,214,400 raw response bytes before text decoding, even without Content-Length or with multibyte UTF-8. Retries only for 429/500/503/transport failure of reads, at most 3 attempts.
- **Redirect limitation:** Business Central's HttpClient cannot switch automatic redirects off and does not expose the final
  address of an answer. The adapter therefore only sends to the fixed Maventa hosts over HTTPS and refuses any 3xx answer without
  reading, storing or caching it and without a retry or follow-up call. Tests prove the refusal; they do not and must not claim
  that the platform never sent a redirect request (Architect ruling 17.12.2026 on issue #3).
- Provider errors show only known OAuth error codes; unknown code/error values and all messages are suppressed, including single credential echoes.
- Unit tests answer HTTP through the internal event `Maventa HTTP ori.OnBeforeSendRequest` (InternalEvent, visible only to the
  test app), because `HttpClientHandler` is OnPrem-scope and this app is Cloud. The native transport is checked by the live
  acceptance on the Maventa test server.
- Approvals (`Maventa Approval ori`) bind request id, operation, connection code and record (`SystemId`, #45), SHA-256 of the canonical
  request and credential revision; they expire after 15 minutes. Deleting a connection closes its Pending and Approved approvals as Expired. Only a person approves, on the Maventa Approvals page, with the capability of the
  connection kind. Product sets grant read only on approvals, and the data-record guard restricts every write to the control tables.

## Setup Notifications
Setup notifications live **only** on Bifröst Foundation's `Setup ori` page. This app never raises a `Notification` of its own.
It makes itself known to Foundation by subscribing to `App Registry ori.OnRegisterApps` and calling `AddApp` with this
app's module id, its display name and its setup page id (`Maventa Setup ori`). Follow
`app/src/Common/DimensionsRegistration.Codeunit.al` in Bifrost Dimensions.

## Target BC Version
28.x (application 28.0.0.0, platform 28.0.0.0, runtime 17.0)

## Source Control
Platform: GitHub
Organization: businesscentralal
Repository: bc-origo-bifrost-maventa
Default branch: main

## Dependencies
- Bifrost Foundation (`7505e808-6e52-4b96-a328-82573391297a`, 28.0.26.0 dependency floor; AppSource live release stays 28.0.24 until 28.0.26 ships)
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


## M3b allocations (issue #20)

| Codeunit / enum value | 10076418 | Mav Invs List Impl ori / Maventa.Invoices.List |
| Codeunit / enum value | 10076419 | Mav Inv Get Impl ori / Maventa.Invoice.Get |
| Codeunit / enum value | 10076420 | Mav Inv File Impl ori / Maventa.Invoice.File |
| Codeunit / enum value | 10076421 | Mav Inv Reroute Impl ori / Maventa.Invoice.Reroute |
| Test codeunit | 99608 | Mav M3b Tests ori |

| Table 10075930 fields | 10077822–10077823 | Reroute Provider State / Reroute Action Key (durable successful read-back) |

| Test codeunit | 99622 | Mav Auth Locale Tests ori (issue #31) |

## Refusal reason allocations (issue #37)

| Codeunit | 10075971 | Maventa Refusal ori |
| Test codeunit | 99624 | Mav Refusal Tests ori |
| Table 10075930 field | 10077824 | Refusal Reason |
| Table 10075931 fields | 10077825–10077826 | Refusal Reason / Outcome HTTP Status |

Approved-call refusals use the shared sanitizer; read/sign-in SanitizedCode is unchanged.

| Enum | 10075970 | Maventa Ack Method ori (issue #34) |
| Table 10075931 field | 10077822 | Acknowledgement Method (issue #34) |
| Test codeunit | 99623 | Mav Invented Co Tests ori (issue #34) |
| Test codeunit | 99625 | Mav Conn Setup Tests ori (issue #35) |

## Approval connection record (issue #45)

| Table 10075930 field | 10077825 | Connection SystemId |
| Test codeunit | 99626 | Mav Appr Conn Tests ori |

## Receiving without a mark at Maventa (issue #54)

Fields 10077813 (table 10075925), 10077823 and 10077829 (table 10075928), enum values 10077813 and 10077814 (exchange state) and test codeunit 99627 are removed and free.

## Company webhooks (issue #62, replaces #59)

| Type | ID | Name |
|---|---|---|
| Table (temporary) | 10075932 | Maventa Webhook ori |
| Page | 10075939 | Maventa Webhooks ori |
| Page | 10075940 | Maventa Webhook Register ori |
| Codeunit | 10075972 | Maventa Webhook Mgt ori |
| Test codeunit | 99628 | Mav Webhook Tests ori |

Codeunit and enum value IDs 10076423 to 10076425 (the message types of #59, never released) are free.

Webhooks are managed only by a person on the page that opens from Maventa Setup, and there is no message type (Gunnar 01.01.2027: no secret may pass through the assistant or a stored message). These writes need a confirmation instead of an approval; every other write keeps its approval. The pages are in `MAV Admin ori` and the Foundation Full role, not in the read roles.

The password is plain text only in the field of the register dialog, until `AcceptPassword` moves it to `SecretText`. Procedures that see the password or the raw list are `[NonDebuggable]`, and so are the global variables that hold them: the attribute on a called procedure does not protect its caller or a global variable. AL does not allow the attribute on a trigger (AL0187), so `OnValidate` of the password field and `OnRun` only call a protected procedure. `TextProperty` and `IsTextToken` in `Maventa Contract Parts ori` have it too, because they read the raw list. No text from a Maventa answer reaches a message: only the HTTP status and a code from the fixed list in `KnownCode`. The temporary table never holds user information or a query, because page inspection shows its fields.

Same address (ruling 01.01.2027): user name and password are ignored, scheme and host ignore case, a missing port is 443, and port, path and query are exact. Events are not part of the match; other events or several matches send nothing. The old subscription is deleted only after a new one with another ID is confirmed.
