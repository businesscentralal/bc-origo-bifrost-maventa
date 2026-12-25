# Partner onboarding

1. Open **Maventa Partner Setup** in the management company. Use the Test environment and enter credentials through the secure key dialogs. **Allow HttpClient Requests** must be on for Bifrost Maventa in **Extension Management**; otherwise Business Central blocks every request to Maventa and the app refuses it at once with no retry.
2. Assign partner read or administration capability explicitly. Customer roles have no partner access.
3. Open **Maventa Company Links** and choose **Edit List**. Select the partner connection and a customer in this Business Central company, then enter the existing company’s country and business identifier. The stored company-link rows remain read-only.
4. Choose **Link Existing Company**. The app checks availability, lists companies reachable with the partner key, and asks you to confirm the unique matching company. A reserved identifier alone proves no ownership. The app creates only a local adopted link; it does not change the provider company, users or keys. A free identifier points you to a new company (step 5 onwards). A reserved company that your key cannot reach needs Maventa partner support (below).
5. For a new registration, review every field under **Exact Request Draft** on **Maventa Approvals** before approving. Approval binds that draft, the connection record and the credential revision for fifteen minutes. Deleting the connection closes its open approvals as **Expired**; a connection created again with the same code needs new requests. Changed drafts, expired approvals and foreign connections are refused.
6. Creation attempts the provider write once. Keep the same approval and onboarding intent during recovery. A company with an uncertain outcome is reconciled through accessible-company reads; an already completed registration only refreshes its actual state.
7. For an uncertain user creation, obtain the result from Maventa. On **Maventa Approvals**, use **Store User Key** to enter the recovered key in the secure dialog. Use **Close as Not Created** only after Maventa confirms that no user was created. Cancellation preserves the unresolved intent.
8. Never prepare another user creation while an earlier one is in progress or unknown. Returned keys stay in company-scoped secure storage and never appear in an integration response.

Registration does not legally authorize a company. Creating a genuinely FREE company remains demonstrated with synthetic mocked responses until an authorized free test fixture is available. The runtime catalogue owns the integration contracts and recovery details.

9. Prepare authorization with **Maventa.Authorization.Prepare**, then acknowledge and confirm on **Maventa Authorizations**. Omit `locale` or supply `EN`; blank, null and all other values are refused. Both **Confirm Company Authorisation** and **Confirm Selected Authorisations** always send `EN`, including rows prepared earlier with another locale. Stored legacy locales remain unchanged.
   In the Maventa **Test** environment only, an invented company is acknowledged with **This is an invented test company. I have checked that this Registration Number is not in the Icelandic company registry.** instead of the registry sentence. The row shows the **Acknowledgement Method**, who ticked it and when, and Maventa receives the matching wording. Production refuses this acknowledgement, and a connection changed to Production after the tick cannot use it.
10. For a batch, use rows with the same acknowledgement method, confirm each row separately and use the same partner and contact e-mail for 1 to 50 rows. Stored locales may differ. The outbound `options` remains a stringified JSON object containing only `authorization_method`.

## Read a refused approved call

```json
{"status":"Failed","httpStatus":400,"reason":"invalid_parameters: Request parameters are invalid; email is invalid; first_name is too long"}
```

Create and send results retain a sanitized reason and HTTP status on the approval. Vendor-link errors and reroute results use the same sanitizer. Single and batch authorization refusals record these on every affected authorization row. Review **Refusal Reason** and **Outcome HTTP Status** on Maventa Approvals or Maventa Authorizations. A legacy or unreadable refusal shows a neutral localized fallback; status zero adds no reason.

The provider text is external data. Follow the existing next step; it never triggers a retry or changes the next step. Only the code, the text and the texts in the `details` list are retained, after removing request values and key patterns. Names of request fields, such as `recipient_post_code`, stay readable. The details follow the text in the order received, separated by `; `. The reason holds 250 characters: when not all details fit, whole details are kept from the start (only the first one can be cut) and the reason ends with **(more left out)**, in the language of the session that recorded the refusal. A `details` value that is not a list of texts is ignored. Read/sign-in errors keep their existing restricted code handling. Letters-only keys shorter than 24 characters cannot always be recognized; and neither can a key shaped exactly like a field name (lower-case words joined by single underscores, with at most one digit at the end). These accepted limits apply to all approved calls.

## An existing company that your partner key cannot reach

Maventa has no usable API for taking over an existing company; partner support does it by hand. The app never sends anything to support and does not use the experimental takeover endpoints.

1. Create a Maventa user with `Maventa.PartnerUser.Create`: prepare the draft without `approvalId`, approve it on **Maventa Approvals**, then execute it with the approval id and the same onboarding id. If the outcome is unknown, recover it as in step 7; never create a second user.
2. Contact Maventa partner support yourself with the user's e-mail, the company name and the registration number.
3. On **Maventa Company Links**, select the partner connection, the customer and, in **Maventa User**, the user you created. Choose **Mark Request Sent**. The row shows **Waiting for Maventa support**, the date and the user's e-mail.
4. When support sends the company UUID, select the same customer and user, enter the UUID in **Company UUID** (masked) and choose **Link with Company UUID**. The app reads the company list with that user's key and links only when the company has the registration number on the customer card. Otherwise nothing changes.
5. The app then reads the company state. Maventa authorizes a company once: an already authorized company is not authorized again. Status reads for this link use the key of that user.

Status reads after company creation and through `Maventa.PartnerCompany.Status` use the user key stored on the company link when it differs from the partner connection's key. Links that share the partner key keep the partner sign-in. Existing created-company links need no data change.

## Set up the connection of a created company

A company that the app created has a stored user key, but sending uses a customer connection. A person with both **MAV PtnrAdmin ori** and **MAV Admin ori** does this on **Maventa Company Links** (Test environment only):

1. Select the company link. If no customer connection has this company yet, enter a new code in **Connection Code**.
2. Choose **Set Up Connection** and confirm. With several connections for the company, you choose one. If the connection already has a key, you are asked before it is replaced; No is the default.
3. The app first reads the company with the link's key. When the company ID matches, it copies the user key and the partner connection's vendor key inside the secret store and enables the connection. Saved tokens and open approvals are cleared. No key is shown.

If you cancel, or Maventa refuses the read or returns another company, an existing connection is not changed. A new connection is then left disabled and without keys, and the message says why.

The action is refused when the owner is not verified, the key does not belong to a user the app created (the partner's own key is always refused), a key is missing, the link belongs to another Business Central company, or an environment is not Test. A company that is not yet authorized is set up too, and the message says that it still needs authorization.
