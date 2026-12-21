namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>List invoices in an immutable UTC window with bounded pages.</summary>
codeunit 10076418 "Mav Invs List Impl ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;
    TableNo = "Message Argument ori";

    trigger OnRun()
    var
        Parts: Codeunit "Maventa Contract Parts ori";
        Response: JsonObject;
    begin
        Response := Parts.ListInvoicePage(Rec.GetRequestJson());
        Response.Add('status', 'Success');
        Rec.SetResponseJson(Response);
    end;

    var
        DescriptionLbl: Label 'List invoices in an immutable UTC window with bounded pages.', Comment = 'is-IS=Birta reikninga á föstu UTC-tímabili með takmörkuðum síðum.';
        KeywordsLbl: Label 'Maventa invoices, delivery, files, approval', Comment = 'is-IS=Maventa-reikningar, afhending, skrár, samþykkt';
        NextStepLbl: Label 'Assign the documented Maventa capability and correct the request.', Comment = 'is-IS=Úthlutaðu skjalfestri Maventa-heimild og leiðréttu beiðnina.';
        EnvelopeLbl: Label '{"subject":{"use":"notUsed","forms":[],"description":"Use data.connectionCode."},"dataRequired":true,"version":"1.0","contentType":"text/json"}', Locked = true;
        Parameter1Lbl: Label 'Enabled current-company customer connection, 1-20 characters.', Locked = true;
        Parameter2Lbl: Label 'SENT or RECEIVED.', Locked = true;
        Parameter3Lbl: Label 'Inclusive UTC window start, ISO8601 ending Z.', Locked = true;
        Parameter4Lbl: Label 'UTC window end after from; preserve both bounds across pages.', Locked = true;
        Parameter5Lbl: Label 'Zero to three distinct PENDING, DELIVERED or FAILED strings.', Locked = true;
        Parameter6Lbl: Label '1 to 2147483647, default 1; a full final integer page refuses rather than overflowing.', Locked = true;
        Parameter7Lbl: Label '1 to 100, default 100.', Locked = true;
        ResponseLbl: Label '{"contentType":"text/json","fields":[{"name":"status","type":"string","description":"Success."},{"name":"invoices","type":"array","description":"id,number,direction,state,receivedAt,createdAt; provider order retained, including duplicates."},{"name":"nextPage","type":"integer","description":"Present for a full provider page. Repeat identical window and filters; deduplicate on id only after persisting each row."}]}', Locked = true;
        ErrorsLbl: Label '[{"code":"BusinessCentralError","when":"Invalid or unknown input, inaccessible resource, invalid provider answer or refused approval.","fix":"Correct the request or connection. Obtain matching approval for reroute."},{"code":"PermissionDenied","when":"Missing actual capability; zero HTTP.","fix":"Assign BIFROST MAVRead ori."}]', Locked = true;
        EffectLbl: Label '{"effect":"read","changes":"List invoices in an immutable UTC window with bounded pages.","idempotent":true,"permissionSet":"BIFROST MAVRead ori","preconditions":["Enabled current-company connection.","Scopes invoice:send invoice:receive."]}', Locked = true;
        MeteringLbl: Label '{"text":"Ordinary chargeable Foundation type. Provider charges, including received file download charges, may also apply."}', Locked = true;
        RelatedLbl: Label '[{"name":"Maventa.Invoice.Send","useInsteadWhen":"Prepare and send exported posted invoices or credit memos."}]', Locked = true;
        WorkflowLbl: Label '{"text":"Use a fixed UTC window, preserve page filters, persist each successful page and deduplicate by invoice id. Read metadata before downloading a listed file."}', Locked = true;
        ExamplesLbl: Label '[{"title":"List invoices in an immutable UTC window with bounded pages.","request":{"type":"Maventa.Invoices.List","data":{"connectionCode":"XTEST","direction":"RECEIVED","from":"2026-12-01T00:00:00Z","to":"2026-12-02T00:00:00Z"}}}]', Locked = true;
        OverviewLbl: Label 'List invoices in an immutable UTC window with bounded pages.', Locked = true;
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
        if not Codeunit.Run(Codeunit::"Mav Invs List Impl ori", Argument) then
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
        Parameters.Add(Contract.Parameter('direction', 'string', true, Parameter2Lbl));
        Parameters.Add(Contract.Parameter('from', 'string', true, Parameter3Lbl));
        Parameters.Add(Contract.Parameter('to', 'string', true, Parameter4Lbl));
        Parameters.Add(Contract.Parameter('statuses', 'array', false, Parameter5Lbl));
        Parameters.Add(Contract.Parameter('page', 'integer', false, Parameter6Lbl));
        Parameters.Add(Contract.Parameter('pageSize', 'integer', false, Parameter7Lbl));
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
