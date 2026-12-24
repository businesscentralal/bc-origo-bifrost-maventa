namespace Origo.Bifrost.Maventa.Test;

using Microsoft.Sales.Customer;
using Origo.Bifrost;
using Origo.Bifrost.Maventa;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>P1a public-dispatch tests: real capabilities, synthetic provider responses and durable no-repeat recovery in both languages.</summary>
codeunit 99604 "Mav P1a Tests ori"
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
        ApprovalMgt: Codeunit "Maventa Approval Mgt ori";
        PartnerMgt: Codeunit "Maventa Partner Mgt ori";
        Statuses: List of [Integer];
        Bodies: List of [Text];
        Methods: List of [Text];
        Paths: List of [Text];
        Calls: Integer;
        TokenCompanies: List of [Guid];
        TokenUsers: List of [Code[50]];
        Writes: Integer;
        Bound: Boolean;
        RefuseStore: Boolean;
        ConfirmAnswer: Boolean;
        ClockOffset: Integer;
        Lcid: Integer;
        PartnerCode: Code[20];
        CustomerNo: Code[20];
        OnboardingId: Guid;
        UserSecretReference: Code[50];
        TokenTok: Label '{"access_token":"bift-p1a-token","token_type":"bearer","expires_in":3600}', Locked = true;
        ProviderIdTok: Label '00000000-0000-0000-0000-000000000111', Locked = true;

    /// <summary>AC1: availability is typed, RESERVED grants no link, and read retries are bounded in both languages.</summary>
    [Test]
    procedure Lookup_HappyAndRetry()
    var
        Link: Record "Maventa Company Link ori";
        Request: JsonObject;
        Response: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Request := LookupRequest('X-BID');
            Enqueue(200, TokenTok);
            Enqueue(429, '{}');
            Enqueue(503, '{}');
            Enqueue(200, '[{"company_bid":"X-BID","company_status":"RESERVED","token":"bift-secret-echo"}]');
            Response := Dispatch(0, Request);
            Assert.AreEqual('Success', Response.GetText('status'), 'Lookup succeeds after bounded retries.');
            Assert.AreEqual('RESERVED', Response.GetObject('result').GetArray('companies').GetObject(0).GetText('availability'), 'No ownership invented.');
            Assert.AreEqual(4, Calls, 'One token and three GET attempts.');
            Assert.IsTrue(Paths.Get(2).Contains('bids%5B%5D=') or Paths.Get(2).Contains('bids[]='), 'Array query parameter.');
            Link.SetRange("Partner Code", PartnerCode);
            Assert.IsTrue(Link.IsEmpty(), 'Lookup cannot create a link.');
            Cleanup();
        end;
    end;

    /// <summary>AC1: list excludes foreign provider results and returns country/state from a validated local link only.</summary>
    [Test]
    procedure List_LocalBoundary()
    var
        Request: JsonObject;
        Response: JsonObject;
        Companies: JsonArray;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            SeedLink();
            SetRole('MAV PtnrRead ori');
            Request.Add('partnerCode', PartnerCode);
            Enqueue(200, TokenTok);
            Enqueue(200, '[{"id":"00000000-0000-0000-0000-000000000111","name":"X-LOCAL","bid":"X-BID","country":"XX","token":"bift-secret-echo"},{"id":"00000000-0000-0000-0000-000000000222","name":"X-FOREIGN","bid":"X-OTHER"}]');
            Response := Dispatch(1, Request);
            Assert.AreEqual('Success', Response.GetText('status'), 'Partner reader can list.');
            Companies := Response.GetObject('result').GetArray('companies');
            Assert.AreEqual(1, Companies.Count(), 'Foreign companies excluded.');
            Assert.AreEqual('IS', Companies.GetObject(0).GetText('country'), 'Local country.');
            Assert.AreEqual('VERIFIED', Companies.GetObject(0).GetText('cachedState'), 'Local cached state.');
            Cleanup();
            Clear(Request);
        end;
    end;

    /// <summary>AC3: a person-approved user create stores its key, and every replay returns the same reference without another POST.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure User_HappyReplay()
    var
        Request: JsonObject;
        Response: JsonObject;
        ApprovalId: Guid;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Request := UserRequest();
            ApprovalId := Prepare(3, Request);
            Assert.AreEqual(0, Calls, 'User preparation performs no HTTP.');
            Request.Add('approvalId', LowerCase(Format(ApprovalId, 0, 4)));
            Enqueue(201, '{"user_api_key":"bift-created-user-key"}');
            Response := Dispatch(3, Request);
            AssertSuccess(Response, 'User success.');
            Assert.IsTrue(Response.GetObject('result').GetBoolean('secretStored'), 'Key exists.');
            Assert.AreEqual(UserSecretReference, Response.GetObject('result').GetText('userReference'), 'Stable P/U reference.');
            Response := Dispatch(3, Request);
            Assert.AreEqual('Success', Response.GetText('status'), 'Replay success.');
            Assert.AreEqual(1, Writes, 'Exactly one provider POST over both dispatches.');
            Assert.AreEqual(1, Calls, 'No replay HTTP.');
            Cleanup();
        end;
    end;

    /// <summary>AC3 recovery: secret-store failure after acceptance is Unknown; a fresh approval or replay cannot create a second user.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure User_SecretFailureAndResolution()
    var
        Approval: Record "Maventa Approval ori";
        Request: JsonObject;
        OtherRequest: JsonObject;
        Response: JsonObject;
        ApprovalId: Guid;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Request := UserRequest();
            ApprovalId := Prepare(3, Request);
            Request.Add('approvalId', LowerCase(Format(ApprovalId, 0, 4)));
            RefuseStore := true;
            Enqueue(201, '{"user_api_key":"bift-created-user-key"}');
            Response := Dispatch(3, Request);
            Assert.AreEqual('Error', Response.GetText('status'), 'Partial failure is never success.');
            Assert.IsFalse(Response.GetObject('result').GetBoolean('secretStored'), 'No key was stored.');
            Response := Dispatch(3, Request);
            Assert.AreEqual('Unknown', Response.GetObject('result').GetText('status'), 'Replay remains Unknown.');
            OtherRequest := UserRequest();
            OtherRequest.Replace('onboardingId', LowerCase(Format(CreateGuid(), 0, 4)));
            AssertErrorResponse(3, OtherRequest);
            Assert.AreEqual(1, Writes, 'No second create for a new onboarding id.');
            ConfirmAnswer := false;
            PartnerMgt.ResolveUser(ApprovalId, false);
            Approval.Get(ApprovalId);
            Assert.AreEqual(Approval.State::Unknown, Approval.State, 'Cancel preserves Unknown.');
            ConfirmAnswer := true;
            PartnerMgt.ResolveUser(ApprovalId, false);
            Response := Dispatch(3, OtherRequest);
            Assert.AreEqual('Success', Response.GetText('status'), 'Person closure releases preparation guard.');
            Assert.AreEqual(1, Calls, 'Resolution and preparation make no HTTP.');
            Cleanup();
        end;
    end;

    /// <summary>AC3 edge: a transport timeout or an invalid accepted body is not retried.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure User_TimeoutAndMissingKey()
    var
        Request: JsonObject;
        Response: JsonObject;
        ApprovalId: Guid;
        Status: Integer;
    begin
        foreach Lcid in Languages() do
            foreach Status in AmbiguousStatuses() do begin
                Initialize();
                Request := UserRequest();
                ApprovalId := Prepare(3, Request);
                Request.Add('approvalId', LowerCase(Format(ApprovalId, 0, 4)));
                Enqueue(Status, '{"token":"bift-secret-echo"}');
                Response := Dispatch(3, Request);
                Assert.AreEqual('Error', Response.GetText('status'), 'Ambiguous write refuses.');
                Response := Dispatch(3, Request);
                Assert.AreEqual('Error', Response.GetText('status'), 'Replay refuses without POST.');
                Assert.AreEqual(1, Writes, 'Exactly one attempt including timeout/429/5xx.');
                Cleanup();
            end;
    end;

    /// <summary>AC2 happy/replay: exact company registration creates one durable link and reads actual state.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Company_HappyReplay()
    var
        Request: JsonObject;
        Response: JsonObject;
        ApprovalId: Guid;
        LinkId: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Request := CompanyRequest();
            Preflight();
            ApprovalId := Prepare(2, Request);
            ResetCalls();
            Preflight();
            Request.Add('approvalId', LowerCase(Format(ApprovalId, 0, 4)));
            Enqueue(201, '{"id":"00000000-0000-0000-0000-000000000111"}');
            Enqueue(200, '{"company_state":"VERIFIED"}');
            Response := Dispatch(2, Request);
            AssertSuccess(Response, 'Company success.');
            Assert.AreEqual('VERIFIED', Response.GetObject('result').GetText('state'), 'Actual state.');
            LinkId := Response.GetObject('result').GetText('linkId');
            Enqueue(200, '{"company_state":"VERIFIED"}');
            Response := Dispatch(2, Request);
            Assert.AreEqual(LinkId, Response.GetObject('result').GetText('linkId'), 'Same durable link.');
            Assert.AreEqual(1, Writes, 'Replay reads status only.');
            Cleanup();
        end;
    end;

    /// <summary>Issue #43: creation, replay and public status use the created user's identity even without the takeover flag.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Company_OwnUserStatusIdentity()
    var
        Link: Record "Maventa Company Link ori";
        Request: JsonObject;
        StatusRequest: JsonObject;
        Response: JsonObject;
        ApprovalId: Guid;
        LinkId: Guid;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Request := UserRequest();
            ApprovalId := Prepare(3, Request);
            Request.Add('approvalId', LowerCase(Format(ApprovalId, 0, 4)));
            Enqueue(201, '{"user_api_key":"bift-created-user-key"}');
            AssertSuccess(Dispatch(3, Request), 'Create the user through the approved flow.');
            Request := CompanyRequest();
            Request.Replace('userReference', UserSecretReference);
            ResetCalls();
            Preflight();
            ApprovalId := Prepare(2, Request);
            ResetCalls();
            Preflight();
            Request.Add('approvalId', LowerCase(Format(ApprovalId, 0, 4)));
            Enqueue(201, '{"id":"00000000-0000-0000-0000-000000000111"}');
            Enqueue(200, TokenTok);
            Enqueue(200, '{"company_state":"UNVERIFIED"}');
            Response := Dispatch(2, Request);
            AssertSuccess(Response, 'Company creation and own-user state read.');
            Evaluate(LinkId, Response.GetObject('result').GetText('linkId'));
            Link.Get(LinkId);
            Assert.IsFalse(Link."Own User Identity", 'Existing created links do not require the takeover flag.');
            Assert.AreEqual('UNVERIFIED', Link."Provider State", 'Creation readback stores the state.');
            AssertOwnIdentity(Link);

            ResetCalls();
            Enqueue(200, TokenTok);
            Enqueue(200, '{"company_state":"UNVERIFIED"}');
            AssertSuccess(Dispatch(2, Request), 'Replay reads without another company write.');
            Assert.AreEqual(0, Writes, 'Replay never creates again.');
            AssertOwnIdentity(Link);

            ResetCalls();
            StatusRequest.Add('partnerCode', PartnerCode);
            StatusRequest.Add('linkId', LowerCase(Format(LinkId, 0, 4)));
            Enqueue(200, TokenTok);
            Enqueue(200, '{"company_state":"VERIFIED","auth_state":"SIGNED"}');
            Response := Dispatch(5, StatusRequest);
            AssertSuccess(Response, 'Public PartnerCompany.Status.');
            Assert.AreEqual('VERIFIED', Response.GetObject('result').GetText('companyState'), 'Status returned.');
            AssertOwnIdentity(Link);
            Clear(StatusRequest);
            Cleanup();
        end;
    end;

    local procedure AssertOwnIdentity(Link: Record "Maventa Company Link ori")
    begin
        Assert.AreEqual(Link."Provider Company Id", TokenCompanies.Get(TokenCompanies.Count()), 'The token client is the linked company.');
        Assert.AreEqual(UserSecretReference, TokenUsers.Get(TokenUsers.Count()), 'The sign-in uses the created user key reference.');
    end;

    /// <summary>AC2 recovery: an uncertain company POST is reconciled by reachable-company list without a second POST.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Company_UnknownReconciles()
    var
        Request: JsonObject;
        Response: JsonObject;
        ApprovalId: Guid;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Request := CompanyRequest();
            Preflight();
            ApprovalId := Prepare(2, Request);
            ResetCalls();
            Preflight();
            Request.Add('approvalId', LowerCase(Format(ApprovalId, 0, 4)));
            Enqueue(0, '');
            Enqueue(200, '[{"id":"00000000-0000-0000-0000-000000000111","bid":"X-BID","name":"X-COMPANY"}]');
            Enqueue(200, '{"company_state":"VERIFIED"}');
            Response := Dispatch(2, Request);
            AssertSuccess(Response, 'One accessible match recovers link.');
            Assert.AreEqual(1, Writes, 'Exactly one POST.');
            Assert.IsTrue(Response.GetObject('result').GetBoolean('created'), 'Recovered durable create result.');
            Cleanup();
        end;
    end;

    /// <summary>AC1/2 refusal: RESERVED never allows company creation, even when a person wants to prepare it.</summary>
    [Test]
    procedure Company_ReservedRefuses()
    var
        Request: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Request := CompanyRequest();
            Enqueue(200, TokenTok);
            Enqueue(200, '[{"company_bid":"X-BID","company_status":"RESERVED"}]');
            AssertErrorResponse(2, Request);
            Assert.AreEqual(0, Writes, 'No company creation for RESERVED.');
            Assert.AreEqual(2, Calls, 'Stops after availability read.');
            Cleanup();
        end;
    end;

    /// <summary>Every handler rejects missing, unknown and wrong-typed parameters before any HTTP or business effect.</summary>
    [Test]
    procedure Schema_MissingUnknownInvalid()
    var
        Request: JsonObject;
        Operation: Integer;
    begin
        foreach Lcid in Languages() do
            for Operation := 0 to 3 do begin
                Initialize();
                Request.Add('partnerCode', PartnerCode);
                if Operation = 1 then
                    Request.Add('unexpected', true);
                AssertErrorResponse(Operation, Request);
                Request.Replace('partnerCode', 1);
                AssertErrorResponse(Operation, Request);
                Clear(Request);
                Request.Add('partnerCode', PartnerCode);
                Request.Add('source', 'person');
                AssertErrorResponse(Operation, Request);
                Assert.AreEqual(0, Calls, 'Invalid external schema never reaches provider.');
                Cleanup();
                Clear(Request);
            end;
    end;

    /// <summary>AC4: real customer roles deny every partner handler with zero provider requests.</summary>
    [Test]
    procedure Permissions_CustomerDeniesAll()
    var
        Request: JsonObject;
        Operation: Integer;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            SetRole('BIFROST MAVFull ori');
            for Operation := 0 to 3 do begin
                Request.Add('partnerCode', PartnerCode);
                AssertErrorResponse(Operation, Request);
                Clear(Request);
            end;
            SetRole('MAV PtnrRead ori');
            AssertErrorResponse(3, UserRequest());
            Assert.AreEqual(0, Calls, 'Customer and partner-reader write denials happen before HTTP.');
            Cleanup();
        end;
    end;

    /// <summary>Person confirmation binds the exact payload; a changed draft or expired approval cannot write.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Approval_ChangedAndExpired()
    var
        Request: JsonObject;
        ApprovalId: Guid;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Request := UserRequest();
            ApprovalId := Prepare(3, Request);
            Request.Replace('email', 'x-changed@example.invalid');
            AssertErrorResponse(3, Request);
            Request.Add('approvalId', LowerCase(Format(ApprovalId, 0, 4)));
            AssertErrorResponse(3, Request);
            Request.Replace('email', 'x-user@example.invalid');
            ClockOffset := 1000000;
            AssertErrorResponse(3, Request);
            Assert.AreEqual(0, Calls, 'Changed/expired approvals never reach provider.');
            Cleanup();
        end;
    end;

    /// <summary>AC1/2 exact boundary: ten identifiers are accepted, while zero and eleven are refused before HTTP.</summary>
    [Test]
    procedure Lookup_CountBoundaries()
    var
        Request: JsonObject;
        Response: JsonObject;
        BusinessIds: JsonArray;
        ProviderCompanies: JsonArray;
        Company: JsonObject;
        ProviderBody: Text;
        Count: Integer;
        Index: Integer;
    begin
        foreach Lcid in Languages() do
            for Count := 0 to 11 do
                if Count in [0, 10, 11] then begin
                    Initialize();
                    Clear(Request);
                    Clear(BusinessIds);
                    Clear(ProviderCompanies);
                    Request.Add('partnerCode', PartnerCode);
                    Request.Add('country', 'IS');
                    for Index := 1 to Count do begin
                        BusinessIds.Add('X-BID-' + Format(Index, 0, 9));
                        Clear(Company);
                        Company.Add('company_bid', 'X-BID-' + Format(Index, 0, 9));
                        Company.Add('company_status', 'FREE');
                        ProviderCompanies.Add(Company);
                    end;
                    Request.Add('businessIds', BusinessIds);
                    if Count = 10 then begin
                        Enqueue(200, TokenTok);
                        ProviderCompanies.WriteTo(ProviderBody);
                        Enqueue(200, ProviderBody);
                        Response := Dispatch(0, Request);
                        AssertSuccess(Response, 'Ten identifiers accepted.');
                        Assert.AreEqual(10, Response.GetObject('result').GetArray('companies').Count(), 'All ten typed results.');
                    end else begin
                        AssertErrorResponse(0, Request);
                        Assert.AreEqual(0, Calls, 'Invalid array count refuses before HTTP.');
                    end;
                    Cleanup();
                end;
    end;

    /// <summary>All required fields and all string overflows are checked before HTTP in both supported languages.</summary>
    [Test]
    procedure Schema_EveryFieldBoundary()
    var
        Contract: Interface "Msg Contract ori";
        Parameters: JsonArray;
        Parameter: JsonToken;
        Request: JsonObject;
        Base: JsonObject;
        MessageType: Enum "Message Type ori";
        FieldName: Text;
        Operation: Integer;
        MaxLength: Integer;
    begin
        foreach Lcid in Languages() do
            for Operation := 0 to 3 do begin
                Initialize();
                case Operation of
                    0: Base := LookupRequest('X-BID');
                    1:
                        begin
                            Clear(Base);
                            Base.Add('partnerCode', PartnerCode);
                        end;
                    2: Base := CompanyRequest();
                    3: Base := UserRequest();
                end;
                MessageType := Enum::"Message Type ori".FromInteger(10076407 + Operation);
                Contract := MessageType;
                Clear(Parameters);
                Contract.GetParameters(Parameters);
                foreach Parameter in Parameters do begin
                    FieldName := Parameter.AsObject().GetText('name');
                    if Parameter.AsObject().GetBoolean('required') then begin
                        Request := Base.Clone().AsObject();
                        Request.Remove(FieldName);
                        AssertErrorResponse(Operation, Request);
                    end;
                    if Parameter.AsObject().Contains('maxLength') then begin
                        MaxLength := Parameter.AsObject().GetInteger('maxLength');
                        Request := Base.Clone().AsObject();
                        if Request.Contains(FieldName) then
                            Request.Replace(FieldName, PadStr('', MaxLength + 1, 'X'))
                        else
                            Request.Add(FieldName, PadStr('', MaxLength + 1, 'X'));
                        AssertErrorResponse(Operation, Request);
                    end;
                end;
                Assert.AreEqual(0, Calls, 'Every missing/overlong field refuses before provider calls.');
                Cleanup();
            end;
    end;

    /// <summary>AC2 ruling: businessId thirty is accepted, thirty-one refuses with no truncation or local business effect.</summary>
    [Test]
    procedure Company_BusinessId30And31()
    var
        Request: JsonObject;
        Response: JsonObject;
        Company: JsonObject;
        Companies: JsonArray;
        Body: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Request := CompanyRequest();
            Request.Replace('businessId', PadStr('', 30, 'X'));
            Company.Add('company_bid', PadStr('', 30, 'X'));
            Company.Add('company_status', 'FREE');
            Companies.Add(Company);
            Companies.WriteTo(Body);
            Enqueue(200, TokenTok);
            Enqueue(200, Body);
            Enqueue(200, TokenTok);
            Enqueue(200, '[]');
            Response := Dispatch(2, Request);
            AssertSuccess(Response, 'Thirty characters accepted unchanged.');
            ResetCalls();
            Request.Replace('businessId', PadStr('', 31, 'X'));
            AssertErrorResponse(2, Request);
            Assert.AreEqual(0, Calls, 'Thirty-one refuses before HTTP.');
            Cleanup();
            Clear(Company);
            Clear(Companies);
        end;
    end;

    /// <summary>AC1 person action adopts only a unique reachable company and stores no created-run or onboarding identity.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Adoption_ConfirmedAndCancelled()
    var
        Link: Record "Maventa Company Link ori";
        LinkId: Guid;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Enqueue(200, TokenTok);
            Enqueue(200, '[{"company_bid":"X-BID","company_status":"RESERVED"}]');
            Enqueue(200, TokenTok);
            Enqueue(200, '[{"id":"00000000-0000-0000-0000-000000000111","bid":"X-BID","name":"X-COMPANY"}]');
            ConfirmAnswer := false;
            LinkId := PartnerMgt.Adopt(PartnerCode, CustomerNo, 'IS', 'X-BID');
            Assert.IsTrue(IsNullGuid(LinkId), 'Cancel creates no link.');
            ResetCalls();
            Enqueue(200, TokenTok);
            Enqueue(200, '[{"company_bid":"X-BID","company_status":"RESERVED"}]');
            Enqueue(200, TokenTok);
            Enqueue(200, '[{"id":"00000000-0000-0000-0000-000000000111","bid":"X-BID","name":"X-COMPANY"}]');
            Enqueue(200, '{"company_state":"VERIFIED"}');
            ConfirmAnswer := true;
            LinkId := PartnerMgt.Adopt(PartnerCode, CustomerNo, 'IS', 'X-BID');
            Link.Get(LinkId);
            Assert.IsTrue(Link.Adopted, 'Existing company adopted locally.');
            Assert.IsTrue(IsNullGuid(Link."Onboarding Id") and IsNullGuid(Link."Created By Run"), 'No invented creation identity.');
            Assert.AreEqual(CompanyProperty.Id(), Link."BC Company Id", 'Current company only.');
            Assert.AreEqual(0, Writes, 'Adoption never creates or changes a provider resource.');
            Cleanup();
        end;
    end;

    /// <summary>AC3 concurrent/stale claims never repeat the provider POST.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure User_ConcurrentAndStaleClaim()
    var
        Approval: Record "Maventa Approval ori";
        Request: JsonObject;
        Response: JsonObject;
        ApprovalId: Guid;
        Canonical: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Request := UserRequest();
            ApprovalId := Prepare(3, Request);
            Request.WriteTo(Canonical);
            Assert.IsTrue(ApprovalMgt.ConsumeOperationByApprovalId(true, 'Maventa.PartnerUser.Create', ApprovalId, PartnerCode, Canonical, 30000, Approval), 'First caller claims.');
            Request.Add('approvalId', LowerCase(Format(ApprovalId, 0, 4)));
            Response := Dispatch(3, Request);
            Assert.AreEqual('InProgress', Response.GetObject('result').GetText('status'), 'Concurrent caller waits.');
            ClockOffset := 120000;
            Response := Dispatch(3, Request);
            Assert.AreEqual('Unknown', Response.GetObject('result').GetText('status'), 'Expired claim is Unknown.');
            Assert.AreEqual(0, Calls, 'Neither concurrent nor stale replay sends a POST.');
            Cleanup();
        end;
    end;

    /// <summary>Removes abandoned synthetic fixtures from failed test attempts; no provider request is possible.</summary>
    [Test]
    procedure Cleanup_AbandonedSyntheticFixtures()
    var
        Customer: Record Customer;
        CustomerNumbers: List of [Code[20]];
        Number: Code[20];
    begin
        PermissionsMock.Stop();
        Customer.SetRange(Name, 'X-P1A-CUSTOMER');
        if Customer.FindSet() then
            repeat
                CustomerNumbers.Add(Customer."No.");
            until Customer.Next() = 0;
        PermissionsMock.Start();
        foreach Number in CustomerNumbers do begin
            PartnerCode := Number;
            CustomerNo := Number;
            Cleanup();
        end;
    end;

    /// <summary>Partner admins can enter an adoption draft in both languages while persisted link fields stay read-only.</summary>
    [Test]
    procedure AdoptionDraft_EditableReadOnlyLinks()
    var
        Link: Record "Maventa Company Link ori";
        LinksPage: TestPage "Maventa Company Links ori";
        OriginalLanguage: Integer;
    begin
        OriginalLanguage := GlobalLanguage();
        foreach Lcid in Languages() do begin
            GlobalLanguage(Lcid);
            Initialize();
            SeedLink();
            SetRole('MAV PtnrAdmin ori');
            LinksPage.OpenEdit();
            Assert.IsTrue(LinksPage.PartnerCode.Editable(), 'Partner selection is editable.');
            Assert.IsTrue(LinksPage.CustomerNo.Editable(), 'Customer selection is editable.');
            Assert.IsTrue(LinksPage.AdoptionCountry.Editable(), 'Country draft is editable.');
            Assert.IsTrue(LinksPage.BusinessId.Editable(), 'Business identifier draft is editable.');
            LinksPage.PartnerCode.SetValue(PartnerCode);
            LinksPage.CustomerNo.SetValue(CustomerNo);
            LinksPage.AdoptionCountry.SetValue('IS');
            LinksPage.BusinessId.SetValue('X-DRAFT');
            Assert.IsFalse(LinksPage.Adopted.Editable(), 'Stored adoption flag stays read-only.');
            Assert.IsFalse(LinksPage.LinkCountry.Editable(), 'Stored country stays read-only.');
            LinksPage.Close();
            Link.SetRange("Partner Code", PartnerCode);
            Assert.AreEqual(1, Link.Count(), 'Draft edits do not insert a link.');
            Link.FindFirst();
            Assert.AreEqual('X-BID', Link."Business Id", 'Draft edits do not modify a link.');
            Assert.AreEqual(0, Calls, 'Draft edits perform no provider call.');
            Cleanup();
        end;
        GlobalLanguage(OriginalLanguage);
    end;

    /// <summary>Self-seeds one mocked Unknown user intent for the coordinated Web Client check; UI_CleanupFixture removes it.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure UI_PrepareFixture()
    var
        Request: JsonObject;
        Response: JsonObject;
        ApprovalId: Guid;
    begin
        Lcid := 1033;
        Initialize();
        Request := UserRequest();
        ApprovalId := Prepare(3, Request);
        Request.Add('approvalId', LowerCase(Format(ApprovalId, 0, 4)));
        Enqueue(0, '');
        Response := Dispatch(3, Request);
        Assert.AreEqual('Unknown', Response.GetObject('result').GetText('status'), 'One synthetic Unknown intent for UI.');
        Assert.AreEqual(1, Writes, 'Mock transport only; live HTTP is blocked by test policy.');
    end;

    /// <summary>Completes the coordinated UI fixture lifecycle without any provider request.</summary>
    [Test]
    procedure UI_CleanupFixture()
    begin
        Cleanup_AbandonedSyntheticFixtures();
    end;

    local procedure Languages() Values: List of [Integer]
    begin
        Values.Add(1033);
        Values.Add(1039);
    end;

    local procedure AmbiguousStatuses() Values: List of [Integer]
    begin
        Values.Add(0);
        Values.Add(201);
        Values.Add(429);
        Values.Add(500);
        Values.Add(503);
    end;

    local procedure Initialize()
    begin
        if not Bound then
            Bound := BindSubscription(this);
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Real permission mocking is active.');
        SetRole('MAV PtnrAdmin ori');
        ResetCalls();
        RefuseStore := false;
        ClockOffset := 0;
        ConfirmAnswer := true;
        OnboardingId := CreateGuid();
        UserSecretReference := PartnerMgt.UserReference(OnboardingId);
        CreateFixtures();
    end;

    local procedure CreateFixtures()
    var
        Setup: Record "Maventa Partner Setup ori";
        Customer: Record Customer;
    begin
        PermissionsMock.Stop(); // Fixture construction only; every dispatch checks that mocking is active.
        PartnerCode := CopyStr('X' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, 20);
        CustomerNo := PartnerCode;
        Customer."No." := CustomerNo;
        Customer.Name := 'X-P1A-CUSTOMER';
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

    local procedure SeedLink()
    var
        Link: Record "Maventa Company Link ori";
    begin
        PermissionsMock.Stop(); // Only synthetic fixture setup, never the operation under test.
        Link."Link Id" := CreateGuid();
        Link."Partner Code" := PartnerCode;
        Evaluate(Link."Provider Company Id", ProviderIdTok);
        Link.Environment := Link.Environment::Test;
        Link."BC Company Id" := CompanyProperty.Id();
        Link."Owner Verified" := true;
        Link.Country := 'IS';
        Link."Business Id" := 'X-BID';
        Link."Provider State" := 'VERIFIED';
        Link.Insert();
        Commit();
        PermissionsMock.Start();
        SetRole('MAV PtnrAdmin ori');
    end;

    local procedure Cleanup()
    var
        Setup: Record "Maventa Partner Setup ori";
        Link: Record "Maventa Company Link ori";
        Approval: Record "Maventa Approval ori";
        Customer: Record Customer;
    begin
        PermissionsMock.Stop(); // Delete only this run's synthetic records after assertions.
        Link.SetRange("Partner Code", PartnerCode);
        Link.DeleteAll();
        Approval.SetRange("Connection Kind", ApprovalMgt.PartnerKind());
        Approval.SetRange("Connection Code", PartnerCode);
        if Approval.FindSet() then
            repeat
                TokenMgt.UnregisterSecrets(PartnerMgt.UserReference(Approval."Request Id"), '', '');
            until Approval.Next() = 0;
        Approval.DeleteAll();
        if Setup.Get(PartnerCode) then
            Setup.Delete(true);
        if Customer.Get(CustomerNo) then
            Customer.Delete();
        Commit();
        PermissionsMock.Start();
        SetRole('MAV PtnrAdmin ori');
    end;

    local procedure SetRole(Role: Code[20])
    begin
        LowerPermissions.SetExactPermissionSet(Role);
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('Maventa Test ori');
    end;

    local procedure LookupRequest(BusinessId: Text) Request: JsonObject
    var
        BusinessIds: JsonArray;
    begin
        Request.Add('partnerCode', PartnerCode);
        Request.Add('country', 'IS');
        BusinessIds.Add(BusinessId);
        Request.Add('businessIds', BusinessIds);
    end;

    local procedure UserRequest() Request: JsonObject
    begin
        Request.Add('partnerCode', PartnerCode);
        Request.Add('onboardingId', LowerCase(Format(OnboardingId, 0, 4)));
        Request.Add('email', 'x-user@example.invalid');
    end;

    local procedure CompanyRequest() Request: JsonObject
    var
        Setup: Record "Maventa Partner Setup ori";
    begin
        Setup.Get(PartnerCode);
        Request.Add('partnerCode', PartnerCode);
        Request.Add('onboardingId', LowerCase(Format(OnboardingId, 0, 4)));
        Request.Add('customerNo', CustomerNo);
        Request.Add('userReference', Setup."User Secret Code");
        Request.Add('country', 'IS');
        Request.Add('businessId', 'X-BID');
        Request.Add('name', 'X-COMPANY');
        Request.Add('address1', 'X-ADDRESS');
        Request.Add('postCode', '101');
        Request.Add('postOffice', 'X-OFFICE');
        Request.Add('city', 'X-CITY');
        Request.Add('contactEmail', 'x-company@example.invalid');
    end;

    local procedure Prepare(Operation: Integer; Request: JsonObject) ApprovalId: Guid
    var
        Response: JsonObject;
    begin
        Response := Dispatch(Operation, Request);
        AssertSuccess(Response, 'Preparation response.');
        Evaluate(ApprovalId, Response.GetObject('result').GetText('approvalId'));
        ApprovalMgt.Approve(ApprovalId);
        Commit();
    end;

    local procedure Dispatch(Operation: Integer; Request: JsonObject) Response: JsonObject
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
        MessageType: Enum "Message Type ori";
    begin
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Operation must execute under real restricted capabilities.');
        Request.WriteTo(RequestText);
        RequestContent.AddText(RequestText);
        MessageType := Enum::"Message Type ori".FromInteger(10076407 + Operation);
        Dispatcher.EnqueueAndProcess(MessageType, Enum::"Message Version ori"::"1.0", '', 'X-P1A-TEST', 'text/json', RequestContent, EmptyTask, Lcid, MessageId, ResponseContent, ContentType, ResponseTime);
        ResponseContent.GetSubText(ResponseText, 1);
        Assert.IsFalse(ResponseText.Contains('bift-created-user-key') or ResponseText.Contains('bift-secret-echo') or ResponseText.Contains('bift-p1a-token'), 'No provider secret in response.');
        Assert.IsTrue(Response.ReadFrom(ResponseText), 'Typed JSON response.');
    end;

    local procedure AssertSuccess(Response: JsonObject; Context: Text)
    var
        Serialized: Text;
    begin
        Response.WriteTo(Serialized);
        Assert.AreEqual('Success', Response.GetText('status'), Context + ' ' + Serialized);
    end;

    local procedure AssertErrorResponse(Operation: Integer; Request: JsonObject)
    var
        Response: JsonObject;
    begin
        Response := Dispatch(Operation, Request);
        Assert.AreEqual('Error', Response.GetText('status'), 'Structured refusal.');
    end;

    local procedure Preflight()
    begin
        Enqueue(200, TokenTok);
        Enqueue(200, '[{"company_bid":"X-BID","company_status":"FREE"}]');
        Enqueue(200, TokenTok);
        Enqueue(200, '[]');
    end;

    local procedure ResetCalls()
    begin
        Clear(TokenCompanies);
        Clear(TokenUsers);
        Clear(Statuses);
        Clear(Bodies);
        Clear(Methods);
        Clear(Paths);
        Calls := 0;
        Writes := 0;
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
        Assert.IsTrue(Calls <= Statuses.Count(), 'Unexpected provider request.');
        Methods.Add(Method);
        Paths.Add(Url);
        if (Method = 'POST') and (Url.EndsWith('/v1/users') or Url.EndsWith('/v1/companies')) then begin
            Assert.IsFalse(Database.IsInWriteTransaction(), 'The provider write follows a committed claim.');
            Writes += 1;
        end;
        Sent := Statuses.Get(Calls) <> 0;
        StatusCode := Statuses.Get(Calls);
        Body := Bodies.Get(Calls);
        RetryAfter := '0';
        Handled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa Partner Mgt ori", OnBeforeStoreUserKey, '', false, false)]
    local procedure MockStore(var Refuse: Boolean)
    begin
        Refuse := RefuseStore;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa Approval Mgt ori", OnReadApprovalClock, '', false, false)]
    local procedure MockClock(var Now: DateTime)
    begin
        Now += ClockOffset;
    end;

    /// <summary>Exercises real person confirmation with explicit yes or cancel.</summary>
    [ConfirmHandler]
    procedure ConfirmPerson(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := ConfirmAnswer;
    end;
}
