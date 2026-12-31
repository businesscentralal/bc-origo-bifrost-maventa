namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>List company webhooks as IDs, host names and events.</summary>
codeunit 10076424 "Mav Webhooks List Impl ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;
    TableNo = "Message Argument ori";

    trigger OnRun()
    var
        Webhooks: Codeunit "Maventa Webhook Mgt ori";
    begin
        Webhooks.Execute(Rec, 2, Rec.GetRequestJson());
    end;

    var
        DescriptionLbl: Label 'List company webhooks as IDs, host names and events.', Comment = 'is-IS=Birta vefkróka fyrirtækis með auðkennum, hýsilheitum og atburðum.';
        KeywordsLbl: Label 'Maventa webhook, notification, subscription, events', Comment = 'is-IS=Maventa-vefkrókur, tilkynning, áskrift, atburðir';
        CapabilityLbl: Label 'Assign the customer capability required by this webhook operation.', Comment = 'is-IS=Úthlutaðu viðskiptavinaheimild sem þessi aðgerð fyrir vefkrók krefst.';
        NotesLbl: Label 'List reads the company subscriptions and returns only ID, host and provider event names, including unusual names. It takes only connectionCode and needs no approval or address. Documented event patterns: DOCUMENTS.*.DELIVERED, DOCUMENTS.*.DELIVERY_CONFIRMED, DOCUMENTS.*.FAILED, DOCUMENTS.*.RECEIVED, DOCUMENTS.INVOICE.TAX_REPORTING, NETWORKS.* and UNACKNOWLEDGED_WEBHOOKS. For invoices, use DOCUMENTS.INVOICE.RECEIVED, DOCUMENTS.INVOICE.DELIVERED, DOCUMENTS.INVOICE.DELIVERY_CONFIRMED or DOCUMENTS.INVOICE.FAILED. Maventa does not check event names; a misspelt name never matches. See the provider event-types reference for the full list. Webhooks may repeat. Use the ordinary receive steps in a job queue with a job queue category; never run the receiving playbook concurrently. Keep a scheduled fetch a couple of times a day: Maventa removes subscriptions after 30 days of delivery failure without notice. Company level only; VENDOR_WEBHOOK is excluded.', Locked = true;

    /// <summary>Checks the actual capability before secrets or HTTP.</summary>
    procedure IsEnabled(): Boolean
    var
        Setup: Record "Maventa Setup ori";
    begin
        exit(Setup.ReadPermission());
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
        exit(Enum::"Msg Direction ori"::Outbound);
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
        if not Codeunit.Run(Codeunit::"Mav Webhooks List Impl ori", Argument) then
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
        Parameters.ReadFrom('[{"name":"connectionCode","type":"string","format":"code20","required":true,"description":"Enabled customer connection in this Business Central company; 1 to 20 characters."}]');
        exit(true);
    end;

    /// <summary>Returns the English response contract chapter.</summary>
    procedure GetResponse(var Response: JsonObject): Boolean
    begin
        Response.ReadFrom('{"contentType":"text/json","fields":[{"name":"status","type":"string","description":"Success; failures use the Foundation structured Error envelope."},{"name":"result","type":"object","description":"Operation result.","children":[{"name":"webhooks","type":"array","description":"Company WEBHOOK subscriptions only; empty array when none.","children":[{"name":"id","type":"string","description":"Subscription UUID."},{"name":"host","type":"string","description":"Host only: no user information, port, path, query, fragment or secret."},{"name":"events","type":"array","description":"Subscribed events."}]}]}]}');
        exit(true);
    end;

    /// <summary>Returns the English errors contract chapter.</summary>
    procedure GetErrors(var Errors: JsonArray): Boolean
    begin
        Errors.ReadFrom('[{"code":"PermissionDenied","when":"Missing customer read capability.","fix":"Assign BIFROST MAVRead ori."},{"code":"BusinessCentralError","when":"Invalid/unknown input, incomplete setup, pending/expired/changed approval, missing subscription, unreadable list, provider refusal or uncertain write. A 400 POST is an ordinary public-address error. Sign-in refusal can mean a wrong company ID/API key or missing company scopes. Provider text is omitted if it contains an address component, also when URL-encoded.","fix":"Correct the request/setup. Approve each write personally. Read the list before preparing a new approval after an uncertain outcome. Reads retry at most three times; writes never retry."}]');
        exit(true);
    end;

    /// <summary>Returns the English effect contract chapter.</summary>
    procedure GetEffect(var Effect: JsonObject): Boolean
    begin
        Effect.ReadFrom('{"effect":"read","changes":"GET /v1/company/notifications; company:read.","idempotent":true,"permissionSet":"BIFROST MAVRead ori","preconditions":["Enabled complete customer connection. Company scope only; no VENDOR_WEBHOOK.","No POST/DELETE after an unreadable list. Unknown ID and provider DELETE 404 mean the subscription does not exist."]}');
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
        Related.ReadFrom('[{"name":"Maventa.Webhook.Register","useInsteadWhen":"Manage company webhook subscriptions."},{"name":"Maventa.Webhook.Delete","useInsteadWhen":"Manage company webhook subscriptions."}]');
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
        Examples.ReadFrom('[{"title":"Maventa.Webhooks.List","request":{"type":"Maventa.Webhooks.List","data":{"connectionCode":"XTEST"}}}]');
        exit(true);
    end;

    /// <summary>Returns the English overview.</summary>
    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'List company webhooks as IDs, host names and events.';
        exit(true);
    end;

    /// <summary>Returns English operating and security notes.</summary>
    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := NotesLbl;
        exit(true);
    end;
}
