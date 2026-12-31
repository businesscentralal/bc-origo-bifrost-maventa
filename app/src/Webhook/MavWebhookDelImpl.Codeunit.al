namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>Prepare a person-approved removal of a company webhook subscription.</summary>
codeunit 10076425 "Mav Webhook Del Impl ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;
    TableNo = "Message Argument ori";

    trigger OnRun()
    var
        Webhooks: Codeunit "Maventa Webhook Mgt ori";
    begin
        Webhooks.Execute(Rec, 3, Rec.GetRequestJson());
    end;

    var
        DescriptionLbl: Label 'Prepare a person-approved removal of a company webhook subscription.', Comment = 'is-IS=Undirbúa eyðingu áskriftar að vefkróki fyrirtækis til samþykktar.';
        KeywordsLbl: Label 'Maventa webhook, notification, subscription, events', Comment = 'is-IS=Maventa-vefkrókur, tilkynning, áskrift, atburðir';
        CapabilityLbl: Label 'Assign the customer capability required by this webhook operation.', Comment = 'is-IS=Úthlutaðu viðskiptavinaheimild sem þessi aðgerð fyrir vefkrók krefst.';
        NotesLbl: Label 'Delete takes connectionCode and webhookId, plus approvalId for the approved call; it never takes an address. The first call reads the company list and refuses an unknown ID without approval. A person approves a known subscription; the approved call reads the list again before one DELETE. An unknown outcome is reconciled by a repeat that only reads the list and never repeats the DELETE. Webhooks may repeat. Use the ordinary receive steps in a job queue with a job queue category; never run the receiving playbook concurrently. Keep a scheduled fetch a couple of times a day: Maventa removes subscriptions after 30 days of delivery failure without notice. Company level only; VENDOR_WEBHOOK is excluded.', Locked = true;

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

    /// <summary>Executes through Foundation gates and structured error handling.</summary>
    [NonDebuggable]
    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    
    begin
        
        Argument.AssertIsLicensed();
        Argument.AssertVersion1();
        if not IsEnabled() then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PermissionDenied, DescriptionLbl, '', '', '', CapabilityLbl);
            exit;
        end;
        
        Commit();
        if not Codeunit.Run(Codeunit::"Mav Webhook Del Impl ori", Argument) then
            Argument.RespondWithLastError();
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
        Parameters.ReadFrom('[{"name":"connectionCode","type":"string","format":"code20","required":true,"description":"Enabled customer connection in this Business Central company; 1 to 20 characters."},{"name":"webhookId","type":"string","format":"uuid","required":true,"description":"ID from this company''s Maventa.Webhooks.List; only a WEBHOOK subscription can be removed."},{"name":"approvalId","type":"string","format":"uuid","required":false,"description":"Omit to prepare. A person approves on Maventa Approvals; repeat the same request with this ID within 15 minutes. Bound to connection record, credential revision and canonical payload."}]');
        exit(true);
    end;

    /// <summary>Returns the English response contract chapter.</summary>
    procedure GetResponse(var Response: JsonObject): Boolean
    begin
        Response.ReadFrom('{"contentType":"text/json","fields":[{"name":"status","type":"string","description":"Success; failures use the Foundation structured Error envelope."},{"name":"result","type":"object","description":"Operation result.","children":[{"name":"approvalRequired","type":"boolean","description":"True after the first list read, when a change needs approval."},{"name":"approvalId","type":"string","description":"Approval to decide on Maventa Approvals."},{"name":"pageReference","type":"string","description":"Web Client link to the pending approval."},{"name":"reconciled","type":"boolean","description":"Unknown approval replay read the list only."},{"name":"subscriptionExists","type":"boolean","description":"Matching subscription currently exists during reconciliation."},{"name":"writeOutcomeUnknown","type":"boolean","description":"The original write outcome remains unknown; this repeat sends no write."},{"name":"nextStep","type":"string","description":"Localized approval guidance."},{"name":"webhookId","type":"string","description":"Created or already registered subscription ID; Register only."},{"name":"alreadyRegistered","type":"boolean","description":"Register only. Address equal except scheme/host case and equal event sets already existed; no POST."},{"name":"deleted","type":"boolean","description":"Delete only. Provider confirmed removal."},{"name":"completed","type":"boolean","description":"Terminal approval replay; no new provider request."},{"name":"alreadyProcessed","type":"boolean","description":"Terminal approval replay; read the list for current IDs."}]}]}');
        exit(true);
    end;

    /// <summary>Returns the English errors contract chapter.</summary>
    procedure GetErrors(var Errors: JsonArray): Boolean
    begin
        Errors.ReadFrom('[{"code":"PermissionDenied","when":"Missing customer administration capability.","fix":"Assign MAV Admin ori."},{"code":"BusinessCentralError","when":"Invalid/unknown input, incomplete setup, pending/expired/changed approval, missing subscription, unreadable list, provider refusal or uncertain write. A 400 POST is an ordinary public-address error. Sign-in refusal can mean a wrong company ID/API key or missing company scopes. Provider text is omitted if it contains an address component, also when URL-encoded.","fix":"Correct the request/setup. Approve each write personally. Read the list before preparing a new approval after an uncertain outcome. Reads retry at most three times; writes never retry."}]');
        exit(true);
    end;

    /// <summary>Returns the English effect contract chapter.</summary>
    procedure GetEffect(var Effect: JsonObject): Boolean
    begin
        Effect.ReadFrom('{"effect":"write","changes":"GET /v1/company/notifications, then person approval, then GET again and DELETE /v1/company/notifications/{id} only for a company WEBHOOK ID; company:read company:write. Removes a provider subscription only, never BC data or a document.","idempotent":true,"permissionSet":"MAV Admin ori","preconditions":["Enabled complete customer connection. Company scope only; no VENDOR_WEBHOOK.","No POST/DELETE after an unreadable list. Unknown ID and provider DELETE 404 mean the subscription does not exist."]}');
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
        Related.ReadFrom('[{"name":"Maventa.Webhook.Register","useInsteadWhen":"Manage company webhook subscriptions."},{"name":"Maventa.Webhooks.List","useInsteadWhen":"Manage company webhook subscriptions."}]');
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
        Examples.ReadFrom('[{"title":"Maventa.Webhook.Delete","request":{"type":"Maventa.Webhook.Delete","data":{"connectionCode":"XTEST","webhookId":"00000000-0000-0000-0000-000000000001"}}}]');
        exit(true);
    end;

    /// <summary>Returns the English overview.</summary>
    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Prepare a person-approved removal of a company webhook subscription.';
        exit(true);
    end;

    /// <summary>Returns English operating and security notes.</summary>
    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := NotesLbl;
        exit(true);
    end;
}
