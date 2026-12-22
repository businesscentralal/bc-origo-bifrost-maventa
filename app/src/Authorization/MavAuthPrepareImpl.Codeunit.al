namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>Prepare a person-confirmed Maventa company authorization from our own customer records.</summary>
codeunit 10076411 "Mav Auth Prepare Impl ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;
    TableNo = "Message Argument ori";

    trigger OnRun()
    begin
        Perform(Rec);
    end;

    var
        PartnerMgt: Codeunit "Maventa Partner Mgt ori";
        AuthMgt: Codeunit "Maventa Auth Mgt ori";
        DescriptionLbl: Label 'Prepare a person-confirmed Maventa company authorization from our own customer records.', Comment = 'is-IS=Undirbúa Maventa-auðkenningu fyrirtækis úr eigin gögnum um viðskiptamenn sem einstaklingur staðfestir.';
                CapabilityLbl: Label 'Assign the explicit Maventa partner capability MAV PtnrAdmin ori for this type.', Comment = 'is-IS=Úthlutaðu sérstöku Maventa-samstarfsaðilaheimildinni MAV PtnrAdmin ori fyrir þessa tegund.';

    /// <summary>Checks the actual capability of this operation.</summary>
    procedure IsEnabled(): Boolean
    begin
        exit(PartnerMgt.IsEnabled(true));
    end;

    /// <summary>No arbitrary record filter is accepted.</summary>
    procedure GetFilterTableNo(): Integer
    begin
        exit(0);
    end;

    /// <summary>Describes the operation in the current language.</summary>
    procedure GetDescription(): Text[250]
    begin
        exit(DescriptionLbl);
    end;

    /// <summary>Returns localized selection text.</summary>
    procedure GetSelectionDescription(): Text
    begin
        exit(DescriptionLbl);
    end;

    /// <summary>Returns localized discovery terms.</summary>
    procedure GetKeywords(): Text
    begin
        exit(DescriptionLbl);
    end;

    /// <summary>Local preparation writes, so the type is inbound.</summary>
    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit(Enum::"Msg Direction ori"::Inbound);
    end;

    /// <summary>Runs through ordinary Foundation licensing, charging and structured errors.</summary>
    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    begin
        Argument.AssertIsLicensed();
        Argument.AssertVersion1();
        if not IsEnabled() then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PermissionDenied, DescriptionLbl, '', '', '', CapabilityLbl);
            exit;
        end;
        if not Codeunit.Run(Codeunit::"Mav Auth Prepare Impl ori", Argument) then
            Argument.RespondWithLastError();
    end;

    local procedure Perform(var Argument: Record "Message Argument ori")
    var
        Response: JsonObject;
    begin
        Response.Add('status', 'Success');
        Response.Add('result', AuthMgt.Prepare(Argument.GetRequestJson()));
        Argument.SetResponseJson(Response);
    end;

    /// <summary>Declares the JSON envelope.</summary>
    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    begin
        Envelope.ReadFrom('{"subject":{"use":"notUsed","forms":[],"description":"Use data.partnerCode in the current company."},"dataRequired":true,"version":"1.0","contentType":"text/json"}');
        exit(true);
    end;

    /// <summary>No external record target.</summary>
    procedure GetTarget(var Target: JsonArray): Boolean
    begin
        exit(false);
    end;

    /// <summary>Declares every accepted field and length limit.</summary>
    procedure GetParameters(var Parameters: JsonArray): Boolean
    begin
        Parameters.ReadFrom('[{"name":"partnerCode","type":"string","required":true,"description":"At most 20 characters.","maxLength":20},{"name":"linkIds","type":"array","required":true,"description":"One to fifty distinct company link ids (GUID) of Icelandic companies in this company and partner. All or nothing."},{"name":"customerNo","type":"string","required":false,"description":"At most 20 characters. When given, it must equal the customer of every link.","maxLength":20},{"name":"contactEmail","type":"string","required":true,"description":"At most 254 characters. Sent as auth_email; no signing by e-mail is offered for Icelandic companies.","maxLength":254},{"name":"locale","type":"string","required":false,"description":"Omit or supply EN. Authorization always uses EN; other supplied values are refused.","maxLength":2}]');
        exit(true);
    end;

    /// <summary>Declares the typed response and approval preparation variants.</summary>
    procedure GetResponse(var Response: JsonObject): Boolean
    begin
        Response.ReadFrom('{"contentType":"text/json","fields":[{"name":"status","type":"string","description":"Success or Error."},{"name":"result","type":"object","children":[{"name":"authorizationRequestId","type":"string","description":"GUID of the prepared rows."},{"name":"state","type":"string","description":"Always PendingHumanConfirmation."},{"name":"pageReference","type":"string","description":"The page where a person confirms each company."}]}]}');
        exit(true);
    end;

    /// <summary>Declares sanitized failures and actionable recovery.</summary>
    procedure GetErrors(var Errors: JsonArray): Boolean
    begin
        Errors.ReadFrom('[{"code":"BusinessCentralError","description":"Invalid schema, capability, approval or provider answer. No credential or upstream body is returned."}]');
        exit(true);
    end;

    /// <summary>Declares effects, provider scope and permission boundary.</summary>
    procedure GetEffect(var Effect: JsonObject): Boolean
    begin
        Effect.ReadFrom('{"mode":"write","idempotent":false,"permissionSet":"MAV PtnrAdmin ori","preconditions":["Explicit partner admin capability. Local only: no provider call. Each link must be an Icelandic company of this partner and company whose customer registration number matches its kennitala."]}');
        exit(true);
    end;

    /// <summary>Uses ordinary Foundation and provider metering.</summary>
    procedure GetMetering(var Metering: JsonObject): Boolean
    begin
        Metering.ReadFrom('{"text":"Ordinary chargeable Foundation type. Provider charges may apply."}');
        exit(true);
    end;

    /// <summary>Related authorization operations.</summary>
    procedure GetRelated(var Related: JsonArray): Boolean
    begin
        exit(false);
    end;

    /// <summary>Workflow is described by the overview and notes.</summary>
    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    begin
        exit(false);
    end;

    /// <summary>Contract parameter descriptions specify the request.</summary>
    procedure GetExamples(var Examples: JsonArray): Boolean
    begin
        exit(false);
    end;

    /// <summary>Runtime help remains English-only.</summary>
    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Prepare one pending Maventa company authorization row per linked Icelandic company after checking the kennitala against our own customer records.';
        exit(true);
    end;

    /// <summary>Runtime help describes approvals, commits, retries and recovery.</summary>
    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := 'The person-operated single and batch activation actions record sanitized refusal reason and HTTP status on every affected authorization row. No readable reason is recorded is a neutral fallback for old or unreadable refusals; status zero shows none. Authorization always uses EN, including previously prepared rows with another stored locale. Omit locale or supply EN; blank, null and other values are refused. Local only: this type never calls Maventa, even with session approval. A person with MAV PtnrAdmin ori confirms each row on the Maventa Authorizations page; only that page can send the authorization. The request is all or nothing: a link of another partner or company, a non-Icelandic company, a missing customer, a missing registration number or one that differs from the link kennitala refuses the whole request before any row is written. The stored reference holds the app, customer number, KTNR-match and the UTC preparation time; it never holds the kennitala. No signing by e-mail is offered for Icelandic companies. Recovery: correct the customer card or the link and prepare again. Requests and confirmations expire 15 minutes after preparation, using the existing Maventa approval lifetime. The prepared payload, linked company and credential revision must still match at confirmation and at the final write claim. After expiry or a credential or payload change, prepare a new request and confirm it again. Existing request rows without this binding are refused and must be prepared again. No retry is needed because nothing is sent.';
        exit(true);
    end;
}
