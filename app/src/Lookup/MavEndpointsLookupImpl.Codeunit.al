namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>Look up the sending options Maventa offers for one to ten business ids.</summary>
codeunit 10076414 "Mav Endpoints Lookup Impl ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;
    TableNo = "Message Argument ori";

    trigger OnRun()
    begin
        Perform(Rec);
    end;

    var
        Parts: Codeunit "Maventa Contract Parts ori";
        TokenMgt: Codeunit "Maventa Token ori";
        DescriptionLbl: Label 'Look up the sending options Maventa offers for one to ten business ids. An empty answer does not show whether a company can receive; use Maventa.Receivers.Lookup for that.', Comment = 'is-IS=Fletta upp sendingarmöguleikum sem Maventa býður fyrir eitt til tíu viðskiptakenni. Tómt svar sýnir ekki hvort fyrirtæki geti tekið á móti; notaðu Maventa.Receivers.Lookup til þess.';
        CapabilityNextStepLbl: Label 'Assign the customer read capability (BIFROST MAVRead ori) to the user.', Comment = 'is-IS=Úthlutaðu notandanum viðskiptavinaheimild til lesturs (BIFROST MAVRead ori).';
        KeywordsLbl: Label 'Maventa endpoint lookup, business id, sending options, invoice', Comment = 'is-IS=Maventa-uppflettiþjónusta endapunkta, viðskiptakenni, sendingarmöguleikar, reikningur';

    /// <summary>Checks the actual customer read capability before secrets or HTTP.</summary>
    procedure IsEnabled(): Boolean
    var
        Setup: Record "Maventa Setup ori";
    begin
        exit(Setup.ReadPermission());
    end;

    /// <summary>Returns the customer connection filter table.</summary>
    procedure GetFilterTableNo(): Integer
    begin
        exit(Database::"Maventa Setup ori");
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

    /// <summary>Reads are Outbound, also the Validator POST.</summary>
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
        if not Codeunit.Run(Codeunit::"Mav Endpoints Lookup Impl ori", Argument) then
            Argument.RespondWithLastError();
    end;

    local procedure Perform(var Argument: Record "Message Argument ori")
    var
        Setup: Record "Maventa Setup ori";
        Request: JsonObject;
        Response: JsonObject;
        Endpoints: JsonArray;
        Rows: JsonArray;
        Row: JsonObject;
        Candidate: JsonObject;
        SendingKinds: JsonArray;
        Item: JsonToken;
        SubItem: JsonToken;
        Value: JsonToken;
        BusinessIds: List of [Text];
        Sending: List of [Text];
        Entry: Text;
        Country: Text;
        Path: Text;
        BusinessId: Text;
        ConnectionCode: Code[20];
        AccessToken: SecretText;
    begin
        Request := Argument.GetRequestJson();
        Parts.ValidateFieldNames(Request, '|connectionCode|businessIds|country|sending|');
        ConnectionCode := Parts.ParseConnectionCode(Request);
        Parts.GetTextList(Request, 'businessIds', true, 1, 10, 1, 250, BusinessIds);
        if Parts.GetText(Request, 'country', false, 2, 2, Country) then
            if not Parts.IsCountry(Country) then
                Parts.RefuseField('country');
        if not Parts.GetTextList(Request, 'sending', false, 1, 10, 1, 50, Sending) then
            Sending.Add('invoice');
        foreach Entry in Sending do
            if DelChr(Entry, '=', 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-') <> '' then
                Parts.RefuseField('sending');
        Parts.RequireConfigured(ConnectionCode, Setup);

        Path := '/v1/lookup/endpoints?';
        foreach Entry in BusinessIds do
            Path += 'business_ids[]=' + Parts.QueryValue(Entry) + '&';
        foreach Entry in Sending do
            Path += 'sending[]=' + Parts.QueryValue(Entry) + '&';
        Path := Path.TrimEnd('&');
        if Country <> '' then
            Path += '&country=' + Country;
        AccessToken := TokenMgt.GetCustomerScopeToken(ConnectionCode, 'lookup');
        Rows := Parts.ReadLookupList(Setup, AccessToken, '/v1/lookup/endpoints', Path, Request);

        foreach Item in Rows do begin
            if not Item.IsObject() then
                Parts.RefuseInvalidAnswer('/v1/lookup/endpoints');
            Row := Item.AsObject();
            BusinessId := Parts.TextProperty(Row, 'bid');
            if BusinessId = '' then
                Parts.RefuseInvalidAnswer('/v1/lookup/endpoints');
            Clear(SendingKinds);
            if Row.Get('sending', Value) then begin
                if not Value.IsArray() then
                    Parts.RefuseInvalidAnswer('/v1/lookup/endpoints');
                foreach SubItem in Value.AsArray() do
                    if SubItem.IsValue() then
                        if Parts.IsTextToken(SubItem) then
                            SendingKinds.Add(Parts.Clip(SubItem.AsValue().AsText(), 250));
            end;
            Clear(Candidate);
            Candidate.Add('businessId', Parts.Clip(BusinessId, 250));
            Candidate.Add('sending', SendingKinds);
            Endpoints.Add(Candidate);
        end;
        Response.Add('status', 'Success');
        Response.Add('endpoints', Endpoints);
        Argument.SetResponseJson(Response);
    end;

    /// <summary>Returns the envelope chapter of the runtime contract.</summary>
    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    begin
        Envelope.ReadFrom('{"subject":{"use":"notUsed","forms":[],"description":"The connection is in data.connectionCode."},"dataRequired":true,"version":"1.0","contentType":"text/json"}');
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
        Parameters.ReadFrom('[{"name":"connectionCode","type":"string","format":"code20","required":true,"description":"An enabled customer connection in this Business Central company; 1 to 20 characters."},{"name":"businessIds","type":"array","required":true,"description":"1 to 10 business ids, 1 to 250 characters each."},{"name":"country","type":"string","required":false,"description":"ISO 3166-1 alpha-2, upper case."},{"name":"sending","type":"array","required":false,"description":"Up to 10 sending kinds, letters, digits, underscore or hyphen; default [\"invoice\"]."}]');
        exit(true);
    end;

    /// <summary>Returns the response chapter of the runtime contract.</summary>
    procedure GetResponse(var Response: JsonObject): Boolean
    begin
        Response.ReadFrom('{"contentType":"text/json","fields":[{"name":"status","type":"string","description":"Success."},{"name":"endpoints","type":"array","description":"One row per answered business id. An empty list does not show whether a company can receive.","children":[{"name":"businessId","type":"string","description":"The business id (bid) of the row."},{"name":"sending","type":"array","description":"Sending options as reported."}]}]}');
        exit(true);
    end;

    /// <summary>Returns the errors chapter of the runtime contract.</summary>
    procedure GetErrors(var Errors: JsonArray): Boolean
    begin
        Errors.ReadFrom('[{"code":"BusinessCentralError","when":"Invalid or unknown request field, unconfigured connection, refused or failed provider read, or an invalid provider answer. Refusals name the fixed path, the HTTP status and Maventa''s code when it is safe to show. For HTTP 400 with the code invalid_parameters the error says that Maventa refused a value and shows Maventa''s code, message and details, without sent values, keys and web addresses. No partial result.","fix":"Correct the request or setup. 400 and 404 are never retried with unchanged input; 429, 500, 503 and timeouts were already retried up to three attempts, so try again later."},{"code":"PermissionDenied","when":"The caller lacks the customer read capability. No provider call.","fix":"Assign BIFROST MAVRead ori (or Foundation Read or Full)."}]');
        exit(true);
    end;

    /// <summary>Returns the effect chapter of the runtime contract.</summary>
    procedure GetEffect(var Effect: JsonObject): Boolean
    begin
        Effect.ReadFrom('{"effect": "read", "changes": "Reads GET /v1/lookup/endpoints. May renew the lookup token cache.", "idempotent": true, "permissionSet": "BIFROST MAVRead ori", "preconditions": ["Customer read capability. Provider scope lookup. No approval is needed and no Business Central record is written."]}');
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
        Related.ReadFrom('[{"name":"Maventa.Receivers.Lookup","useInsteadWhen":"Find out whether a company can receive: find receivers by name and read their electronic address."}]');
        exit(true);
    end;

    /// <summary>Returns the workflow chapter of the runtime contract.</summary>
    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    begin
        Workflow.ReadFrom('{"text":"Send up to ten business ids. This is a sending-option lookup, not a receiver electronic-address lookup. To find out whether a company can receive, use Maventa.Receivers.Lookup."}');
        exit(true);
    end;

    /// <summary>Returns the examples chapter of the runtime contract.</summary>
    procedure GetExamples(var Examples: JsonArray): Boolean
    begin
        Examples.ReadFrom('[{"title":"Check one business id","request":{"type":"Maventa.Endpoints.Lookup","data":{"connectionCode":"XTEST","businessIds":["0000000000"]}},"response":{"status":"Success","endpoints":[{"businessId":"0000000000","sending":["invoice"]}]}}]');
        exit(true);
    end;

    /// <summary>Returns the overview chapter of the runtime contract.</summary>
    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Look up the sending options of up to ten business ids. It does not return a receiver address and does not show whether a company can receive; use Maventa.Receivers.Lookup for that.';
        exit(true);
    end;

    /// <summary>Returns the notes chapter of the runtime contract.</summary>
    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := 'Reads retry only 429, 500, 503 and timeouts, at most three attempts. An empty answer is a successful empty list. It does not show whether the company can receive: active receivers can be missing from the answer. Use Maventa.Receivers.Lookup for that question. Unknown provider fields are ignored.';
        exit(true);
    end;
}
