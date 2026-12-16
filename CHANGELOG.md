# Changelog

## [Unreleased]

- Scaffold (#1): app object range moved to 10075920-10075984. Codeunit 10075920 `Maventa Registration ori` registers the app with Foundation's `App Registry ori`; codeunit 10075921 `Maventa App Status ori` answers `OnGetAppStatus` for its own app id (not ready, one note in English and Icelandic); permission sets 10075920-10075922 and extensions 10075923-10075924 for the Foundation Full and Read roles. Icelandic translation file added. Tests: codeunit 99600 and permission set 99601.

## [28.0.0.0] - 2026-12-16

- Repository set up: build pipeline, source guards and app manifests. No AL objects yet.
