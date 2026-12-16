# Bifröst Maventa

**App name:** Bifrost Maventa
**Publisher:** Origo — **Version:** 28.0.0.0 — **Target:** Cloud (BC 28, runtime 17.0)
**App ID:** `95501eac-4ebf-4b40-80d2-195d90bb7971` — **Test app ID:** `0fe177fe-945e-4aec-b667-c10117a9015c`
**Object ID range:** 10075920–10075984 (tests 99600–99699) — **Namespace:** `Origo.Bifrost.Maventa`

Bifrost Maventa will connect Business Central to the [Maventa](https://documentation.maventa.com/) e-invoicing network
through Bifröst message types: sending and receiving electronic invoices and business documents, delivery status and
recipient lookups. It is a feature app on Bifrost Foundation and depends on no other Bifröst app.

**Status:** scaffold. The app installs, registers itself with Bifrost Foundation and reports that no message types are available yet. No message types and no calls to Maventa.

---

## Object ranges

| Object | Range |
| --- | --- |
| App (`app/`) | 10075920-10075984 |
| Test app (`test/`) | 99600-99699 |

---

## Documentation

All public documentation lives in the [businesscentralal/bifrost](https://github.com/businesscentralal/bifrost)
site repository and is published at <https://docs.bifrost.origo.is>.

| What | Where |
| --- | --- |
| Product documentation | <https://docs.bifrost.origo.is/en-us/maventa/> |
| Bifröst documentation home | <https://docs.bifrost.origo.is> |
| Release notes | [CHANGELOG.md](CHANGELOG.md) |

---

## Dependencies

| App | ID | Publisher | Version |
| --- | --- | --- | --- |
| Bifrost Foundation | `7505e808-6e52-4b96-a328-82573391297a` | Origo | 28.0.24.0 |

---

## Repository layout

| Folder | Content |
| --- | --- |
| `app/` | The AppSource app (`Bifrost Maventa`), registration, app status and permission sets; no message types yet |
| `test/` | Test app (`Bifrost Maventa - Tests`) |
| `tools/` | Pipeline guard scripts |
| `.AL-Go/`, `.github/`, `.alpaca/` | AL-Go for GitHub / COSMO Alpaca pipeline configuration |
