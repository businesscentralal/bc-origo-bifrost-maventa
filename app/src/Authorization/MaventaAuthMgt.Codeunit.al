namespace Origo.Bifrost.Maventa;

using Microsoft.Sales.Customer;
using System.Security.Encryption;

/// <summary>
/// Maventa company authorization (issue #10). Prepare writes local Pending rows only. The legal authorization calls run only from the
/// person-operated page actions with the real partner capability; no message type can confirm, create or activate. The kennitala is
/// checked against our own customer records and never leaves the record (no log, error, telemetry or reference).
/// </summary>
codeunit 10075960 "Maventa Auth Mgt ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        TokenMgt: Codeunit "Maventa Token ori";
        ApprovalMgt: Codeunit "Maventa Approval Mgt ori";
        Http: Codeunit "Maventa HTTP ori";
        Parts: Codeunit "Maventa Contract Parts ori";
        InputErr: Label 'The authorization request has a missing, unknown or invalid field. Check the contract and prepare the request again.', Comment = 'is-IS=Í auðkenningarbeiðninni vantar reit eða reitur er óþekktur eða ógildur. Athugaðu samninginn og undirbúðu beiðnina aftur.';
        CapabilityErr: Label 'Assign the explicit Maventa partner capability MAV PtnrAdmin ori for this operation.', Comment = 'is-IS=Úthlutaðu sérstöku Maventa-samstarfsaðilaheimildinni MAV PtnrAdmin ori fyrir þessa aðgerð.';
        ReadCapabilityErr: Label 'Assign the explicit Maventa partner capability MAV PtnrRead ori for this operation.', Comment = 'is-IS=Úthlutaðu sérstöku Maventa-samstarfsaðilaheimildinni MAV PtnrRead ori fyrir þessa aðgerð.';
        SetupErr: Label 'An enabled Test partner connection with its keys is required in this Business Central company.', Comment = 'is-IS=Virk prófunartenging samstarfsaðila með lyklum þarf að vera í þessu Business Central-fyrirtæki.';
        LinkErr: Label 'A company link is missing, belongs to another partner or company, or is not an Icelandic company. Nothing was prepared or sent.', Comment = 'is-IS=Fyrirtækjatengingu vantar, hún tilheyrir öðrum samstarfsaðila eða fyrirtæki eða er ekki íslenskt fyrirtæki. Ekkert var undirbúið eða sent.';
        CustomerErr: Label 'The customer of a company link is missing or differs from the requested or prepared customer. Nothing was sent. Prepare the authorization again.', Comment = 'is-IS=Viðskiptamann fyrirtækjatengingar vantar eða hann er annar en sá sem beðið var um eða undirbúinn. Ekkert var sent. Undirbúðu auðkenninguna aftur.';
        KennitalaErr: Label 'The registration number of the customer is missing, is not ten digits, or does not match the Maventa company. Nothing was sent. Correct the customer card; Icelandic companies cannot sign by e-mail.', Comment = 'is-IS=Kennitölu viðskiptamanns vantar, hún er ekki tíu tölustafir eða passar ekki við Maventa-fyrirtækið. Ekkert var sent. Leiðréttu viðskiptamannaspjaldið; íslensk fyrirtæki geta ekki undirritað með tölvupósti.';
        PersonErr: Label 'Only a person with the partner administration capability can confirm a Maventa authorization on the Maventa Authorizations page.', Comment = 'is-IS=Aðeins einstaklingur með stjórnunarheimild samstarfsaðila getur staðfest Maventa-auðkenningu á síðunni Maventa-auðkenningar.';
        StateErr: Label 'Only a pending row, or a row a person has confirmed, can be activated. Refresh the status or prepare a new request.', Comment = 'is-IS=Aðeins línu í bið, eða línu sem einstaklingur hefur staðfest, er hægt að virkja. Uppfærðu stöðuna eða undirbúðu nýja beiðni.';
        VerifiedErr: Label 'The company is already verified at Maventa. No authorization is sent.', Comment = 'is-IS=Fyrirtækið er þegar staðfest hjá Maventa. Engin auðkenning er send.';
        ReReadErr: Label 'The last Maventa company state is not UNVERIFIED. Use Refresh Status first; nothing was sent.', Comment = 'is-IS=Síðasta staða fyrirtækis hjá Maventa er ekki UNVERIFIED. Notaðu Uppfæra stöðu fyrst; ekkert var sent.';
        BatchErr: Label 'A batch takes 1 to 50 rows that a person confirmed separately and that share partner and contact e-mail. Nothing was sent.', Comment = 'is-IS=Runa tekur 1 til 50 línur sem einstaklingur staðfesti hverja fyrir sig og deila samstarfsaðila og netfangi tengiliðar. Ekkert var sent.';
        ProviderErr: Label 'Maventa refused the authorization (HTTP %1, code %2). The actual company state is kept. Contact Maventa support with the request id from this page; do not try another reference.', Comment = '%1 = HTTP status, %2 = sanitized code, is-IS=Maventa hafnaði auðkenningunni (HTTP %1, kóði %2). Raunveruleg staða fyrirtækisins helst óbreytt. Hafðu samband við þjónustuver Maventa með auðkenni beiðninnar af þessari síðu; reyndu ekki aðra tilvísun.';
        UnknownErr: Label 'The authorization outcome is unknown (HTTP %1). It is never repeated automatically. Use Refresh Status to read the actual state.', Comment = '%1 = HTTP status, is-IS=Niðurstaða auðkenningarinnar er óviss (HTTP %1). Hún er aldrei endurtekin sjálfkrafa. Notaðu Uppfæra stöðu til að lesa raunverulega stöðu.';
        StatusErr: Label 'Maventa did not return a known company state (HTTP %1, code %2). No state was changed. Try Refresh Status again later.', Comment = '%1 = HTTP status, %2 = sanitized code, is-IS=Maventa skilaði ekki þekktri stöðu fyrirtækis (HTTP %1, kóði %2). Engri stöðu var breytt. Reyndu Uppfæra stöðu aftur síðar.';
        DoneMsg: Label 'Maventa accepted the authorization. Company state now: %1. An API success is not evidence of production process approval.', Comment = '%1 = company state, is-IS=Maventa tók við auðkenningunni. Staða fyrirtækis núna: %1. Árangur í API er ekki sönnun um samþykkt ferli í raunumhverfi.';
        ConfirmQst: Label 'Confirm that customer %1 passed the kennitala check in our own records and authorize this Maventa company? This is a legal confirmation in your name.', Comment = '%1 = customer no., is-IS=Staðfesta að viðskiptamaður %1 hafi staðist kennitöluathugun í okkar eigin gögnum og auðkenna þetta Maventa-fyrirtæki? Þetta er lagaleg staðfesting í þínu nafni.';
        BatchQst: Label 'Send one authorization for the %1 separately confirmed companies? This is a legal confirmation in your name.', Comment = '%1 = number of rows, is-IS=Senda eina auðkenningu fyrir %1 fyrirtæki sem hvert um sig hefur verið staðfest? Þetta er lagaleg staðfesting í þínu nafni.';
        AddedMsg: Label 'The existing Maventa company was linked to the customer. Prepare and confirm its authorization next.', Comment = 'is-IS=Fyrirliggjandi Maventa-fyrirtæki var tengt viðskiptamanninum. Undirbúðu og staðfestu auðkenningu þess næst.';
        FreeMsg: Label 'No Maventa company exists for this customer yet. Create it with the person-approved Maventa.PartnerUser.Create and Maventa.PartnerCompany.Create on Maventa Approvals, then return here.', Comment = 'is-IS=Ekkert Maventa-fyrirtæki er til fyrir þennan viðskiptamann ennþá. Stofnaðu það með Maventa.PartnerUser.Create og Maventa.PartnerCompany.Create sem einstaklingur samþykkir á síðunni Maventa-samþykktir og komdu svo aftur hingað.';
        AppTok: Label 'Bifrost Maventa', Locked = true;
        MatchTok: Label 'KTNR-match', Locked = true;
        NoneTok: Label 'none', Locked = true;
        AckTok: Label 'registry verified by user acknowledgement', Locked = true;
        InventedTok: Label 'invented test company, not in the registry, by user acknowledgement', Locked = true;
        InventedKeyTok: Label 'InventedTestCompany', Locked = true;
        InventedEnvironmentErr: Label 'A company can be acknowledged as an invented test company only when the partner connection uses the Maventa Test environment. Nothing was sent.', Comment = 'is-IS=Aðeins er hægt að staðfesta fyrirtæki sem tilbúið prófunarfyrirtæki þegar samstarfsaðilatengingin notar prófunarumhverfi Maventa. Ekkert var sent.';
        MixedMethodErr: Label 'A batch cannot mix invented test companies with companies verified in the registry. Select rows with the same acknowledgement method. Nothing was sent.', Comment = 'is-IS=Ekki er hægt að blanda saman tilbúnum prófunarfyrirtækjum og fyrirtækjum sem voru staðfest í skrá í sömu runu. Veldu línur með sömu aðferð staðfestingar. Ekkert var sent.';
        AckErr: Label 'Tick the acknowledgement that you verified this Registration Number in the Icelandic company and VAT registry before you confirm. Nothing was sent.', Comment = 'is-IS=Hakaðu við staðfestinguna um að þú hafir athugað þessa kennitölu í fyrirtækjaskrá og virðisaukaskattsskrá áður en þú staðfestir. Ekkert var sent.';
        AckChangedErr: Label 'The company, customer or Registration Number changed after the acknowledgement, so the acknowledgement was cleared. Verify the registry again and tick it again. Nothing was sent.', Comment = 'is-IS=Fyrirtækinu, viðskiptamanninum eða kennitölunni var breytt eftir staðfestinguna og því var hún hreinsuð. Athugaðu skrána aftur og hakaðu aftur við. Ekkert var sent.';

        ExpiredErr: Label 'The authorization request has expired. Requests are valid for 15 minutes after preparation; prepare a new request. Nothing was sent.', Comment = 'is-IS=Auðkenningarbeiðnin er útrunnin. Beiðnir gilda í 15 mínútur eftir undirbúning; undirbúðu nýja beiðni. Ekkert var sent.';
        PreparationChangedErr: Label 'The authorization payload, company or credentials changed after preparation. Prepare a new request and confirm it again. Nothing was sent.', Comment = 'is-IS=Gögnum auðkenningarbeiðninnar, fyrirtækinu eða auðkennum var breytt eftir undirbúning. Undirbúðu nýja beiðni og staðfestu hana aftur. Ekkert var sent.';

    /// <summary>Validates and prepares one Pending row per link. All or nothing; no HTTP call is ever made.</summary>
    /// <param name="Request">The Maventa.Authorization.Prepare request.</param>
    /// <returns>JsonObject. authorizationRequestId, state and pageReference.</returns>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Auth Request ori", 'RI')]
    procedure Prepare(Request: JsonObject) Result: JsonObject
    var
        Setup: Record "Maventa Partner Setup ori";
        Link: Record "Maventa Company Link ori";
        AuthRequest: Record "Maventa Auth Request ori";
        LinkIds: List of [Guid];
        LinkId: Guid;
        RequestId: Guid;
        PartnerCode: Code[20];
        CustomerNo: Code[20];
        ContactEmail: Text;
        Locale: Text;
        PreparedAt: DateTime;
    begin
        if not TokenMgt.HasPartnerCapability() then
            Error(CapabilityErr);
        CheckFields(Request, 'partnerCode,linkIds,customerNo,contactEmail,locale');
        PartnerCode := CopyStr(RequireText(Request, 'partnerCode', 20, true), 1, 20);
        CustomerNo := CopyStr(RequireText(Request, 'customerNo', 20, false), 1, 20);
        ContactEmail := RequireText(Request, 'contactEmail', 254, true);
        CheckEmail(ContactEmail);
        Locale := 'EN';
        if Request.Contains('locale') then begin
            Locale := RequireText(Request, 'locale', 2, true);
            if UpperCase(Locale) <> 'EN' then
                Error(InputErr);
        end;
        ReadLinkIds(Request, LinkIds);
        RequireConnection(PartnerCode, Setup);
        foreach LinkId in LinkIds do begin
            GetLink(Setup, LinkId, Link);
            if (CustomerNo <> '') and (Link."Customer No." <> CustomerNo) then
                Error(CustomerErr);
            CheckKennitala(Link, Link."Customer No.");
        end;
        RequestId := CreateGuid();
        PreparedAt := AuthorizationClock();
        foreach LinkId in LinkIds do begin
            GetLink(Setup, LinkId, Link);
            AuthRequest.Init();
            AuthRequest."Request Id" := RequestId;
            AuthRequest."Link Id" := LinkId;
            AuthRequest."Partner Code" := PartnerCode;
            AuthRequest."Identity Check Reference" := CopyStr(PrepareReference(Link."Customer No.", Format(PreparedAt, 0, 9)), 1, MaxStrLen(AuthRequest."Identity Check Reference"));
            AuthRequest.State := AuthRequest.State::Pending;
            AuthRequest."Contact Email" := CopyStr(ContactEmail, 1, MaxStrLen(AuthRequest."Contact Email"));
            AuthRequest.Locale := CopyStr(Locale, 1, MaxStrLen(AuthRequest.Locale));
            AuthRequest."Provider State" := Link."Provider State";
            AuthRequest."Expires At" := PreparedAt + ApprovalMgt.ValidityMs();
            AuthRequest."Preparation Key" := PreparationKey(AuthRequest, Setup, Link);
            AuthRequest.Insert(true);
        end;
        Result.Add('authorizationRequestId', LowerCase(Format(RequestId, 0, 4)));
        Result.Add('state', 'PendingHumanConfirmation');
        Result.Add('pageReference', 'Maventa Authorizations ori (page 10075938)');
    end;

    /// <summary>Reads the actual company state of one link with company:read and stores it locally. Unknown values change nothing.</summary>
    /// <param name="Request">The Maventa.PartnerCompany.Status request.</param>
    /// <returns>JsonObject. companyState, authState and authorizationRequired.</returns>
    procedure Status(Request: JsonObject) Result: JsonObject
    var
        Setup: Record "Maventa Partner Setup ori";
        Link: Record "Maventa Company Link ori";
        CompanyState: Text[30];
        AuthState: Text[30];
        LinkId: Guid;
        PartnerCode: Code[20];
    begin
        if not Link.ReadPermission() then
            Error(ReadCapabilityErr);
        CheckFields(Request, 'partnerCode,linkId');
        PartnerCode := CopyStr(RequireText(Request, 'partnerCode', 20, true), 1, 20);
        LinkId := RequireGuid(Request, 'linkId');
        RequireConnection(PartnerCode, Setup);
        GetLink(Setup, LinkId, Link);
        ReadState(Setup, Link, CompanyState, AuthState);
        StoreState(Link, CompanyState);
        Result.Add('companyState', CompanyState);
        Result.Add('authState', AuthState);
        Result.Add('authorizationRequired', CompanyState <> 'VERIFIED');
    end;

    /// <summary>Page action: re-reads the state of the row's company.</summary>
    /// <param name="AuthRequest">The row.</param>
    procedure RefreshStatus(var AuthRequest: Record "Maventa Auth Request ori")
    var
        Setup: Record "Maventa Partner Setup ori";
        Link: Record "Maventa Company Link ori";
        CompanyState: Text[30];
        AuthState: Text[30];
    begin
        RequireConnection(AuthRequest."Partner Code", Setup);
        GetLink(Setup, AuthRequest."Link Id", Link);
        ReadState(Setup, Link, CompanyState, AuthState);
        StoreState(Link, CompanyState);
        AuthRequest.Get(AuthRequest."Request Id", AuthRequest."Link Id");
    end;

    /// <summary>Page action: adds a Business Central customer. RESERVED and reachable is adopted (person-confirmed); FREE points to the person-approved create.</summary>
    /// <param name="PartnerCode">The partner connection.</param>
    /// <param name="CustomerNo">The customer.</param>
    procedure AddCustomer(PartnerCode: Code[20]; CustomerNo: Code[20])
    var
        Setup: Record "Maventa Partner Setup ori";
        Customer: Record Customer;
        PartnerMgt: Codeunit "Maventa Partner Mgt ori";
        Availability: JsonObject;
        BusinessIds: JsonArray;
        Kennitala: Text;
    begin
        CheckPerson();
        RequireConnection(PartnerCode, Setup);
        Customer.SetLoadFields("Registration Number");
        if not Customer.Get(CustomerNo) then
            Error(CustomerErr);
        if not TryNormalize(Customer."Registration Number", Kennitala) then
            Error(KennitalaErr);
        BusinessIds.Add(Kennitala);
        Availability := PartnerMgt.Lookup(PartnerCode, 'IS', BusinessIds);
        case Availability.GetArray('companies').GetObject(0).GetText('availability') of
            'RESERVED':
                if not IsNullGuid(PartnerMgt.Adopt(PartnerCode, CustomerNo, 'IS', Kennitala)) then
                    Message(AddedMsg);
            'FREE':
                Message(FreeMsg);
            else
                Error(LinkErr);
        end;
    end;

    /// <summary>Page tick: a person acknowledges, row by row, that they verified the Registration Number of this company in the Icelandic company and VAT registry. No HTTP call.</summary>
    /// <param name="AuthRequest">The row.</param>
    /// <param name="Acknowledged">True to acknowledge, false to clear the acknowledgement.</param>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Auth Request ori", 'RM')]
    procedure Acknowledge(var AuthRequest: Record "Maventa Auth Request ori"; Acknowledged: Boolean)
    begin
        CheckPerson();
        SetAcknowledgement(AuthRequest, Acknowledged, Enum::"Maventa Ack Method ori"::Registry);
    end;

    /// <summary>Page tick, Maventa Test environment only: a person acknowledges that the row is an invented test company whose Registration Number is not in the Icelandic company registry. It is never stored as registry verified. No HTTP call.</summary>
    /// <param name="AuthRequest">The row.</param>
    /// <param name="Acknowledged">True to acknowledge, false to clear the acknowledgement.</param>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Auth Request ori", 'RM')]
    procedure AcknowledgeInventedCompany(var AuthRequest: Record "Maventa Auth Request ori"; Acknowledged: Boolean)
    begin
        CheckPerson();
        AuthRequest.Get(AuthRequest."Request Id", AuthRequest."Link Id");
        CheckInventedEnvironment(AuthRequest."Partner Code");
        SetAcknowledgement(AuthRequest, Acknowledged, Enum::"Maventa Ack Method ori"::"Invented Test Company");
    end;

    /// <summary>Returns the active acknowledgement of a row. Rows acknowledged before the method was stored count as Registry.</summary>
    /// <param name="AuthRequest">The row.</param>
    /// <returns>Enum. Blank when nothing is acknowledged.</returns>
    procedure ActiveMethod(AuthRequest: Record "Maventa Auth Request ori"): Enum "Maventa Ack Method ori"
    begin
        if AuthRequest."Registry Acknowledged" then
            exit(Enum::"Maventa Ack Method ori"::Registry);
        if AuthRequest."Acknowledgement Method" = AuthRequest."Acknowledgement Method"::"Invented Test Company" then
            exit(Enum::"Maventa Ack Method ori"::"Invented Test Company");
        exit(Enum::"Maventa Ack Method ori"::" ");
    end;

    /// <summary>Tells the page whether the row's partner connection uses the Maventa Test environment.</summary>
    /// <param name="PartnerCode">The partner connection.</param>
    /// <returns>Boolean. True only for an existing connection in the Test environment.</returns>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Partner Setup ori", 'R')]
    procedure IsTestConnection(PartnerCode: Code[20]): Boolean
    var
        Setup: Record "Maventa Partner Setup ori";
    begin
        Setup.SetLoadFields(Environment);
        if not Setup.Get(PartnerCode) then
            exit(false);
        exit(Setup.Environment = Setup.Environment::Test);
    end;

    /// <summary>Tells the page whether at least one enabled partner connection uses the Maventa Test environment.</summary>
    /// <returns>Boolean. True when the invented-company column may be shown.</returns>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Partner Setup ori", 'R')]
    procedure HasEnabledTestConnection(): Boolean
    var
        Setup: Record "Maventa Partner Setup ori";
    begin
        Setup.SetRange(Enabled, true);
        Setup.SetRange(Environment, Setup.Environment::Test);
        exit(not Setup.IsEmpty());
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Auth Request ori", 'RM')]
    local procedure SetAcknowledgement(var AuthRequest: Record "Maventa Auth Request ori"; Acknowledged: Boolean; Method: Enum "Maventa Ack Method ori")
    var
        Link: Record "Maventa Company Link ori";
    begin
        AuthRequest.ReadIsolation := IsolationLevel::UpdLock;
        AuthRequest.Get(AuthRequest."Request Id", AuthRequest."Link Id");
        if not (AuthRequest.State in [AuthRequest.State::Pending, AuthRequest.State::Approved]) then
            Error(StateErr);
        if Acknowledged then begin
            RecheckRow(AuthRequest, Link, false);
            AuthRequest."Acknowledgement Method" := Method;
            AuthRequest."Registry Acknowledged" := Method = Method::Registry;
            AuthRequest."Acknowledged By" := CopyStr(UserId(), 1, MaxStrLen(AuthRequest."Acknowledged By"));
            AuthRequest."Acknowledged At" := CurrentDateTime();
            AuthRequest."Acknowledgement Key" := MethodKey(AuthRequest, Link);
        end else
            ClearAcknowledgement(AuthRequest);
        AuthRequest.Modify(true);
    end;

    /// <summary>Returns the company name and the Registration Number the row authorizes, for display on the page only.</summary>
    /// <param name="AuthRequest">The row.</param>
    /// <param name="CompanyName">The customer name.</param>
    /// <param name="RegistrationNo">The customer Registration Number.</param>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Company Link ori", 'R')]
    procedure GetDisplay(AuthRequest: Record "Maventa Auth Request ori"; var CompanyName: Text; var RegistrationNo: Text)
    var
        Link: Record "Maventa Company Link ori";
        Customer: Record Customer;
    begin
        CompanyName := '';
        RegistrationNo := '';
        if not Link.Get(AuthRequest."Link Id") then
            exit;
        Customer.SetLoadFields(Name, "Registration Number");
        if not Customer.Get(Link."Customer No.") then
            exit;
        CompanyName := Customer.Name;
        RegistrationNo := Customer."Registration Number";
    end;

    /// <summary>Page action: a person confirms one row for a later batch. Re-runs every check; no HTTP call.</summary>
    /// <param name="AuthRequest">The row.</param>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Auth Request ori", 'RM')]
    procedure ConfirmRow(var AuthRequest: Record "Maventa Auth Request ori")
    var
        Link: Record "Maventa Company Link ori";
    begin
        CheckPerson();
        AuthRequest.ReadIsolation := IsolationLevel::UpdLock;
        AuthRequest.Get(AuthRequest."Request Id", AuthRequest."Link Id");
        if AuthRequest.State <> AuthRequest.State::Pending then
            Error(StateErr);
        RecheckRow(AuthRequest, Link, true);
        if not Confirm(ConfirmQst, false, Link."Customer No.") then
            Error('');
        MarkConfirmed(AuthRequest);
        AuthRequest.Modify(true);
    end;

    /// <summary>Page action: confirms and sends POST /v1/company/authorization for one row in the linked company's own context, then re-reads the status.</summary>
    /// <param name="AuthRequest">The row.</param>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Auth Request ori", 'RM')]
    procedure ActivateSingle(var AuthRequest: Record "Maventa Auth Request ori")
    var
        Setup: Record "Maventa Partner Setup ori";
        Link: Record "Maventa Company Link ori";
        RequestIds: List of [Guid];
        Rows: List of [Guid];
        Body: JsonObject;
        AccessToken: SecretText;
        BodyText: Text;
    begin
        CheckPerson();
        AuthRequest.ReadIsolation := IsolationLevel::UpdLock;
        AuthRequest.Get(AuthRequest."Request Id", AuthRequest."Link Id");
        if not (AuthRequest.State in [AuthRequest.State::Pending, AuthRequest.State::Approved]) then
            Error(StateErr);
        CheckInventedRow(AuthRequest);
        RequireConnection(AuthRequest."Partner Code", Setup);
        RecheckRow(AuthRequest, Link, true);
        if not Confirm(ConfirmQst, false, Link."Customer No.") then
            Error('');
        if AuthRequest.State = AuthRequest.State::Pending then
            MarkConfirmed(AuthRequest);
        AuthRequest.Modify(true);
        Commit();
        Body.Add('auth_email', AuthRequest."Contact Email");
        Body.Add('locale', 'EN');
        Body.Add('options', Options(AcknowledgementMethod(AuthRequest, Link."Customer No.", false)));
        Body.WriteTo(BodyText);
        AccessToken := TokenMgt.GetLinkWriteToken(Setup.Code, Link."Provider Company Id", Link."User Secret Code");
        Commit();
        RequestIds.Add(AuthRequest."Request Id");
        Rows.Add(AuthRequest."Link Id");
        Send(Setup, '/v1/company/authorization', BodyText, AccessToken, RequestIds, Rows);
        AuthRequest.Get(AuthRequest."Request Id", AuthRequest."Link Id");
    end;

    /// <summary>Page action: sends POST /v1/companies/authorizations for 1 to 50 separately confirmed rows in the partner context, then re-reads each status.</summary>
    /// <param name="Selected">The selected rows (filtered by the page).</param>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Auth Request ori", 'RM')]
    procedure ActivateBatch(var Selected: Record "Maventa Auth Request ori")
    var
        Setup: Record "Maventa Partner Setup ori";
        Link: Record "Maventa Company Link ori";
        AuthRequest: Record "Maventa Auth Request ori";
        Rows: List of [Guid];
        RequestIds: List of [Guid];
        Body: JsonObject;
        CompanyIds: JsonArray;
        AccessToken: SecretText;
        BatchId: Guid;
        PartnerCode: Code[20];
        Email: Text;
        BodyText: Text;
        BatchReference: Text;
        RowMethods: Text;
        BatchMethod: Enum "Maventa Ack Method ori";
        i: Integer;
    begin
        CheckPerson();
        if (Selected.Count() < 1) or (Selected.Count() > 50) then
            Error(BatchErr);
        Selected.FindSet();
        PartnerCode := Selected."Partner Code";
        Email := Selected."Contact Email";
        CheckInventedRow(Selected);
        RequireConnection(PartnerCode, Setup);
        repeat
            AuthRequest.ReadIsolation := IsolationLevel::UpdLock;
            AuthRequest.Get(Selected."Request Id", Selected."Link Id");
            if (AuthRequest.State <> AuthRequest.State::Approved) or IsNullGuid(AuthRequest."Confirmed By") then
                Error(BatchErr);
            if (AuthRequest."Partner Code" <> PartnerCode) or (AuthRequest."Contact Email" <> Email) then
                Error(BatchErr);
            if Rows.Contains(AuthRequest."Link Id") then
                Error(BatchErr);
            RecheckRow(AuthRequest, Link, true);
            if Rows.Count() = 0 then
                BatchMethod := ActiveMethod(AuthRequest);
            if ActiveMethod(AuthRequest) <> BatchMethod then
                Error(MixedMethodErr);
            Rows.Add(AuthRequest."Link Id");
            RequestIds.Add(AuthRequest."Request Id");
            CompanyIds.Add(LowerCase(Format(Link."Provider Company Id", 0, 4)));
            if RowMethods <> '' then
                RowMethods += '|';
            RowMethods += AcknowledgementMethod(AuthRequest, Link."Customer No.", true);
        until Selected.Next() = 0;
        if not Confirm(BatchQst, false, Rows.Count()) then
            Error('');
        BatchId := CreateGuid();
        BatchReference := AppTok + ';batch=' + LowerCase(Format(BatchId, 0, 4)) + ';' + MethodText(BatchMethod) + ';confirmedBy=' + UserId() + ';confirmed=' + Format(CurrentDateTime(), 0, 9) + ';rows=' + RowMethods;
        for i := 1 to Rows.Count() do begin
            AuthRequest.Get(RequestIds.Get(i), Rows.Get(i));
            AuthRequest."Identity Check Reference" := CopyStr(AuthRequest."Identity Check Reference" + ';batch=' + LowerCase(Format(BatchId, 0, 4)), 1, MaxStrLen(AuthRequest."Identity Check Reference"));
            AuthRequest.Modify(true);
        end;
        Commit();
        Body.Add('auth_email', Email);
        Body.Add('company_ids', CompanyIds);
        Body.Add('locale', 'EN');
        Body.Add('options', Options(BatchReference));
        Body.WriteTo(BodyText);
        AccessToken := TokenMgt.GetPartnerWriteToken(Setup.Code);
        Commit();
        Send(Setup, '/v1/companies/authorizations', BodyText, AccessToken, RequestIds, Rows);
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Auth Request ori", 'RM')]
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Company Link ori", 'R')]
    local procedure Send(Setup: Record "Maventa Partner Setup ori"; Path: Text; BodyText: Text; AccessToken: SecretText; RequestIds: List of [Guid]; Rows: List of [Guid])
    var
        AuthRequest: Record "Maventa Auth Request ori";
        Link: Record "Maventa Company Link ori";
        Refusal: Codeunit "Maventa Refusal ori";
        SentRequest: JsonObject;
        ReasonText: Text[250];
        NewState: Enum "Maventa Approval State ori";
        CompanyState: Text[30];
        AuthState: Text[30];
        ResponseText: Text;
        StatusCode: Integer;
        i: Integer;
    begin
        // Claim every row (Approved -> Unknown) under UpdLock and commit before the non-idempotent POST,
        // so a second partner-admin session finds the row no longer eligible and cannot repeat the write.
        for i := 1 to Rows.Count() do begin
            AuthRequest.ReadIsolation := IsolationLevel::UpdLock;
            AuthRequest.Get(RequestIds.Get(i), Rows.Get(i));
            if not (AuthRequest.State in [AuthRequest.State::Pending, AuthRequest.State::Approved]) then
                Error(StateErr);
            RecheckRow(AuthRequest, Link, true);
            AuthRequest.State := AuthRequest.State::Unknown;
            AuthRequest.Modify(true);
        end;
        Commit();
        if not TrySend(Setup.Environment, Path, BodyText, AccessToken, StatusCode, ResponseText) then
            StatusCode := 0;
        case true of
            StatusCode in [200, 202]:
                NewState := NewState::Completed;
            StatusCode in [400, 401, 403, 404, 409, 422]:
                NewState := NewState::Failed;
            else
                NewState := NewState::Unknown;
        end;
        SentRequest.ReadFrom(BodyText);
        SentRequest.Add('path', Path);
        SentRequest.Add('actingUser', UserId());
        for i := 1 to Rows.Count() do begin
            AuthRequest.Get(RequestIds.Get(i), Rows.Get(i));
            Link.Get(Rows.Get(i));
            SentRequest.Add('customer' + Format(i, 0, 9), Link."Customer No.");
            SentRequest.Add('acknowledgedBy' + Format(i, 0, 9), AuthRequest."Acknowledged By");
        end;
        ReasonText := Refusal.Reason(ResponseText, StatusCode, SentRequest, '', false);
        Clear(ResponseText);
        for i := 1 to Rows.Count() do begin
            AuthRequest.Get(RequestIds.Get(i), Rows.Get(i));
            AuthRequest.State := NewState;
            AuthRequest."Outcome HTTP Status" := StatusCode;
            AuthRequest."Refusal Reason" := ReasonText;
            AuthRequest.Modify(true);
        end;
        Commit();
        case NewState of
            NewState::Failed:
                Error(ProviderErr, StatusCode, Refusal.Display(ReasonText, StatusCode, true));
            NewState::Unknown:
                Error(UnknownErr, StatusCode);
        end;
        for i := 1 to Rows.Count() do begin
            Link.Get(Rows.Get(i));
            ReadState(Setup, Link, CompanyState, AuthState);
            StoreState(Link, CompanyState);
        end;
        if GuiAllowed() then
            Message(DoneMsg, CompanyState);
    end;

    [TryFunction]
    [NonDebuggable]
    local procedure TrySend(Environment: Enum "Maventa Environment ori"; Path: Text; BodyText: Text; AccessToken: SecretText; var StatusCode: Integer; var ResponseText: Text)
    var
        Body: SecretText;
        PublicPart: Text;
    begin
        Body := BodyText;
        PublicPart := 'json:auth_email,locale,options';
        if Path = '/v1/companies/authorizations' then
            PublicPart += ',company_ids';
        OnBeforeSendAuthorization(Path, BodyText);
        Http.SendAuthorization(Environment, Path, Body, AccessToken, PublicPart, StatusCode, ResponseText);
    end;

    /// <summary>Lets the test app inspect the exact authorization payload without exposing it in transport logs.</summary>
    [InternalEvent(false)]
    local procedure OnBeforeSendAuthorization(Path: Text; Payload: Text)
    begin
    end;

    local procedure ReadState(Setup: Record "Maventa Partner Setup ori"; Link: Record "Maventa Company Link ori"; var CompanyState: Text[30]; var AuthState: Text[30])
    var
        Answer: JsonObject;
        AccessToken: SecretText;
        Body: Text;
        State: Text;
        StatusCode: Integer;
    begin
        AccessToken := TokenMgt.GetPartnerReadToken(Setup.Code, 'company:read');
        Commit();
        if not TryRead(Setup.Environment, '/v1/companies/' + LowerCase(Format(Link."Provider Company Id", 0, 4)) + '/status', AccessToken, StatusCode, Body) then
            Error(StatusErr, StatusCode, NoneTok);
        if StatusCode <> 200 then
            Error(StatusErr, StatusCode, TokenMgt.SanitizedCode(Body));
        if not Answer.ReadFrom(Body) then
            Error(StatusErr, StatusCode, NoneTok);
        State := UpperCase(Parts.TextProperty(Answer, 'company_state'));
        if not (State in ['UNVERIFIED', 'VERIFIED', 'UNKNOWN']) then
            Error(StatusErr, StatusCode, NoneTok);
        CompanyState := CopyStr(State, 1, 30);
        AuthState := SanitizeState(Parts.TextProperty(Answer, 'auth_state'));
    end;

    [TryFunction]
    local procedure TryRead(Environment: Enum "Maventa Environment ori"; Path: Text; AccessToken: SecretText; var StatusCode: Integer; var Body: Text)
    var
        EmptyBody: SecretText;
    begin
        Http.Send(Environment, 'GET', Path, EmptyBody, false, AccessToken, true, Http.DefaultTimeout(), true, '', StatusCode, Body);
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Company Link ori", 'RM')]
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Auth Request ori", 'RM')]
    local procedure StoreState(var Link: Record "Maventa Company Link ori"; CompanyState: Text[30])
    var
        AuthRequest: Record "Maventa Auth Request ori";
    begin
        Link.Get(Link."Link Id");
        Link."Provider State" := CompanyState;
        Link.Modify();
        AuthRequest.SetRange("Link Id", Link."Link Id");
        AuthRequest.ModifyAll("Provider State", CompanyState);
        Commit();
    end;

    local procedure SanitizeState(Value: Text): Text[30]
    var
        i: Integer;
    begin
        Value := UpperCase(Value);
        if (Value = '') or (StrLen(Value) > 30) then
            exit('');
        for i := 1 to StrLen(Value) do
            if not (Value[i] in ['A' .. 'Z', '_']) then
                exit('');
        exit(CopyStr(Value, 1, 30));
    end;

    local procedure RecheckRow(AuthRequest: Record "Maventa Auth Request ori"; var Link: Record "Maventa Company Link ori"; RequireAcknowledgement: Boolean)
    var
        Setup: Record "Maventa Partner Setup ori";
    begin
        if RequireAcknowledgement then
            CheckInventedRow(AuthRequest);
        RequireConnection(AuthRequest."Partner Code", Setup);
        GetLink(Setup, AuthRequest."Link Id", Link);
        if RequireAcknowledgement then begin
            if ActiveMethod(AuthRequest) = Enum::"Maventa Ack Method ori"::" " then
                Error(AckErr);
            if AuthRequest."Acknowledgement Key" <> MethodKey(AuthRequest, Link) then begin
                ClearAcknowledgement(AuthRequest);
                AuthRequest.Modify(true);
                Commit();
                Error(AckChangedErr);
            end;
        end;
        if (AuthRequest."Expires At" = 0DT) or (AuthorizationClock() > AuthRequest."Expires At") then
            Error(ExpiredErr);
        if (AuthRequest."Preparation Key" = '') or (AuthRequest."Preparation Key" <> PreparationKey(AuthRequest, Setup, Link)) then
            Error(PreparationChangedErr);
        if not AuthRequest."Identity Check Reference".StartsWith(AppTok + ';customer=' + Link."Customer No." + ';' + MatchTok + ';') then
            Error(CustomerErr);
        CheckKennitala(Link, Link."Customer No.");
        CheckEmail(AuthRequest."Contact Email");
        case Link."Provider State" of
            'UNVERIFIED':
                ;
            'VERIFIED':
                Error(VerifiedErr);
            else
                Error(ReReadErr);
        end;
    end;

    local procedure PreparationKey(AuthRequest: Record "Maventa Auth Request ori"; Setup: Record "Maventa Partner Setup ori"; Link: Record "Maventa Company Link ori"): Text[64]
    var
        Binding: JsonObject;
        CanonicalBinding: Text;
    begin
        Binding.Add('requestId', Format(AuthRequest."Request Id", 0, 4));
        Binding.Add('partnerCode', Setup.Code);
        Binding.Add('partnerCompany', Format(Setup."Partner Company Reference", 0, 4));
        Binding.Add('environment', Setup.Environment.AsInteger());
        Binding.Add('credentialRevision', Setup."Credential Revision");
        Binding.Add('partnerUserReference', Setup."User Secret Code");
        Binding.Add('vendorReference', Setup."Vendor Secret Code");
        Binding.Add('linkUserReference', Link."User Secret Code");
        Binding.Add('company', AcknowledgementKey(AuthRequest, Link));
        Binding.Add('contactEmail', AuthRequest."Contact Email");
        Binding.Add('locale', AuthRequest.Locale);
        Binding.WriteTo(CanonicalBinding);
        exit(ApprovalMgt.PayloadHash(CanonicalBinding));
    end;

    local procedure AuthorizationClock() Now: DateTime
    begin
        Now := CurrentDateTime();
        OnReadAuthorizationClock(Now);
    end;

    /// <summary>Internal clock seam for deterministic authorization expiry tests.</summary>
    [InternalEvent(false)]
    local procedure OnReadAuthorizationClock(var Now: DateTime)
    begin
    end;

    local procedure MarkConfirmed(var AuthRequest: Record "Maventa Auth Request ori")
    var
        ConfirmedAt: DateTime;
    begin
        ConfirmedAt := CurrentDateTime();
        AuthRequest."Confirmed By" := UserSecurityId();
        AuthRequest."Confirmed At" := ConfirmedAt;
        AuthRequest."Identity Check Reference" := CopyStr(AuthRequest."Identity Check Reference" + ';confirmedBy=' + UserId() + ';confirmed=' + Format(ConfirmedAt, 0, 9), 1, MaxStrLen(AuthRequest."Identity Check Reference"));
        AuthRequest.State := AuthRequest.State::Approved;
    end;

    local procedure ClearAcknowledgement(var AuthRequest: Record "Maventa Auth Request ori")
    begin
        AuthRequest."Acknowledgement Method" := AuthRequest."Acknowledgement Method"::" ";
        AuthRequest."Registry Acknowledged" := false;
        AuthRequest."Acknowledged By" := '';
        AuthRequest."Acknowledged At" := 0DT;
        AuthRequest."Acknowledgement Key" := '';
    end;

    local procedure AcknowledgementKey(AuthRequest: Record "Maventa Auth Request ori"; Link: Record "Maventa Company Link ori"): Text[64]
    var
        Customer: Record Customer;
        CryptographyManagement: Codeunit "Cryptography Management";
        HashAlgorithmType: Option MD5,SHA1,SHA256,SHA384,SHA512;
        RegistrationNo: Text;
    begin
        Customer.SetLoadFields("Registration Number");
        if Customer.Get(Link."Customer No.") then
            RegistrationNo := DelChr(Customer."Registration Number", '=', ' -');
        exit(CopyStr(LowerCase(CryptographyManagement.GenerateHash(
            Format(AuthRequest."Link Id", 0, 4) + '|' + Format(Link."Provider Company Id", 0, 4) + '|' + Link."Customer No." + '|' + RegistrationNo + '|' + DelChr(Link."Business Id", '=', ' -'),
            HashAlgorithmType::SHA256)), 1, 64));
    end;

    local procedure MethodKey(AuthRequest: Record "Maventa Auth Request ori"; Link: Record "Maventa Company Link ori"): Text[64]
    begin
        // The registry key keeps its original form; the invented-company key also binds the method, so one can never stand in for the other.
        if ActiveMethod(AuthRequest) = Enum::"Maventa Ack Method ori"::"Invented Test Company" then
            exit(ApprovalMgt.PayloadHash(AcknowledgementKey(AuthRequest, Link) + '|' + InventedKeyTok));
        exit(AcknowledgementKey(AuthRequest, Link));
    end;

    local procedure MethodText(Method: Enum "Maventa Ack Method ori"): Text
    begin
        if Method = Method::"Invented Test Company" then
            exit(InventedTok);
        exit(AckTok);
    end;

    local procedure CheckInventedRow(AuthRequest: Record "Maventa Auth Request ori")
    begin
        if ActiveMethod(AuthRequest) = Enum::"Maventa Ack Method ori"::"Invented Test Company" then
            CheckInventedEnvironment(AuthRequest."Partner Code");
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Partner Setup ori", 'R')]
    local procedure CheckInventedEnvironment(PartnerCode: Code[20])
    var
        Setup: Record "Maventa Partner Setup ori";
    begin
        Setup.SetLoadFields(Environment);
        if not Setup.Get(PartnerCode) then
            Error(SetupErr);
        if Setup.Environment <> Setup.Environment::Test then
            Error(InventedEnvironmentErr);
    end;

    /// <summary>Builds the authorization_method text: customer, the fixed acknowledgement wording, the acknowledging user and UTC time. Never the kennitala.</summary>
    /// <param name="AuthRequest">The acknowledged row.</param>
    /// <param name="CustomerNo">The customer of the link.</param>
    /// <param name="BatchRow">True for the per-row part of a batch reference.</param>
    /// <returns>Text. The method text.</returns>
    procedure AcknowledgementMethod(AuthRequest: Record "Maventa Auth Request ori"; CustomerNo: Code[20]; BatchRow: Boolean): Text
    begin
        if BatchRow then
            exit('customer=' + CustomerNo + ',acknowledgedBy=' + AuthRequest."Acknowledged By" + ',acknowledged=' + Format(AuthRequest."Acknowledged At", 0, 9));
        exit(AppTok + ';customer=' + CustomerNo + ';' + MethodText(ActiveMethod(AuthRequest)) + ';acknowledgedBy=' + AuthRequest."Acknowledged By" + ';acknowledged=' + Format(AuthRequest."Acknowledged At", 0, 9));
    end;

    local procedure Options(Reference: Text) Result: Text
    var
        OptionsJson: JsonObject;
    begin
        OptionsJson.Add('authorization_method', Reference);
        OptionsJson.WriteTo(Result);
    end;

    local procedure PrepareReference(CustomerNo: Code[20]; PreparedAt: Text): Text
    begin
        exit(AppTok + ';customer=' + CustomerNo + ';' + MatchTok + ';prepared=' + PreparedAt);
    end;

    local procedure CheckKennitala(Link: Record "Maventa Company Link ori"; CustomerNo: Code[20])
    var
        Customer: Record Customer;
        CustomerId: Text;
        LinkId: Text;
    begin
        if CustomerNo = '' then
            Error(CustomerErr);
        Customer.SetLoadFields("Registration Number");
        if not Customer.Get(CustomerNo) then
            Error(CustomerErr);
        if not TryNormalize(Customer."Registration Number", CustomerId) then
            Error(KennitalaErr);
        if not TryNormalize(Link."Business Id", LinkId) then
            Error(KennitalaErr);
        if CustomerId <> LinkId then
            Error(KennitalaErr);
    end;

    /// <summary>Removes spaces and hyphens and requires exactly ten digits. Compared as text, never as a number.</summary>
    /// <param name="Value">The raw identifier.</param>
    /// <param name="Normalized">The normalized identifier.</param>
    /// <returns>Boolean. True when the value is exactly ten digits after normalization.</returns>
    procedure TryNormalize(Value: Text; var Normalized: Text): Boolean
    var
        i: Integer;
    begin
        Normalized := DelChr(Value, '=', ' -');
        if StrLen(Normalized) <> 10 then
            exit(false);
        for i := 1 to 10 do
            if not (Normalized[i] in ['0' .. '9']) then
                exit(false);
        exit(true);
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Company Link ori", 'R')]
    local procedure GetLink(Setup: Record "Maventa Partner Setup ori"; LinkId: Guid; var Link: Record "Maventa Company Link ori")
    begin
        if not Link.Get(LinkId) then
            Error(LinkErr);
        if (Link."Partner Code" <> Setup.Code) or (Link.Environment <> Setup.Environment) or (Link."BC Company Id" <> CompanyProperty.Id()) or (Link.Country <> 'IS') or IsNullGuid(Link."Provider Company Id") then
            Error(LinkErr);
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Partner Setup ori", 'R')]
    local procedure RequireConnection(PartnerCode: Code[20]; var Setup: Record "Maventa Partner Setup ori")
    begin
        if not Setup.Get(PartnerCode) then
            Error(SetupErr);
        if not Setup.Enabled or (Setup.Environment <> Setup.Environment::Test) then
            Error(SetupErr);
    end;

    local procedure CheckPerson()
    begin
        if not GuiAllowed() then
            Error(PersonErr);
        if not TokenMgt.HasPartnerCapability() then
            Error(PersonErr);
    end;

    local procedure CheckFields(Request: JsonObject; AllowedList: Text)
    var
        Allowed: List of [Text];
        Name: Text;
    begin
        Allowed := AllowedList.Split(',');
        foreach Name in Request.Keys() do
            if not Allowed.Contains(Name) then
                Error(InputErr);
    end;

    local procedure ReadLinkIds(Request: JsonObject; var LinkIds: List of [Guid])
    var
        Value: JsonToken;
        Item: JsonToken;
        Holder: JsonObject;
        LinkId: Guid;
    begin
        if not Request.Get('linkIds', Value) then
            Error(InputErr);
        if not Value.IsArray() then
            Error(InputErr);
        if (Value.AsArray().Count() < 1) or (Value.AsArray().Count() > 50) then
            Error(InputErr);
        foreach Item in Value.AsArray() do begin
            Clear(Holder);
            Holder.Add('id', Item);
            LinkId := RequireGuid(Holder, 'id');
            if LinkIds.Contains(LinkId) then
                Error(InputErr);
            LinkIds.Add(LinkId);
        end;
    end;

    local procedure RequireText(Request: JsonObject; Name: Text; MaxLength: Integer; Required: Boolean): Text
    var
        Value: JsonToken;
        Serialized: Text;
        TextValue: Text;
    begin
        if not Request.Get(Name, Value) then begin
            if Required then
                Error(InputErr);
            exit('');
        end;
        if not Value.IsValue() then
            Error(InputErr);
        Value.WriteTo(Serialized);
        if not Serialized.StartsWith('"') then
            Error(InputErr);
        TextValue := Value.AsValue().AsText();
        if (StrLen(TextValue) > MaxLength) or (Required and (TextValue = '')) or (TextValue <> TextValue.Trim()) then
            Error(InputErr);
        exit(TextValue);
    end;

    local procedure RequireGuid(Request: JsonObject; Name: Text) Value: Guid
    var
        GuidText: Text;
    begin
        GuidText := RequireText(Request, Name, 36, true);
        if not Evaluate(Value, GuidText) then
            Error(InputErr);
        if IsNullGuid(Value) or (LowerCase(GuidText) <> LowerCase(Format(Value, 0, 4))) then
            Error(InputErr);
    end;

    local procedure CheckEmail(Value: Text)
    begin
        if (StrPos(Value, '@') < 2) or Value.EndsWith('@') or (StrPos(Value, ' ') > 0) or (StrLen(Value) > 254) then
            Error(InputErr);
    end;

}
