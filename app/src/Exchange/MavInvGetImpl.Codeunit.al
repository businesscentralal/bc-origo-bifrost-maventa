namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>Read invoice status, actions and file metadata.</summary>
codeunit 10076419 "Mav Inv Get Impl ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;
    TableNo = "Message Argument ori";

    trigger OnRun()
    var
        Parts: Codeunit "Maventa Contract Parts ori";
        Response: JsonObject;
    begin
        Response := Parts.GetInvoice(Rec.GetRequestJson());
        Response.Add('status', 'Success');
        Rec.SetResponseJson(Response);
    end;

    var
        DescriptionLbl: Label 'Read invoice status, actions and file metadata.', Comment = 'is-IS=Lesa stöðu reiknings, aðgerðir og lýsigögn skráa.';
        KeywordsLbl: Label 'Maventa invoices, delivery, files, approval', Comment = 'is-IS=Maventa-reikningar, afhending, skrár, samþykkt';
        NextStepLbl: Label 'Assign the documented Maventa capability and correct the request.', Comment = 'is-IS=Úthlutaðu skjalfestri Maventa-heimild og leiðréttu beiðnina.';
        EnvelopeLbl: Label '{"subject":{"use":"notUsed","forms":[],"description":"Use data.connectionCode."},"dataRequired":true,"version":"1.0","contentType":"text/json"}', Locked = true;
        Parameter1Lbl: Label 'Enabled current-company customer connection, 1-20 characters.', Locked = true;
        Parameter2Lbl: Label 'Nonempty canonical UUID.', Locked = true;
        Parameter3Lbl: Label 'Default false. Only no_delivered_document 404 yields available=false.', Locked = true;
        ResponseLbl: Label '{"contentType":"text/json","fields":[{"name":"status","type":"string","description":"Success."},{"name":"invoice","type":"object","description":"id,number,state,dates {receivedAt,createdAt,date,dueDate},totals {amount,tax},currency."},{"name":"actions","type":"array","description":"type,channel,key,happenedAt; no free-form messages, credentials or arbitrary URLs."},{"name":"files","type":"array","description":"Attachments: id,fileName,mimeType,type; no arbitrary URLs. Can be empty although the invoice has a document, because the document itself is not listed."},{"name":"deliveredDocument","type":"object","description":"When requested: available and, when available, fileId,fileName,mimeType."}]}', Locked = true;
        ErrorsLbl: Label '[{"code":"BusinessCentralError","when":"Invalid or unknown input, inaccessible resource, invalid provider answer or refused approval.","fix":"Correct the request or connection. Obtain matching approval for reroute."},{"code":"PermissionDenied","when":"Missing actual capability; zero HTTP.","fix":"Assign BIFROST MAVRead ori."}]', Locked = true;
        EffectLbl: Label '{"effect":"read","changes":"Read invoice status, actions and file metadata.","idempotent":true,"permissionSet":"BIFROST MAVRead ori","preconditions":["Enabled current-company connection.","Scopes invoice:send invoice:receive."]}', Locked = true;
        MeteringLbl: Label '{"text":"Ordinary chargeable Foundation type. Provider charges, including received file download charges, may also apply."}', Locked = true;
        RelatedLbl: Label '[{"name":"Maventa.Invoice.Send","useInsteadWhen":"Prepare and send exported posted invoices or credit memos."}]', Locked = true;
        WorkflowLbl: Label '{"text":"Use a fixed UTC window, preserve page filters, persist each successful page and deduplicate by invoice id. Read metadata before downloading a listed file."}', Locked = true;
        ExamplesLbl: Label '[{"title":"Read invoice status, actions and file metadata.","request":{"type":"Maventa.Invoice.Get","data":{"connectionCode":"XTEST","invoiceId":"00000000-0000-0000-0000-000000000001"}}}]', Locked = true;
        OverviewLbl: Label 'Read invoice status, actions and file metadata.', Locked = true;
        NotesLbl: Label 'Reads retry only 429/500/503/timeouts, at most three attempts. 400/404 are not retried. Provider bodies and URLs are never passed through. First received content retrieval can incur a provider receive charge, separately from Foundation metering.', Locked = true;

    /// <summary>Checks the actual capability before any provider request.</summary>
    procedure IsEnabled(): Boolean
    var
        Setup: Record "Maventa Setup ori";
    begin
        exit(Setup.ReadPermission());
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
        exit(Enum::"Msg Direction ori"::Outbound);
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
        if not Codeunit.Run(Codeunit::"Mav Inv Get Impl ori", Argument) then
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
        Parameters.Add(Contract.Parameter('includeDeliveredDocument', 'boolean', false, Parameter3Lbl));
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
