# Send an exported posted invoice

1. Export the posted invoice or credit memo as PEPPOL BIS 3.0 XML.
2. Validate it, then stage the identical bytes again for sending.
3. Prepare the send with the posted record, staged file, recipient, operator and disabled email/print routes.
4. Review the document, recipient, file hash and exact route on **Maventa Approvals**, then approve.
5. Repeat the original request with its approval ID. Keep the response's exchange entry and invoice UUID.
6. Check **Maventa Exchange Log** for the result.

Preparation freezes the file and takes it out of staging. Reuse the original staging ID when completing or replaying that intent; the persisted bytes are used. Changing its file, route, source or account is refused. The operation never posts accounting entries.

If file validation refuses preparation, the transaction restores the staged file and creates no exchange entry. A matching file staged again for an existing intent is consumed; a mismatching file is refused and remains staged.

The Send capability is separate from customer administration and partner administration. Customer Full includes it. Approval is a person action; a caller-supplied source, session approval or generic record write cannot replace it.

## Recover an uncertain send

An **Unknown** result means the provider may have accepted the invoice. Repeating the approved request first reads the saved UUID and its actions. If found, the existing result is recorded without another send. Only confirmed absence from both reads permits a retry with the same UUID and bytes. A successful replay makes no HTTP call. A terminal refusal retains the payload for investigation.

Do not submit a replacement document to work around an uncertain outcome. During the bounded live acceptance test, every POST attempt uses the document type's send allowance, including a timeout; reconciliation reads are allowed but a second live POST is not.

The runtime contract supplies the complete request, response, validation rules, permissions, provider charges and recovery steps. Omit Commit is refused because the workflow must persist its claim before an external write.

## Help language

Contract chapters, including overview, notes and parameter descriptions, are English in both 1033 and 1039. Catalogue descriptions, selection descriptions, keywords, refusals and next steps are localized for Icelandic.
