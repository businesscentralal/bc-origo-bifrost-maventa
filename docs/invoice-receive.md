# Receive invoices as Incoming Documents

1. Select an enabled customer connection whose receiving owner is Maventa. A company with Iceland DocEx installed is refused. Receiving needs the **MAV Receive** permission set.
2. Prepare the request with `Maventa.Invoice.Receive`: either a UTC `from`/`to` window or one or more invoice ids (no upper limit; each id is fetched and imported on its own). An id whose provider answer has no valid received time is refused before anything is staged. The first window of a connection needs an explicit `from`; later windows start 60 seconds before the completed point. Preparation reads nothing from Maventa.
3. Approve the prepared request. The approval binds the frozen window (or the id list) and cannot be reused for another one.
4. Run the approved request. Each page is read with the M3b list, detail and file reads, plus one read of the invoice document itself (`return_format=PEPPOLBIS30`). The document is imported as Peppol BIS 3.0 XML, as the main attachment, and the listed attachments follow; an empty list is not an error. An answer that is not an XML invoice or credit note (another HTTP status, content that is not well-formed XML or another root element) is refused with the invoice id, HTTP status and content type, nothing is imported for that invoice and the cursor stays. Per invoice, the Incoming Document, its attachments and the exchange claim are written in one local transaction. An invoice already claimed is reported as a duplicate. The cursor moves only after every page succeeded; id runs never move it.
5. Received invoices are tracked in Business Central. Nothing is changed at Maventa: the invoice keeps its status in Maventa's own screens. The exchange claim of each invoice, in state **Received**, is the record of what has been received, so a repeated run creates no second Incoming Document.

## How often to fetch

When received invoices are fetched on a schedule, a couple of times a day is enough. The app starts no schedule itself. Every run still needs approval by a person: the request must be approved and the approved run started within 15 minutes after it is prepared, so plan the runs for when someone can approve.

## First run and copied companies

A new installation or a new company has no list of earlier invoices, so the first run needs a start date (`from`). A company made with Copy Company has the list only up to the time of the copy; invoices that the original company receives later are not in it. Let only one of the two companies receive.

Runtime message help holds the request and response contracts. Help chapters are English in both locales; catalogue descriptions, refusals and next steps are translated.
