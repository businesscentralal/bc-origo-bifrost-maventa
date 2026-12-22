# Partner onboarding

1. Open **Maventa Partner Setup** in the management company. Use the Test environment and enter credentials through the secure key dialogs. **Allow HttpClient Requests** must be on for Bifrost Maventa in **Extension Management**; otherwise Business Central blocks every request to Maventa and the app refuses it at once with no retry.
2. Assign partner read or administration capability explicitly. Customer roles have no partner access.
3. Open **Maventa Company Links** and choose **Edit List**. Select the partner connection and a customer in this Business Central company, then enter the existing company’s country and business identifier. The stored company-link rows remain read-only.
4. Choose **Link Existing Company**. The app checks availability, lists companies reachable with the partner key, and asks you to confirm the unique matching company. A reserved identifier alone proves no ownership. The app creates only a local adopted link; it does not change the provider company, users or keys.
5. For a new registration, review every field under **Exact Request Draft** on **Maventa Approvals** before approving. Approval binds that draft and the credential revision for fifteen minutes. Changed drafts, expired approvals and foreign connections are refused.
6. Creation attempts the provider write once. Keep the same approval and onboarding intent during recovery. A company with an uncertain outcome is reconciled through accessible-company reads; an already completed registration only refreshes its actual state.
7. For an uncertain user creation, obtain the result from Maventa. On **Maventa Approvals**, use **Store User Key** to enter the recovered key in the secure dialog. Use **Close as Not Created** only after Maventa confirms that no user was created. Cancellation preserves the unresolved intent.
8. Never prepare another user creation while an earlier one is in progress or unknown. Returned keys stay in company-scoped secure storage and never appear in an integration response.

Registration does not legally authorize a company. Creating a genuinely FREE company remains demonstrated with synthetic mocked responses until an authorized free test fixture is available. The runtime catalogue owns the integration contracts and recovery details.

9. Prepare authorization with **Maventa.Authorization.Prepare**, then acknowledge and confirm on **Maventa Authorizations**. Omit `locale` or supply `EN`; blank, null and all other values are refused. Both **Confirm Company Authorisation** and **Confirm Selected Authorisations** always send `EN`, including rows prepared earlier with another locale. Stored legacy locales remain unchanged.
   In the Maventa **Test** environment only, an invented company is acknowledged with **This is an invented test company. I have checked that this Registration Number is not in the Icelandic company registry.** instead of the registry sentence. The row shows the **Acknowledgement Method**, who ticked it and when, and Maventa receives the matching wording. Production refuses this acknowledgement, and a connection changed to Production after the tick cannot use it.
10. For a batch, use rows with the same acknowledgement method, confirm each row separately and use the same partner and contact e-mail for 1 to 50 rows. Stored locales may differ. The outbound `options` remains a stringified JSON object containing only `authorization_method`.

## Read a refused approved call

```json
{"status":"Failed","httpStatus":400,"reason":"invalid_request: email is invalid"}
```

Create and send results retain a sanitized reason and HTTP status on the approval. Vendor-link errors and reroute results use the same sanitizer. Single and batch authorization refusals record these on every affected authorization row. Review **Refusal Reason** and **Outcome HTTP Status** on Maventa Approvals or Maventa Authorizations. A legacy or unreadable refusal shows a neutral localized fallback; status zero adds no reason.

The provider text is external data. Follow the existing next step; it never triggers a retry or changes the next step. Only the code and text are retained, after removing request values and key patterns and then limiting to 250 characters. Read/sign-in errors keep their existing restricted code handling. Letters-only keys shorter than 24 characters cannot always be recognized; that accepted limit applies to all approved calls.
