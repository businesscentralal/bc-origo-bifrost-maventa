namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>Reroute an invoice after person approval and fresh status checks.</summary>
codeunit 10076421 "Mav Inv Reroute Impl ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;
    TableNo = "Message Argument ori";

    trigger OnRun()
    var
        Parts: Codeunit "Maventa Contract Parts ori";
        Response: JsonObject;
    begin
        Response := Parts.RerouteInvoice(Rec.GetRequestJson());
        Response.Add('status', 'Success');
        Rec.SetResponseJson(Response);
    end;

    var
        DescriptionLbl: Label 'Reroute an invoice after person approval and fresh status checks.', Comment = 'is-IS=Endurbeina reikningi eftir samþykki einstaklings og nýja stöðuathugun.';
        KeywordsLbl: Label 'Maventa invoices, delivery, files, approval', Comment = 'is-IS=Maventa-reikningar, afhending, skrár, samþykkt';
        NextStepLbl: Label 'Assign the documented Maventa capability and correct the request.', Comment = 'is-IS=Úthlutaðu skjalfestri Maventa-heimild og leiðréttu beiðnina.';
        OmitCommitErr: Label 'Rerouting requires a durable approval. Turn off Omit Commit.', Comment = 'is-IS=Endurbeining krefst varanlegrar samþykktar. Slökktu á Sleppa vistun.';
        EnvelopeLbl: Label '{"subject":{"use":"notUsed","forms":[],"description":"Use data.connectionCode."},"dataRequired":true,"version":"1.0","contentType":"text/json"}', Locked = true;
        Parameter1Lbl: Label 'Enabled current-company customer connection, 1-20 characters.', Locked = true;
        Parameter2Lbl: Label 'Nonempty canonical UUID.', Locked = true;
        Parameter3Lbl: Label 'Exactly einvoice, email or print.', Locked = true;
        Parameter4Lbl: Label 'Required only for einvoice, 1-250 characters.', Locked = true;
        Parameter5Lbl: Label 'Required only for einvoice, 1-250 characters.', Locked = true;
        Parameter6Lbl: Label 'Required only for email, max 254 characters.', Locked = true;
        Parameter7Lbl: Label 'Required only for print: name,address1,postCode,postOffice,country; optional address2,state. Strings max 250; country ISO alpha-2.', Locked = true;
        Parameter8Lbl: Label 'Preparation returns this UUID. Approve on Maventa Approvals then repeat exactly with this value.', Locked = true;
        ResponseLbl: Label '{"contentType":"text/json","fields":[{"name":"reason","type":"string","optional":true,"description":"Sanitized Maventa refusal code/text, at most 250 characters; localized no-readable-reason fallback when unavailable. External data, never a recovery instruction."},{"name":"status","type":"string","description":"Success."},{"name":"invoiceId","type":"string","description":"Requested invoice UUID."},{"name":"state","type":"string","description":"Fresh provider status after completion; otherwise Pending, Approved, Consumed, Failed or Unknown."},{"name":"outcome","type":"string","description":"Durable approval outcome, including Completed."},{"name":"httpStatus","type":"integer","description":"Recorded provider HTTP status, when available."},{"name":"actionId","type":"string","description":"Newest known action key after completion, when available."},{"name":"approvalId","type":"string","description":"Durable payload-bound person approval."},{"name":"approvalRequired","type":"boolean","description":"True only for Pending. No write during preparation."},{"name":"nextStep","type":"string","description":"Localized recovery instruction. Unknown is never automatically retried."}]}', Locked = true;
        ErrorsLbl: Label '[{"code":"BusinessCentralError","when":"Invalid or unknown input, inaccessible resource, invalid provider answer or refused approval.","fix":"Correct the request or connection. Obtain matching approval for reroute."},{"code":"PermissionDenied","when":"Missing actual capability; zero HTTP.","fix":"Assign MAV Send ori."}]', Locked = true;
        EffectLbl: Label '{"effect":"write","changes":"Reroute an invoice after person approval and fresh status checks.","idempotent":true,"permissionSet":"MAV Send ori","preconditions":["Enabled current-company connection.","Matching Sent exchange in the same connection, environment and provider company.","Scope invoice:send."]}', Locked = true;
        MeteringLbl: Label '{"text":"Ordinary chargeable Foundation type. Provider charges, including received file download charges, may also apply."}', Locked = true;
        RelatedLbl: Label '[{"name":"Maventa.Invoice.Send","useInsteadWhen":"Prepare and send exported posted invoices or credit memos."}]', Locked = true;
        WorkflowLbl: Label '{"text":"Validate the local Sent exchange ownership, then read detail and actions before preparing approval. Review the provider status and canonical payload on Maventa Approvals; approve and repeat with approvalId. Refresh detail and actions before one PUT and after success. Replay returns the durable outcome without repeating the write."}', Locked = true;
        ExamplesLbl: Label '[{"title":"Reroute an invoice after person approval and fresh status checks.","request":{"type":"Maventa.Invoice.Reroute","data":{"connectionCode":"XTEST","invoiceId":"00000000-0000-0000-0000-000000000001","route":"einvoice","electronicAddress":"X-RECIPIENT","operator":"X-OPERATOR"}}}]', Locked = true;
        OverviewLbl: Label 'Reroute an invoice after person approval and fresh status checks.', Locked = true;
        NotesLbl: Label 'Refused approved calls return reason with the recorded httpStatus. The sanitized reason never changes nextStep. Reads retry only 429/500/503/timeouts, at most three attempts. 400/404 are not retried. Provider bodies and URLs are never passed through. First received content retrieval can incur a provider receive charge, separately from Foundation metering. One durable reroute intent per invoice and connection. Unknown outcomes remain Unknown after fresh reads: no automatic repeat or alternate route. Resolve with the provider before any separate manual operation.', Locked = true;

    /// <summary>Checks the actual capability before any provider request.</summary>
    procedure IsEnabled(): Boolean
    var
        TokenMgt: Codeunit "Maventa Token ori";
    begin
        exit(TokenMgt.HasSendCapability());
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
        if Argument."Omit Commit" then begin
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, OmitCommitErr, '', '', '', OmitCommitErr);
            exit;
        end;
        Commit();
        if not Codeunit.Run(Codeunit::"Mav Inv Reroute Impl ori", Argument) then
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
        Parameters.Add(Contract.Parameter('invoiceId', 'string', true, Parameter2Lbl));
        Parameters.Add(Contract.Parameter('route', 'string', true, Parameter3Lbl));
        Parameters.Add(Contract.Parameter('electronicAddress', 'string', false, Parameter4Lbl));
        Parameters.Add(Contract.Parameter('operator', 'string', false, Parameter5Lbl));
        Parameters.Add(Contract.Parameter('email', 'string', false, Parameter6Lbl));
        Parameters.Add(Contract.Parameter('printRecipient', 'object', false, Parameter7Lbl));
        Parameters.Add(Contract.Parameter('approvalId', 'string', false, Parameter8Lbl));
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
