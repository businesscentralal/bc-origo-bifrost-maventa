namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>Read the actual Maventa authorization state of a linked partner company.</summary>
codeunit 10076412 "Mav PtnrCo Status Impl ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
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
        DescriptionLbl: Label 'Read the actual Maventa authorization state of a linked partner company.', Comment = 'is-IS=Lesa raunverulega auðkenningarstöðu tengds fyrirtækis samstarfsaðila hjá Maventa.';
                CapabilityLbl: Label 'Assign the explicit Maventa partner capability MAV PtnrRead ori for this type.', Comment = 'is-IS=Úthlutaðu sérstöku Maventa-samstarfsaðilaheimildinni MAV PtnrRead ori fyrir þessa tegund.';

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

    /// <summary>Status reads are outbound.</summary>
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
        if not Codeunit.Run(Codeunit::"Mav PtnrCo Status Impl ori", Argument) then
            Argument.RespondWithLastError();
    end;

    local procedure Perform(var Argument: Record "Message Argument ori")
    var
        Response: JsonObject;
    begin
        Response.Add('status', 'Success');
        Response.Add('result', AuthMgt.Status(Argument.GetRequestJson()));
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
        Parameters.ReadFrom('[{"name":"partnerCode","type":"string","required":true,"description":"At most 20 characters.","maxLength":20},{"name":"linkId","type":"string","required":true,"description":"Company link id (GUID) of an Icelandic company of this partner in this company.","maxLength":36}]');
        exit(true);
    end;

    /// <summary>Declares the typed response and approval preparation variants.</summary>
    procedure GetResponse(var Response: JsonObject): Boolean
    begin
        Response.ReadFrom('{"contentType":"text/json","fields":[{"name":"status","type":"string","description":"Success or Error."},{"name":"result","type":"object","children":[{"name":"companyState","type":"string","description":"UNVERIFIED, VERIFIED or UNKNOWN."},{"name":"authState","type":"string","description":"Sanitized provider auth_state, at most 30 characters; never drives a write."},{"name":"authorizationRequired","type":"boolean","description":"True unless companyState is VERIFIED."}]}]}');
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
        Effect.ReadFrom('{"mode":"read","idempotent":true,"permissionSet":"MAV PtnrRead ori","preconditions":["Explicit partner read capability. Provider scope company:read. Stores the read company state on the local link."]}');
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
        Overview := 'Read the actual Maventa authorization state of one linked partner company.';
        exit(true);
    end;

    /// <summary>Runtime help describes approvals, commits, retries and recovery.</summary>
    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := 'Calls GET /v1/companies/{id}/status with scope company:read. Reads retry only 429, 500, 503 and timeouts, at most three attempts. Provider charges may apply. Any company_state outside UNVERIFIED, VERIFIED and UNKNOWN is refused and changes nothing. authorizationRequired is true unless the state is VERIFIED; only UNVERIFIED allows a person to activate on the Maventa Authorizations page. Recovery: on UNKNOWN or a refusal, read the status again later.';
        exit(true);
    end;
}
