namespace Origo.Bifrost.Maventa.Test;

using Microsoft.Sales.Customer;
using Origo.Bifrost;
using Origo.Bifrost.Maventa;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>P1b (#10): authorization preparation, status reads and person-operated activation on synthetic data, mocked HTTP, 1033 and 1039.</summary>
codeunit 99605 "Mav P1b Tests ori"
{
    Subtype = Test;
    TestPermissions = Restrictive;
    TestHttpRequestPolicy = BlockOutboundRequests;
    EventSubscriberInstance = Manual;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        Assert: Codeunit "Library Assert";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        PermissionsMock: Codeunit "Permissions Mock";
        TokenMgt: Codeunit "Maventa Token ori";
        AuthMgt: Codeunit "Maventa Auth Mgt ori";
        Statuses: List of [Integer];
        Bodies: List of [Text];
        Methods: List of [Text];
        Paths: List of [Text];
        PublicParts: List of [Text];
        Calls: Integer;
        TokenCompanies: List of [Guid];
        TokenUsers: List of [Code[50]];
        Writes: Integer;
        ApprovedAtWrite: Integer;
        Bound: Boolean;
        ConfirmAnswer: Boolean;
        AuthorizationNow: DateTime;
        ExpireAtToken: DateTime;
        Lcid: Integer;
        PartnerCode: Code[20];
        CustomerNo: Code[20];
        TokenTok: Label '{"access_token":"bift-p1b-token","token_type":"bearer","expires_in":3600}', Locked = true;
        KennitalaTok: Label '4101012345', Locked = true;
        RegistrationTok: Label '410101-2345', Locked = true;
        OtherKennitalaTok: Label '4101019999', Locked = true;

    /// <summary>AC1: Prepare writes one Pending row per link with a reference built from our records and makes no HTTP call.</summary>
    [Test]
    procedure Prepare_HappyNoHttp()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        Response: JsonObject;
        LinkIds: List of [Guid];
        RequestId: Guid;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
            LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
            Response := Dispatch(10076411, PrepareRequest(LinkIds, CustomerNo, 'EN'));
            AssertSuccess(Response, 'Prepare');
            Assert.AreEqual('PendingHumanConfirmation', Response.GetObject('result').GetText('state'), 'Pending human confirmation.');
            Evaluate(RequestId, Response.GetObject('result').GetText('authorizationRequestId'));
            AuthRequest.SetRange("Request Id", RequestId);
            Assert.AreEqual(2, AuthRequest.Count(), 'One row per link.');
            AuthRequest.FindFirst();
            Assert.AreEqual(AuthRequest.State::Pending, AuthRequest.State, 'Pending row.');
            Assert.IsTrue(AuthRequest."Identity Check Reference".Contains('KTNR-match'), 'Traceable reference.');
            Assert.IsTrue(AuthRequest."Identity Check Reference".Contains('customer=' + CustomerNo), 'Reference names the customer.');
            Assert.IsFalse(AuthRequest."Identity Check Reference".Contains(KennitalaTok), 'The kennitala never enters the reference.');
            Assert.IsTrue(IsNullGuid(AuthRequest."Confirmed By"), 'Nobody confirmed yet.');
            Assert.AreEqual(0, Calls, 'Prepare makes no HTTP call.');
            Cleanup();
            Clear(LinkIds);
        end;
    end;

    /// <summary>AC1 refusals: mismatch, missing number, other customer, unknown field, invalid locale, duplicate link and a second failing link refuse all before any row or HTTP.</summary>
    [Test]
    procedure Prepare_RefusalsAllOrNothing()
    var
        Request: JsonObject;
        LinkIds: List of [Guid];
        GoodLink: Guid;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            GoodLink := SeedLink(KennitalaTok, 'UNVERIFIED');
            LinkIds.Add(GoodLink);
            LinkIds.Add(SeedLink(OtherKennitalaTok, 'UNVERIFIED'));
            AssertPrepareRefused(PrepareRequest(LinkIds, '', 'EN'), 'Second link differs: whole request refused.');
            Clear(LinkIds);
            LinkIds.Add(GoodLink);
            AssertPrepareRefused(PrepareRequest(LinkIds, 'X-OTHER', 'EN'), 'customerNo differs from the link customer.');
            AssertPrepareRefused(PrepareRequest(LinkIds, CustomerNo, 'IS'), 'Only EN is accepted.');
            Request := PrepareRequest(LinkIds, CustomerNo, 'EN');
            Request.Add('identityCheckReference', 'typed-by-a-person');
            AssertPrepareRefused(Request, 'Free-text reference is an unknown field.');
            Request := PrepareRequest(LinkIds, CustomerNo, 'EN');
            Request.Replace('contactEmail', 'not-an-email');
            AssertPrepareRefused(Request, 'Invalid e-mail.');
            LinkIds.Add(GoodLink);
            AssertPrepareRefused(PrepareRequest(LinkIds, CustomerNo, 'EN'), 'Duplicate link id.');
            Clear(LinkIds);
            LinkIds.Add(GoodLink);
            SetRegistration('');
            AssertPrepareRefused(PrepareRequest(LinkIds, CustomerNo, 'EN'), 'Missing registration number.');
            Cleanup();
            Clear(LinkIds);
        end;
    end;

    /// <summary>Permission boundary: partner read and the customer role cannot prepare; denied calls make zero HTTP.</summary>
    [Test]
    procedure Prepare_PermissionBoundary()
    var
        LinkIds: List of [Guid];
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
            SetRole('MAV PtnrRead ori');
            AssertPrepareRefused(PrepareRequest(LinkIds, CustomerNo, 'EN'), 'Partner read cannot prepare.');
            SetRole('BIFROST MAVFull ori');
            AssertPrepareRefused(PrepareRequest(LinkIds, CustomerNo, 'EN'), 'The customer role cannot prepare.');
            SetRole('MAV PtnrAdmin ori');
            Cleanup();
            Clear(LinkIds);
        end;
    end;

    /// <summary>Status maps company_state, sanitizes auth_state and refuses an unfamiliar state without changing the link.</summary>
    [Test]
    procedure Status_MappingAndRefusal()
    var
        Link: Record "Maventa Company Link ori";
        Response: JsonObject;
        LinkId: Guid;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            LinkId := SeedLink(KennitalaTok, '');
            SetRole('MAV PtnrRead ori');
            Enqueue(200, TokenTok);
            Enqueue(200, '{"auth_state":"PENDING","auth_email":"bift-test@example.invalid","company_state":"UNVERIFIED"}');
            Response := Dispatch(10076412, StatusRequest(LinkId));
            AssertSuccess(Response, 'Status');
            Assert.AreEqual('UNVERIFIED', Response.GetObject('result').GetText('companyState'), 'Company state.');
            Assert.AreEqual('PENDING', Response.GetObject('result').GetText('authState'), 'Auth state passed through.');
            Assert.IsTrue(Response.GetObject('result').GetBoolean('authorizationRequired'), 'UNVERIFIED requires authorization.');
            Assert.AreEqual('GET', Methods.Get(2), 'Status read is GET.');
            Assert.IsTrue(Paths.Get(2).EndsWith('/status'), 'Status path.');
            Assert.IsTrue(PublicParts.Get(1).Contains('scope=company:read'), 'Exact read scope.');
            Link.Get(LinkId);
            Assert.AreEqual('UNVERIFIED', Link."Provider State", 'State stored on the link.');

            Enqueue(200, '{"auth_state":"bift <script>","company_state":"VERIFIED"}');
            Response := Dispatch(10076412, StatusRequest(LinkId));
            Assert.IsFalse(Response.GetObject('result').GetBoolean('authorizationRequired'), 'VERIFIED needs no authorization.');
            Assert.AreEqual('', Response.GetObject('result').GetText('authState'), 'Unsafe auth_state is dropped.');

            Enqueue(200, '{"company_state":"SOMETHING"}');
            Response := Dispatch(10076412, StatusRequest(LinkId));
            Assert.AreEqual('Error', Response.GetText('status'), 'Unfamiliar state is refused.');
            Link.Get(LinkId);
            Assert.AreEqual('VERIFIED', Link."Provider State", 'Refusal changes nothing.');
            SetRole('BIFROST MAVFull ori');
            ResetCalls();
            Response := Dispatch(10076412, StatusRequest(LinkId));
            Assert.AreEqual('Error', Response.GetText('status'), 'Customer role is denied.');
            Assert.AreEqual(0, Calls, 'Denied call makes zero HTTP.');
            SetRole('MAV PtnrAdmin ori');
            Cleanup();
        end;
    end;

    /// <summary>Issue #43: blank/shared keys keep partner sign-in; an explicit own-identity flag takes precedence.</summary>
    [Test]
    procedure Status_PartnerIdentityFallback()
    var
        Setup: Record "Maventa Partner Setup ori";
        Link: Record "Maventa Company Link ori";
        LinkId: Guid;
        IdentityCase: Integer;
    begin
        foreach Lcid in Languages() do
            for IdentityCase := 0 to 2 do begin
                Initialize();
                Setup.Get(PartnerCode);
                LinkId := SeedLink(KennitalaTok, '');
                PermissionsMock.Stop(); // Synthetic link variants only.
                Link.Get(LinkId);
                if IdentityCase = 0 then
                    Link."User Secret Code" := '';
                Link."Own User Identity" := IdentityCase = 2;
                Link.Modify();
                Commit();
                PermissionsMock.Start();
                SetRole('MAV PtnrRead ori');
                Enqueue(200, TokenTok);
                Enqueue(200, '{"company_state":"UNVERIFIED"}');
                AssertSuccess(Dispatch(10076412, StatusRequest(LinkId)), 'Identity fallback status.');
                Assert.AreEqual(1, TokenCompanies.Count(), 'One token request.');
                if IdentityCase = 2 then
                    Assert.AreEqual(Link."Provider Company Id", TokenCompanies.Get(1), 'Explicit own identity uses the linked company.')
                else
                    Assert.AreEqual(Setup."Partner Company Reference", TokenCompanies.Get(1), 'Blank/shared link key uses the partner company.');
                Assert.AreEqual(Setup."User Secret Code", TokenUsers.Get(1), 'The sign-in uses the selected partner user reference.');
                SetRole('MAV PtnrAdmin ori');
                Cleanup();
            end;
    end;

    /// <summary>AC2/AC4: single Activate uses the link context and company:write, sends one authorization, re-reads the status and stores the confirming person.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson,MessageSeen')]
    procedure ActivateSingle_HappyPath()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        LinkIds: List of [Guid];
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
            PrepareRow(LinkIds, AuthRequest);
            Ack(AuthRequest);
            Enqueue(200, TokenTok);
            Enqueue(200, '{"status":"BIFT-EXAMPLE","count":1}');
            Enqueue(200, TokenTok);
            Enqueue(200, '{"auth_state":"SIGNED","company_state":"VERIFIED"}');
            GlobalLanguage(Lcid);
            AuthMgt.ActivateSingle(AuthRequest);
            Assert.AreEqual(4, Calls, 'Token, one authorization, token, one status re-read.');
            Assert.AreEqual(1, Writes, 'Exactly one authorization write.');
            Assert.AreEqual(0, ApprovedAtWrite, 'The row is claimed (no longer Approved) and committed before the provider write, so a second session cannot repeat it.');
            Assert.IsTrue(PublicParts.Get(1).Contains('scope=company:write'), 'Exact write scope.');
            Assert.AreEqual('POST', Methods.Get(2), 'Authorization is POST.');
            Assert.IsTrue(Paths.Get(2).EndsWith('/v1/company/authorization'), 'Single endpoint.');
            Assert.IsTrue(Paths.Get(4).EndsWith('/status'), 'Status re-read after success.');
            AuthRequest.Get(AuthRequest."Request Id", AuthRequest."Link Id");
            Assert.AreEqual(AuthRequest.State::Completed, AuthRequest.State, 'Completed.');
            Assert.AreEqual(UserSecurityId(), AuthRequest."Confirmed By", 'Confirming person stored.');
            Assert.IsTrue(AuthRequest."Identity Check Reference".Contains(';confirmedBy='), 'Reference names the confirming user.');
            Assert.IsFalse(AuthRequest."Identity Check Reference".Contains(KennitalaTok), 'No kennitala in the reference.');
            Assert.AreEqual('VERIFIED', AuthRequest."Provider State", 'Actual state re-read.');
            Assert.IsTrue(AuthRequest."Registry Acknowledged", 'Acknowledgement kept after sending.');
            Assert.AreEqual(UserId(), AuthRequest."Acknowledged By", 'Acknowledging user kept.');
            GlobalLanguage(1033);
            Cleanup();
            Clear(LinkIds);
        end;
    end;

    /// <summary>Person confirmation: changed registration number, changed customer and an already verified company refuse with zero HTTP.</summary>
    [Test]
    procedure ActivateSingle_ChecksRefuseBeforeHttp()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        Link: Record "Maventa Company Link ori";
        LinkIds: List of [Guid];
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
            PrepareRow(LinkIds, AuthRequest);
            GlobalLanguage(Lcid);
            Ack(AuthRequest);
            SetRegistration('4101010000');
            asserterror AuthMgt.ActivateSingle(AuthRequest);
            AuthRequest.Get(AuthRequest."Request Id", AuthRequest."Link Id");
            Assert.IsFalse(AuthRequest."Registry Acknowledged", 'A changed Registration Number clears the acknowledgement.');
            asserterror AuthMgt.Acknowledge(AuthRequest, true);
            Assert.IsFalse(GetLastErrorText().Contains(KennitalaTok), 'No kennitala in the error.');
            SetRegistration('');
            asserterror AuthMgt.Acknowledge(AuthRequest, true);
            asserterror AuthMgt.ActivateSingle(AuthRequest);
            SetRegistration(RegistrationTok);
            Ack(AuthRequest);
            PermissionsMock.Stop();
            Link.Get(LinkIds.Get(1));
            Link."Customer No." := 'X-CHANGED';
            Link.Modify();
            Commit();
            PermissionsMock.Start();
            SetRole('MAV PtnrAdmin ori');
            asserterror AuthMgt.ActivateSingle(AuthRequest);
            PermissionsMock.Stop();
            Link.Get(LinkIds.Get(1));
            Link."Customer No." := CustomerNo;
            Link."Provider State" := 'VERIFIED';
            Link.Modify();
            Commit();
            PermissionsMock.Start();
            SetRole('MAV PtnrAdmin ori');
            asserterror AuthMgt.ActivateSingle(AuthRequest);
            Assert.AreEqual(0, Calls, 'Every refusal is before HTTP.');
            AuthRequest.Get(AuthRequest."Request Id", AuthRequest."Link Id");
            Assert.AreEqual(AuthRequest.State::Pending, AuthRequest.State, 'Row stays pending.');
            GlobalLanguage(1033);
            Cleanup();
            Clear(LinkIds);
        end;
    end;

    /// <summary>AC3 recovery: a refusal keeps the actual state with a support next step; a timeout stays Unknown and is never repeated.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure ActivateSingle_RefusalAndTimeout()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        LinkIds: List of [Guid];
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
            PrepareRow(LinkIds, AuthRequest);
            Ack(AuthRequest);
            Enqueue(200, TokenTok);
            Enqueue(400, '{"code":"invalid_request","message":"bift-secret-echo"}');
            GlobalLanguage(Lcid);
            asserterror AuthMgt.ActivateSingle(AuthRequest);
            Assert.IsFalse(GetLastErrorText().Contains('bift-secret-echo'), 'No upstream message in the error.');
            Assert.IsFalse(GetLastErrorText().Contains(KennitalaTok), 'No kennitala in the error.');
            AuthRequest.Get(AuthRequest."Request Id", AuthRequest."Link Id");
            Assert.AreEqual(AuthRequest.State::Failed, AuthRequest.State, 'Refusal recorded.');
            Assert.AreEqual('UNVERIFIED', AuthRequest."Provider State", 'Actual state kept.');
            Assert.AreEqual(1, Writes, 'One write.');

            Clear(LinkIds);
            LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
            PrepareRow(LinkIds, AuthRequest);
            Ack(AuthRequest);
            Enqueue(200, TokenTok);
            Enqueue(0, '');
            asserterror AuthMgt.ActivateSingle(AuthRequest);
            AuthRequest.Get(AuthRequest."Request Id", AuthRequest."Link Id");
            Assert.AreEqual(AuthRequest.State::Unknown, AuthRequest.State, 'Uncertain write stays Unknown.');
            ResetCalls();
            asserterror AuthMgt.ActivateSingle(AuthRequest);
            Assert.AreEqual(0, Calls, 'An Unknown write is never repeated.');
            GlobalLanguage(1033);
            Cleanup();
            Clear(LinkIds);
        end;
    end;

    /// <summary>AC3: batch takes only separately confirmed rows, uses the partner context and company_ids, then re-reads each status.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson,MessageSeen')]
    procedure ActivateBatch_HappyPath()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        LinkIds: List of [Guid];
        RequestId: Guid;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
            LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
            PrepareRow(LinkIds, AuthRequest);
            RequestId := AuthRequest."Request Id";
            GlobalLanguage(Lcid);
            AuthRequest.SetRange("Link Id");
            AuthRequest.SetRange("Request Id", RequestId);
            AuthRequest.FindSet();
            repeat
                Ack(AuthRequest);
                AuthMgt.ConfirmRow(AuthRequest);
                Commit();
            until AuthRequest.Next() = 0;
            Assert.AreEqual(0, Calls, 'Confirming makes no HTTP call.');
            Enqueue(200, TokenTok);
            Enqueue(202, '{"status":"BIFT-EXAMPLE","count":2}');
            Enqueue(200, TokenTok);
            Enqueue(200, '{"company_state":"VERIFIED"}');
            Enqueue(200, '{"company_state":"VERIFIED"}');
            AuthMgt.ActivateBatch(AuthRequest);
            Assert.AreEqual(5, Calls, 'Token, one batch write, token, two status re-reads.');
            Assert.AreEqual(1, Writes, 'One batch write.');
            Assert.AreEqual(0, ApprovedAtWrite, 'Every batch row is claimed before the provider write.');
            Assert.IsTrue(PublicParts.Get(1).Contains('scope=company:write'), 'Exact write scope.');
            Assert.IsTrue(Paths.Get(2).EndsWith('/v1/companies/authorizations'), 'Batch endpoint.');
            Assert.IsTrue(PublicParts.Get(2).Contains('company_ids'), 'company_ids sent.');
            AuthRequest.FindSet();
            repeat
                Assert.AreEqual(AuthRequest.State::Completed, AuthRequest.State, 'Each row completed.');
                Assert.IsTrue(AuthRequest."Identity Check Reference".Contains(';batch='), 'Row names its batch.');
            until AuthRequest.Next() = 0;
            GlobalLanguage(1033);
            Cleanup();
            Clear(LinkIds);
        end;
    end;

    /// <summary>AC3 refusal: an unconfirmed row cannot join a batch; zero HTTP.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure ActivateBatch_RefusesUnconfirmed()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        LinkIds: List of [Guid];
        RequestId: Guid;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
            LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
            PrepareRow(LinkIds, AuthRequest);
            RequestId := AuthRequest."Request Id";
            GlobalLanguage(Lcid);
            AuthRequest.SetRange("Request Id", RequestId);
            AuthRequest.FindFirst();
            Ack(AuthRequest);
            AuthMgt.ConfirmRow(AuthRequest);
            Commit();
            AuthRequest.SetRange("Link Id");
            asserterror AuthMgt.ActivateBatch(AuthRequest);
            Assert.AreEqual(0, Calls, 'Unconfirmed row refuses the batch before HTTP.');
            GlobalLanguage(1033);
            Cleanup();
            Clear(LinkIds);
        end;
    end;

    /// <summary>Ruling 7894680705 p5: no tick refuses Confirm and Activate with zero HTTP; MarkConfirmed never sets the acknowledgement.</summary>
    [Test]
    procedure Ack_NoTickRefusedNothingSent()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        LinkIds: List of [Guid];
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
            PrepareRow(LinkIds, AuthRequest);
            GlobalLanguage(Lcid);
            asserterror AuthMgt.ConfirmRow(AuthRequest);
            asserterror AuthMgt.ActivateSingle(AuthRequest);
            Assert.AreEqual(0, Calls, 'Without the tick nothing is sent.');
            AuthRequest.Get(AuthRequest."Request Id", AuthRequest."Link Id");
            Assert.AreEqual(AuthRequest.State::Pending, AuthRequest.State, 'Row stays pending.');
            Assert.IsFalse(AuthRequest."Registry Acknowledged", 'No acknowledgement was set.');
            Assert.IsTrue(IsNullGuid(AuthRequest."Confirmed By"), 'Nobody confirmed.');
            Ack(AuthRequest);
            Ack(AuthRequest);
            AuthMgt.Acknowledge(AuthRequest, false);
            Commit();
            AuthRequest.Get(AuthRequest."Request Id", AuthRequest."Link Id");
            Assert.IsFalse(AuthRequest."Registry Acknowledged", 'Unticking clears the acknowledgement.');
            Assert.AreEqual('', AuthRequest."Acknowledged By", 'Unticking clears the attribution.');
            asserterror AuthMgt.ConfirmRow(AuthRequest);
            Assert.AreEqual(0, Calls, 'Still nothing sent.');
            GlobalLanguage(1033);
            Cleanup();
            Clear(LinkIds);
        end;
    end;

    /// <summary>Ruling 7895795484 p2: tick then confirm keeps the acknowledgement and its attribution; authorization_method names the customer, the wording, the user and the UTC time, never the kennitala.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Ack_TickThenConfirmKeepsAttribution()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        LinkIds: List of [Guid];
        AckBy: Code[50];
        AckAt: DateTime;
        Method: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
            PrepareRow(LinkIds, AuthRequest);
            GlobalLanguage(Lcid);
            Ack(AuthRequest);
            AuthRequest.Get(AuthRequest."Request Id", AuthRequest."Link Id");
            Assert.IsTrue(AuthRequest."Registry Acknowledged", 'Tick stored on the row.');
            Assert.AreEqual(UserId(), AuthRequest."Acknowledged By", 'Acknowledging user stored.');
            Assert.AreNotEqual(0DT, AuthRequest."Acknowledged At", 'Acknowledgement time stored.');
            Assert.IsFalse(AuthRequest."Acknowledgement Key".Contains(KennitalaTok), 'The key is a hash, not the kennitala.');
            AckBy := AuthRequest."Acknowledged By";
            AckAt := AuthRequest."Acknowledged At";
            AuthMgt.ConfirmRow(AuthRequest);
            Commit();
            AuthRequest.Get(AuthRequest."Request Id", AuthRequest."Link Id");
            Assert.AreEqual(AuthRequest.State::Approved, AuthRequest.State, 'Confirmed.');
            Assert.IsTrue(AuthRequest."Registry Acknowledged", 'MarkConfirmed keeps the tick.');
            Assert.AreEqual(AckBy, AuthRequest."Acknowledged By", 'MarkConfirmed does not overwrite the acknowledging user.');
            Assert.AreEqual(AckAt, AuthRequest."Acknowledged At", 'MarkConfirmed does not overwrite the acknowledgement time.');
            Method := AuthMgt.AcknowledgementMethod(AuthRequest, CustomerNo, false);
            Assert.IsTrue(Method.Contains('customer=' + CustomerNo), 'Method names the customer.');
            Assert.IsTrue(Method.Contains('registry verified by user acknowledgement'), 'Method names the acknowledgement.');
            Assert.IsTrue(Method.Contains('acknowledgedBy=' + UserId()), 'Method names the user.');
            Assert.IsTrue(Method.Contains(';acknowledged=' + Format(AckAt, 0, 9)), 'Method names the UTC time.');
            Assert.IsFalse(Method.Contains(KennitalaTok) or Method.Contains(RegistrationTok), 'Method never holds the kennitala.');
            Assert.AreEqual(0, Calls, 'Ticking and confirming make no HTTP call.');
            GlobalLanguage(1033);
            Cleanup();
            Clear(LinkIds);
        end;
    end;

    /// <summary>Ruling 7894680705 p5: a batch with one unacknowledged row is refused with zero HTTP.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Ack_BatchWithUnacknowledgedRowRefused()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        LinkIds: List of [Guid];
        RequestId: Guid;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
            LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
            PrepareRow(LinkIds, AuthRequest);
            RequestId := AuthRequest."Request Id";
            GlobalLanguage(Lcid);
            AuthRequest.SetRange("Link Id");
            AuthRequest.SetRange("Request Id", RequestId);
            AuthRequest.FindSet();
            repeat
                Ack(AuthRequest);
                AuthMgt.ConfirmRow(AuthRequest);
                Commit();
            until AuthRequest.Next() = 0;
            AuthRequest.FindLast();
            AuthMgt.Acknowledge(AuthRequest, false);
            Commit();
            asserterror AuthMgt.ActivateBatch(AuthRequest);
            Assert.AreEqual(0, Calls, 'One unacknowledged row refuses the whole batch before HTTP.');
            AuthRequest.FindSet();
            repeat
                Assert.AreEqual(AuthRequest.State::Approved, AuthRequest.State, 'Rows stay confirmed, nothing sent.');
            until AuthRequest.Next() = 0;
            GlobalLanguage(1033);
            Cleanup();
            Clear(LinkIds);
        end;
    end;

    /// <summary>Ruling 7895795484 p2: a change to the company, customer or Registration Number clears the acknowledgement; nothing is sent.</summary>
    [Test]
    procedure Ack_ChangeClearsAcknowledgement()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        Link: Record "Maventa Company Link ori";
        LinkIds: List of [Guid];
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
            PrepareRow(LinkIds, AuthRequest);
            GlobalLanguage(Lcid);
            Ack(AuthRequest);
            PermissionsMock.Stop();
            Link.Get(LinkIds.Get(1));
            Link."Business Id" := OtherKennitalaTok;
            Link.Modify();
            Commit();
            PermissionsMock.Start();
            SetRole('MAV PtnrAdmin ori');
            SetRegistration(OtherKennitalaTok);
            asserterror AuthMgt.ActivateSingle(AuthRequest);
            Assert.AreEqual(0, Calls, 'Nothing sent after a change.');
            AuthRequest.Get(AuthRequest."Request Id", AuthRequest."Link Id");
            Assert.IsFalse(AuthRequest."Registry Acknowledged", 'Company and number change cleared the acknowledgement.');
            Assert.AreEqual('', AuthRequest."Acknowledged By", 'Attribution cleared.');
            Assert.AreEqual(AuthRequest.State::Pending, AuthRequest.State, 'Row stays pending.');
            GlobalLanguage(1033);
            Cleanup();
            Clear(LinkIds);
        end;
    end;

    /// <summary>F2: rotating either partner credential invalidates a separately confirmed row before single or batch HTTP.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson,MessageSeen')]
    procedure Binding_RotatedCredentialsRefused()
    begin
        foreach Lcid in Languages() do begin
            CheckRotatedCredential(false);
            CheckRotatedCredential(true);
        end;
    end;

    local procedure CheckRotatedCredential(Vendor: Boolean)
    var
        AuthRequest: Record "Maventa Auth Request ori";
        LinkIds: List of [Guid];
    begin
        Initialize();
        LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
        PrepareRow(LinkIds, AuthRequest);
        GlobalLanguage(Lcid);
        Ack(AuthRequest);
        AuthMgt.ConfirmRow(AuthRequest);
        Commit();
        TokenMgt.StoreKey(true, PartnerCode, Vendor, SecretText.SecretStrSubstNo('bift-rotated-test-key'));
        Commit();
        asserterror AuthMgt.ActivateSingle(AuthRequest);
        AssertBindingError();
        asserterror AuthMgt.ActivateBatch(AuthRequest);
        AssertBindingError();
        Assert.AreEqual(0, Calls, 'Credential rotation refuses both actions before token or authorization HTTP.');
        // A fresh preparation binds the new credential revision; the old confirmation is never reused.
        PrepareRow(LinkIds, AuthRequest);
        Ack(AuthRequest);
        AuthMgt.ConfirmRow(AuthRequest);
        Commit();
        Enqueue(200, TokenTok);
        Enqueue(200, '{"status":"BIFT-EXAMPLE","count":1}');
        Enqueue(200, TokenTok);
        Enqueue(200, '{"company_state":"VERIFIED"}');
        AuthMgt.ActivateBatch(AuthRequest);
        Assert.AreEqual(1, Writes, 'A new preparation and confirmation recover after credential rotation.');
        GlobalLanguage(1033);
        Cleanup();
    end;

    /// <summary>F2: a different linked key reference invalidates the original preparation without reading any secret.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Binding_LinkCredentialRefused()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        Link: Record "Maventa Company Link ori";
        LinkIds: List of [Guid];
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
            PrepareRow(LinkIds, AuthRequest);
            Ack(AuthRequest);
            AuthMgt.ConfirmRow(AuthRequest);
            Commit();
            PermissionsMock.Stop();
            Link.Get(LinkIds.Get(1));
            Link."User Secret Code" := 'X-OTHER-KEY';
            Link.Modify();
            Commit();
            PermissionsMock.Start();
            SetRole('MAV PtnrAdmin ori');
            GlobalLanguage(Lcid);
            asserterror AuthMgt.ActivateSingle(AuthRequest);
            AssertBindingError();
            asserterror AuthMgt.ActivateBatch(AuthRequest);
            AssertBindingError();
            Assert.AreEqual(0, Calls, 'Changed link credentials refuse before all HTTP.');
            GlobalLanguage(1033);
            Cleanup();
            Clear(LinkIds);
        end;
    end;

    /// <summary>F2: contact e-mail and locale cannot be changed underneath an existing confirmation.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Binding_ChangedPayloadRefused()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        LinkIds: List of [Guid];
        OriginalEmail: Text[254];
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
            PrepareRow(LinkIds, AuthRequest);
            Ack(AuthRequest);
            AuthMgt.ConfirmRow(AuthRequest);
            Commit();
            OriginalEmail := AuthRequest."Contact Email";
            PermissionsMock.Stop();
            AuthRequest."Contact Email" := 'bift-changed@example.invalid';
            AuthRequest.Modify();
            Commit();
            PermissionsMock.Start();
            SetRole('MAV PtnrAdmin ori');
            GlobalLanguage(Lcid);
            asserterror AuthMgt.ActivateSingle(AuthRequest);
            AssertBindingError();
            asserterror AuthMgt.ActivateBatch(AuthRequest);
            AssertBindingError();
            PermissionsMock.Stop();
            AuthRequest."Contact Email" := OriginalEmail;
            AuthRequest.Locale := 'FI';
            AuthRequest.Modify();
            Commit();
            PermissionsMock.Start();
            SetRole('MAV PtnrAdmin ori');
            asserterror AuthMgt.ActivateSingle(AuthRequest);
            AssertBindingError();
            asserterror AuthMgt.ActivateBatch(AuthRequest);
            AssertBindingError();
            Assert.AreEqual(0, Calls, 'Changed payload refuses both actions before HTTP.');
            GlobalLanguage(1033);
            Cleanup();
            Clear(LinkIds);
        end;
    end;

    /// <summary>F2: validity uses the existing 15-minute preparation policy, including the exact expiry boundary.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson,MessageSeen')]
    procedure Expiry_ExactBoundaryAllowed()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        ApprovalMgt: Codeunit "Maventa Approval Mgt ori";
        LinkIds: List of [Guid];
        Offset: Integer;
    begin
        foreach Lcid in Languages() do
            for Offset := -1 to 0 do begin
                Initialize();
                LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
                PrepareRow(LinkIds, AuthRequest);
                Assert.AreEqual(AuthorizationNow + ApprovalMgt.ValidityMs(), AuthRequest."Expires At", '15-minute validity starts at preparation.');
                GlobalLanguage(Lcid);
                Ack(AuthRequest);
                AuthorizationNow := AuthRequest."Expires At" + Offset;
                Enqueue(200, TokenTok);
                Enqueue(200, '{"status":"BIFT-EXAMPLE","count":1}');
                Enqueue(200, TokenTok);
                Enqueue(200, '{"company_state":"VERIFIED"}');
                AuthMgt.ActivateSingle(AuthRequest);
                Assert.AreEqual(4, Calls, 'Valid boundary sends exactly token, single write, token and status.');
                Assert.AreEqual(1, Writes, 'One authorization at the valid boundary.');
                GlobalLanguage(1033);
                Cleanup();
                Clear(LinkIds);
            end;
    end;

    /// <summary>F2: pending and previously confirmed rows expire; both actions refuse before any HTTP and keep attribution.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Expiry_PendingAndBatchRefused()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        LinkIds: List of [Guid];
        ConfirmFirst: Integer;
        OriginalConfirmedAt: DateTime;
    begin
        foreach Lcid in Languages() do
            for ConfirmFirst := 0 to 1 do begin
                Initialize();
                LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
                PrepareRow(LinkIds, AuthRequest);
                GlobalLanguage(Lcid);
                Ack(AuthRequest);
                if ConfirmFirst = 1 then
                    AuthMgt.ConfirmRow(AuthRequest);
                Commit();
                OriginalConfirmedAt := AuthRequest."Confirmed At";
                AuthorizationNow := AuthRequest."Expires At" + 1;
                asserterror AuthMgt.ActivateSingle(AuthRequest);
                AssertExpiryError();
                if ConfirmFirst = 1 then begin
                    asserterror AuthMgt.ActivateBatch(AuthRequest);
                    AssertExpiryError();
                end else begin
                    asserterror AuthMgt.ConfirmRow(AuthRequest);
                    AssertExpiryError();
                end;
                Assert.AreEqual(0, Calls, 'Expired rows refuse before every HTTP call.');
                AuthRequest.Get(AuthRequest."Request Id", AuthRequest."Link Id");
                Assert.AreEqual(OriginalConfirmedAt, AuthRequest."Confirmed At", 'Expiry does not renew the old confirmation.');
                GlobalLanguage(1033);
                Cleanup();
                Clear(LinkIds);
            end;
    end;

    /// <summary>F2: expiration during token acquisition is checked again under the final claim before the authorization POST.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Expiry_RecheckedBeforeWrite()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        LinkIds: List of [Guid];
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
            PrepareRow(LinkIds, AuthRequest);
            Ack(AuthRequest);
            ExpireAtToken := AuthRequest."Expires At" + 1;
            Enqueue(200, TokenTok);
            GlobalLanguage(Lcid);
            asserterror AuthMgt.ActivateSingle(AuthRequest);
            AssertExpiryError();
            Assert.AreEqual(1, Calls, 'Only token acquisition occurred.');
            Assert.AreEqual(0, Writes, 'Expiry at the final claim refuses the non-idempotent write.');
            GlobalLanguage(1033);
            Cleanup();
            Clear(LinkIds);
        end;
    end;

    local procedure AssertBindingError()
    begin
        if Lcid = 1039 then
            Assert.IsTrue(LowerCase(GetLastErrorText()).Contains('undirbúðu nýja beiðni'), 'Icelandic binding refusal with recovery.')
        else
            Assert.IsTrue(GetLastErrorText().Contains('Prepare a new request'), 'English binding refusal with recovery.');
    end;

    local procedure AssertExpiryError()
    begin
        Assert.IsTrue(GetLastErrorText().Contains('15'), 'Expiry refusal explains the 15-minute lifetime.');
        if Lcid = 1039 then
            Assert.IsTrue(GetLastErrorText().Contains('útrunnin'), 'Icelandic expiry refusal.')
        else
            Assert.IsTrue(GetLastErrorText().Contains('expired'), 'English expiry refusal.');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa Auth Mgt ori", OnReadAuthorizationClock, '', false, false)]
    local procedure ReadAuthorizationClock(var Now: DateTime)
    begin
        Now := AuthorizationNow;
    end;

    /// <summary>The kennitala comparison removes spaces and hyphens, requires ten digits and compares text.</summary>
    [Test]
    procedure Kennitala_Normalization()
    var
        Normalized: Text;
    begin
        Assert.IsTrue(AuthMgt.TryNormalize('410101-2345', Normalized), 'Hyphen form.');
        Assert.AreEqual(KennitalaTok, Normalized, 'Normalized.');
        Assert.IsTrue(AuthMgt.TryNormalize(' 410101 2345 ', Normalized), 'Spaces.');
        Assert.IsTrue(AuthMgt.TryNormalize('0101012345', Normalized), 'Leading zero kept as text.');
        Assert.AreEqual('0101012345', Normalized, 'Text, not a number.');
        Assert.IsFalse(AuthMgt.TryNormalize('', Normalized), 'Empty.');
        Assert.IsFalse(AuthMgt.TryNormalize('41010123456', Normalized), 'Eleven digits.');
        Assert.IsFalse(AuthMgt.TryNormalize('41010A2345', Normalized), 'Letter.');
    end;

    local procedure Languages() Values: List of [Integer]
    begin
        Values.Add(1033);
        Values.Add(1039);
    end;

    /// <summary>Issue 37 AC1/2: single and two-row batch refusals store the same sanitized status/reason on each approval row.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Refusal_SingleBatchStatusReason()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        LinkIds: List of [Guid];
        Status: Integer;
        Batch: Integer;
        Count: Integer;
        FirstReason: Text;
    begin
        foreach Lcid in Languages() do
            foreach Status in RefusalStatuses() do
                for Batch := 0 to 1 do begin
                    Initialize();
                    Clear(LinkIds);
                    LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
                    if Batch = 1 then
                        LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
                    PrepareRow(LinkIds, AuthRequest);
                    AuthRequest.SetRange("Link Id");
                    AuthRequest.SetRange("Request Id", AuthRequest."Request Id");
                    AuthRequest.FindSet();
                    repeat
                        Ack(AuthRequest);
                        AuthMgt.ConfirmRow(AuthRequest);
                    until AuthRequest.Next() = 0;
                    Commit();
                    Enqueue(200, TokenTok);
                    Enqueue(Status, '{"code":"invalid_request","message":"authorization invalid x@example.invalid 1234-5678 abcdefghijklmnopqrstuvwx 00000000-0000-0000-0000-000000000111","details":["customer ' + CustomerNo + ' is wrong for x@example.invalid","authorization_method is missing for ' + RegistrationTok + ' bift-vendor-key-1"]}');
                    GlobalLanguage(Lcid);
                    if Batch = 1 then
                        asserterror AuthMgt.ActivateBatch(AuthRequest)
                    else
                        asserterror AuthMgt.ActivateSingle(AuthRequest);
                    Assert.IsTrue(GetLastErrorText().Contains('authorization invalid'), 'Sanitized reason reaches person.');
                    AssertDetails(GetLastErrorText());
                    Count := 0;
                    FirstReason := '';
                    AuthRequest.FindSet();
                    repeat
                        Count += 1;
                        Assert.AreEqual(Status, AuthRequest."Outcome HTTP Status", 'Every row stores status.');
                        Assert.IsTrue(AuthRequest."Refusal Reason".Contains('authorization invalid'), 'Every row stores reason.');
                        AssertDetails(AuthRequest."Refusal Reason");
                        Assert.IsFalse(AuthRequest."Refusal Reason".Contains('@') or AuthRequest."Refusal Reason".Contains('1234') or AuthRequest."Refusal Reason".Contains('abcdefghijkl'), 'No patterns.');
                        if FirstReason <> '' then
                            Assert.AreEqual(FirstReason, AuthRequest."Refusal Reason", 'Batch reason identical.');
                        FirstReason := AuthRequest."Refusal Reason";
                    until AuthRequest.Next() = 0;
                    Assert.AreEqual(Batch + 1, Count, 'Both selected batch rows.');
                    GlobalLanguage(1033);
                    Cleanup();
                end;
    end;

    /// <summary>AC2/Q2: a two-character customer number is a sent value and never reaches the person or the authorization row.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Refusal_ShortCustomerNumberRemoved()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        Customer: Record Customer;
        LinkIds: List of [Guid];
    begin
        Initialize();
        PermissionsMock.Stop(); // Synthetic fixture only: a two-character customer number.
        Customer.Get(CustomerNo);
        Customer.Rename('42');
        CustomerNo := '42';
        Commit();
        PermissionsMock.Start();
        SetRole('MAV PtnrAdmin ori');
        LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
        PrepareRow(LinkIds, AuthRequest);
        Ack(AuthRequest);
        AuthMgt.ConfirmRow(AuthRequest);
        Commit();
        Enqueue(200, TokenTok);
        Enqueue(400, '{"code":"invalid_request","message":"customer 42 is invalid"}');
        asserterror AuthMgt.ActivateSingle(AuthRequest);
        Assert.IsFalse(GetLastErrorText().Contains('42'), 'Customer number not shown to the person.');
        AuthRequest.SetRecFilter();
        AuthRequest.FindFirst();
        Assert.AreEqual('invalid_request: customer *** is invalid', AuthRequest."Refusal Reason", 'Customer number not stored.');
        Cleanup();
    end;

    local procedure AssertDetails(Value: Text)
    begin
        Assert.IsTrue(Value.Contains('; customer *** is wrong for ***; authorization_method is missing for ******'), 'Both details texts, cleaned: ' + Value);
        Assert.IsFalse(Value.Contains(CustomerNo) or Value.Contains('410101') or Value.Contains('bift-vendor-key'), 'No echoed value in details.');
    end;

    local procedure RefusalStatuses() Values: List of [Integer]
    begin
        Values.Add(400);
        Values.Add(401);
        Values.Add(403);
        Values.Add(409);
        Values.Add(422);
    end;

    local procedure Initialize()
    begin
        if not Bound then
            Bound := BindSubscription(this);
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Real permission mocking is active.');
        SetRole('MAV PtnrAdmin ori');
        ResetCalls();
        ConfirmAnswer := true;
        AuthorizationNow := CreateDateTime(Today(), 000000T);
        ExpireAtToken := 0DT;
        CreateFixtures();
    end;

    local procedure CreateFixtures()
    var
        Setup: Record "Maventa Partner Setup ori";
        Customer: Record Customer;
    begin
        PermissionsMock.Stop(); // Fixture construction only.
        PartnerCode := CopyStr('X' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, 20);
        CustomerNo := PartnerCode;
        Customer."No." := CustomerNo;
        Customer.Name := 'X-P1B-CUSTOMER';
        Customer."Registration Number" := RegistrationTok;
        Customer.Insert();
        Setup.Code := PartnerCode;
        Setup.Insert(true);
        Setup.Validate("Partner Company Reference", CreateGuid());
        Setup.Modify(true);
        TokenMgt.StoreKey(true, PartnerCode, false, SecretText.SecretStrSubstNo('bift-existing-user-key'));
        TokenMgt.StoreKey(true, PartnerCode, true, SecretText.SecretStrSubstNo('bift-vendor-key'));
        Setup.Get(PartnerCode);
        Setup.Validate(Enabled, true);
        Setup.Modify(true);
        Commit();
        PermissionsMock.Start();
        SetRole('MAV PtnrAdmin ori');
    end;

    local procedure SeedLink(BusinessId: Text; State: Text) LinkId: Guid
    var
        Setup: Record "Maventa Partner Setup ori";
        Link: Record "Maventa Company Link ori";
    begin
        PermissionsMock.Stop(); // Synthetic fixture only.
        Setup.Get(PartnerCode);
        Link."Link Id" := CreateGuid();
        Link."Partner Code" := PartnerCode;
        Link."Provider Company Id" := CreateGuid();
        Link.Environment := Link.Environment::Test;
        Link."BC Company Id" := CompanyProperty.Id();
        Link."Customer No." := CustomerNo;
        Link."Owner Verified" := true;
        Link.Adopted := true;
        Link."User Secret Code" := Setup."User Secret Code";
        Link.Country := 'IS';
        Link."Business Id" := CopyStr(BusinessId, 1, 30);
        Link."Provider State" := CopyStr(State, 1, 30);
        Link.Insert();
        LinkId := Link."Link Id";
        Commit();
        PermissionsMock.Start();
        SetRole('MAV PtnrAdmin ori');
    end;

    local procedure SetRegistration(Value: Text)
    var
        Customer: Record Customer;
    begin
        PermissionsMock.Stop(); // Synthetic fixture change between preparing and confirming.
        Customer.Get(CustomerNo);
        Customer."Registration Number" := CopyStr(Value, 1, MaxStrLen(Customer."Registration Number"));
        Customer.Modify();
        Commit();
        PermissionsMock.Start();
        SetRole('MAV PtnrAdmin ori');
    end;

    local procedure Cleanup()
    var
        Setup: Record "Maventa Partner Setup ori";
        Link: Record "Maventa Company Link ori";
        AuthRequest: Record "Maventa Auth Request ori";
        Customer: Record Customer;
    begin
        PermissionsMock.Stop(); // Delete only this run's synthetic records after assertions.
        AuthRequest.SetRange("Partner Code", PartnerCode);
        AuthRequest.DeleteAll();
        Link.SetRange("Partner Code", PartnerCode);
        Link.DeleteAll();
        if Setup.Get(PartnerCode) then
            Setup.Delete(true);
        if Customer.Get(CustomerNo) then
            Customer.Delete();
        Commit();
        PermissionsMock.Start();
        SetRole('MAV PtnrAdmin ori');
        ResetCalls();
    end;

    local procedure SetRole(Role: Code[20])
    begin
        LowerPermissions.SetExactPermissionSet(Role);
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('Maventa Test ori');
    end;

    local procedure PrepareRequest(LinkIds: List of [Guid]; Customer: Text; Locale: Text) Request: JsonObject
    var
        Ids: JsonArray;
        LinkId: Guid;
    begin
        foreach LinkId in LinkIds do
            Ids.Add(LowerCase(Format(LinkId, 0, 4)));
        Request.Add('partnerCode', PartnerCode);
        Request.Add('linkIds', Ids);
        if Customer <> '' then
            Request.Add('customerNo', Customer);
        Request.Add('contactEmail', 'bift-test@example.invalid');
        Request.Add('locale', Locale);
    end;

    local procedure StatusRequest(LinkId: Guid) Request: JsonObject
    begin
        Request.Add('partnerCode', PartnerCode);
        Request.Add('linkId', LowerCase(Format(LinkId, 0, 4)));
    end;

    local procedure Ack(var AuthRequest: Record "Maventa Auth Request ori")
    begin
        AuthMgt.Acknowledge(AuthRequest, true);
        Commit();
    end;

    local procedure PrepareRow(LinkIds: List of [Guid]; var AuthRequest: Record "Maventa Auth Request ori")
    begin
        PrepareRowLocale(LinkIds, 'EN', AuthRequest);
    end;

    local procedure PrepareRowLocale(LinkIds: List of [Guid]; Locale: Text; var AuthRequest: Record "Maventa Auth Request ori")
    var
        Response: JsonObject;
        RequestId: Guid;
    begin
        Response := Dispatch(10076411, PrepareRequest(LinkIds, CustomerNo, Locale));
        AssertSuccess(Response, 'Prepare');
        Evaluate(RequestId, Response.GetObject('result').GetText('authorizationRequestId'));
        AuthRequest.Reset();
        AuthRequest.SetRange("Request Id", RequestId);
        AuthRequest.FindFirst();
        AuthRequest.SetRange("Request Id");
        AuthRequest.SetRange("Link Id", AuthRequest."Link Id");
        AuthRequest.SetRange("Request Id", RequestId);
        ResetCalls();
    end;

    local procedure AssertPrepareRefused(Request: JsonObject; Context: Text)
    var
        AuthRequest: Record "Maventa Auth Request ori";
        Response: JsonObject;
    begin
        Response := Dispatch(10076411, Request);
        Assert.AreEqual('Error', Response.GetText('status'), Context);
        AuthRequest.SetRange("Partner Code", PartnerCode);
        Assert.IsTrue(AuthRequest.IsEmpty(), Context + ' No row written.');
        Assert.AreEqual(0, Calls, Context + ' No HTTP.');
    end;

    local procedure Dispatch(TypeId: Integer; Request: JsonObject) Response: JsonObject
    var
        Dispatcher: Codeunit "Dispatcher ori";
        RequestContent: BigText;
        ResponseContent: BigText;
        RequestText: Text;
        ResponseText: Text;
        ContentType: Text[100];
        MessageId: Guid;
        EmptyTask: Guid;
        ResponseTime: Duration;
    begin
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Operation must execute under real restricted capabilities.');
        Request.WriteTo(RequestText);
        RequestContent.AddText(RequestText);
        Dispatcher.EnqueueAndProcess(Enum::"Message Type ori".FromInteger(TypeId), Enum::"Message Version ori"::"1.0", '', 'X-P1B-TEST', 'text/json', RequestContent, EmptyTask, Lcid, MessageId, ResponseContent, ContentType, ResponseTime);
        ResponseContent.GetSubText(ResponseText, 1);
        Assert.IsFalse(ResponseText.Contains('bift-p1b-token') or ResponseText.Contains('bift-secret-echo') or ResponseText.Contains(KennitalaTok), 'No secret or kennitala in the response.');
        Assert.IsTrue(Response.ReadFrom(ResponseText), 'Typed JSON response.');
    end;

    local procedure AssertSuccess(Response: JsonObject; Context: Text)
    var
        Serialized: Text;
    begin
        Response.WriteTo(Serialized);
        Assert.AreEqual('Success', Response.GetText('status'), Context + ' ' + Serialized);
    end;

    local procedure ResetCalls()
    begin
        Clear(TokenCompanies);
        Clear(TokenUsers);
        Clear(Statuses);
        Clear(Bodies);
        Clear(Methods);
        Clear(Paths);
        Clear(PublicParts);
        Calls := 0;
        Writes := 0;
        ApprovedAtWrite := 0;
    end;

    local procedure Enqueue(Status: Integer; Body: Text)
    begin
        Statuses.Add(Status);
        Bodies.Add(Body);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa Token ori", OnBeforeTokenRequest, '', false, false)]
    local procedure ObserveTokenIdentity(CompanyReference: Guid; UserSecretCode: Code[50]; Scope: Text)
    begin
        TokenCompanies.Add(CompanyReference);
        TokenUsers.Add(UserSecretCode);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa HTTP ori", OnBeforeSendRequest, '', false, false)]
    local procedure MockSend(Method: Text; Url: Text; PublicBodyPart: Text; HasToken: Boolean; var Sent: Boolean; var StatusCode: Integer; var Body: Text; var RetryAfter: Text; var Handled: Boolean)
    begin
        Calls += 1;
        if (ExpireAtToken <> 0DT) and Url.EndsWith('/oauth2/token') then
            AuthorizationNow := ExpireAtToken;
        Assert.IsTrue(Calls <= Statuses.Count(), 'Unexpected provider request.');
        Methods.Add(Method);
        Paths.Add(Url);
        PublicParts.Add(PublicBodyPart);
        Assert.IsFalse(PublicBodyPart.Contains(KennitalaTok) or PublicBodyPart.Contains('example.invalid'), 'No kennitala or e-mail in the logged body part.');
        if (Method = 'POST') and Url.Contains('authorization') then begin
            Assert.IsFalse(Database.IsInWriteTransaction(), 'The provider write follows a committed confirmation.');
            Writes += 1;
            ApprovedAtWrite += CountApproved();
        end;
        Sent := Statuses.Get(Calls) <> 0;
        StatusCode := Statuses.Get(Calls);
        Body := Bodies.Get(Calls);
        RetryAfter := '0';
        Handled := true;
    end;

    local procedure CountApproved(): Integer
    var
        AuthRequest: Record "Maventa Auth Request ori";
    begin
        AuthRequest.SetRange("Partner Code", PartnerCode);
        AuthRequest.SetRange(State, AuthRequest.State::Approved);
        exit(AuthRequest.Count());
    end;

    /// <summary>Exercises real person confirmation with explicit yes or cancel.</summary>
    [ConfirmHandler]
    procedure ConfirmPerson(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := ConfirmAnswer;
    end;

    /// <summary>Accepts the success message that says an API success is not production approval.</summary>
    [MessageHandler]
    procedure MessageSeen(Message: Text[1024])
    begin
        Assert.AreNotEqual('', Message, 'A message is shown.');
    end;
}
