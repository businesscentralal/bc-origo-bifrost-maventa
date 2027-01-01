# Register a company webhook

```json
{"type":"Maventa.Webhook.Register","data":{"connectionCode":"XTEST","address":"https://example.invalid/webhook?key=example","events":["DOCUMENTS.*.RECEIVED"]}}
```

Register reads the company list first. An existing subscription with the same address and event set returns `alreadyRegistered: true` and its `webhookId`, without an approval or POST. Scheme and host ignore case; path and query stay exact. Events are compared as a set, so order and repeats do not matter. This covers sequential requests, not simultaneous registrations.

For a new subscription, the answer contains `approvalRequired`, `approvalId`, `pageReference` and localized `nextStep`. A person approves on **Maventa Approvals**. Repeat the same request with `approvalId` within 15 minutes, including the address again. The approved call reads the list again before sending one POST to `/v1/company/notifications`, with `destination_type: WEBHOOK`, `destination` and `events`. The caller needs **MAV Admin ori** and the token requests `company:read company:write`.

| Field | Rule |
| --- | --- |
| `connectionCode` | Required, 1–20 characters; enabled customer connection in this BC company. |
| `address` | Required HTTPS address without user information, whitespace or a fragment. Never stored or returned by this operation. |
| `events` | Optional array. Missing, null or [] means `DOCUMENTS.*.RECEIVED`. Names use uppercase parts separated by dots, with `*` occupying a whole part. Single-part names such as `UNACKNOWLEDGED_WEBHOOKS` are accepted. |
| `approvalId` | Omit for the first list read and preparation; supply the returned UUID after personal approval. Bound to the connection record, credential revision, host, events and SHA-256 of the exact address. |

Another address or other events make a new subscription and can give the same event twice. A playbook or job that contains the address keeps its own copy; Register redacts both its initial and approved requests. Redaction is committed before parsing or checking the request, so an invalid array or other unsupported shape cannot leave its address in the message log. Supply a JSON object with the documented fields. Only the host, normalized events and address digest are stored in the approval.

Documented event patterns are `DOCUMENTS.*.DELIVERED`, `DOCUMENTS.*.DELIVERY_CONFIRMED`, `DOCUMENTS.*.FAILED`, `DOCUMENTS.*.RECEIVED`, `DOCUMENTS.INVOICE.TAX_REPORTING`, `NETWORKS.*` and `UNACKNOWLEDGED_WEBHOOKS`. For invoices, use `DOCUMENTS.INVOICE.RECEIVED`, `DOCUMENTS.INVOICE.DELIVERED`, `DOCUMENTS.INVOICE.DELIVERY_CONFIRMED` or `DOCUMENTS.INVOICE.FAILED`. Maventa does not check event names: a misspelt name never matches. See [Maventa event types](https://documentation.maventa.com/integration-guide/integration-tools/webhooks/#event-types).

# List company subscriptions

```json
{"type":"Maventa.Webhooks.List","data":{"connectionCode":"XTEST"}}
```

List calls GET `/v1/company/notifications` with `company:read`. It takes only `connectionCode` and needs **BIFROST MAVRead ori**. The answer contains company `WEBHOOK` IDs, host names and the provider event names as returned, including unusual names. It never includes paths, queries or user information, even for subscriptions created outside Business Central. `VENDOR_WEBHOOK` is excluded throughout.

# Remove a company subscription

```json
{"type":"Maventa.Webhook.Delete","data":{"connectionCode":"XTEST","webhookId":"00000000-0000-0000-0000-000000000059"}}
```

Delete reads the company list before preparing approval. An unknown ID is refused with no approval and no DELETE. A known company `WEBHOOK` ID returns `approvalId` and `pageReference`. After personal approval, repeat with `approvalId`; Delete reads the list again before one DELETE to `/v1/company/notifications/{id}`. It never takes an address. It removes only the provider subscription, never BC data or documents. It needs **MAV Admin ori** and `company:read company:write`. If the subscription disappears before the approved read, or Maventa returns DELETE 404, the answer says it does not exist.

# Refusals and uncertain outcomes

An unreadable or refused list prevents both writes. A failed sign-in or list read after an approved claim records **Failed**: no write was sent. Sign-in refusals (HTTP 400, 401 and 403) and operation refusals with HTTP 401 or 403 name the company ID and API keys and the API-key owner's right to read and change company settings. A POST 400 is an ordinary public-address error. Definite refusal errors retain HTTP status and a bounded provider code; provider prose is omitted if it contains a path or query component, including URL-encoded forms and JSON-escaped provider text. The address and provider text are compared as sent, URL-decoded once and URL-decoded twice. Decoded provider strings are checked before masking or truncation so neither operation can expose a remaining key fragment. Safe ordinary prose is retained. An address secret echoed as a provider code is also omitted.

Writes are never retried. A completed approval returns `completed` and `alreadyProcessed` without another provider call. A write that may have left but has no reliable answer records **Unknown**, including 5xx and other unlisted non-success HTTP statuses. Repeating that approval reads the list and reports `reconciled`, `subscriptionExists`, `writeOutcomeUnknown` and the matching ID when present; it never repeats the POST or DELETE. The list shows the current state, without claiming proof of which call produced it. Only definite refusals (400, 401, 403, 404, 409 and 422) record **Failed** after a write. A 201 without a usable ID records completion and directs the caller to List.

# Start receiving from an event

1. Start the ordinary receive steps in a job queue with a job queue category.
2. Prevent overlapping runs of the receiving playbook. Each document can produce an event, and an event can arrive more than once.
3. Keep a scheduled fetch a couple of times a day as a safety net. Maventa removes a subscription after 30 days of failed deliveries without notice.

Help chapters are English in both 1033 and 1039. Catalogue descriptions, refusals and next steps are translated into Icelandic. Tests use mocks only and make no Maventa call.
