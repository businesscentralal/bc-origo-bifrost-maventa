namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>Read availability for up to ten business identifiers without granting ownership.</summary>
codeunit 10076407 "Mav PtnrCos Lookup Impl ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;
    TableNo = "Message Argument ori";

    trigger OnRun()
    begin
        Perform(Rec);
    end;

    var
        PartnerMgt: Codeunit "Maventa Partner Mgt ori";
        DescriptionLbl: Label 'Read availability for up to ten business identifiers without granting ownership.', Comment = 'is-IS=Lesa framboð fyrir allt að tíu kennitölur án þess að veita eignarheimild.';
        OutcomeLbl: Label 'The create operation has not completed successfully. Follow the recovery next step before preparing another intent.', Comment = 'is-IS=Stofnunaraðgerðinni hefur ekki lokið með árangri. Fylgdu næsta skrefi endurheimtar áður en önnur beiðni er undirbúin.';
        CapabilityLbl: Label 'Assign the explicit Maventa partner capability for this type.', Comment = 'is-IS=Úthlutaðu sérstakri Maventa-samstarfsaðilaheimild fyrir þessa tegund.';

    /// <summary>Checks the actual capability of this operation.</summary>
    procedure IsEnabled(): Boolean
    begin
        exit(PartnerMgt.IsEnabled(false));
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
        exit(Enum::"Msg Direction ori"::Outbound);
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
        if not Codeunit.Run(Codeunit::"Mav PtnrCos Lookup Impl ori", Argument) then
            Argument.RespondWithLastError();
    end;

    local procedure Perform(var Argument: Record "Message Argument ori")
    var
        Result: JsonObject;
        Response: JsonObject;
        StatusValue: JsonToken;
    begin
        Result := PartnerMgt.Execute(0, Argument.GetRequestJson());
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
        Parameters.ReadFrom('[{"name":"partnerCode","type":"string","required":true,"description":"At most 20 characters. No credentials or cross-company references.","maxLength":20},{"name":"country","type":"string","required":true,"description":"At most 2 characters. No credentials or cross-company references.","maxLength":2},{"name":"businessIds","type":"array","required":true,"description":"One to ten nonempty strings, each at most 250 characters; ISO country is required."}]');
        exit(true);
    end;

    /// <summary>Declares the typed response and approval preparation variants.</summary>
    procedure GetResponse(var Response: JsonObject): Boolean
    begin
        Response.ReadFrom('{"contentType":"text/json","fields":[{"name":"status","type":"string","description":"Success or Error; partial failures are never success."},{"name":"result","type":"object","children":[{"name":"companies","type":"array","description":"Availability only; RESERVED does not prove ownership.","children":[{"name":"businessId","type":"string"},{"name":"availability","type":"string","description":"FREE or RESERVED."}]}]}]}');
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
        Effect.ReadFrom('{"mode":"read","idempotent":true,"permissionSet":"MAV PtnrRead ori","preconditions":["Explicit partner read capability. Provider scope partner:lookups."]}');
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
        Overview := 'Read availability for up to ten business identifiers without granting ownership.';
        exit(true);
    end;

    /// <summary>Runtime help describes approvals, commits, retries and recovery.</summary>
    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := 'Reads retry only 429, 500, 503 and timeouts, at most three attempts. Provider charges may apply. RESERVED does not grant ownership. Use the person-confirmed local link action only after listing accessible companies. Foreign company identifiers and unvalidated provider fields are never returned.';
        exit(true);
    end;
}
