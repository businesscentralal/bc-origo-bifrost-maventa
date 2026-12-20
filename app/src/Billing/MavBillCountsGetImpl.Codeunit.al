namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>Read billed transaction counts and completeness of a Maventa partner. Counts only.</summary>
codeunit 10076462 "Mav BillCounts Get Impl ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;
    TableNo = "Message Argument ori";

    trigger OnRun()
    begin
        Perform(Rec);
    end;

    var
        Billing: Codeunit "Maventa Billing Mgt ori";
        DescriptionLbl: Label 'Read billed Maventa transaction counts of a partner for one month, with the latest complete month.', Comment = 'is-IS=Lesa færslufjölda Maventa-samstarfsaðila til reikningsgerðar fyrir einn mánuð, ásamt síðasta fullgerða mánuði.';
        CapabilityNextStepLbl: Label 'Assign the explicit partner read capability MAV PtnrRead ori.', Comment = 'is-IS=Úthlutaðu skýrri samstarfsheimild til lesturs, MAV PtnrRead ori.';
        KeywordsLbl: Label 'Maventa billing, transaction counts, partner, latest complete month', Comment = 'is-IS=Maventa-reikningar, færslufjöldi, samstarfsaðili, síðasti fullgerði mánuður';

    /// <summary>Checks the actual partner read capability before secrets or HTTP.</summary>
    procedure IsEnabled(): Boolean
    var
        CompanyLink: Record "Maventa Company Link ori";
    begin
        exit(CompanyLink.ReadPermission());
    end;

    /// <summary>Returns the partner company link filter table.</summary>
    procedure GetFilterTableNo(): Integer
    begin
        exit(Database::"Maventa Company Link ori");
    end;

    /// <summary>Describes this operation in the current language.</summary>
    procedure GetDescription(): Text[250]
    begin
        exit(DescriptionLbl);
    end;

    /// <summary>Returns search terms in the current language.</summary>
    procedure GetKeywords(): Text
    begin
        exit(KeywordsLbl);
    end;

    /// <summary>Explains when to select this operation.</summary>
    procedure GetSelectionDescription(): Text
    begin
        exit(DescriptionLbl);
    end;

    /// <summary>A read is Outbound.</summary>
    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit(Enum::"Msg Direction ori"::Outbound);
    end;

    /// <summary>Executes under Foundation charging and licensing, returning structured errors.</summary>
    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    begin
        Argument.AssertIsLicensed();
        Argument.AssertVersion1();
        if not IsEnabled() then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PermissionDenied, DescriptionLbl, '', '', '', CapabilityNextStepLbl);
            exit;
        end;
        if not Codeunit.Run(Codeunit::"Mav BillCounts Get Impl ori", Argument) then
            Argument.RespondWithLastError();
    end;

    local procedure Perform(var Argument: Record "Message Argument ori")
    var
        Request: JsonObject;
        Result: JsonObject;
        Response: JsonObject;
        PartnerCode: Code[20];
        Year: Integer;
        Month: Integer;
        Stale: Boolean;
    begin
        Request := Argument.GetRequestJson();
        Billing.ValidateRequest(Request, PartnerCode, Year, Month);
        Result := Billing.ReadCounts(PartnerCode, Year, Month, Stale);
        Response.Add('status', 'Success');
        Response.Add('result', Result);
        Argument.SetResponseJson(Response);
    end;

    /// <summary>Returns the envelope chapter of the runtime contract.</summary>
    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    begin
        Envelope.ReadFrom('{"subject":{"use":"notUsed","forms":[],"description":"The partner and month are in data."},"dataRequired":true,"version":"1.0","contentType":"text/json"}');
        exit(true);
    end;

    /// <summary>Returns the target chapter of the runtime contract.</summary>
    procedure GetTarget(var Target: JsonArray): Boolean
    begin
        exit(false);
    end;

    /// <summary>Returns the parameters chapter of the runtime contract.</summary>
    procedure GetParameters(var Parameters: JsonArray): Boolean
    begin
        Parameters.ReadFrom('[{"name":"partnerCode","type":"string","format":"code20","required":true,"description":"An enabled partner connection of this Business Central company; 1 to 20 characters. Billing Company Reference must be filled in on its setup."},{"name":"year","type":"integer","required":true,"description":"Calendar year of the month, as an integer."},{"name":"month","type":"integer","required":true,"description":"Calendar month 1 to 12. A future month is refused. A month older than the retention rule is refused with PeriodUnavailable naming the oldest readable month."}]');
        exit(true);
    end;

    /// <summary>Returns the response chapter of the runtime contract.</summary>
    procedure GetResponse(var Response: JsonObject): Boolean
    begin
        Response.ReadFrom('{"contentType":"text/json","fields":[{"name":"status","type":"string","description":"Success."},{"name":"result","type":"object","description":"Billed counts of the requested month.","children":[{"name":"latestCompleteMonth","type":"string","description":"YYYY-MM from Maventa. Governs completeness; an older value than the previous calendar month means the data lags."},{"name":"provisional","type":"boolean","description":"True when the requested month is newer than latestCompleteMonth."},{"name":"transactions","type":"array","description":"One entry per provider row of a linked company. Rows are not merged.","children":[{"name":"linkId","type":"string","description":"UUID of the local company link."},{"name":"type","type":"string","description":"Provider action name when it is a plain code, otherwise Unknown."},{"name":"count","type":"integer","description":"Billed action count."},{"name":"period","type":"string","description":"The requested month as YYYY-MM."}]},{"name":"unlinkedCount","type":"integer","description":"Sum of the counts of rows without an eligible link for this partner and environment. No identifiers."}]}]}');
        exit(true);
    end;

    /// <summary>Returns the errors chapter of the runtime contract.</summary>
    procedure GetErrors(var Errors: JsonArray): Boolean
    begin
        Errors.ReadFrom('[{"code":"BusinessCentralError","when":"Invalid request, future month, PeriodUnavailable (older than the retention rule; names the oldest readable month), blank Billing Company Reference, invalid or missing latest-month marker, failed read or invalid provider answer. No partial result.","fix":"Correct the request or the partner setup. Read again later."},{"code":"PermissionDenied","when":"The caller lacks the explicit partner read capability. No provider call.","fix":"Assign MAV PtnrRead ori."}]');
        exit(true);
    end;

    /// <summary>Returns the effect chapter of the runtime contract.</summary>
    procedure GetEffect(var Effect: JsonObject): Boolean
    begin
        Effect.ReadFrom('{"effect":"read","changes":"Reads the latest complete month and one month of billed counts from the Maventa Billing API (Test host). May renew the billing token cache. No business write.","idempotent":true,"permissionSet":"MAV PtnrRead ori","preconditions":["Provider scope billing:reports with Billing Company Reference as client id. Partner Read is sufficient; every customer role is denied."]}');
        exit(true);
    end;

    /// <summary>Returns the metering chapter of the runtime contract.</summary>
    procedure GetMetering(var Metering: JsonObject): Boolean
    begin
        Metering.ReadFrom('{"text":"Ordinary chargeable Foundation type. Provider charges may apply."}');
        exit(true);
    end;

    /// <summary>Returns the related chapter of the runtime contract.</summary>
    procedure GetRelated(var Related: JsonArray): Boolean
    begin
        Related.ReadFrom('[{"name":"Maventa.Connection.Get","useInsteadWhen":"Read the status of a customer connection instead of partner billing."}]');
        exit(true);
    end;

    /// <summary>Returns the workflow chapter of the runtime contract.</summary>
    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    begin
        Workflow.ReadFrom('{"text":"Request one month. Compare latestCompleteMonth and provisional before using the numbers. An empty transactions array with unlinkedCount 0 means no rows for that query, never settled zero charges."}');
        exit(true);
    end;

    /// <summary>Returns the examples chapter of the runtime contract.</summary>
    procedure GetExamples(var Examples: JsonArray): Boolean
    begin
        Examples.ReadFrom('[{"title":"Stale marker, no rows","request":{"type":"Maventa.BillingCounts.Get","data":{"partnerCode":"XPARTNER","year":2026,"month":12}},"response":{"status":"Success","result":{"latestCompleteMonth":"2026-05","provisional":true,"transactions":[],"unlinkedCount":0}}}]');
        exit(true);
    end;

    /// <summary>Returns the overview chapter of the runtime contract.</summary>
    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Read billed transaction counts of one month for a Maventa partner, with the latest complete month. Counts only: no prices, no calculated invoices, no names or identifiers of unlinked customers.';
        exit(true);
    end;

    /// <summary>Returns the notes chapter of the runtime contract.</summary>
    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := 'The latest complete month is read first on every call (all dates UTC). Readable months: the current and previous month, the current quarter and, up to the 15th of its first month, the previous quarter. A month newer than latestCompleteMonth is read and marked provisional. A latestCompleteMonth older than the previous calendar month is stale: use it as the completeness limit. Reads retry only 429, 500, 503 and timeouts, at most three attempts. A type that is not a plain code is returned as Unknown with its count kept.';
        exit(true);
    end;
}
