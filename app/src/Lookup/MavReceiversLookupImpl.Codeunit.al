namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>Look up Maventa receivers by name and network and return every candidate address.</summary>
codeunit 10076413 "Mav Receivers Lookup Impl ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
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
        DescriptionLbl: Label 'Look up Maventa receivers by name and network and return every candidate address.', Comment = 'is-IS=Fletta upp móttakendum í Maventa eftir nafni og neti og skila öllum mögulegum vistföngum.';
        CapabilityNextStepLbl: Label 'Assign the customer read capability (BIFROST MAVRead ori) to the user.', Comment = 'is-IS=Úthlutaðu notandanum viðskiptavinaheimild til lesturs (BIFROST MAVRead ori).';
        OneCountryErr: Label 'The field countries takes one country, but the request has %1. Maventa looks up one country per call.', Comment = '%1 = number of entries, is-IS=Reiturinn countries tekur eitt land en beiðnin inniheldur %1. Maventa flettir upp einu landi í hverri beiðni.';
        OneCountryNextStepLbl: Label 'Make one call per country, each with exactly one code in countries.', Comment = 'is-IS=Sendu eina beiðni fyrir hvert land, með nákvæmlega einum landskóða í countries í hverri beiðni.';
        KeywordsLbl: Label 'Maventa receiver lookup, recipient, address, network, Peppol, name search', Comment = 'is-IS=Maventa-uppflettiþjónusta móttakenda, móttakandi, vistfang, net, Peppol, nafnaleit';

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
        if not Codeunit.Run(Codeunit::"Mav Receivers Lookup Impl ori", Argument) then
            Argument.RespondWithLastError();
    end;

    local procedure Perform(var Argument: Record "Message Argument ori")
    var
        Setup: Record "Maventa Setup ori";
        Request: JsonObject;
        Response: JsonObject;
        Receivers: JsonArray;
        Rows: JsonArray;
        Row: JsonObject;
        Participant: JsonObject;
        Candidate: JsonObject;
        Item: JsonToken;
        Value: JsonToken;
        Networks: List of [Text];
        Seen: List of [Text];
        Countries: List of [Text];
        Entry: Text;
        QueryText: Text;
        Path: Text;
        Address: Text;
        ConnectionCode: Code[20];
        Page: Integer;
        PageSize: Integer;
        CountryCount: Integer;
        HasPage: Boolean;
        HasPageSize: Boolean;
        AccessToken: SecretText;
    begin
        Request := Argument.GetRequestJson();
        CountryCount := CountCountries(Request);
        if CountryCount > 1 then begin
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(OneCountryErr, CountryCount), 'countries', '', '', OneCountryNextStepLbl);
            exit;
        end;
        Parts.ValidateFieldNames(Request, '|connectionCode|networks|query|countries|page|pageSize|');
        ConnectionCode := Parts.ParseConnectionCode(Request);
        Parts.GetTextList(Request, 'networks', true, 1, 3, 1, 10, Networks);
        foreach Entry in Networks do begin
            if not (Entry in ['PEPPOL', 'INTERNAL', 'EXTERNAL']) then
                Parts.RefuseField('networks');
            if Seen.Contains(Entry) then
                Parts.RefuseField('networks');
            Seen.Add(Entry);
        end;
        Parts.GetText(Request, 'query', true, 4, 250, QueryText);
        if Parts.GetTextList(Request, 'countries', false, 1, 1, 2, 2, Countries) then
            foreach Entry in Countries do
                if not Parts.IsCountry(Entry) then
                    Parts.RefuseField('countries');
        HasPage := Parts.GetInteger(Request, 'page', 1, 100000, Page);
        HasPageSize := Parts.GetInteger(Request, 'pageSize', 1, 100, PageSize);
        Parts.RequireConfigured(ConnectionCode, Setup);

        Path := '/v1/lookup/receivers?';
        foreach Entry in Networks do
            Path += 'network[]=' + Entry + '&';
        Path += 'name=' + Parts.QueryValue(QueryText);
        foreach Entry in Countries do
            Path += '&country=' + Entry;
        if HasPage then
            Path += '&page=' + Format(Page, 0, 9);
        if HasPageSize then
            Path += '&per_page=' + Format(PageSize, 0, 9);
        AccessToken := TokenMgt.GetCustomerScopeToken(ConnectionCode, 'lookup');
        Rows := Parts.ReadLookupList(Setup, AccessToken, '/v1/lookup/receivers', Path, Request);

        foreach Item in Rows do begin
            if not Item.IsObject() then
                Parts.RefuseInvalidAnswer('/v1/lookup/receivers');
            Row := Item.AsObject();
            Address := Parts.TextProperty(Row, 'eia');
            if Address = '' then
                Parts.RefuseInvalidAnswer('/v1/lookup/receivers');
            Clear(Participant);
            if Row.Get('participant', Value) then
                if Value.IsObject() then
                    Participant := Value.AsObject();
            Clear(Candidate);
            Candidate.Add('name', Parts.Clip(Parts.TextProperty(Participant, 'name'), 250));
            Candidate.Add('country', Parts.Clip(Parts.TextProperty(Participant, 'country'), 250));
            Candidate.Add('address', Parts.Clip(Address, 250));
            Candidate.Add('operator', Parts.Clip(Parts.TextProperty(Row, 'operator'), 250));
            Candidate.Add('network', Parts.Clip(Parts.TextProperty(Row, 'network'), 250));
            Receivers.Add(Candidate);
        end;
        Response.Add('status', 'Success');
        Response.Add('receivers', Receivers);
        if HasPageSize and (Receivers.Count() = PageSize) then begin
            if not HasPage then
                Page := 1;
            Response.Add('nextPage', Page + 1);
        end;
        Argument.SetResponseJson(Response);
    end;

    /// <summary>Counts the entries before any other field check; another shape than a list is refused later.</summary>
    local procedure CountCountries(Request: JsonObject): Integer
    var
        Value: JsonToken;
    begin
        if Request.Get('countries', Value) then
            if Value.IsArray() then
                exit(Value.AsArray().Count());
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
        Parameters.ReadFrom('[{"name":"connectionCode","type":"string","format":"code20","required":true,"description":"An enabled customer connection in this Business Central company; 1 to 20 characters."},{"name":"networks","type":"array","required":true,"description":"1 to 3 of PEPPOL, INTERNAL, EXTERNAL, without duplicates. Candidates of different networks are all returned, never merged."},{"name":"query","type":"string","required":true,"description":"Name search, 4 to 250 characters. Sent as name, never as bid."},{"name":"countries","type":"array","required":false,"description":"Exactly one ISO 3166-1 alpha-2 code, upper case, when given. Maventa takes one country per call: make one call per country. Leave it out to search all countries."},{"name":"page","type":"integer","required":false,"description":"1 or higher."},{"name":"pageSize","type":"integer","required":false,"description":"1 to 100. Sent as per_page."}]');
        exit(true);
    end;

    /// <summary>Returns the response chapter of the runtime contract.</summary>
    procedure GetResponse(var Response: JsonObject): Boolean
    begin
        Response.ReadFrom('{"contentType":"text/json","fields":[{"name":"status","type":"string","description":"Success."},{"name":"receivers","type":"array","description":"Candidates in provider order.","children":[{"name":"name","type":"string","description":"Participant name."},{"name":"country","type":"string","description":"Participant country."},{"name":"address","type":"string","description":"The electronic address (eia) to use as recipient address."},{"name":"operator","type":"string","description":"Provider operator."},{"name":"network","type":"string","description":"PEPPOL, INTERNAL or EXTERNAL as reported."}]},{"name":"nextPage","type":"integer","description":"page + 1, only when pageSize was given and exactly pageSize rows came back. A following page can be empty.","optional":true}]}');
        exit(true);
    end;

    /// <summary>Returns the errors chapter of the runtime contract.</summary>
    procedure GetErrors(var Errors: JsonArray): Boolean
    begin
        Errors.ReadFrom('[{"code":"BusinessCentralError","when":"Invalid or unknown request field, unconfigured connection, refused or failed provider read, or an invalid provider answer. Refusals name the fixed path, the HTTP status and Maventa''s code when it is safe to show. For HTTP 400 with the code invalid_parameters the error says that Maventa refused a value and shows Maventa''s code, message and details, without sent values, keys and web addresses. No partial result.","fix":"Correct the request or setup. 400 and 404 are never retried with unchanged input; 429, 500, 503 and timeouts were already retried up to three attempts, so try again later."},{"code":"PermissionDenied","when":"The caller lacks the customer read capability. No provider call.","fix":"Assign BIFROST MAVRead ori (or Foundation Read or Full)."},{"code":"InvalidParameter","when":"countries has more than one entry, also when an entry is repeated or invalid. Checked before the other fields. No provider call.","fix":"Make one call per country, each with exactly one code in countries."}]');
        exit(true);
    end;

    /// <summary>Returns the effect chapter of the runtime contract.</summary>
    procedure GetEffect(var Effect: JsonObject): Boolean
    begin
        Effect.ReadFrom('{"effect": "read", "changes": "Reads GET /v1/lookup/receivers. May renew the lookup token cache.", "idempotent": true, "permissionSet": "BIFROST MAVRead ori", "preconditions": ["Customer read capability. Provider scope lookup. No approval is needed and no Business Central record is written."]}');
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
        Related.ReadFrom('[{"name":"Maventa.Endpoints.Lookup","useInsteadWhen":"Check sending options of business ids instead of finding receivers by name."}]');
        exit(true);
    end;

    /// <summary>Returns the workflow chapter of the runtime contract.</summary>
    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    begin
        Workflow.ReadFrom('{"text":"Search by name with one or more networks. Read all candidates; never select one automatically when networks differ. Use address as the recipient address. Follow nextPage until it is absent. For several countries, make one call per country."}');
        exit(true);
    end;

    /// <summary>Returns the examples chapter of the runtime contract.</summary>
    procedure GetExamples(var Examples: JsonArray): Boolean
    begin
        Examples.ReadFrom('[{"title":"Search a name on Peppol","request":{"type":"Maventa.Receivers.Lookup","data":{"connectionCode":"XTEST","networks":["PEPPOL"],"query":"Example","pageSize":10}},"response":{"status":"Success","receivers":[{"name":"Example ehf","country":"IS","address":"example-eia","operator":"EXAMPLE","network":"PEPPOL"}]}}]');
        exit(true);
    end;

    /// <summary>Returns the overview chapter of the runtime contract.</summary>
    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Look up receivers by name on one to three networks. Every candidate is returned with its network; nothing is selected for the caller.';
        exit(true);
    end;

    /// <summary>Returns the notes chapter of the runtime contract.</summary>
    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := 'Reads retry only 429, 500, 503 and timeouts, at most three attempts. Identifier details, document types and participant ids are not returned. Unknown provider fields are ignored. Rows repeating across pages are returned unchanged. A row without an address makes the whole answer invalid.';
        exit(true);
    end;
}
