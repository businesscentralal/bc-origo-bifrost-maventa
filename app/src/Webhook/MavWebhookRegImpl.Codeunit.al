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
        NotesLbl: Label 'The complete address is never stored, returned or logged. Approval stores only host, normalized events and SHA-256 of the exact address. Supply the address again with approvalId. Equality uses the exact address and a sorted unique event set. Empty events use DOCUMENTS.*.RECEIVED. Webhooks may repeat. Use the ordinary receive steps in a job queue with a job queue category; never run the receiving playbook concurrently. Keep a scheduled fetch a couple of times a day: Maventa removes subscriptions after 30 days of delivery failure without notice. Company level only; VENDOR_WEBHOOK is excluded.', Locked = true;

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
        Runner: Codeunit "Mav Webhook Reg Impl ori";
        Input: JsonObject;
    begin
        Input := Argument.GetRequestJson();
        Argument.RedactRequestData();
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
        Parameters.ReadFrom('[{"name":"connectionCode","type":"string","format":"code20","required":true,"description":"Enabled customer connection in this Business Central company; 1 to 20 characters."},{"name":"address","type":"string","required":true,"sensitive":true,"description":"HTTPS address without user information, fragment or whitespace. Never retained or returned. Resubmit it with approvalId."},{"name":"events","type":"array","required":false,"description":"Missing or empty defaults to DOCUMENTS.*.RECEIVED. Uppercase dot-separated names or whole-part wildcards; single-part names accepted. Order and duplicates do not matter."},{"name":"approvalId","type":"string","format":"uuid","required":false,"description":"Omit to prepare. A person approves on Maventa Approvals; repeat the same request with this ID within 15 minutes. Bound to connection record, credential revision and canonical payload."}]');
        exit(true);
    end;

    /// <summary>Returns the English response contract chapter.</summary>
    procedure GetResponse(var Response: JsonObject): Boolean
    begin
        Response.ReadFrom('{"contentType":"text/json","fields":[{"name":"status","type":"string","description":"Success; failures use the Foundation structured Error envelope."},{"name":"result","type":"object","description":"Operation result.","children":[{"name":"approvalRequired","type":"boolean","description":"True on preparation; no provider call."},{"name":"approvalId","type":"string","description":"Approval to decide on Maventa Approvals."},{"name":"nextStep","type":"string","description":"Localized approval guidance."},{"name":"webhookId","type":"string","description":"Created or already registered subscription ID; Register only."},{"name":"alreadyRegistered","type":"boolean","description":"Register only. Exact address and equal event sets already existed; no POST."},{"name":"deleted","type":"boolean","description":"Delete only. Provider confirmed removal."},{"name":"completed","type":"boolean","description":"Terminal approval replay; no new provider request."},{"name":"alreadyProcessed","type":"boolean","description":"Terminal approval replay; read the list for current IDs."}]}]}');
        exit(true);
    end;

    /// <summary>Returns the English errors contract chapter.</summary>
    procedure GetErrors(var Errors: JsonArray): Boolean
    begin
        Errors.ReadFrom('[{"code":"PermissionDenied","when":"Missing customer administration capability.","fix":"Assign MAV Admin ori."},{"code":"BusinessCentralError","when":"Invalid/unknown input, incomplete setup, pending/expired/changed approval, missing subscription, unreadable list, provider refusal or uncertain write. A 400 POST is an ordinary public-address error. Sign-in refusal can mean a wrong company ID/API key or missing company scopes. Provider text is omitted to prevent address disclosure.","fix":"Correct the request/setup. Approve each write personally. Read the list before preparing a new approval after an uncertain outcome. Reads retry at most three times; writes never retry."}]');
        exit(true);
    end;

    /// <summary>Returns the English effect contract chapter.</summary>
    procedure GetEffect(var Effect: JsonObject): Boolean
    begin
        Effect.ReadFrom('{"effect":"write","changes":"Person-approved GET then POST /v1/company/notifications with destination_type WEBHOOK, destination and events; company:read company:write.","idempotent":true,"permissionSet":"MAV Admin ori","preconditions":["Enabled complete customer connection. Company scope only; no VENDOR_WEBHOOK.","No POST/DELETE after an unreadable list. Unknown ID and provider DELETE 404 mean the subscription does not exist."]}');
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
        Workflow.ReadFrom('{"text":"Prepare, approve on Maventa Approvals, repeat with approvalId and identical fields. Trigger ordinary receive steps in a job queue with a job queue category to prevent concurrent runs. Events may be repeated; several arriving documents each produce an event. Keep a scheduled fetch a couple of times a day as a safety net."}');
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
