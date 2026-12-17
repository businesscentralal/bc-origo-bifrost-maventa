# Changelog

## [Unreleased]

- M1b follow-up (#4, verify-close 17.12.2026): a token with `expires_in` inside the 60-second renew margin now records its scope set and expiry (the token itself is still not cached), so `Maventa.Connection.Get` reports the scopes of the token it used instead of an empty or older set. Test `AC1_ShortLivedTokenScopes` in 99603. No new objects.
- M1b amendment (#4): Vendor.Link commits a refreshed token's cache metadata before the provider write and reconciliation read, so no database transaction is held across an external call. No new objects.
- M1b (#4): customer connection discovery and person-approved vendor linking, with immutable approval claims and reconciliation after uncertain outcomes. Unlink is a person-only Setup action with Cancel as the default. New table 10075927 `Maventa Company Link ori`, permission set 10075965 `MAV PtnrRead ori`, enum extension 10075950 `Maventa Message Types ori`, codeunits 10075969 `Maventa Contract Parts ori`, 10076405 `Mav Conn Get Impl ori`, 10076406 `Mav Vendor Link Impl ori`, and test codeunit 99603 `Mav M1b Tests ori`. Added approval states 10077811-10077813 and outcome fields 10077819-10077821. Customer readers gain no partner access or Business Central write permission. Runtime help documents both approval variants and the always-commit behavior. Exact observed stage vendor state `LINKED` is mapped; all unobserved values remain Unknown.

- M1a amendment 2 (#3): a refused extra-scope answer names only documented Maventa scope names and counts other words, so a key or token echoed in the token `scope` field never reaches the error text.
- M1a amendment (#3): normalize documented OAuth scope aliases, suppress unknown provider error codes and enforce the raw response byte cap before text decoding.

- M1a (#3): isolated customer and partner connections. Tables 10075925 `Maventa Setup ori`, 10075926 `Maventa Partner Setup ori`, 10075930 `Maventa Approval ori`; pages 10075933 `Maventa Setup ori`, 10075934 `Maventa Partner Setup ori`, 10075937 `Maventa Approvals ori`; page extension 10075945 `Maventa Navigation ori` (one action on the Bifröst page); enums 10075946 `Maventa Environment ori`, 10075948 `Maventa Receive Owner ori`, 10075949 `Maventa Approval State ori`; codeunits 10075951 `Maventa HTTP ori`, 10075952 `Maventa Token ori`, 10075953 `Maventa Approval Mgt ori`, 10075954 `Maventa Setup Events ori`; permission sets 10075964 `MAV Admin ori` and 10075966 `MAV PtnrAdmin ori`. `BIFROST MAVFull ori` now includes `MAV Admin ori`; the app registers `Maventa Setup ori` as its setup page. app.json adds the ranges 10076405-10076484 and 10077806-10077884. Tests: codeunit 99602. No message type.
- Scaffold (#1): app object range moved to 10075920-10075984. Codeunit 10075920 `Maventa Registration ori` registers the app with Foundation's `App Registry ori`; codeunit 10075921 `Maventa App Status ori` answers `OnGetAppStatus` for its own app id (not ready, one note in English and Icelandic); permission sets 10075920-10075922 and extensions 10075923-10075924 for the Foundation Full and Read roles. Icelandic translation file added. Tests: codeunit 99600 and permission set 99601.

## [28.0.0.0] - 2026-12-16

- Repository set up: build pipeline, source guards and app manifests. No AL objects yet.
