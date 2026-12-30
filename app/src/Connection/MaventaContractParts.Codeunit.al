namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;
using System.Security.Encryption;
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
        InvoiceChannelsTok: Label '||EINVOICE|PRINT|SCAN|EMAIL|', Locked = true;
        InvoiceActionKeysTok: Label '||action_created|action_sent_print|action_sent_email|action_error|action_route_failed|action_incoming_receive|action_incoming_bank|action_internal_sent|action_sent_email_failed|action_seen|action_send_fail|action_accepted|action_paper_ordered|action_sent_paper|action_expired|action_confirmed|action_declined|action_disputed|action_archived|action_paid|action_reminder|action_delivered|action_delivery_failed|action_signed|action_trx_ok|action_trx_fail|action_trx_delay|action_canceled|action_collection|action_external_delivery|action_notice|action_reminder_and_collection|action_marked_as_handled|action_queued_print|action_send_without_attachments|', Locked = true;
        InvoiceFileErr: Label 'The file does not belong to this invoice. Read the invoice files and use one of their ids.', Comment = 'is-IS=Skráin tilheyrir ekki þessum reikningi. Lestu skrár reikningsins og notaðu eitt auðkenni þeirra.';
        RerouteSummaryLbl: Label 'Provider status: %1. Reroute this invoice to the destination in the canonical request.', Comment = '%1 = provider status, is-IS=Staða hjá þjónustuveitanda: %1. Endurbeina þessum reikningi til viðtakandans í samþykktarbeiðninni.';
        RerouteOwnerErr: Label 'This invoice is not a sent exchange for this connection, environment and provider company. Use an invoice sent by this connection.', Comment = 'is-IS=Reikningurinn er ekki send samskiptafærsla fyrir þessa tengingu, umhverfi og fyrirtæki hjá þjónustuveitanda. Notaðu reikning sem var sendur með þessari tengingu.';
        RerouteReadLbl: Label 'Use Maventa.Invoice.Get to read current status and actions. This approval never sends another reroute.', Comment = 'is-IS=Notaðu Maventa.Invoice.Get til að lesa núverandi stöðu og aðgerðir. Þessi samþykkt sendir aldrei aðra endurbeiningu.';
        RerouteApprovalLbl: Label 'Review the exact route and recipient on Maventa Approvals, approve, and repeat with approvalId.', Comment = 'is-IS=Yfirfarðu leið og viðtakanda í Maventa-samþykktum, samþykktu og endurtaktu með approvalId.';
        RerouteUnknownLbl: Label 'The outcome is uncertain. Read status and actions and reconcile with Maventa; do not submit another reroute.', Comment = 'is-IS=Niðurstaðan er óviss. Lestu stöðu og aðgerðir og samræmdu við Maventa; ekki senda aðra endurbeiningu.';
        InvoiceRerouteFieldsTok: Label '|connectionCode|invoiceId|route|electronicAddress|operator|email|printRecipient|approvalId|', Locked = true;
        InvoiceFileFieldsTok: Label '|connectionCode|invoiceId|fileId|', Locked = true;
        InvoiceGetFieldsTok: Label '|connectionCode|invoiceId|includeDeliveredDocument|', Locked = true;
        InvoiceListFieldsTok: Label '|connectionCode|direction|from|to|statuses|page|pageSize|', Locked = true;
        InputErr: Label 'The request must contain connectionCode (1 to 20 characters) and only the documented fields. Correct the request and try again.', Comment = 'is-IS=Beiðnin verður að innihalda connectionCode (1 til 20 stafi) og aðeins skjalfesta reiti. Leiðréttu beiðnina og reyndu aftur.';
        ApprovalErr: Label 'approvalId must be a nonempty UUID. Use the approval returned by the preparation request.', Comment = 'is-IS=approvalId verður að vera gilt UUID. Notaðu samþykktina sem undirbúningsbeiðnin skilaði.';
        ReadErr: Label 'Maventa read %1 failed (HTTP %2, code %3). Check the connection and its scopes, then read again later.', Comment = '%1 = fixed read path, %2 = status, %3 = sanitized code, is-IS=Maventa-lestur %1 mistókst (HTTP %2, kóði %3). Athugaðu tenginguna og heimildir hennar og lestu aftur síðar.';
        LookupRefusedErr: Label 'Maventa refused a value in the lookup %1 (HTTP %2). Correct the request; the same request gets the same answer. Maventa answered: %3', Comment = '%1 = fixed read path, %2 = status, %3 = cleaned code and details, is-IS=Maventa hafnaði gildi í uppflettingunni %1 (HTTP %2). Leiðréttu beiðnina; óbreytt beiðni fær sama svar. Svar Maventa: %3';
        InvalidAnswerErr: Label 'Maventa read %1 returned an invalid answer. No partial result was returned. Read again later.', Comment = '%1 = fixed read path, is-IS=Maventa-lestur %1 skilaði ógildu svari. Engu hlutasvari var skilað. Lestu aftur síðar.';
        DocumentAnswerErr: Label 'Maventa did not return invoice %1 as an XML invoice or credit note (HTTP %2, content type %3). Nothing was imported for this invoice. Check the invoice in Maventa and repeat.', Comment = '%1 = invoice id, %2 = HTTP status, %3 = content type, is-IS=Maventa skilaði ekki reikningi %1 sem XML-reikningi eða kreditreikningi (HTTP %2, efnistegund %3). Ekkert var flutt inn fyrir þennan reikning. Athugaðu reikninginn í Maventa og endurtaktu.';
        DocumentQueryTok: Label '?return_format=PEPPOLBIS30', Locked = true;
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
            Notes := 'Writes are sent once per approval, with no automatic retry. A timeout or uncertain HTTP result is preserved as Unknown and reconciled with one bounded vendor-status read. A young claim returns InProgress. A claim older than timeout plus 60 seconds is reconciled. Completed returns Linked; Failed returns the recorded HTTP status and sanitized refusal reason (or a localized no-readable-reason fallback) and needs a new request and approval. Unlink exists only on the Setup page: a person confirms, default Cancel, then one DELETE and one bounded status read. Refresh later if Unknown.'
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
        if (Serialized = '') or (Serialized.StartsWith('"')) or (StrLen(Serialized) > 10) or (DelChr(Serialized, '=', '0123456789') <> '') then
            RefuseField(Name);
        if not Evaluate(Result, Serialized, 9) then
            RefuseField(Name);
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
        Rows := ParseRows(FixedPath, Status, Body);
    end;

    /// <summary>Reads a lookup list like ReadList; an HTTP 400 with the code invalid_parameters says that Maventa refused a value and shows its cleaned code and details.</summary>
    /// <param name="Setup">The configured connection.</param>
    /// <param name="AccessToken">The bearer token.</param>
    /// <param name="FixedPath">The fixed path without query, used in errors.</param>
    /// <param name="FullPath">The path with the encoded query.</param>
    /// <param name="Request">The request; its values are removed from the provider text.</param>
    /// <returns>JsonArray. The rows of the answer.</returns>
    procedure ReadLookupList(Setup: Record "Maventa Setup ori"; AccessToken: SecretText; FixedPath: Text; FullPath: Text; Request: JsonObject) Rows: JsonArray
    var
        Body: Text;
        Status: Integer;
    begin
        if not TryRead(Setup, AccessToken, FullPath, Status, Body) then
            Error(ReadErr, FixedPath, Status, 'none');
        if (Status = 400) and IsInvalidParameters(Body) then
            Error(LookupRefusedErr, FixedPath, Status, LookupReason(Body, Status, Request));
        Rows := ParseRows(FixedPath, Status, Body);
    end;

    local procedure ParseRows(FixedPath: Text; Status: Integer; Body: Text) Rows: JsonArray
    begin
        if Status <> 200 then
            Error(ReadErr, FixedPath, Status, ProviderCode(Body));
        if not Rows.ReadFrom(Body) then
            Error(InvalidAnswerErr, FixedPath);
    end;

    /// <summary>Compares the raw code only; it is never shown from here.</summary>
    local procedure IsInvalidParameters(Body: Text): Boolean
    var
        Answer: JsonObject;
    begin
        if Answer.ReadFrom(Body) then
            exit(TextProperty(Answer, 'code') = 'invalid_parameters');
    end;

    local procedure LookupReason(Body: Text; Status: Integer; Request: JsonObject): Text
    var
        Refusal: Codeunit "Maventa Refusal ori";
        Answer: JsonObject;
        SentValues: JsonObject;
        AddressFreeBody: Text;
    begin
        // Web addresses go first: the cleaning of sent values can remove a part of the scheme, and the rest of the address would then stay.
        Answer.ReadFrom(Body);
        WithoutAddresses(Answer).WriteTo(AddressFreeBody);
        // A country code is not secret, and removing the sent IS would also blank the word "is" in Maventa's text.
        SentValues := Request.Clone().AsObject();
        if SentValues.Contains('countries') then
            SentValues.Remove('countries');
        // A sent value with an address in it now stands in the answer without that address; it is removed in that form too.
        SentValues.Add('withoutAddresses', WithoutAddresses(SentValues));
        exit(Refusal.Display(Refusal.Reason(AddressFreeBody, Status, SentValues, '', false), Status, true));
    end;

    /// <summary>Copies an object with every web address in its texts and lists of texts replaced with ***.</summary>
    local procedure WithoutAddresses(Source: JsonObject) Result: JsonObject
    var
        Entries: JsonArray;
        Entry: JsonToken;
        Value: JsonToken;
        Name: Text;
    begin
        foreach Name in Source.Keys() do begin
            Source.Get(Name, Value);
            if Value.IsArray() then begin
                Clear(Entries);
                foreach Entry in Value.AsArray() do
                    if IsTextToken(Entry) then
                        Entries.Add(RemoveAddresses(Entry.AsValue().AsText()))
                    else
                        Entries.Add(Entry.Clone());
                Result.Add(Name, Entries);
            end else
                if IsTextToken(Value) then
                    Result.Add(Name, RemoveAddresses(Value.AsValue().AsText()))
                else
                    Result.Add(Name, Value.Clone());
        end;
    end;

    local procedure RemoveAddresses(Value: Text): Text
    var
        Regex: Codeunit Regex;
    begin
        // A semicolon after the address stays.
        exit(Regex.Replace(Value, '[^\s"''()\[\]<>]*://\S*?(?=;?(?:\s|$))', '***'));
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
    /// <summary>Lists one bounded page without advancing the caller's immutable UTC window or dropping duplicate rows.</summary>
    procedure ListInvoicePage(Request: JsonObject) Result: JsonObject
    var
        Setup: Record "Maventa Setup ori";
        ConnectionCode: Code[20];
        Direction: Text;
        StartText: Text;
        EndText: Text;
        Path: Text;
        StatusFilter: Text;
        Statuses: List of [Text];
        Seen: List of [Text];
        StartAt: DateTime;
        EndAt: DateTime;
        PageNumber: Integer;
        PageSize: Integer;
        Rows: JsonArray;
        Invoices: JsonArray;
        Item: JsonToken;
        Row: JsonObject;
        Invoice: JsonObject;
        AccessToken: SecretText;
    begin
        ValidateFieldNames(Request, InvoiceListFieldsTok);
        ConnectionCode := ParseConnectionCode(Request);
        GetText(Request, 'direction', true, 1, 8, Direction);
        if not (Direction in ['SENT', 'RECEIVED']) then
            RefuseField('direction');
        GetText(Request, 'from', true, 20, 30, StartText);
        GetText(Request, 'to', true, 20, 30, EndText);
        StartAt := ParseUtc(StartText, 'from');
        EndAt := ParseUtc(EndText, 'to');
        if StartAt >= EndAt then
            RefuseField('to');
        PageNumber := 1;
        PageSize := 100;
        GetInteger(Request, 'page', 1, 2147483647, PageNumber);
        GetInteger(Request, 'pageSize', 1, 100, PageSize);
        GetTextList(Request, 'statuses', false, 0, 3, 1, 9, Statuses);
        foreach StatusFilter in Statuses do begin
            if not (StatusFilter in ['PENDING', 'DELIVERED', 'FAILED']) or Seen.Contains(StatusFilter) then
                RefuseField('statuses');
            Seen.Add(StatusFilter);
        end;
        Path := '/v1/invoices?direction=' + Direction;
        if Direction = 'RECEIVED' then
            Path += '&received_at_start=' + QueryValue(StartText) + '&received_at_end=' + QueryValue(EndText)
        else
            Path += '&created_at_start=' + QueryValue(StartText) + '&created_at_end=' + QueryValue(EndText);
        foreach StatusFilter in Statuses do
            Path += '&status[]=' + StatusFilter;
        Path += '&sort[]=received_at&page=' + Format(PageNumber, 0, 9) + '&per_page=' + Format(PageSize, 0, 9);
        RequireConfigured(ConnectionCode, Setup);
        AccessToken := TokenMgt.GetCustomerScopeToken(ConnectionCode, 'invoice:send invoice:receive');
        Rows := ReadList(Setup, AccessToken, '/v1/invoices', Path);
        if Rows.Count() > PageSize then
            RefuseInvalidAnswer('/v1/invoices');
        foreach Item in Rows do begin
            if not Item.IsObject() then
                RefuseInvalidAnswer('/v1/invoices');
            Row := Item.AsObject();
            Clear(Invoice);
            Invoice.Add('id', ProviderInvoiceId(Row, ''));
            Invoice.Add('number', InvoiceText(Row, 'number', 250));
            Invoice.Add('direction', Direction);
            Invoice.Add('state', InvoiceState(Row));
            Invoice.Add('receivedAt', ProviderDate(Row, 'received_at', false));
            Invoice.Add('createdAt', ProviderDate(Row, 'created_at', false));
            Invoices.Add(Invoice);
        end;
        Result.Add('invoices', Invoices);
        if Rows.Count() = PageSize then begin
            if PageNumber = 2147483647 then
                RefuseField('page');
            Result.Add('nextPage', PageNumber + 1);
        end;
    end;

    /// <summary>Combines allowlisted invoice detail, actions and file metadata; optional document absence is narrowly recognized.</summary>
    procedure GetInvoice(Request: JsonObject) Result: JsonObject
    var
        Setup: Record "Maventa Setup ori";
        ConnectionCode: Code[20];
        InvoiceId: Guid;
        Detail: JsonObject;
        Invoice: JsonObject;
        Dates: JsonObject;
        Totals: JsonObject;
        Delivered: JsonObject;
        Files: JsonArray;
        ActionRows: JsonArray;
        IncludeDelivered: Boolean;
        Path: Text;
        Body: Text;
        StatusCode: Integer;
        AccessToken: SecretText;
    begin
        ValidateFieldNames(Request, InvoiceGetFieldsTok);
        ConnectionCode := ParseConnectionCode(Request);
        InvoiceId := InvoiceGuid(Request, 'invoiceId', true);
        IncludeDelivered := InvoiceBoolean(Request, 'includeDeliveredDocument');
        RequireConfigured(ConnectionCode, Setup);
        AccessToken := TokenMgt.GetCustomerScopeToken(ConnectionCode, 'invoice:send invoice:receive');
        Path := '/v1/invoices/' + LowerCase(Format(InvoiceId, 0, 4));
        Detail := Read(Setup, AccessToken, Path);
        Invoice.Add('id', ProviderInvoiceId(Detail, LowerCase(Format(InvoiceId, 0, 4))));
        Invoice.Add('number', InvoiceText(Detail, 'number', 250));
        Invoice.Add('state', InvoiceState(Detail));
        Dates.Add('receivedAt', ProviderDate(Detail, 'received_at', false));
        Dates.Add('createdAt', ProviderDate(Detail, 'created_at', false));
        Dates.Add('date', ProviderDate(Detail, 'date', true));
        Dates.Add('dueDate', ProviderDate(Detail, 'date_due', true));
        Totals.Add('amount', InvoiceDecimal(Detail, 'sum'));
        Totals.Add('tax', InvoiceDecimal(Detail, 'sum_tax'));
        Invoice.Add('dates', Dates);
        Invoice.Add('totals', Totals);
        Invoice.Add('currency', InvoiceCurrency(Detail));
        Files := InvoiceFiles(Detail);
        ActionRows := InvoiceActions(Setup, AccessToken, Path, '');
        Result.Add('invoice', Invoice);
        Result.Add('actions', ActionRows);
        Result.Add('files', Files);
        if IncludeDelivered then begin
            if not TryRead(Setup, AccessToken, Path + '/delivered_document', StatusCode, Body) then
                RefuseInvalidAnswer('/v1/invoices/{id}/delivered_document');
            Clear(Detail);
            if not Detail.ReadFrom(Body) then
                RefuseInvalidAnswer('/v1/invoices/{id}/delivered_document');
            if (StatusCode = 404) and (TextProperty(Detail, 'code') = 'no_delivered_document') then
                Delivered.Add('available', false)
            else begin
                if StatusCode <> 200 then
                    Error(ReadErr, '/v1/invoices/{id}/delivered_document', StatusCode, 'none');
                Delivered.Add('available', true);
                Delivered.Add('fileId', ProviderFileId(Detail, 'file_id'));
                Delivered.Add('fileName', ProviderFileName(Detail));
                Delivered.Add('mimeType', ProviderMimeType(Detail));
            end;
            Result.Add('deliveredDocument', Delivered);
        end;
    end;

    /// <summary>
    /// Reads the invoice document itself (Peppol BIS 3.0 XML) for Receive and stages its exact bytes. The files list of an invoice
    /// holds only attachments. Any answer that is not an XML invoice or credit note is refused before anything is staged.
    /// </summary>
    internal procedure StageInvoiceDocument(Setup: Record "Maventa Setup ori"; InvoiceId: Guid) Result: JsonObject
    var
        Blob: Codeunit "Temp Blob";
        Id: Text;
        ContentType: Text;
        StatusCode: Integer;
        AccessToken: SecretText;
    begin
        Id := LowerCase(Format(InvoiceId, 0, 4));
        Http.CheckMaxFileBytes(Setup."Max File Bytes");
        AccessToken := TokenMgt.GetCustomerScopeToken(Setup.Code, 'invoice:send invoice:receive');
        Http.ReadInvoiceDocument(Setup, '/v1/invoices/' + Id + DocumentQueryTok, AccessToken, StatusCode, ContentType, Blob);
        if StatusCode <> 200 then
            Error(DocumentAnswerErr, Id, StatusCode, ContentType);
        if not IsInvoiceXml(Blob) then
            Error(DocumentAnswerErr, Id, StatusCode, ContentType);
        exit(StageFile(Blob, Id + '.xml', 'application/xml'));
    end;

    local procedure StageFile(var Blob: Codeunit "Temp Blob"; FileName: Text; MimeType: Text) Result: JsonObject
    var
        Staging: Codeunit "Blob Staging ori";
        Crypto: Codeunit "Cryptography Management";
        Algorithm: Option MD5,SHA1,SHA256,SHA384,SHA512;
        Input: InStream;
        StagingId: Guid;
        Hash: Text;
    begin
        Blob.CreateInStream(Input);
        Hash := LowerCase(Crypto.GenerateHash(Input, Algorithm::SHA256));
        Blob.CreateInStream(Input);
        StagingId := Staging.Create(Input, CopyStr(FileName, 1, 250), CopyStr(MimeType, 1, 100), 'Maventa.Invoice.File');
        Result.Add('stagingId', LowerCase(Format(StagingId, 0, 4)));
        Result.Add('fileName', FileName);
        Result.Add('contentType', MimeType);
        Result.Add('byteSize', Blob.Length());
        Result.Add('sha256', Hash);
    end;

    /// <summary>Validates parent ownership before retrieving and staging exact binary bytes in the caller's company.</summary>
    procedure GetInvoiceFile(Request: JsonObject) Result: JsonObject
    var
        Setup: Record "Maventa Setup ori";
        Blob: Codeunit "Temp Blob";
        ConnectionCode: Code[20];
        InvoiceId: Guid;
        FileId: Text;
        Path: Text;
        FileName: Text;
        MimeType: Text;
        Detail: JsonObject;
        File: JsonObject;
        Files: JsonArray;
        Item: JsonToken;
        Matched: Boolean;
        StatusCode: Integer;
        AccessToken: SecretText;
    begin
        ValidateFieldNames(Request, InvoiceFileFieldsTok);
        ConnectionCode := ParseConnectionCode(Request);
        InvoiceId := InvoiceGuid(Request, 'invoiceId', true);
        GetText(Request, 'fileId', true, 1, 250, FileId);
        CheckFileId(FileId);
        RequireConfigured(ConnectionCode, Setup);
        Http.CheckMaxFileBytes(Setup."Max File Bytes");
        AccessToken := TokenMgt.GetCustomerScopeToken(ConnectionCode, 'invoice:send invoice:receive');
        Path := '/v1/invoices/' + LowerCase(Format(InvoiceId, 0, 4));
        Detail := Read(Setup, AccessToken, Path);
        ProviderInvoiceId(Detail, LowerCase(Format(InvoiceId, 0, 4)));
        Files := InvoiceFiles(Detail);
        foreach Item in Files do begin
            File := Item.AsObject();
            if File.GetText('id') = FileId then begin
                if Matched then
                    RefuseInvalidAnswer('/v1/invoices/{id}/files');
                FileName := File.GetText('fileName');
                MimeType := File.GetText('mimeType');
                Matched := true;
            end;
        end;
        if not Matched then
            Error(InvoiceFileErr);
        Http.ReadInvoiceFile(Setup, Path + '/files/' + QueryValue(FileId), AccessToken, StatusCode, Blob);
        if StatusCode <> 200 then
            Error(ReadErr, '/v1/invoices/{id}/files/{file_id}', StatusCode, 'none');
        if Blob.Length() = 0 then
            RefuseInvalidAnswer('/v1/invoices/{id}/files/{file_id}');
        exit(StageFile(Blob, FileName, MimeType));
    end;

    /// <summary>Prepares a payload-bound reroute; a person-approved invocation claims durably before fresh reads and one PUT.</summary>
    procedure RerouteInvoice(Request: JsonObject) Result: JsonObject
    var
        Setup: Record "Maventa Setup ori";
        Approval: Record "Maventa Approval ori";
        Approvals: Codeunit "Maventa Approval Mgt ori";
        Refusal: Codeunit "Maventa Refusal ori";
        ConnectionCode: Code[20];
        InvoiceId: Guid;
        ApprovalId: Guid;
        Canonical: JsonObject;
        Payload: JsonObject;
        Route: Text;
        CanonicalText: Text;
        PayloadText: Text;
        ResponseText: Text;
        Path: Text;
        StatusCode: Integer;
        Claimed: Boolean;
        AccessToken: SecretText;
        ProviderState: Text;
        ActionId: Text;
    begin
        TokenMgt.CheckSendCapability();
        ValidateFieldNames(Request, InvoiceRerouteFieldsTok);
        ConnectionCode := ParseConnectionCode(Request);
        InvoiceId := InvoiceGuid(Request, 'invoiceId', true);
        ApprovalId := InvoiceGuid(Request, 'approvalId', false);
        GetText(Request, 'route', true, 1, 8, Route);
        Payload := ReroutePayload(Request, Route);
        RequireConfigured(ConnectionCode, Setup);
        CheckRerouteOwner(Setup, InvoiceId);
        Path := '/v1/invoices/' + LowerCase(Format(InvoiceId, 0, 4));
        Canonical.Add('connectionCode', ConnectionCode);
        Canonical.Add('invoiceId', LowerCase(Format(InvoiceId, 0, 4)));
        Canonical.Add('route', Route);
        Canonical.Add('payload', Payload);
        Canonical.Add('company', LowerCase(Format(Setup."Company Reference", 0, 4)));
        Canonical.Add('environment', Setup.Environment.AsInteger());
        Canonical.WriteTo(CanonicalText);
        if IsNullGuid(ApprovalId) then begin
            AccessToken := TokenMgt.GetInvoiceToken(ConnectionCode);
            if not TryRefreshReroute(Setup, InvoiceId, Path, AccessToken, ProviderState, ActionId) then
                RefuseInvalidAnswer('/v1/invoices/{id}');
            // Serialize concurrent preparation on the existing customer connection.
            Setup.ReadIsolation := IsolationLevel::UpdLock;
            Setup.Get(ConnectionCode);
            CheckRerouteOwner(Setup, InvoiceId);
            ApprovalId := Approvals.CreatePending(false, ConnectionCode, 'Maventa.Invoice.Reroute', InvoiceId, CopyStr(StrSubstNo(RerouteSummaryLbl, ProviderState), 1, 250), CanonicalText);
            Commit();
            Approval.Get(ApprovalId);
            exit(RerouteResult(InvoiceId, Approval));
        end;
        Claimed := Approvals.ConsumeOperationByApprovalId(false, 'Maventa.Invoice.Reroute', ApprovalId, ConnectionCode, CanonicalText, Setup."Timeout Milliseconds", Approval);
        if Approval.State in [Approval.State::Completed, Approval.State::Failed, Approval.State::Consumed] then
            if not Claimed then
                exit(RerouteResult(InvoiceId, Approval));
        AccessToken := TokenMgt.GetInvoiceToken(ConnectionCode);
        if not TryRefreshReroute(Setup, InvoiceId, Path, AccessToken, ProviderState, ActionId) then begin
            Approvals.RecordOperationOutcome(false, 'Maventa.Invoice.Reroute', ApprovalId, Approval.State::Unknown, 0, Approval);
            exit(RerouteResult(InvoiceId, Approval));
        end;
        if not Claimed then
            exit(RerouteResult(InvoiceId, Approval)); // Unknown never sends another PUT, even after successful reads.
        Payload.WriteTo(PayloadText);
        if not TryRerouteWrite(Setup, Path + '/reroute/' + Route, PayloadText, AccessToken, StatusCode, ResponseText) then
            StatusCode := 0;
        case StatusCode of
            200, 204:
                if TryRefreshReroute(Setup, InvoiceId, Path, AccessToken, ProviderState, ActionId) then
                    Approvals.RecordRerouteOutcome(ApprovalId, ProviderState, ActionId, StatusCode, Approval)
                else
                    Approvals.RecordOperationOutcome(false, 'Maventa.Invoice.Reroute', ApprovalId, Approval.State::Unknown, StatusCode, Approval);
            400, 401, 403, 404, 409, 422:
                Approvals.RecordOperationOutcome(false, 'Maventa.Invoice.Reroute', ApprovalId, Approval.State::Failed, StatusCode, Refusal.Reason(ResponseText, StatusCode, Canonical, '', false), Approval);
            else
                Approvals.RecordOperationOutcome(false, 'Maventa.Invoice.Reroute', ApprovalId, Approval.State::Unknown, StatusCode, Approval);
        end;
        Clear(ResponseText);
        exit(RerouteResult(InvoiceId, Approval, true));
    end;

    local procedure CheckRerouteOwner(Setup: Record "Maventa Setup ori"; InvoiceId: Guid)
    var
        Exchange: Record "Maventa Exchange Entry ori";
    begin
        Exchange.ReadIsolation := IsolationLevel::ReadCommitted;
        Exchange.SetRange("Connection Code", Setup.Code);
        Exchange.SetRange(Environment, Setup.Environment);
        Exchange.SetRange("Provider Company Id", Setup."Company Reference");
        Exchange.SetRange("Provider Document Id", InvoiceId);
        Exchange.SetRange(Direction, 'SENT');
        Exchange.SetRange(State, Exchange.State::Sent);
        if Exchange.IsEmpty() then
            Error(RerouteOwnerErr);
    end;

    [TryFunction]
    local procedure TryRefreshReroute(Setup: Record "Maventa Setup ori"; InvoiceId: Guid; Path: Text; var AccessToken: SecretText; var ProviderState: Text; var ActionId: Text)
    var
        Detail: JsonObject;
        ActionRows: JsonArray;
        Item: JsonToken;
        InvoiceAction: JsonObject;
        HappenedAt: DateTime;
        LatestAt: DateTime;
    begin
        Clear(ProviderState);
        Clear(ActionId);
        LatestAt := 0DT;
        Detail := Read(Setup, AccessToken, Path);
        ProviderInvoiceId(Detail, LowerCase(Format(InvoiceId, 0, 4)));
        ProviderState := InvoiceState(Detail);
        ActionRows := InvoiceActions(Setup, AccessToken, Path, '');
        foreach Item in ActionRows do begin
            InvoiceAction := Item.AsObject();
            Evaluate(HappenedAt, InvoiceAction.GetText('happenedAt'), 9);
            if HappenedAt >= LatestAt then begin
                LatestAt := HappenedAt;
                ActionId := InvoiceAction.GetText('key');
            end;
        end;
    end;

    [TryFunction]
    local procedure TryRerouteWrite(Setup: Record "Maventa Setup ori"; Path: Text; Payload: Text; AccessToken: SecretText; var StatusCode: Integer; var ResponseText: Text)
    begin
        Http.RerouteInvoice(Setup, Path, Payload, AccessToken, StatusCode, ResponseText);
    end;

    local procedure RerouteResult(InvoiceId: Guid; Approval: Record "Maventa Approval ori"): JsonObject
    begin
        exit(RerouteResult(InvoiceId, Approval, false));
    end;

    local procedure RerouteResult(InvoiceId: Guid; Approval: Record "Maventa Approval ori"; Fresh: Boolean) Result: JsonObject
    var
        Refusal: Codeunit "Maventa Refusal ori";
    begin
        Result.Add('invoiceId', LowerCase(Format(InvoiceId, 0, 4)));
        Result.Add('approvalId', LowerCase(Format(Approval."Approval Id", 0, 4)));
        if Approval.State = Approval.State::Completed then begin
            Result.Add('state', Approval."Reroute Provider State");
            if Approval."Reroute Action Key" <> '' then
                Result.Add('actionId', Approval."Reroute Action Key");
        end else
            Result.Add('state', Approval.State.Names().Get(Approval.State.Ordinals().IndexOf(Approval.State.AsInteger())));
        Result.Add('outcome', Approval.State.Names().Get(Approval.State.Ordinals().IndexOf(Approval.State.AsInteger())));
        if Approval."Outcome HTTP Status" <> 0 then
            Result.Add('httpStatus', Approval."Outcome HTTP Status");
        if (Approval."Outcome HTTP Status" >= 400) and (Approval."Outcome HTTP Status" <= 499) then
            Result.Add('reason', Refusal.Display(Approval."Refusal Reason", Approval."Outcome HTTP Status", Fresh));
        Result.Add('approvalRequired', Approval.State = Approval.State::Pending);
        if Approval.State = Approval.State::Pending then
            Result.Add('nextStep', RerouteApprovalLbl)
        else
            if Approval.State in [Approval.State::Unknown, Approval.State::Consumed] then
                Result.Add('nextStep', RerouteUnknownLbl + ' ' + RerouteReadLbl)
            else
                Result.Add('nextStep', RerouteReadLbl);
    end;

    local procedure ReroutePayload(Request: JsonObject; Route: Text) Payload: JsonObject
    var
        TextValue: Text;
        Recipient: JsonObject;
        Value: JsonToken;
        Name: Text;
        ProviderNames: Dictionary of [Text, Text];
    begin
        case Route of
            'einvoice':
                begin
                    if Request.Contains('email') or Request.Contains('printRecipient') then
                        RefuseField('route');
                    GetText(Request, 'electronicAddress', true, 1, 250, TextValue);
                    Payload.Add('recipient_eia', TextValue);
                    GetText(Request, 'operator', true, 1, 250, TextValue);
                    Payload.Add('recipient_operator', TextValue);
                end;
            'email':
                begin
                    if Request.Contains('electronicAddress') or Request.Contains('operator') or Request.Contains('printRecipient') then
                        RefuseField('route');
                    GetText(Request, 'email', true, 3, 254, TextValue);
                    if (TextValue.Split('@').Count() <> 2) or TextValue.StartsWith('@') or TextValue.EndsWith('@') or TextValue.Contains(' ') or HasControl(TextValue) then
                        RefuseField('email');
                    Payload.Add('recipient_email', TextValue);
                end;
            'print':
                begin
                    if Request.Contains('electronicAddress') or Request.Contains('operator') or Request.Contains('email') then
                        RefuseField('route');
                    if not Request.Get('printRecipient', Value) then
                        RefuseField('printRecipient');
                    if not Value.IsObject() then
                        RefuseField('printRecipient');
                    Recipient := Value.AsObject();
                    ValidateFieldNames(Recipient, '|name|address1|address2|postCode|postOffice|state|country|');
                    ProviderNames.Add('name', 'recipient_name');
                    ProviderNames.Add('address1', 'recipient_address1');
                    ProviderNames.Add('address2', 'recipient_address2');
                    ProviderNames.Add('postCode', 'recipient_post_code');
                    ProviderNames.Add('postOffice', 'recipient_post_office');
                    ProviderNames.Add('state', 'recipient_state');
                    ProviderNames.Add('country', 'recipient_country');
                    foreach Name in ProviderNames.Keys() do
                        if GetText(Recipient, Name, not (Name in ['address2', 'state']), 1, 250, TextValue) then begin
                            if (Name = 'country') and not (IsCountry(TextValue) or (TextValue = 'XK')) then
                                RefuseField('country');
                            if HasControl(TextValue) then
                                RefuseField(Name);
                            Payload.Add(ProviderNames.Get(Name), TextValue);
                        end;
                end;
            else
                RefuseField('route');
        end;
    end;

    local procedure InvoiceGuid(Request: JsonObject; Name: Text; Required: Boolean) Id: Guid
    var
        Value: Text;
    begin
        if not GetText(Request, Name, Required, 36, 36, Value) then
            exit;
        if not Evaluate(Id, Value) then
            RefuseField(Name);
        if IsNullGuid(Id) or (LowerCase(Value) <> LowerCase(Format(Id, 0, 4))) then
            RefuseField(Name);
    end;

    local procedure InvoiceBoolean(Request: JsonObject; Name: Text): Boolean
    var
        Value: JsonToken;
    begin
        if not Request.Get(Name, Value) then
            exit(false);
        if not IsBoolean(Value) then
            RefuseField(Name);
        exit(Value.AsValue().AsBoolean());
    end;

    local procedure ParseUtc(Value: Text; FieldName: Text) Parsed: DateTime
    begin
        if not Value.EndsWith('Z') or not Value.Contains('T') then
            RefuseField(FieldName);
        if not Evaluate(Parsed, Value, 9) then
            RefuseField(FieldName);
        if Parsed = 0DT then
            RefuseField(FieldName);
    end;

    local procedure ProviderInvoiceId(Row: JsonObject; Expected: Text) Id: Text
    var
        Parsed: Guid;
    begin
        Id := InvoiceText(Row, 'id', 36);
        if (StrLen(Id) <> 36) or not Evaluate(Parsed, Id) then
            RefuseInvalidAnswer('/v1/invoices');
        if IsNullGuid(Parsed) or (LowerCase(Id) <> LowerCase(Format(Parsed, 0, 4))) then
            RefuseInvalidAnswer('/v1/invoices');
        Id := LowerCase(Id);
        if (Expected <> '') and (Id <> Expected) then
            RefuseInvalidAnswer('/v1/invoices/{id}');
    end;

    local procedure InvoiceText(Row: JsonObject; Name: Text; Maximum: Integer) Result: Text
    var
        Value: JsonToken;
    begin
        if not Row.Get(Name, Value) then
            exit;
        if Value.IsValue() then
            if Value.AsValue().IsNull() then
                exit;
        if not IsTextToken(Value) then
            RefuseInvalidAnswer('/v1/invoices');
        Result := Value.AsValue().AsText();
        if (StrLen(Result) > Maximum) or HasControl(Result) then
            RefuseInvalidAnswer('/v1/invoices');
    end;

    local procedure InvoiceState(Row: JsonObject) State: Text
    begin
        State := InvoiceText(Row, 'status', 20);
        if not (State in ['PENDING', 'DELIVERED', 'FAILED']) then
            RefuseInvalidAnswer('/v1/invoices');
    end;

    local procedure InvoiceCurrency(Row: JsonObject) Currency: Text
    begin
        Currency := InvoiceText(Row, 'currency', 3);
        if (StrLen(Currency) <> 3) or (DelChr(Currency, '=', 'ABCDEFGHIJKLMNOPQRSTUVWXYZ') <> '') then
            RefuseInvalidAnswer('/v1/invoices/{id}');
    end;

    local procedure ProviderDate(Row: JsonObject; Name: Text; DateOnly: Boolean) Value: Text
    var
        ParsedDate: Date;
        ParsedDateTime: DateTime;
    begin
        Value := InvoiceText(Row, Name, 30);
        if Value = '' then
            exit;
        if DateOnly then begin
            if (StrLen(Value) <> 10) or not Evaluate(ParsedDate, Value, 9) then
                RefuseInvalidAnswer('/v1/invoices');
        end else
            if not Value.EndsWith('Z') or not Value.Contains('T') or not Evaluate(ParsedDateTime, Value, 9) then
                RefuseInvalidAnswer('/v1/invoices');
    end;

    local procedure InvoiceDecimal(Row: JsonObject; Name: Text) Result: Decimal
    var
        Value: JsonToken;
        Serialized: Text;
    begin
        if not Row.Get(Name, Value) then
            RefuseInvalidAnswer('/v1/invoices/{id}');
        Value.WriteTo(Serialized);
        if Serialized.StartsWith('"') or not Evaluate(Result, Serialized, 9) then
            RefuseInvalidAnswer('/v1/invoices/{id}');
    end;

    local procedure IsInvoiceXml(var Blob: Codeunit "Temp Blob"): Boolean
    var
        Document: XmlDocument;
        Root: XmlElement;
        Input: InStream;
    begin
        if Blob.Length() = 0 then
            exit(false);
        Blob.CreateInStream(Input);
        if not XmlDocument.ReadFrom(Input, Document) then
            exit(false);
        if not Document.GetRoot(Root) then
            exit(false);
        exit(Root.LocalName() in ['Invoice', 'CreditNote']);
    end;

    local procedure InvoiceFiles(Detail: JsonObject) Files: JsonArray
    var
        Values: JsonToken;
        Item: JsonToken;
        Row: JsonObject;
        File: JsonObject;
    begin
        if not Detail.Get('files', Values) then
            exit;
        if not Values.IsArray() then
            RefuseInvalidAnswer('/v1/invoices/{id}/files');
        foreach Item in Values.AsArray() do begin
            if not Item.IsObject() then
                RefuseInvalidAnswer('/v1/invoices/{id}/files');
            Row := Item.AsObject();
            Clear(File);
            File.Add('id', ProviderFileId(Row, 'id'));
            File.Add('fileName', ProviderFileName(Row));
            File.Add('mimeType', ProviderMimeType(Row));
            File.Add('type', InvoiceText(Row, 'type', 250));
            Files.Add(File);
        end;
    end;

    local procedure ProviderFileId(Row: JsonObject; Name: Text) Id: Text
    begin
        Id := InvoiceText(Row, Name, 250);
        CheckFileId(Id);
    end;

    local procedure CheckFileId(Id: Text)
    begin
        if (Id = '') or (DelChr(Id, '=', 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-') <> '') then
            RefuseField('fileId');
    end;

    local procedure ProviderFileName(Row: JsonObject) Name: Text
    begin
        Name := InvoiceText(Row, 'filename', 250);
        if (Name = '') or Name.Contains('/') or Name.Contains('\') or Name.Contains('"') or (Name in ['.', '..']) then
            RefuseInvalidAnswer('/v1/invoices/{id}/files');
    end;

    local procedure ProviderMimeType(Row: JsonObject) Mime: Text
    begin
        Mime := InvoiceText(Row, 'mimetype', 250);
        if not Mime.Contains('/') or Mime.Contains(' ') then
            RefuseInvalidAnswer('/v1/invoices/{id}/files');
    end;

    /// <summary>
    /// True when the invoice actions show that the received invoice is marked as handled. The default read leaves out actions of type INFO,
    /// so they are asked for when the first read does not show it. A failed or invalid read raises an error and never means "not handled".
    /// </summary>
    internal procedure IsMarkedHandled(Setup: Record "Maventa Setup ori"; InvoiceId: Guid): Boolean
    var
        AccessToken: SecretText;
        Path: Text;
    begin
        AccessToken := TokenMgt.GetCustomerScopeToken(Setup.Code, 'invoice:send invoice:receive');
        Path := '/v1/invoices/' + LowerCase(Format(InvoiceId, 0, 4));
        if HasHandledAction(InvoiceActions(Setup, AccessToken, Path, '')) then
            exit(true);
        exit(HasHandledAction(InvoiceActions(Setup, AccessToken, Path, '&type[]=INFO')));
    end;

    local procedure HasHandledAction(ActionRows: JsonArray): Boolean
    var
        Item: JsonToken;
    begin
        foreach Item in ActionRows do
            if Item.AsObject().GetText('key') = 'action_marked_as_handled' then
                exit(true);
    end;

    local procedure InvoiceActions(Setup: Record "Maventa Setup ori"; AccessToken: SecretText; Path: Text; TypeFilter: Text) ActionRows: JsonArray
    var
        Rows: JsonArray;
        Item: JsonToken;
        Row: JsonObject;
        InvoiceAction: JsonObject;
        Value: Text;
    begin
        Rows := ReadList(Setup, AccessToken, '/v1/invoices/{id}/actions', Path + '/actions?channel_details_version=1' + TypeFilter);
        foreach Item in Rows do begin
            if not Item.IsObject() then
                RefuseInvalidAnswer('/v1/invoices/{id}/actions');
            Row := Item.AsObject();
            Clear(InvoiceAction);
            Value := InvoiceText(Row, 'type', 20);
            if not (Value in ['RECEIVED', 'CREATED', 'SENT', 'DELIVERED', 'INFO', 'ERROR']) then
                RefuseInvalidAnswer('/v1/invoices/{id}/actions');
            InvoiceAction.Add('type', Value);
            Value := InvoiceText(Row, 'channel', 40);
            if not InvoiceChannelsTok.Contains('|' + Value + '|') then
                RefuseInvalidAnswer('/v1/invoices/{id}/actions');
            InvoiceAction.Add('channel', Value);
            Value := InvoiceText(Row, 'key', 100);
            if not InvoiceActionKeysTok.Contains('|' + Value + '|') then
                Value := '';
            InvoiceAction.Add('key', Value);
            Value := ProviderDate(Row, 'happened_at', false);
            if Value = '' then
                RefuseInvalidAnswer('/v1/invoices/{id}/actions');
            InvoiceAction.Add('happenedAt', Value);
            ActionRows.Add(InvoiceAction);
        end;
    end;

    local procedure HasControl(Value: Text): Boolean
    var
        Index: Integer;
    begin
        for Index := 1 to StrLen(Value) do
            if (Value[Index] < 32) or (Value[Index] = 127) then
                exit(true);
        exit(false);
    end;
}
