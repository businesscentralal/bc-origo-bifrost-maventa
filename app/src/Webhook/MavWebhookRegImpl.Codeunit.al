namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>Prepare a person-approved company webhook registration.</summary>
codeunit 10076423 "Mav Webhook Reg Impl ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;
    TableNo = "Message Argument ori";

    trigger OnRun()
    var
        Webhooks: Codeunit "Maventa Webhook Mgt ori";
    begin
        Webhooks.Execute(Rec, 1, Request);
    end;

    var
        Request: JsonObject;
        DescriptionLbl: Label 'Prepare a person-approved company webhook registration.', Comment = 'is-IS=Undirbúa skráningu vefkróks fyrirtækis til samþykktar.';
        KeywordsLbl: Label 'Maventa webhook, notification, subscription, events', Comment = 'is-IS=Maventa-vefkrókur, tilkynning, áskrift, atburðir';
        CapabilityLbl: Label 'Assign the customer capability required by this webhook operation.', Comment = 'is-IS=Úthlutaðu viðskiptavinaheimild sem þessi aðgerð fyrir vefkrók krefst.';
        RequestObjectErr: Label 'Webhook registration data must be a JSON object. Supply connectionCode and address in that object.', Comment = 'is-IS=Gögn fyrir skráningu vefkróks verða að vera JSON-hlutur. Gefðu upp connectionCode og address í þeim hlut.';
        NotesLbl: Label 'The complete address is never stored, returned or logged by this operation. A playbook or job that contains the address keeps its own copy. Approval stores only host, normalized events and SHA-256 of the exact address. Supply the address again with approvalId. The first call reads the company list before preparing approval; an existing subscription returns alreadyRegistered and its ID without approval. The approved call reads the list again. Equality ignores scheme and host case only; path/query are exact and events form a set. Missing, null or empty events use DOCUMENTS.*.RECEIVED. Another address or other events make a new subscription and can give the same event twice. A repeat after an unknown write reads the list, reports its current state and never repeats the write. Sequential requests are covered; simultaneous registrations are not. Documented event patterns: DOCUMENTS.*.DELIVERED, DOCUMENTS.*.DELIVERY_CONFIRMED, DOCUMENTS.*.FAILED, DOCUMENTS.*.RECEIVED, DOCUMENTS.INVOICE.TAX_REPORTING, NETWORKS.* and UNACKNOWLEDGED_WEBHOOKS. For invoices, use DOCUMENTS.INVOICE.RECEIVED, DOCUMENTS.INVOICE.DELIVERED, DOCUMENTS.INVOICE.DELIVERY_CONFIRMED or DOCUMENTS.INVOICE.FAILED. Maventa does not check event names; a misspelt name never matches. See the provider event-types reference for the full list. Webhooks may repeat. Use the ordinary receive steps in a job queue with a job queue category; never run the receiving playbook concurrently. Keep a scheduled fetch a couple of times a day: Maventa removes subscriptions after 30 days of delivery failure without notice. Company level only; VENDOR_WEBHOOK is excluded.', Locked = true;

    /// <summary>Checks the actual capability before secrets or HTTP.</summary>
    procedure IsEnabled(): Boolean
    var
        TokenMgt: Codeunit "Maventa Token ori";
    begin
        exit(TokenMgt.HasCustomerCapability());
    end;

    /// <summary>Returns the customer connection table.</summary>
    procedure GetFilterTableNo(): Integer
    begin
        exit(Database::"Maventa Setup ori");
    end;

    /// <summary>Returns the localized catalogue description.</summary>
    procedure GetDescription(): Text[250]
    begin
        exit(DescriptionLbl);
    end;

    /// <summary>Returns localized search words.</summary>
    procedure GetKeywords(): Text
    begin
        exit(KeywordsLbl);
    end;

    /// <summary>Returns localized selection guidance.</summary>
    procedure GetSelectionDescription(): Text
    begin
        exit(DescriptionLbl);
    end;

    /// <summary>Reads are outbound; approved writes are inbound.</summary>
    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit(Enum::"Msg Direction ori"::Inbound);
    end;

    /// <summary>Reads transient input and redacts both calls before any validation, licence or capability check.</summary>
    [NonDebuggable]
    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        TempRequestArgument: Record "Message Argument ori" temporary;
        Runner: Codeunit "Mav Webhook Reg Impl ori";
        Input: JsonObject;
    begin
        // Share the existing temporary table so GetRequestJson can calculate its request BLOB.
        TempRequestArgument.Copy(Argument, true);
        Argument.RedactRequestData();
        // A later parse, licence or version error must not restore the queued address.
        Commit();
        if not TryReadRequest(TempRequestArgument, Input) then begin
            Clear(TempRequestArgument);
            ClearLastError();
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, RequestObjectErr, 'data', '', '', '');
            exit;
        end;
        Clear(TempRequestArgument);
        Argument.AssertIsLicensed();
        Argument.AssertVersion1();
        if not IsEnabled() then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PermissionDenied, DescriptionLbl, '', '', '', CapabilityLbl);
            exit;
        end;
        Runner.SetRequest(Input);
        Commit();
        if not Runner.Run(Argument) then
            Argument.RespondWithLastError();
        Clear(Runner);
    end;

    [TryFunction]
    [NonDebuggable]
    local procedure TryReadRequest(var Argument: Record "Message Argument ori"; var Input: JsonObject)
    begin
        Input := Argument.GetRequestJson();
    end;

    /// <summary>Supplies the request to this transient runner; never persists it on the argument.</summary>
    [NonDebuggable]
    internal procedure SetRequest(Input: JsonObject)
    begin
        Request := Input;
    end;

    /// <summary>No record target is used.</summary>
    procedure GetTarget(var Target: JsonArray): Boolean
    begin
        exit(false);
    end;

    /// <summary>Returns the English envelope contract chapter.</summary>
    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    begin
        Envelope.ReadFrom('{"subject":{"use":"notUsed","forms":[],"description":"Connection is in data.connectionCode."},"dataRequired":true,"version":"1.0","contentType":"text/json"}');
        exit(true);
    end;

    /// <summary>Returns the English parameters contract chapter.</summary>
    procedure GetParameters(var Parameters: JsonArray): Boolean
    begin
        Parameters.ReadFrom('[{"name":"connectionCode","type":"string","format":"code20","required":true,"description":"Enabled customer connection in this Business Central company; 1 to 20 characters."},{"name":"address","type":"string","required":true,"sensitive":true,"description":"HTTPS address without user information, fragment or whitespace. Never retained or returned. Resubmit it with approvalId."},{"name":"events","type":"array","required":false,"description":"Missing, null or empty defaults to DOCUMENTS.*.RECEIVED. Uppercase dot-separated names or whole-part wildcards; single-part names accepted. Order and duplicates do not matter."},{"name":"approvalId","type":"string","format":"uuid","required":false,"description":"Omit to prepare. A person approves on Maventa Approvals; repeat the same request with this ID within 15 minutes. Bound to connection record, credential revision and canonical payload."}]');
        exit(true);
    end;

    /// <summary>Returns the English response contract chapter.</summary>
    procedure GetResponse(var Response: JsonObject): Boolean
    begin
        Response.ReadFrom('{"contentType":"text/json","fields":[{"name":"status","type":"string","description":"Success; failures use the Foundation structured Error envelope."},{"name":"result","type":"object","description":"Operation result.","children":[{"name":"approvalRequired","type":"boolean","description":"True after the first list read, when a change needs approval."},{"name":"approvalId","type":"string","description":"Approval to decide on Maventa Approvals."},{"name":"pageReference","type":"string","description":"Web Client link to the pending approval."},{"name":"reconciled","type":"boolean","description":"Unknown approval replay read the list only."},{"name":"subscriptionExists","type":"boolean","description":"Matching subscription currently exists during reconciliation."},{"name":"writeOutcomeUnknown","type":"boolean","description":"The original write outcome remains unknown; this repeat sends no write."},{"name":"nextStep","type":"string","description":"Localized approval guidance."},{"name":"webhookId","type":"string","description":"Created or already registered subscription ID; Register only."},{"name":"alreadyRegistered","type":"boolean","description":"Register only. Address equal except scheme/host case and equal event sets already existed; no POST."},{"name":"completed","type":"boolean","description":"Terminal approval replay; no new provider request."},{"name":"alreadyProcessed","type":"boolean","description":"Terminal approval replay; read the list for current IDs."}]}]}');
        exit(true);
    end;

    /// <summary>Returns the English errors contract chapter.</summary>
    procedure GetErrors(var Errors: JsonArray): Boolean
    begin
        Errors.ReadFrom('[{"code":"InvalidParameter","when":"Registration data is not a JSON object, including malformed JSON.","fix":"Supply connectionCode and address in a JSON object. The refused request is redacted."},{"code":"PermissionDenied","when":"Missing customer administration capability.","fix":"Assign MAV Admin ori."},{"code":"BusinessCentralError","when":"Invalid/unknown input, incomplete setup, pending/expired/changed approval, missing subscription, unreadable list, provider refusal or uncertain write. A 400 POST is an ordinary public-address error. Sign-in refusal can mean a wrong company ID/API key or missing company scopes. Provider text is omitted if it contains an address component, also when URL-encoded.","fix":"Correct the request/setup. Approve each write personally. Read the list before preparing a new approval after an uncertain outcome. Reads retry at most three times; writes never retry."}]');
        exit(true);
    end;

    /// <summary>Returns the English effect contract chapter.</summary>
    procedure GetEffect(var Effect: JsonObject): Boolean
    begin
        Effect.ReadFrom('{"effect":"write","changes":"GET, then person approval, then GET and POST /v1/company/notifications with destination_type WEBHOOK, destination and events; company:read company:write.","idempotent":true,"permissionSet":"MAV Admin ori","preconditions":["Enabled complete customer connection. Company scope only; no VENDOR_WEBHOOK.","The company list must be readable before both preparation and the approved POST."]}');
        exit(true);
    end;

    /// <summary>Returns the English metering contract chapter.</summary>
    procedure GetMetering(var Metering: JsonObject): Boolean
    begin
        Metering.ReadFrom('{"text":"Ordinary chargeable Foundation type. Provider charges may apply."}');
        exit(true);
    end;

    /// <summary>Returns the English related contract chapter.</summary>
    procedure GetRelated(var Related: JsonArray): Boolean
    begin
        Related.ReadFrom('[{"name":"Maventa.Webhooks.List","useInsteadWhen":"Manage company webhook subscriptions."},{"name":"Maventa.Webhook.Delete","useInsteadWhen":"Manage company webhook subscriptions."}]');
        exit(true);
    end;

    /// <summary>Returns the English workflow contract chapter.</summary>
    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    begin
        Workflow.ReadFrom('{"text":"Read the company list first; an existing registration returns its ID without approval. Otherwise prepare, approve on Maventa Approvals and repeat with approvalId and the same address/events. The approved call reads again before one write. An Unknown repeat reads only. Trigger ordinary receiving in a job queue with a job queue category, prevent concurrent runs and keep a scheduled fetch a couple of times a day."}');
        exit(true);
    end;

    /// <summary>Returns the English examples contract chapter.</summary>
    procedure GetExamples(var Examples: JsonArray): Boolean
    begin
        Examples.ReadFrom('[{"title":"Maventa.Webhook.Register","request":{"type":"Maventa.Webhook.Register","data":{"connectionCode":"XTEST","address":"https://example.invalid/webhook?key=example","events":["DOCUMENTS.*.RECEIVED"]}}}]');
        exit(true);
    end;

    /// <summary>Returns the English overview.</summary>
    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Prepare a person-approved company webhook registration.';
        exit(true);
    end;

    /// <summary>Returns English operating and security notes.</summary>
    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := NotesLbl;
        exit(true);
    end;
}
