namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;
using System.Utilities;

/// <summary>Shared validation, provider reads and contract chapters for customer connection messages.</summary>
codeunit 10075969 "Maventa Contract Parts ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        UriHelper: Codeunit Uri;
        TokenMgt: Codeunit "Maventa Token ori";
        Http: Codeunit "Maventa HTTP ori";
        InputErr: Label 'The request must contain connectionCode (1 to 20 characters) and only the documented fields. Correct the request and try again.', Comment = 'is-IS=Beiðnin verður að innihalda connectionCode (1 til 20 stafi) og aðeins skjalfesta reiti. Leiðréttu beiðnina og reyndu aftur.';
        ApprovalErr: Label 'approvalId must be a nonempty UUID. Use the approval returned by the preparation request.', Comment = 'is-IS=approvalId verður að vera gilt UUID. Notaðu samþykktina sem undirbúningsbeiðnin skilaði.';
        ReadErr: Label 'Maventa read %1 failed (HTTP %2, code %3). Check the connection and its scopes, then read again later.', Comment = '%1 = fixed read path, %2 = status, %3 = sanitized code, is-IS=Maventa-lestur %1 mistókst (HTTP %2, kóði %3). Athugaðu tenginguna og heimildir hennar og lestu aftur síðar.';
        InvalidAnswerErr: Label 'Maventa read %1 returned an invalid answer. No partial result was returned. Read again later.', Comment = '%1 = fixed read path, is-IS=Maventa-lestur %1 skilaði ógildu svari. Engu hlutasvari var skilað. Lestu aftur síðar.';
        NotConfiguredErr: Label 'The Maventa connection is not enabled and complete. Complete Maventa Setup before linking.', Comment = 'is-IS=Maventa-tengingin er ekki virk og fullbúin. Ljúktu uppsetningu Maventa áður en þú tengir.';
        FieldErr: Label 'The field %1 is missing or not valid. Correct the request to match the contract and try again.', Comment = '%1 = field name, is-IS=Reiturinn %1 vantar eða er ógildur. Leiðréttu beiðnina þannig að hún passi við samninginn og reyndu aftur.';
        UnknownFieldErr: Label 'The request contains a field that is not part of the contract. Remove it and try again.', Comment = 'is-IS=Beiðnin inniheldur reit sem er ekki hluti samningsins. Fjarlægðu hann og reyndu aftur.';
        CountriesTok: Label '|AD|AE|AF|AG|AI|AL|AM|AO|AQ|AR|AS|AT|AU|AW|AX|AZ|BA|BB|BD|BE|BF|BG|BH|BI|BJ|BL|BM|BN|BO|BQ|BR|BS|BT|BV|BW|BY|BZ|CA|CC|CD|CF|CG|CH|CI|CK|CL|CM|CN|CO|CR|CU|CV|CW|CX|CY|CZ|DE|DJ|DK|DM|DO|DZ|EC|EE|EG|EH|ER|ES|ET|FI|FJ|FK|FM|FO|FR|GA|GB|GD|GE|GF|GG|GH|GI|GL|GM|GN|GP|GQ|GR|GS|GT|GU|GW|GY|HK|HM|HN|HR|HT|HU|ID|IE|IL|IM|IN|IO|IQ|IR|IS|IT|JE|JM|JO|JP|KE|KG|KH|KI|KM|KN|KP|KR|KW|KY|KZ|LA|LB|LC|LI|LK|LR|LS|LT|LU|LV|LY|MA|MC|MD|ME|MF|MG|MH|MK|ML|MM|MN|MO|MP|MQ|MR|MS|MT|MU|MV|MW|MX|MY|MZ|NA|NC|NE|NF|NG|NI|NL|NO|NP|NR|NU|NZ|OM|PA|PE|PF|PG|PH|PK|PL|PM|PN|PR|PS|PT|PW|PY|QA|RE|RO|RS|RU|RW|SA|SB|SC|SD|SE|SG|SH|SI|SJ|SK|SL|SM|SN|SO|SR|SS|ST|SV|SX|SY|SZ|TC|TD|TF|TG|TH|TJ|TK|TL|TM|TN|TO|TR|TT|TV|TW|TZ|UA|UG|UM|US|UY|UZ|VA|VC|VE|VG|VI|VN|VU|WF|WS|YE|YT|ZA|ZM|ZW|', Locked = true;

    /// <summary>Rejects every unknown field and validates the complete customer request before any HTTP.</summary>
    procedure ValidateRequest(Request: JsonObject; Link: Boolean; var ConnectionCode: Code[20]; var ApprovalId: Guid)
    var
        Name: Text;
        Value: JsonToken;
        TextValue: Text;
    begin
        foreach Name in Request.Keys() do
            if (Name <> 'connectionCode') and not (Link and (Name = 'approvalId')) then
                Error(InputErr);
        if not Request.Get('connectionCode', Value) then
            Error(InputErr);
        if not Value.IsValue() then
            Error(InputErr);
        if not IsText(Value) then
            Error(InputErr);
        TextValue := Value.AsValue().AsText();
        if (StrLen(TextValue) < 1) or (StrLen(TextValue) > 20) or (TextValue.Trim() <> TextValue) then
            Error(InputErr);
        ConnectionCode := CopyStr(TextValue, 1, 20);
        TokenMgt.CheckConnectionCode(ConnectionCode);
        Clear(ApprovalId);
        if not Request.Get('approvalId', Value) then
            exit;
        if not Value.IsValue() then
            Error(ApprovalErr);
        if not IsText(Value) then
            Error(ApprovalErr);
        TextValue := Value.AsValue().AsText();
        if StrLen(TextValue) <> 36 then
            Error(ApprovalErr);
        if not Evaluate(ApprovalId, TextValue) then
            Error(ApprovalErr);
        if IsNullGuid(ApprovalId) or (LowerCase(TextValue) <> LowerCase(Format(ApprovalId, 0, 4))) then
            Error(ApprovalErr);
    end;

    /// <summary>Returns false for missing, disabled or incomplete setup, without making a provider request.</summary>
    procedure IsConfigured(ConnectionCode: Code[20]; var Setup: Record "Maventa Setup ori"): Boolean
    begin
        Setup.ReadIsolation := IsolationLevel::ReadCommitted;
        if not Setup.Get(ConnectionCode) then
            exit(false);
        exit(Setup.Enabled and not IsNullGuid(Setup."Company Reference") and (Setup."User Secret Code" <> '') and (Setup."Vendor Secret Code" <> ''));
    end;

    /// <summary>Refuses a provider write until the configured connection is complete.</summary>
    procedure RequireConfigured(ConnectionCode: Code[20]; var Setup: Record "Maventa Setup ori")
    begin
        if not IsConfigured(ConnectionCode, Setup) then
            Error(NotConfiguredErr);
    end;

    /// <summary>Reads the three fixed endpoints and builds an allowlisted result; user data and identifiers never pass through.</summary>
    procedure ReadConnection(ConnectionCode: Code[20]) Result: JsonObject
    var
        Setup: Record "Maventa Setup ori";
        Current: JsonObject;
        Authorization: JsonObject;
        Vendor: JsonObject;
        Company: JsonObject;
        CompanyResult: JsonObject;
        AuthorizationResult: JsonObject;
        ScopeArray: JsonArray;
        Scopes: List of [Text];
        Scope: Text;
        Country: Text;
        State: Text;
        AuthState: Text;
        Value: JsonToken;
        AccessToken: SecretText;
    begin
        if not IsConfigured(ConnectionCode, Setup) then begin
            Result.Add('configured', false);
            exit;
        end;
        AccessToken := TokenMgt.GetCustomerReadToken(ConnectionCode);
        Current := Read(Setup, AccessToken, '/oauth2/current');
        Authorization := Read(Setup, AccessToken, '/v1/company/authorization');
        Vendor := Read(Setup, AccessToken, '/v1/company/vendors');
        if not Current.Get('company', Value) then
            Error(InvalidAnswerErr, '/oauth2/current');
        if not Value.IsObject() then
            Error(InvalidAnswerErr, '/oauth2/current');
        Company := Value.AsObject();
        Country := TextProperty(Company, 'country');
        if (StrLen(Country) <> 2) or not CountriesTok.Contains('|' + Country + '|') then
            Error(InvalidAnswerErr, '/oauth2/current');
        if not Company.Get('disabled', Value) then
            Error(InvalidAnswerErr, '/oauth2/current');
        if not Value.IsValue() then
            Error(InvalidAnswerErr, '/oauth2/current');
        if not IsBoolean(Value) then
            Error(InvalidAnswerErr, '/oauth2/current');
        CompanyResult.Add('country', Country);
        CompanyResult.Add('disabled', Value.AsValue().AsBoolean());
        State := UpperCase(TextProperty(Authorization, 'company_state'));
        if not (State in ['VERIFIED', 'UNVERIFIED', 'UNKNOWN']) then
            State := 'UNKNOWN';
        AuthState := UpperCase(TextProperty(Authorization, 'auth_state'));
        if not (AuthState in ['PENDING', 'SENT', 'SIGNED', 'CANCELED', 'NONE']) then
            AuthState := 'UNKNOWN';
        CompanyResult.Add('state', State);
        AuthorizationResult.Add('authState', AuthState);
        AuthorizationResult.Add('companyState', State);
        Setup.Get(ConnectionCode);
        Scopes := TokenMgt.NormalizeScopes(Setup."Token Scopes").Split(' ');
        foreach Scope in Scopes do
            if Scope <> '' then
                ScopeArray.Add(Scope);
        Result.Add('environment', Setup.Environment.Names().Get(Setup.Environment.Ordinals().IndexOf(Setup.Environment.AsInteger())));
        Result.Add('configured', true);
        Result.Add('currentCompany', CompanyResult);
        Result.Add('grantedScopes', ScopeArray);
        Result.Add('authorization', AuthorizationResult);
        Result.Add('vendorLinkStatus', VendorStatus(Vendor));
    end;

    /// <summary>Returns only an observed pinned status; unrecognized provider values never imply a successful link.</summary>
    procedure VendorStatus(Answer: JsonObject): Text
    begin
        // GET /v1/company/vendors on ax-stage, 17 December 2026, HTTP 200: exact observed literal.
        // No NotLinked value is pinned: this run did not unlink a disposable vendor.
        if TextProperty(Answer, 'state') = 'LINKED' then
            exit('Linked');
        exit('Unknown');
    end;

    /// <summary>Reads a fixed resource with the shared bounded retry policy and sanitized errors naming the failed read.</summary>
    procedure Read(Setup: Record "Maventa Setup ori"; AccessToken: SecretText; Path: Text) Answer: JsonObject
    var
        Body: Text;
        Status: Integer;
    begin
        if not TryRead(Setup, AccessToken, Path, Status, Body) then
            Error(ReadErr, Path, Status, 'none');
        if Status <> 200 then
            Error(ReadErr, Path, Status, TokenMgt.SanitizedCode(Body));
        if not Answer.ReadFrom(Body) then
            Error(InvalidAnswerErr, Path);
    end;

    [TryFunction]
    local procedure TryRead(Setup: Record "Maventa Setup ori"; AccessToken: SecretText; Path: Text; var Status: Integer; var Body: Text)
    var
        EmptyBody: SecretText;
    begin
        Http.Send(Setup.Environment, 'GET', Path, EmptyBody, false, AccessToken, true, Setup."Timeout Milliseconds", true, '', Status, Body);
    end;

    /// <summary>Returns an untrusted string for immediate allowlist validation only; never echo this value.</summary>
    procedure TextProperty(Answer: JsonObject; Name: Text): Text
    var
        Value: JsonToken;
    begin
        if Answer.Get(Name, Value) then
            if Value.IsValue() then
                if IsText(Value) then
                    exit(Value.AsValue().AsText());
    end;

    /// <summary>Returns the envelope contract chapter.</summary>
    procedure GetEnvelope(Link: Boolean; var Envelope: JsonObject): Boolean
    begin
        Envelope.ReadFrom('{"subject":{"use":"notUsed","forms":[],"description":"The connection is in data.connectionCode."},"dataRequired":true,"version":"1.0","contentType":"text/json"}');
        exit(true);
    end;

    /// <summary>Returns the target contract chapter.</summary>
    procedure GetTarget(Link: Boolean; var Target: JsonArray): Boolean
    begin
        exit(false);
    end;

    /// <summary>Returns the parameters contract chapter.</summary>
    procedure GetParameters(Link: Boolean; var Parameters: JsonArray): Boolean
    begin
        if Link then
            Parameters.ReadFrom('[{"name":"connectionCode","type":"string","format":"code20","required":true,"description":"An enabled customer connection in this Business Central company; 1 to 20 characters."},{"name":"approvalId","type":"string","format":"uuid","required":false,"description":"Omit to prepare. After a person approves, use a new dispatch id with this id and the same connectionCode. The approval binds the canonical payload and credential revision."}]')
        else
            Parameters.ReadFrom('[{"name":"connectionCode","type":"string","format":"code20","required":true,"description":"An enabled customer connection in this Business Central company; 1 to 20 characters."}]');
        exit(true);
    end;

    /// <summary>Returns the response contract chapter.</summary>
    procedure GetResponse(Link: Boolean; var Response: JsonObject): Boolean
    begin
        if Link then
            Response.ReadFrom('{"contentType":"text/json","fields":[{"name":"status","type":"string","description":"Success."},{"name":"result","type":"object","description":"Preparation or completion variant.","children":[{"name":"approvalRequired","type":"boolean","description":"True only in preparation.","optional":true},{"name":"approvalId","type":"string","description":"UUID; only in preparation.","optional":true},{"name":"pageReference","type":"string","description":"Web Client URL filtered to this approval; only in preparation.","optional":true},{"name":"linked","type":"boolean","description":"True only for a completed, confirmed link."},{"name":"status","type":"string","description":"PendingApproval, Linked, InProgress or Unknown. Refusals are structured errors."}]}]}')
        else
            Response.ReadFrom('{"contentType":"text/json","fields":[{"name":"status","type":"string","description":"Success."},{"name":"result","type":"object","description":"Exactly configured=false when missing, disabled or incomplete. Otherwise every configured property below is returned.","children":[{"name":"configured","type":"boolean","description":"Whether setup is enabled and complete."},{"name":"environment","type":"string","description":"Setup environment value name; configured only."},{"name":"currentCompany","type":"object","description":"Configured only. No identifiers.","children":[{"name":"country","type":"string","description":"ISO 3166-1 alpha-2 from current.company.country."},{"name":"state","type":"string","description":"Authorization company_state: VERIFIED, UNVERIFIED, UNKNOWN."},{"name":"disabled","type":"boolean","description":"current.company.disabled."}]},{"name":"grantedScopes","type":"array","description":"Sorted, de-duplicated token grant metadata, never current.scopes."},{"name":"authorization","type":"object","description":"Configured only.","children":[{"name":"authState","type":"string","description":"PENDING, SENT, SIGNED, CANCELED, NONE or UNKNOWN."},{"name":"companyState","type":"string","description":"VERIFIED, UNVERIFIED or UNKNOWN."}]},{"name":"vendorLinkStatus","type":"string","description":"Linked, NotLinked or Unknown. Only observed pinned literals imply Linked/NotLinked."}]}]}');
        exit(true);
    end;

    /// <summary>Returns the errors contract chapter.</summary>
    procedure GetErrors(Link: Boolean; var Errors: JsonArray): Boolean
    begin
        Errors.ReadFrom('[{"code":"BusinessCentralError","when":"Invalid request, invalid provider answer, failed read or refused approval. Failed reads name the fixed path, HTTP status and sanitized code. No partial result.","fix":"Correct input or setup. Read again later. A failed write needs a new request and a new approval."},{"code":"PermissionDenied","when":"The caller lacks the real customer capability. No provider call.","fix":"Assign BIFROST MAVRead ori for reading or MAV Admin ori for linking."}]');
        exit(true);
    end;

    /// <summary>Returns the effect contract chapter.</summary>
    procedure GetEffect(Link: Boolean; var Effect: JsonObject): Boolean
    begin
        if Link then
            Effect.ReadFrom('{"effect":"write","changes":"Prepares an approval without a provider write, or claims and commits it before exactly one POST to link the configured vendor. This type always commits, including when Omit Commit is requested.","idempotent":false,"permissionSet":"MAV Admin ori","preconditions":["A person must approve the exact immutable request, connection and credential revision within 15 minutes.","Use a fresh dispatch id for completion. Duplicates with the same approval never send another POST."]}')
        else
            Effect.ReadFrom('{"effect":"read","changes":"Reads three fixed Maventa endpoints; may renew the token cache. No business write.","idempotent":true,"permissionSet":"BIFROST MAVRead ori","preconditions":["Customer read capability. Provider scopes global, company:read and company:write. The write scope needed by vendor status grants no BC write."]}');
        exit(true);
    end;

    /// <summary>Returns the metering contract chapter.</summary>
    procedure GetMetering(Link: Boolean; var Metering: JsonObject): Boolean
    begin
        Metering.ReadFrom('{"text":"Ordinary chargeable Foundation type. Provider charges may apply."}');
        exit(true);
    end;

    /// <summary>Returns the related contract chapter.</summary>
    procedure GetRelated(Link: Boolean; var Related: JsonArray): Boolean
    begin
        if Link then
            Related.ReadFrom('[{"name":"Maventa.Connection.Get","useInsteadWhen":"Read connection status without linking."}]')
        else
            Related.ReadFrom('[{"name":"Maventa.Vendor.Link","useInsteadWhen":"A person needs to approve linking the configured vendor."}]');
        exit(true);
    end;

    /// <summary>Returns the workflow contract chapter.</summary>
    procedure GetWorkflow(Link: Boolean; var Workflow: JsonObject): Boolean
    begin
        if Link then
            Workflow.ReadFrom('{"text":"Prepare without approvalId. Open the filtered approvals page and let a person approve. Send a new dispatch with approvalId and the same connectionCode. If Unknown, read Connection.Get later, then repeat Vendor.Link with the same approvalId to reconcile only. Never prepare another write to resolve Unknown."}')
        else
            Workflow.ReadFrom('{"text":"Read the configured connection. Missing, disabled or incomplete setup returns only configured=false without HTTP."}');
        exit(true);
    end;

    /// <summary>Returns the examples contract chapter.</summary>
    procedure GetExamples(Link: Boolean; var Examples: JsonArray): Boolean
    begin
        if Link then
            Examples.ReadFrom('[{"title":"Prepare a vendor link","request":{"type":"Maventa.Vendor.Link","data":{"connectionCode":"XTEST"}},"response":{"status":"Success","result":{"approvalRequired":true,"approvalId":"00000000-0000-0000-0000-000000000001","pageReference":"<filtered Web Client URL>","linked":false,"status":"PendingApproval"}}}]')
        else
            Examples.ReadFrom('[{"title":"Missing setup","request":{"type":"Maventa.Connection.Get","data":{"connectionCode":"XNONE"}},"response":{"status":"Success","result":{"configured":false}}}]');
        exit(true);
    end;

    /// <summary>Returns the overview contract chapter.</summary>
    procedure GetOverview(Link: Boolean; var Overview: Text): Boolean
    begin
        if Link then
            Overview := 'Prepare a person-approved vendor link. Complete it with a new dispatch and the approvalId. This type always commits.'
        else
            Overview := 'Read the current account, authorization and configured vendor status. No user details, company identifiers or credentials are returned.';
        exit(true);
    end;

    /// <summary>Returns the notes contract chapter.</summary>
    procedure GetNotes(Link: Boolean; var Notes: Text): Boolean
    begin
        if Link then
            Notes := 'Writes are sent once per approval, with no automatic retry. A timeout or uncertain HTTP result is preserved as Unknown and reconciled with one bounded vendor-status read. A young claim returns InProgress. A claim older than timeout plus 60 seconds is reconciled. Completed returns Linked; Failed returns the recorded HTTP refusal and needs a new request and approval. Unlink exists only on the Setup page: a person confirms, default Cancel, then one DELETE and one bounded status read. Refresh later if Unknown.'
        else
            Notes := 'A request that Business Central blocks (Allow HttpClient Requests off for Bifrost Maventa in Extension Management) is refused at once, with no retry. Every read retries only 429, 500, 503 and transport failures, at most three attempts; a failure reports timeout only when the timeout was reached, else no connection. The result is all or nothing. current.scopes and undocumented current.company_state are ignored. Unknown provider states never imply a link.';
        exit(true);
    end;
    /// <summary>Refuses a request field that is not in the allowed list (for example "|connectionCode|query|"), before any HTTP.</summary>
    /// <param name="Request">The request.</param>
    /// <param name="Allowed">The allowed field names, each between vertical bars.</param>
    procedure ValidateFieldNames(Request: JsonObject; Allowed: Text)
    var
        Name: Text;
    begin
        foreach Name in Request.Keys() do
            if (StrPos(Name, '|') > 0) or not Allowed.Contains('|' + Name + '|') then
                Error(UnknownFieldErr);
    end;

    /// <summary>Validates and returns connectionCode of a request that may carry other (already checked) fields.</summary>
    /// <param name="Request">The request.</param>
    /// <returns>Code[20]. The connection code.</returns>
    procedure ParseConnectionCode(Request: JsonObject) ConnectionCode: Code[20]
    var
        Only: JsonObject;
        Value: JsonToken;
        ApprovalId: Guid;
    begin
        if Request.Get('connectionCode', Value) then
            Only.Add('connectionCode', Value.Clone());
        ValidateRequest(Only, false, ConnectionCode, ApprovalId);
    end;

    /// <summary>Raises the standard refusal for an invalid or missing field.</summary>
    /// <param name="Name">The field name.</param>
    procedure RefuseField(Name: Text)
    begin
        Error(FieldErr, Name);
    end;

    /// <summary>Raises the refusal for an answer that does not match the pinned shape. Nothing partial is returned.</summary>
    /// <param name="Path">The fixed read path.</param>
    procedure RefuseInvalidAnswer(Path: Text)
    begin
        Error(InvalidAnswerErr, Path);
    end;

    /// <summary>Reads a text field: a JSON string of MinLen to MaxLen characters, not padded with blanks.</summary>
    /// <returns>Boolean. False when the field is absent and not required; an invalid value is refused.</returns>
    procedure GetText(Request: JsonObject; Name: Text; Required: Boolean; MinLen: Integer; MaxLen: Integer; var Result: Text): Boolean
    var
        Value: JsonToken;
    begin
        if not Request.Get(Name, Value) then begin
            if Required then
                RefuseField(Name);
            exit(false);
        end;
        if not Value.IsValue() then
            RefuseField(Name);
        if not IsText(Value) then
            RefuseField(Name);
        Result := Value.AsValue().AsText();
        if (StrLen(Result) < MinLen) or (StrLen(Result) > MaxLen) or (Result.Trim() <> Result) then
            RefuseField(Name);
        exit(true);
    end;

    /// <summary>Reads an array of text items (MinCount to MaxCount items of MinLen to MaxLen characters).</summary>
    /// <returns>Boolean. False when the field is absent and not required; an invalid value is refused.</returns>
    procedure GetTextList(Request: JsonObject; Name: Text; Required: Boolean; MinCount: Integer; MaxCount: Integer; MinLen: Integer; MaxLen: Integer; var Items: List of [Text]): Boolean
    var
        Value: JsonToken;
        Item: JsonToken;
        Entry: Text;
    begin
        Clear(Items);
        if not Request.Get(Name, Value) then begin
            if Required then
                RefuseField(Name);
            exit(false);
        end;
        if not Value.IsArray() then
            RefuseField(Name);
        if (Value.AsArray().Count() < MinCount) or (Value.AsArray().Count() > MaxCount) then
            RefuseField(Name);
        foreach Item in Value.AsArray() do begin
            if not Item.IsValue() then
                RefuseField(Name);
            if not IsText(Item) then
                RefuseField(Name);
            Entry := Item.AsValue().AsText();
            if (StrLen(Entry) < MinLen) or (StrLen(Entry) > MaxLen) or (Entry.Trim() <> Entry) then
                RefuseField(Name);
            Items.Add(Entry);
        end;
        exit(true);
    end;

    /// <summary>Reads an integer field between Minimum and Maximum (a JSON number without fraction or exponent).</summary>
    /// <returns>Boolean. False when the field is absent; an invalid value is refused.</returns>
    procedure GetInteger(Request: JsonObject; Name: Text; Minimum: Integer; Maximum: Integer; var Result: Integer): Boolean
    var
        Value: JsonToken;
        Serialized: Text;
    begin
        if not Request.Get(Name, Value) then
            exit(false);
        if not Value.IsValue() then
            RefuseField(Name);
        Value.WriteTo(Serialized);
        if (Serialized = '') or (Serialized.StartsWith('"')) or (StrLen(Serialized) > 9) or (DelChr(Serialized, '=', '0123456789') <> '') then
            RefuseField(Name);
        Evaluate(Result, Serialized, 9);
        if (Result < Minimum) or (Result > Maximum) then
            RefuseField(Name);
        exit(true);
    end;

    /// <summary>Tells whether a text is an ISO 3166-1 alpha-2 country code in the pinned list (upper case).</summary>
    /// <param name="Country">The code to check.</param>
    /// <returns>Boolean. True for a known code.</returns>
    procedure IsCountry(Country: Text): Boolean
    begin
        exit((StrLen(Country) = 2) and (Country = UpperCase(Country)) and CountriesTok.Contains('|' + Country + '|'));
    end;

    /// <summary>Percent-encodes one query value.</summary>
    /// <param name="Value">The raw value.</param>
    /// <returns>Text. The encoded value.</returns>
    procedure QueryValue(Value: Text): Text
    begin
        exit(UriHelper.EscapeDataString(Value));
    end;

    /// <summary>Clips an untrusted provider string to the contract length.</summary>
    /// <param name="Value">The provider string.</param>
    /// <param name="MaxLen">The contract length.</param>
    /// <returns>Text. The clipped string.</returns>
    procedure Clip(Value: Text; MaxLen: Integer): Text
    begin
        exit(CopyStr(Value, 1, MaxLen));
    end;

    /// <summary>Returns the provider error code only when it looks like a code (upper case letters, digits and underscore, 3 to 40 characters); otherwise "none".</summary>
    /// <param name="ResponseText">The provider answer body.</param>
    /// <returns>Text. The code or none.</returns>
    procedure ProviderCode(ResponseText: Text): Text
    var
        Answer: JsonObject;
        Candidate: Text;
    begin
        if not Answer.ReadFrom(ResponseText) then
            exit('none');
        Candidate := TextProperty(Answer, 'code');
        if (StrLen(Candidate) < 3) or (StrLen(Candidate) > 40) or (DelChr(Candidate, '=', 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_') <> '') then
            exit('none');
        exit(Candidate);
    end;

    /// <summary>Reads a fixed lookup resource that answers a JSON array, with the shared bounded retry policy (429, 500, 503, transport; never 400 or 404).</summary>
    /// <param name="Setup">The configured connection.</param>
    /// <param name="AccessToken">The bearer token.</param>
    /// <param name="FixedPath">The fixed path without query, used in errors.</param>
    /// <param name="FullPath">The path with the encoded query.</param>
    /// <returns>JsonArray. The rows of the answer.</returns>
    procedure ReadList(Setup: Record "Maventa Setup ori"; AccessToken: SecretText; FixedPath: Text; FullPath: Text) Rows: JsonArray
    var
        Body: Text;
        Status: Integer;
    begin
        if not TryRead(Setup, AccessToken, FullPath, Status, Body) then
            Error(ReadErr, FixedPath, Status, 'none');
        if Status <> 200 then
            Error(ReadErr, FixedPath, Status, ProviderCode(Body));
        if not Rows.ReadFrom(Body) then
            Error(InvalidAnswerErr, FixedPath);
    end;

    /// <summary>Sends the validation upload with the shared bounded retry policy; a failure returns false and leaves a sanitized last error.</summary>
    /// <param name="Setup">The configured connection.</param>
    /// <param name="Multipart">The complete multipart body.</param>
    /// <param name="Boundary">The boundary of the body.</param>
    /// <param name="AccessToken">The bearer token (scope validate).</param>
    /// <param name="Status">Receives the HTTP status.</param>
    /// <param name="ResponseText">Receives the answer body.</param>
    [TryFunction]
    procedure TrySendValidate(Setup: Record "Maventa Setup ori"; Multipart: Text; Boundary: Text; AccessToken: SecretText; var Status: Integer; var ResponseText: Text)
    begin
        Http.SendValidate(Setup.Environment, '/v1/validate', Multipart, Boundary, AccessToken, Setup."Timeout Milliseconds", Status, ResponseText);
    end;

    /// <summary>Tells whether a JSON token is a text value.</summary>
    /// <param name="Value">The token.</param>
    /// <returns>Boolean. True for a string.</returns>
    procedure IsTextToken(Value: JsonToken): Boolean
    begin
        exit(IsText(Value));
    end;

    local procedure IsText(Value: JsonToken): Boolean
    var
        Serialized: Text;
    begin
        Value.WriteTo(Serialized);
        exit(Serialized.StartsWith('"'));
    end;

    local procedure IsBoolean(Value: JsonToken): Boolean
    var
        Serialized: Text;
    begin
        Value.WriteTo(Serialized);
        exit(Serialized in ['true', 'false']);
    end;
}
