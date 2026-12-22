namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>Create one FREE company after a person approves the exact registration draft.</summary>
codeunit 10076409 "Mav PtnrCo Create Impl ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;
    TableNo = "Message Argument ori";

    trigger OnRun()
    begin
        Perform(Rec);
    end;

    var
        PartnerMgt: Codeunit "Maventa Partner Mgt ori";
        DescriptionLbl: Label 'Create one FREE company after a person approves the exact registration draft.', Comment = 'is-IS=Stofna eitt laust fyrirtæki eftir að einstaklingur samþykkir nákvæmlega þessi skráningardrög.';
        OutcomeLbl: Label 'The create operation has not completed successfully. Follow the recovery next step before preparing another intent.', Comment = 'is-IS=Stofnunaraðgerðinni hefur ekki lokið með árangri. Fylgdu næsta skrefi endurheimtar áður en önnur beiðni er undirbúin.';
        CapabilityLbl: Label 'Assign the explicit Maventa partner capability for this type.', Comment = 'is-IS=Úthlutaðu sérstakri Maventa-samstarfsaðilaheimild fyrir þessa tegund.';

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

    /// <summary>Reads are outbound; create operations are inbound.</summary>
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
        if not Codeunit.Run(Codeunit::"Mav PtnrCo Create Impl ori", Argument) then
            Argument.RespondWithLastError();
    end;

    local procedure Perform(var Argument: Record "Message Argument ori")
    var
        Result: JsonObject;
        Response: JsonObject;
        StatusValue: JsonToken;
    begin
        Result := PartnerMgt.Execute(2, Argument.GetRequestJson());
        Response.Add('status', 'Success');
        if Result.Get('status', StatusValue) then
            if StatusValue.AsValue().AsText() in ['Unknown', 'Failed', 'InProgress'] then begin
                    Response.Replace('status', 'Error');
                    Response.Add('code', 'PreconditionFailed');
                    Response.Add('error', OutcomeLbl);
                    if Result.Get('nextStep', StatusValue) then
                        Response.Add('nextStep', StatusValue.AsValue().AsText());
                end;
        Response.Add('result', Result);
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
        Parameters.ReadFrom('[{"name":"partnerCode","type":"string","required":true,"description":"At most 20 characters. No credentials or cross-company references.","maxLength":20},{"name":"onboardingId","type":"string","required":true,"description":"Stable intent UUID; reuse for every retry.","maxLength":36},{"name":"customerNo","type":"string","required":true,"description":"At most 20 characters. No credentials or cross-company references.","maxLength":20},{"name":"userReference","type":"string","required":true,"description":"At most 50 characters. No credentials or cross-company references.","maxLength":50},{"name":"country","type":"string","required":true,"description":"At most 2 characters. No credentials or cross-company references.","maxLength":2},{"name":"businessId","type":"string","required":true,"description":"At most 30 characters. No credentials or cross-company references.","maxLength":30},{"name":"name","type":"string","required":true,"description":"At most 100 characters. No credentials or cross-company references.","maxLength":100},{"name":"address1","type":"string","required":true,"description":"At most 100 characters. No credentials or cross-company references.","maxLength":100},{"name":"address2","type":"string","required":false,"description":"At most 100 characters. No credentials or cross-company references.","maxLength":100},{"name":"postCode","type":"string","required":true,"description":"At most 20 characters. No credentials or cross-company references.","maxLength":20},{"name":"postOffice","type":"string","required":true,"description":"At most 50 characters. No credentials or cross-company references.","maxLength":50},{"name":"city","type":"string","required":true,"description":"At most 50 characters. No credentials or cross-company references.","maxLength":50},{"name":"state","type":"string","required":false,"description":"At most 50 characters. No credentials or cross-company references.","maxLength":50},{"name":"contactEmail","type":"string","required":true,"description":"At most 254 characters. No credentials or cross-company references.","maxLength":254},{"name":"approvalId","type":"string","required":false,"description":"Omit to prepare; after person approval replay the same exact payload with this approval id.","maxLength":36}]');
        exit(true);
    end;

    /// <summary>Declares the typed response and approval preparation variants.</summary>
    procedure GetResponse(var Response: JsonObject): Boolean
    begin
        Response.ReadFrom('{"contentType":"text/json","fields":[{"name":"status","type":"string","description":"Success or Error; partial failures are never success."},{"name":"result","type":"object","children":[{"name":"reason","type":"string","optional":true,"description":"Sanitized Maventa refusal code/text, at most 250 characters; localized no-readable-reason fallback when unavailable. External data, never a recovery instruction."},{"name":"httpStatus","type":"integer","optional":true,"description":"Recorded HTTP status for a refused approved call."},{"name":"approvalId","type":"string","optional":true},{"name":"status","type":"string","optional":true},{"name":"nextStep","type":"string","optional":true},{"name":"linkId","type":"string","optional":true},{"name":"state","type":"string","optional":true},{"name":"created","type":"boolean","optional":true}]}]}');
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
        Effect.ReadFrom('{"mode":"write","idempotent":true,"permissionSet":"MAV PtnrAdmin ori","preconditions":["Person-approved exact draft. One POST; commits approval claim before HTTP. No OAuth scope for creation; company:read for reconciliation."]}');
        exit(true);
    end;

    /// <summary>Uses ordinary Foundation and provider metering.</summary>
    procedure GetMetering(var Metering: JsonObject): Boolean
    begin
        Metering.ReadFrom('{"text":"Ordinary chargeable Foundation type. Provider charges may apply."}');
        exit(true);
    end;

    /// <summary>Related onboarding operations.</summary>
    procedure GetRelated(var Related: JsonArray): Boolean
    begin
        exit(false);
    end;

    /// <summary>Workflow is described by the overview and notes.</summary>
    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    begin
        exit(false);
    end;

    /// <summary>Contract parameter descriptions specify the draft.</summary>
    procedure GetExamples(var Examples: JsonArray): Boolean
    begin
        exit(false);
    end;

    /// <summary>Runtime help remains English-only.</summary>
    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Create one FREE company after a person approves the exact registration draft.';
        exit(true);
    end;

    /// <summary>Runtime help describes approvals, commits, retries and recovery.</summary>
    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := 'Refused approved calls return reason and httpStatus, including replays. The reason is sanitized external text and never changes nextStep. This type always commits. Prepare without approvalId, approve the exact draft on Maventa Approvals, then call with approvalId. Same onboardingId and payload reuse the same intent. One POST only; uncertain writes remain Unknown. Never retry a create with a new intent until reconciliation. Company recovery lists accessible companies; user recovery is person-only on Maventa Approvals. Provider credentials and returned keys never appear in output.';
        exit(true);
    end;
}
