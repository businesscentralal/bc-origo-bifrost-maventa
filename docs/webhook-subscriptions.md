# Register a company webhook

```json
{"type":"Maventa.Webhook.Register","data":{"connectionCode":"XTEST","address":"https://example.invalid/webhook?key=example","events":["DOCUMENTS.*.RECEIVED"]}}
```

Prepare a company webhook subscription, then have a person approve it on **Maventa Approvals**. Repeat the same request with its `approvalId` within 15 minutes, including the address again. The caller needs **MAV Admin ori**. The provider token requests `company:read company:write`.

| Field | Rule |
| --- | --- |
| `connectionCode` | Required, 1–20 characters, enabled customer connection in this BC company. |
| `address` | Required HTTPS address, without user information, whitespace or a fragment. Never stored or returned. |
| `events` | Optional array. Missing or empty uses `DOCUMENTS.*.RECEIVED`. Uppercase dot-separated names; `*` occupies a whole part. Single-part names such as `UNACKNOWLEDGED_WEBHOOKS` are accepted. Ordering and duplicates do not matter. |
| `approvalId` | Omit to prepare; repeat with the returned nonempty UUID after personal approval. Bound to this connection record, credential revision, host, normalized events and the SHA-256 of the exact address. |

The approved request reads the company's subscriptions first. An identical address and event set returns `alreadyRegistered: true` and the existing `webhookId`, with no POST. Otherwise it sends one JSON POST to `/v1/company/notifications`, with `destination_type: WEBHOOK`, `destination` and `events`. A repeated completed approval returns `completed` and `alreadyProcessed` without another provider call.

# List company subscriptions

```json
{"type":"Maventa.Webhooks.List","data":{"connectionCode":"XTEST"}}
```

The caller needs **BIFROST MAVRead ori**. The provider token requests only `company:read`. The result contains `webhooks`, an array of `id`, `host` and `events` for company `WEBHOOK` subscriptions. The host excludes user information, port, path, query and fragment, including when the subscription was created outside Business Central. Partner `VENDOR_WEBHOOK` subscriptions are excluded.

# Remove a company subscription

```json
{"type":"Maventa.Webhook.Delete","data":{"connectionCode":"XTEST","webhookId":"00000000-0000-0000-0000-000000000059"}}
```

This also prepares a person's approval. Repeat with `approvalId` after approval. It reads the company's subscriptions, then sends one DELETE to `/v1/company/notifications/{id}` only for a matching company `WEBHOOK` ID. It removes the subscription at Maventa only; it never deletes a Business Central record or document. An unknown ID sends no DELETE. A DELETE returning 404 also means that the subscription does not exist.

An unreadable or refused list prevents both POST and DELETE. Sign-in refusals can mean a wrong company ID or API key, or missing provider scopes. A POST 400 is an ordinary public-address error. Error responses retain the HTTP status and a safe provider code; provider prose is omitted because it can echo a secret path or query, including encoded forms. The full address is absent from the queue request, approval, response, transport projection and telemetry.

Writes are never retried. After a timeout or uncertain outcome, read the list and reconcile before preparing another approval. The same approval cannot send a second write.

# Start receiving from an event

1. Start the ordinary receive steps in a job queue with a job queue category.
2. Prevent overlapping runs of the receiving playbook. Each document can produce an event, and an event can arrive more than once.
3. Keep a scheduled fetch a couple of times a day as a safety net. Maventa removes a subscription after 30 days of failed deliveries without notice.

Help chapters are English in both 1033 and 1039. Catalogue descriptions and local refusals are translated into Icelandic. Tests for this feature use mocks only and make no Maventa call.
