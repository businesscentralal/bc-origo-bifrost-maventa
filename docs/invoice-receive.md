# Receive invoices as Incoming Documents

1. Select an enabled customer connection whose receiving owner is Maventa. A company with Iceland DocEx installed is refused. Receiving needs the **MAV Receive** permission set.
2. Prepare the request with `Maventa.Invoice.Receive`: either a UTC `from`/`to` window or one or more invoice ids (no upper limit; each id is fetched and imported on its own). An id whose provider answer has no valid received time is refused before anything is staged. The first window of a connection needs an explicit `from`; later windows start 60 seconds before the completed point. Preparation reads nothing from Maventa.
3. Approve the prepared request. The approval binds the frozen window (or the id list) and cannot be reused for another one.
4. Run the approved request. Each page is read with the M3b list, detail and file reads. Per invoice, the Incoming Document, its attachments and the exchange claim are written in one local transaction. An invoice already claimed is reported as a duplicate. The cursor moves only after every page succeeded; id runs never move it.
5. When *Acknowledge Enabled* is on, one HANDLED acknowledgment is sent per newly imported invoice after the local commit. A replay of an acknowledged invoice sends nothing. An unclear outcome stays unclear until it is reconciled from the invoice actions; a failed acknowledgment never repeats the import.

*Acknowledge Enabled* defaults to off. On the shared stage account an acknowledgment changes event state for every other consumer: enable it only by agreement.

Runtime message help holds the request and response contracts. Help chapters are English in both locales; catalogue descriptions, refusals and next steps are translated.
