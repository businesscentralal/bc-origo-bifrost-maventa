# Inspect delivery and retrieve invoice files

1. Select an enabled customer connection in the current company. Reading needs **Bifrost Maventa Read**; rerouting needs **Maventa Send**.
2. List sent or received invoices within a fixed UTC time window. Keep both timestamps and all filters unchanged while paging. Persist every successful page before advancing the window, and deduplicate by invoice ID. Received polling should overlap the preceding window by about a minute. A couple of times a day is enough.
3. Open the invoice detail to inspect its status, actions and available files. An unavailable optional delivered document does not mean that sending failed. An access refusal remains an error.
The listed files are the invoice's attachments. The list can be empty although the invoice has a document, because the document itself is not listed.
4. Retrieve only a file listed on that invoice. The original bytes are staged for the current caller and company with a file name, MIME type, byte count and SHA256. Provider download links are never followed. The first download of received content can incur a Maventa receive charge, separately from Foundation charges.

## Approve a reroute

Prepare exactly one electronic, email or print route and its recipient. The invoice must match a local Sent exchange in the same connection, environment and provider company. Preparation reads provider status and actions, then creates a pending approval showing that status; it makes no provider write. Invalid reads create no approval. On **Maventa Approvals**, inspect the provider status and complete canonical request and approve it as a person. Repeat the approved request to refresh invoice status and actions and issue one reroute. PENDING, DELIVERED and FAILED are not local eligibility restrictions: the person approves the request and the provider decides whether to accept it. A provider refusal is recorded as Failed with its HTTP status.

An uncertain outcome stays **Unknown**. Repeating the same request reads status and actions but never repeats the write or switches to an alternate route. Reconcile the outcome with Maventa before taking further action. After a successful PUT, a fresh read supplies the response state and optional newest actionId. A failed read-back stays Unknown. A completed replay returns the saved result without another provider call. The outcome field separately names the durable approval state, and nextStep points to Maventa.Invoice.Get.

The durable approval is bound to the connection record (not only its code), provider company, environment, invoice, route, recipient and credential revision. A changed payload or credential, expired approval, forged approval or refused confirmation cannot write. There is one durable reroute intent per invoice and connection; a rejected, expired or failed intent cannot be replaced through a new message. This version has no cancel or supersede message.

Runtime message help contains the request and response contracts. Help chapters are English in both locales; catalogue descriptions, refusals and next steps are translated into Icelandic. Reads retry only 429, 500, 503 and transport timeouts, with at most three attempts. Reroute writes never automatically retry.

Implementation source: adopted M3b story at bifrost-support commit `349e1f5d8bf9523ac55b8b2f08ead8c1aa279951`, blob `968dc27e58df5606ab69a99904267207f7b33539`, per issue #20 ruling 7903188036. AutoXChange schema 0.85.763 was rechecked on 21 December 2026; the selected endpoint inputs and response shapes match the adopted 0.85.760 contract. Live acceptance remains gated by the test-company verification evidence on #10.
