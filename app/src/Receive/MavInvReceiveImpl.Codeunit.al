namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>Import received Maventa invoices as Incoming Documents after person approval, then optionally acknowledge them.</summary>
codeunit 10076422 "Mav Inv Receive Impl ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;
    TableNo = "Message Argument ori";

    trigger OnRun()
    var
        Receive: Codeunit "Maventa Receive Mgt ori";
        Response: JsonObject;
    begin
        Response := Receive.Execute(Rec.GetRequestJson());
        Response.Add('status', 'Success');
        Rec.SetResponseJson(Response);
    end;

    var
        DescriptionLbl: Label 'Import received Maventa invoices as Incoming Documents after person approval, then optionally acknowledge them.', Comment = 'is-IS=Flytja móttekna Maventa-reikninga inn sem innkomin skjöl eftir samþykkt einstaklings og staðfesta þá valfrjálst.';
        KeywordsLbl: Label 'Maventa invoices, receive, incoming documents, acknowledge, approval', Comment = 'is-IS=Maventa-reikningar, móttaka, innkomin skjöl, staðfesting, samþykkt';
        NextStepLbl: Label 'Assign the Maventa receive capability, select Maventa as receiving owner and correct the request.', Comment = 'is-IS=Úthlutaðu Maventa-móttökuheimild, veldu Maventa sem eiganda móttöku og leiðréttu beiðnina.';
        EnvelopeLbl: Label '{"subject":{"use":"notUsed","forms":[],"description":"Use data.connectionCode."},"dataRequired":true,"version":"1.0","contentType":"text/json"}', Locked = true;
        Parameter1Lbl: Label 'Enabled current-company customer connection whose receiving owner is Maventa, 1-20 characters.', Locked = true;
        Parameter2Lbl: Label 'UTC window start. Required for the first window of a connection; later windows start 60 seconds before the completed point.', Locked = true;
        Parameter3Lbl: Label 'UTC window end, not in the future; defaults to now. Not allowed with invoiceIds.', Locked = true;
        Parameter4Lbl: Label 'One or more distinct invoice UUIDs of received invoices, with no upper limit (each id is fetched and imported on its own), run separately from the window and never moving the cursor.', Locked = true;
        Parameter5Lbl: Label 'Approval id returned by the preparation request; the window or id list is read back from it.', Locked = true;
        ResponseLbl: Label '{"contentType":"text/json","fields":[{"name":"status","type":"string","description":"Success."},{"name":"approvalId","type":"string","description":"Approval of this exact window or id list."},{"name":"state","type":"string","description":"Pending until a person approves, then Completed."},{"name":"approvalRequired","type":"boolean","description":"True while a person must approve."},{"name":"imported","type":"array","description":"Per invoice: invoiceId, incomingDocumentId, entryNo, entryId."},{"name":"duplicates","type":"array","description":"Invoice ids that already had an Incoming Document."},{"name":"pendingAcknowledgments","type":"integer","description":"Number of rows in openAcknowledgments."},{"name":"openAcknowledgments","type":"array","description":"One row per imported invoice of this approval, its id list or its window (from and to included) that Maventa does not yet show as handled. The invoice stays imported. Always the current state, also when a completed approval is repeated; empty in a run while acknowledgment is off. Per row: invoiceId; outcome (Refused = Maventa refused the last attempt, Unclear = no confirmed answer); httpStatus (HTTP status of the last attempt, 0 = no answer); reason (cleaned reason Maventa gave, or a text saying that none is recorded; empty for Unclear); attempted (true only when this run sent an acknowledgment for the invoice; false when an action read failed, when an earlier attempt may still be in progress, and always when a completed approval is repeated; httpStatus and reason then belong to the last attempt that was sent)."},{"name":"nextStep","type":"string","description":"Localized next step."}]}', Locked = true;
        ErrorsLbl: Label '[{"code":"BusinessCentralError","when":"Invalid input, owner not Maventa, Iceland DocEx installed, first window without from, approval for another window, an id of a sent invoice or an id whose provider answer has no valid received time (refused before any file is staged), invalid provider answer or a local import failure. Nothing partial is committed for the failing invoice.","fix":"Correct the request or setup and repeat with the same approvalId."},{"code":"BusinessCentralError","when":"Maventa did not return the invoice as an XML invoice or credit note: an HTTP status other than 200, a body that is not well-formed XML or another root element. The refusal names the invoice id, HTTP status and content type, never the content. Nothing is imported for this invoice and the cursor stays.","fix":"Check the invoice in Maventa and repeat."},{"code":"PermissionDenied","when":"Missing the receive capability; zero HTTP.","fix":"Assign MAV Receive ori."}]', Locked = true;
        EffectLbl: Label '{"effect":"write","changes":"Creates Incoming Documents with their attachments, a unique exchange claim per provider document and moves the receive cursor. Sends HANDLED once per document only when acknowledgment is enabled. Posts nothing and deletes nothing.","idempotent":true,"permissionSet":"MAV Receive ori","preconditions":["Receiving owner Maventa.","Iceland DocEx not installed.","Person approval of the exact window or id list."]}', Locked = true;
        MeteringLbl: Label '{"text":"Ordinary chargeable Foundation type. Provider charges for received documents may also apply."}', Locked = true;
        RelatedLbl: Label '[{"name":"Maventa.Invoices.List","useInsteadWhen":"Only read the received invoices of a window."},{"name":"Maventa.Invoice.Get","useInsteadWhen":"Read one invoice with its actions."}]', Locked = true;
        WorkflowLbl: Label '{"text":"Prepare, let a person approve on Maventa Approvals, then repeat with approvalId. Each invoice document is imported as Peppol BIS 3.0 XML, as the main attachment, and the attachments of the invoice follow. Each document is imported atomically and committed before HANDLED. A refused or unclear acknowledgment does not undo the receive: the invoice stays imported and is listed in openAcknowledgments. A person reads the reason there or in Maventa Exchange Log, corrects the cause and repeats the same invoiceIds with a new approval while acknowledgment is enabled. That run first reads the invoice actions, sends HANDLED again only when they do not show the invoice as handled, and never repeats the import."}', Locked = true;
        ExamplesLbl: Label '[{"title":"Prepare the first window.","request":{"type":"Maventa.Invoice.Receive","data":{"connectionCode":"XTEST","from":"2026-12-01T00:00:00Z","to":"2026-12-02T00:00:00Z"}}}]', Locked = true;
        OverviewLbl: Label 'Import received Maventa invoices into Incoming Documents without duplicates, after person approval.', Locked = true;
        NotesLbl: Label 'Reads retry only 429/500/503/timeouts, at most three attempts; the acknowledgment PATCH is never retried by the transport. A refused acknowledgment is not a failed receive: status stays Success and the invoice stays imported, so do not import it again. If the invoice actions cannot be read before a retry, nothing is sent and the acknowledgment stays open. Windows are paged without a whole-workload cap. The window start uses a 60-second overlap; duplicates are recognized by the unique claim. Acknowledgment is off by default and its event state is shared with other integrations of the Maventa company.', Locked = true;

    /// <summary>Checks the actual capability before any provider request.</summary>
    procedure IsEnabled(): Boolean
    var
        Tokens: Codeunit "Maventa Token ori";
    begin
        exit(Tokens.HasReceiveCapability());
    end;

    /// <summary>Uses the customer connection as filter context.</summary>
    procedure GetFilterTableNo(): Integer
    begin
        exit(Database::"Maventa Setup ori");
    end;

    /// <summary>Returns localized catalogue text.</summary>
    procedure GetDescription(): Text[250]
    begin
        exit(DescriptionLbl);
    end;

    /// <summary>Returns localized search keywords.</summary>
    procedure GetKeywords(): Text
    begin
        exit(KeywordsLbl);
    end;

    /// <summary>Returns localized selection guidance.</summary>
    procedure GetSelectionDescription(): Text
    begin
        exit(DescriptionLbl);
    end;

    /// <summary>Declares the business direction.</summary>
    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit(Enum::"Msg Direction ori"::Inbound);
    end;

    /// <summary>Uses Foundation licensing and the isolated execution boundary.</summary>
    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    begin
        Argument.AssertIsLicensed();
        Argument.AssertVersion1();
        if not IsEnabled() then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PermissionDenied, DescriptionLbl, '', '', '', NextStepLbl);
            exit;
        end;
        if not Codeunit.Run(Codeunit::"Mav Inv Receive Impl ori", Argument) then
            Argument.RespondWithLastError();
    end;

    /// <summary>Returns the English envelope contract chapter.</summary>
    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    begin
        Envelope.ReadFrom(EnvelopeLbl);
        exit(true);
    end;

    /// <summary>Returns the English parameters contract chapter.</summary>
    procedure GetParameters(var Parameters: JsonArray): Boolean
    var
        Contract: Codeunit "Msg Contract Mgt ori";
    begin
        Parameters.Add(Contract.Parameter('connectionCode', 'string', true, Parameter1Lbl));
        Parameters.Add(Contract.Parameter('from', 'string', false, Parameter2Lbl));
        Parameters.Add(Contract.Parameter('to', 'string', false, Parameter3Lbl));
        Parameters.Add(Contract.Parameter('invoiceIds', 'array', false, Parameter4Lbl));
        Parameters.Add(Contract.Parameter('approvalId', 'string', false, Parameter5Lbl));
        exit(true);
    end;

    /// <summary>Returns the English response contract chapter.</summary>
    procedure GetResponse(var Response: JsonObject): Boolean
    begin
        Response.ReadFrom(ResponseLbl);
        exit(true);
    end;

    /// <summary>Returns the English errors contract chapter.</summary>
    procedure GetErrors(var Errors: JsonArray): Boolean
    begin
        Errors.ReadFrom(ErrorsLbl);
        exit(true);
    end;

    /// <summary>Returns the English effect contract chapter.</summary>
    procedure GetEffect(var Effect: JsonObject): Boolean
    begin
        Effect.ReadFrom(EffectLbl);
        exit(true);
    end;

    /// <summary>Returns the English metering contract chapter.</summary>
    procedure GetMetering(var Metering: JsonObject): Boolean
    begin
        Metering.ReadFrom(MeteringLbl);
        exit(true);
    end;

    /// <summary>Returns the English related contract chapter.</summary>
    procedure GetRelated(var Related: JsonArray): Boolean
    begin
        Related.ReadFrom(RelatedLbl);
        exit(true);
    end;

    /// <summary>Returns the English workflow contract chapter.</summary>
    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    begin
        Workflow.ReadFrom(WorkflowLbl);
        exit(true);
    end;

    /// <summary>Returns the English examples contract chapter.</summary>
    procedure GetExamples(var Examples: JsonArray): Boolean
    begin
        Examples.ReadFrom(ExamplesLbl);
        exit(true);
    end;

    /// <summary>Returns the English overview.</summary>
    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := OverviewLbl;
        exit(true);
    end;

    /// <summary>Returns the English notes.</summary>
    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := NotesLbl;
        exit(true);
    end;

    /// <summary>No target record is required.</summary>
    procedure GetTarget(var Target: JsonArray): Boolean
    begin
        exit(false);
    end;
}
