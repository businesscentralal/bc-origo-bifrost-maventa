namespace Origo.Bifrost.Maventa.Test;

using Microsoft.Sales.Customer;
using Origo.Bifrost;
using Origo.Bifrost.Maventa;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>Issue #29: manual takeover of an existing company with partner support, on synthetic data and mocked HTTP, 1033 and 1039.</summary>
codeunit 99621 "Mav Takeover Tests ori"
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
        AuthMgt: Codeunit "Maventa Auth Mgt ori";
        Statuses: List of [Integer];
        Bodies: List of [Text];
        Paths: List of [Text];
        Messages: List of [Text];
        Calls: Integer;
        TokenCompanies: List of [Guid];
        TokenUsers: List of [Code[50]];
        CompetingLink: Boolean;
        Lcid: Integer;
        Bound: Boolean;
        ConfirmAnswer: Boolean;
        PartnerCode: Code[20];
        CustomerNo: Code[20];
        OtherCustomerNo: Code[20];
        UserApprovalId: Guid;
        UiTok: Label 'X-MAV29-UI', Locked = true;
        TokenTok: Label '{"access_token":"bift-takeover-token","token_type":"bearer","expires_in":3600}', Locked = true;
        KennitalaTok: Label '4101012345', Locked = true;
        ReservedTok: Label '[{"company_bid":"4101012345","company_status":"RESERVED"}]', Locked = true;
        FreeTok: Label '[{"company_bid":"4101012345","company_status":"FREE"}]', Locked = true;
        CompanyIdTok: Label '11111111-2222-3333-4444-555555555555', Locked = true;
        OtherCompanyIdTok: Label '99999999-2222-3333-4444-555555555555', Locked = true;
        ListTok: Label '[{"id":"%1","bid":"%2","name":"X-COMPANY"}]', Locked = true;
        StateTok: Label '{"company_state":"%1"}', Locked = true;

    /// <summary>AC1: FREE, RESERVED and reachable, RESERVED and not reachable each give their own next step in en-US and is-IS.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson,MessageSeen')]
    procedure Guidance_ThreeOutcomes()
    var
        Link: Record "Maventa Company Link ori";
        Texts: List of [Text];
        Text: Text;
        LinkId: Guid;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Enqueue(200, TokenTok);
            Enqueue(200, FreeTok);
            AuthMgt.AddCustomer(PartnerCode, CustomerNo);
            Assert.AreEqual(1, Messages.Count(), 'FREE shows one message.');
            Assert.IsTrue(Messages.Get(1).Contains('Maventa.PartnerCompany.Create'), 'FREE points to company creation.');
            Texts.Add(Messages.Get(1));

            ResetCalls();
            // The lookup token of the FREE step is still cached; the company:read token is new.
            Enqueue(200, ReservedTok);
            Enqueue(200, TokenTok);
            Enqueue(200, '[]');
            AuthMgt.AddCustomer(PartnerCode, CustomerNo);
            Assert.AreEqual(1, Messages.Count(), 'Not reachable shows the guidance only, never success.');
            Assert.IsTrue(Messages.Get(1).Contains('Maventa.PartnerUser.Create') and Messages.Get(1).Contains('UUID'), 'Manual takeover steps.');
            Assert.IsFalse(Messages.Get(1).Contains(KennitalaTok), 'No registration number in the guidance.');
            Texts.Add(Messages.Get(1));
            FilterLinks(Link, CustomerNo);
            Assert.IsTrue(Link.IsEmpty(), 'Guidance creates no link.');

            ResetCalls();
            EnqueueReserved(StrSubstNo(ListTok, CompanyIdTok, KennitalaTok));
            Enqueue(200, StrSubstNo(StateTok, 'UNVERIFIED'));
            LinkId := PartnerMgt.Adopt(PartnerCode, CustomerNo, 'IS', KennitalaTok);
            PartnerMgt.ShowLinked(LinkId);
            Commit();
            Link.Get(LinkId);
            Assert.IsFalse(Link."Own User Identity", 'The partner key path keeps the partner identity.');
            Texts.Add(Messages.Get(1));
            Cleanup();
        end;
        for Lcid := 1 to 3 do
            Assert.AreNotEqual(Texts.Get(Lcid), Texts.Get(Lcid + 3), 'The next step is translated to is-IS.');
        foreach Text in Texts do
            Assert.IsFalse(Text.Contains(CompanyIdTok), 'No company id in messages.');
    end;

    /// <summary>AC1 refusals: two reachable companies are ambiguous and a failed reachable read is a sanitized error, not guidance.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Guidance_AmbiguousAndFailedRead()
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            EnqueueReserved('[{"id":"' + CompanyIdTok + '","bid":"4101012345"},{"id":"' + OtherCompanyIdTok + '","bid":"4101012345"}]');
            asserterror PartnerMgt.Adopt(PartnerCode, CustomerNo, 'IS', KennitalaTok);
            AssertSafeError();
            ResetCalls();
            Enqueue(200, TokenTok);
            Enqueue(200, ReservedTok);
            Enqueue(200, TokenTok);
            Enqueue(401, '{"error":"invalid_token","error_description":"4101012345"}');
            asserterror PartnerMgt.Adopt(PartnerCode, CustomerNo, 'IS', KennitalaTok);
            Assert.IsTrue(GetLastErrorText().Contains('401'), 'Failed read keeps the sanitized error.');
            AssertSafeError();
            Cleanup();
        end;
    end;

    /// <summary>AC2: a link that another session saves while the status is read refuses the adoption; one company keeps one link.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Adopt_ConcurrentLinkRefused()
    var
        Link: Record "Maventa Company Link ori";
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            EnqueueReserved(StrSubstNo(ListTok, CompanyIdTok, KennitalaTok));
            Enqueue(200, StrSubstNo(StateTok, 'UNVERIFIED'));
            CompetingLink := true;
            asserterror PartnerMgt.Adopt(PartnerCode, CustomerNo, 'IS', KennitalaTok);
            AssertSafeError();
            Assert.AreEqual(Statuses.Count(), Calls, 'Refused after the status read.');
            Link.SetRange("Partner Code", PartnerCode);
            Link.SetRange("Provider Company Id", CompanyGuid());
            Assert.AreEqual(1, Link.Count(), 'One link per provider company.');
            Link.FindFirst();
            Assert.AreEqual(OtherCustomerNo, Link."Customer No.", 'The other session keeps its link.');
            Cleanup();
        end;
    end;

    /// <summary>AC3: linking an already linked company again stores the state just read, so a cached UNVERIFIED cannot authorize it.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson,MessageSeen')]
    procedure Readopt_StoresFreshState()
    var
        Link: Record "Maventa Company Link ori";
        AuthRequest: Record "Maventa Auth Request ori";
        Request: JsonObject;
        Response: JsonObject;
        LinkIds: JsonArray;
        States: List of [Text];
        State: Text;
        LinkedText: Text;
        LinkId: Guid;
        RequestId: Guid;
        ByCompanyId: Boolean;
        Path: Integer;
    begin
        States.Add('VERIFIED');
        States.Add('UNKNOWN');
        foreach Lcid in Languages() do
            foreach State in States do
                for Path := 0 to 1 do begin
                    ByCompanyId := Path = 1;
                    Initialize();
                    EnqueueReserved(StrSubstNo(ListTok, CompanyIdTok, KennitalaTok));
                    Enqueue(200, StrSubstNo(StateTok, 'UNVERIFIED'));
                    LinkId := PartnerMgt.Adopt(PartnerCode, CustomerNo, 'IS', KennitalaTok);
                    PartnerMgt.ShowLinked(LinkId);
                    LinkedText := Messages.Get(1);
                    Commit();
                    Clear(Request);
                    Clear(LinkIds);
                    LinkIds.Add(LowerCase(Format(LinkId, 0, 4)));
                    Request.Add('partnerCode', PartnerCode);
                    Request.Add('linkIds', LinkIds);
                    Request.Add('contactEmail', 'x-contact@example.invalid');
                    Request.Add('locale', 'EN');
                    Response := AuthMgt.Prepare(Request);
                    Evaluate(RequestId, Response.GetText('authorizationRequestId'));
                    Commit();

                    ResetCalls();
                    if ByCompanyId then begin
                        EnqueueLink(CompanyIdTok, KennitalaTok, State);
                        Assert.AreEqual(LinkId, PartnerMgt.LinkWithCompanyId(PartnerCode, CustomerNo, UserApprovalId, CompanyIdTok), 'The same link.');
                    end else begin
                        EnqueueReserved(StrSubstNo(ListTok, CompanyIdTok, KennitalaTok));
                        Enqueue(200, StrSubstNo(StateTok, State));
                        Assert.AreEqual(LinkId, PartnerMgt.Adopt(PartnerCode, CustomerNo, 'IS', KennitalaTok), 'The same link.');
                    end;
                    PartnerMgt.ShowLinked(LinkId);
                    Commit();
                    Assert.AreNotEqual(LinkedText, Messages.Get(1), 'No invitation to authorize.');
                    Link.Get(LinkId);
                    Assert.AreEqual(State, Link."Provider State", 'The fresh state is stored.');
                    Assert.IsFalse(Link."Own User Identity", 'The identity is unchanged.');
                    AuthRequest.Get(RequestId, LinkId);
                    Assert.AreEqual(State, AuthRequest."Provider State", 'The prepared row shows the fresh state.');
                    ResetCalls();
                    asserterror AuthMgt.Acknowledge(AuthRequest, true);
                    AssertSafeError();
                    Assert.AreEqual(0, Calls, 'No authorization write.');
                    Cleanup();
                end;
    end;

    /// <summary>AC2 and AC3 on the page: mark the request as sent, then link with the UUID; a verified company is not authorized again.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson,MessageSeen,PickUser')]
    procedure Page_MarkSentThenLinkVerified()
    var
        Link: Record "Maventa Company Link ori";
        AuthRequest: Record "Maventa Auth Request ori";
        LinksPage: TestPage "Maventa Company Links ori";
        Request: JsonObject;
        LinkIds: JsonArray;
        WaitingId: Guid;
        RequestId: Guid;
        Response: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            LinksPage.OpenEdit();
            LinksPage.PartnerCode.SetValue(PartnerCode);
            LinksPage.CustomerNo.SetValue(CustomerNo);
            LinksPage.SupportUser.AssistEdit();
            Assert.AreEqual('x-user@example.invalid', LinksPage.SupportUser.Value(), 'The selected user e-mail.');
            LinksPage.MarkSent.Invoke();
            Commit();
            Assert.AreEqual(0, Calls, 'Marking sends nothing.');
            FilterLinks(Link, CustomerNo);
            Assert.AreEqual(1, Link.Count(), 'One waiting row.');
            Link.FindFirst();
            WaitingId := Link."Link Id";
            Assert.IsTrue((Link."Support Requested At" <> 0DT) and IsNullGuid(Link."Provider Company Id"), 'Waiting with a date and no company.');
            Assert.AreEqual('x-user@example.invalid', Link."Support User Email", 'Who was named.');
            Assert.IsFalse(Link."Owner Verified", 'A waiting row proves no ownership.');
            Assert.AreEqual('', Link."User Secret Code", 'No key is bound before verification.');

            EnqueueLink(CompanyIdTok, KennitalaTok, 'VERIFIED');
            LinksPage.CompanyId.SetValue(CompanyIdTok);
            LinksPage.LinkWithId.Invoke();
            Commit();
            Assert.AreEqual('', LinksPage.CompanyId.Value(), 'The UUID input is cleared.');
            LinksPage.Close();
            Assert.IsTrue(Paths.Get(2).Contains('/v1/companies?bid=4101012345&country=IS'), 'Identity is checked in the company list.');
            Assert.IsTrue(Paths.Get(4).EndsWith('/v1/companies/' + CompanyIdTok + '/status'), 'Then the status is read.');
            Link.Get(WaitingId);
            Assert.AreEqual('VERIFIED', Link."Provider State", 'State stored on the same row.');
            Assert.IsTrue(Link."Owner Verified" and Link."Own User Identity" and (Link."Support Requested At" = 0DT), 'Linked; waiting cleared.');
            Assert.AreEqual(PartnerMgt.UserReference(UserRequestId()), Link."User Secret Code", 'The created user key is bound.');
            Assert.AreEqual(1, Messages.Count(), 'One message.');
            Assert.IsFalse(Messages.Get(1).Contains(CompanyIdTok) or Messages.Get(1).Contains(KennitalaTok), 'No identifiers in the message.');

            // Status refresh uses the bound identity: one fresh token, never the partner cache.
            ResetCalls();
            Enqueue(200, TokenTok);
            Enqueue(200, StrSubstNo(StateTok, 'VERIFIED'));
            Clear(Request);
            Request.Add('partnerCode', PartnerCode);
            Request.Add('linkId', LowerCase(Format(WaitingId, 0, 4)));
            Response := AuthMgt.Status(Request);
            Assert.IsFalse(Response.GetBoolean('authorizationRequired'), 'Authorized already.');
            Assert.AreEqual(2, Calls, 'Token and status.');
            Assert.AreEqual(Link."Provider Company Id", TokenCompanies.Get(1), 'UUID link signs in as its own company.');
            Assert.AreEqual(Link."User Secret Code", TokenUsers.Get(1), 'UUID link signs in with its bound user key reference.');

            ResetCalls();
            Clear(Request);
            Clear(LinkIds);
            LinkIds.Add(LowerCase(Format(WaitingId, 0, 4)));
            Request.Add('partnerCode', PartnerCode);
            Request.Add('linkIds', LinkIds);
            Request.Add('contactEmail', 'x-contact@example.invalid');
            Request.Add('locale', 'EN');
            Response := AuthMgt.Prepare(Request);
            Evaluate(RequestId, Response.GetText('authorizationRequestId'));
            Commit();
            AuthRequest.Get(RequestId, WaitingId);
            asserterror AuthMgt.Acknowledge(AuthRequest, true);
            AssertSafeError();
            Assert.AreEqual(0, Calls, 'A verified company is never authorized again.');
            Cleanup();
        end;
    end;

    /// <summary>AC2 refusals: a UUID whose company has another registration number, is not listed or is not a UUID changes nothing.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Link_MismatchRefused()
    var
        Link: Record "Maventa Company Link ori";
        WaitingId: Guid;
        Input: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            WaitingId := PartnerMgt.MarkRequestSent(PartnerCode, CustomerNo, UserApprovalId);
            Commit();
            foreach Input in Inputs() do begin
                ResetCalls();
                asserterror PartnerMgt.LinkWithCompanyId(PartnerCode, CustomerNo, UserApprovalId, Input);
                AssertSafeError();
                Assert.AreEqual(0, Calls, 'Invalid input makes no call.');
            end;
            AssertLinkRefused(StrSubstNo(ListTok, CompanyIdTok, '5500000000'));
            AssertLinkRefused(StrSubstNo(ListTok, OtherCompanyIdTok, KennitalaTok));
            AssertLinkRefused('[{"id":"' + CompanyIdTok + '","bid":""}]');
            AssertLinkRefused('[]');
            AssertLinkRefused('{}');
            ResetCalls();
            EnqueueLink(CompanyIdTok, KennitalaTok, 'SOMETHING-ELSE');
            asserterror PartnerMgt.LinkWithCompanyId(PartnerCode, CustomerNo, UserApprovalId, CompanyIdTok);
            AssertSafeError();
            Link.Get(WaitingId);
            Assert.IsTrue(IsNullGuid(Link."Provider Company Id") and (Link."Support Requested At" <> 0DT) and not Link."Owner Verified", 'The waiting row is unchanged.');
            Cleanup();
        end;
    end;

    /// <summary>One waiting row per customer, several customers may wait, one link per company id, and only an administrator with a created user.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Waiting_DuplicatesCancelAndPermission()
    var
        Link: Record "Maventa Company Link ori";
        Nothing: Guid;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            ConfirmAnswer := false;
            Assert.IsTrue(IsNullGuid(PartnerMgt.MarkRequestSent(PartnerCode, CustomerNo, UserApprovalId)), 'Cancel marks nothing.');
            Assert.IsTrue(IsNullGuid(PartnerMgt.LinkWithCompanyId(PartnerCode, CustomerNo, UserApprovalId, CompanyIdTok)), 'Cancel links nothing.');
            Assert.AreEqual(0, Calls, 'Cancel makes no call.');
            ConfirmAnswer := true;
            asserterror PartnerMgt.MarkRequestSent(PartnerCode, CustomerNo, Nothing);
            PartnerMgt.MarkRequestSent(PartnerCode, CustomerNo, UserApprovalId);
            Commit();
            asserterror PartnerMgt.MarkRequestSent(PartnerCode, CustomerNo, UserApprovalId);
            PartnerMgt.MarkRequestSent(PartnerCode, OtherCustomerNo, UserApprovalId);
            Commit();
            Link.Reset();
            Link.SetRange("Partner Code", PartnerCode);
            Assert.AreEqual(2, Link.Count(), 'Two customers wait with a blank company id.');
            EnqueueLink(CompanyIdTok, KennitalaTok, 'UNVERIFIED');
            PartnerMgt.LinkWithCompanyId(PartnerCode, CustomerNo, UserApprovalId, CompanyIdTok);
            Commit();
            ResetCalls();
            EnqueueLink(CompanyIdTok, KennitalaTok, 'UNVERIFIED');
            asserterror PartnerMgt.LinkWithCompanyId(PartnerCode, OtherCustomerNo, UserApprovalId, CompanyIdTok);
            AssertSafeError();
            Link.SetRange("Provider Company Id", CompanyGuid());
            Assert.AreEqual(1, Link.Count(), 'One link per company id.');

            SetRole('MAV PtnrRead ori');
            ResetCalls();
            asserterror PartnerMgt.MarkRequestSent(PartnerCode, OtherCustomerNo, UserApprovalId);
            asserterror PartnerMgt.LinkWithCompanyId(PartnerCode, OtherCustomerNo, UserApprovalId, OtherCompanyIdTok);
            Assert.AreEqual(0, Calls, 'Partner read cannot mark or link.');
            SetRole('MAV PtnrAdmin ori');
            Cleanup();
        end;
    end;

    /// <summary>Leaves one synthetic waiting row for the screen captures; UI_CleanupFixture removes it.</summary>
    [Test]
    procedure UI_PrepareFixture()
    var
        Customer: Record Customer;
        Link: Record "Maventa Company Link ori";
    begin
        RemoveUiFixture();
        PermissionsMock.Stop(); // Synthetic fixture only.
        Customer."No." := UiTok;
        Customer.Name := UiTok;
        Customer.Insert();
        Link."Link Id" := CreateGuid();
        Link."Partner Code" := UiTok;
        Link.Environment := Link.Environment::Test;
        Link."BC Company Id" := CompanyProperty.Id();
        Link."Customer No." := UiTok;
        Link.Country := 'IS';
        Link."Support Requested At" := CreateDateTime(DMY2Date(22, 12, 2026), 120000T);
        Link."Support User Email" := 'x-user@example.invalid';
        Link.Insert();
        Commit();
        PermissionsMock.Start();
    end;

    /// <summary>Removes the screen-capture fixture.</summary>
    [Test]
    procedure UI_CleanupFixture()
    begin
        RemoveUiFixture();
    end;

    local procedure RemoveUiFixture()
    var
        Customer: Record Customer;
        Link: Record "Maventa Company Link ori";
    begin
        PermissionsMock.Stop(); // Deletes only the synthetic screen-capture records.
        Link.SetRange("Partner Code", UiTok);
        Link.DeleteAll();
        if Customer.Get(UiTok) then
            Customer.Delete();
        Commit();
        PermissionsMock.Start();
    end;

    local procedure AssertLinkRefused(List: Text)
    begin
        ResetCalls();
        Enqueue(200, TokenTok);
        Enqueue(200, List);
        asserterror PartnerMgt.LinkWithCompanyId(PartnerCode, CustomerNo, UserApprovalId, CompanyIdTok);
        AssertSafeError();
        Assert.AreEqual(2, Calls, 'No status read after a failed identity check.');
    end;

    local procedure AssertSafeError()
    var
        ErrorText: Text;
    begin
        ErrorText := GetLastErrorText();
        Assert.AreNotEqual('', ErrorText, 'Refused.');
        Assert.IsFalse(ErrorText.Contains(KennitalaTok) or ErrorText.Contains(CompanyIdTok) or ErrorText.Contains(OtherCompanyIdTok) or ErrorText.Contains('bift-'), 'No identifier or key in the error.');
        ClearLastError();
    end;

    local procedure Inputs() Values: List of [Text]
    begin
        Values.Add('');
        Values.Add('not-a-uuid');
        Values.Add('00000000-0000-0000-0000-000000000000');
    end;

    local procedure Languages() Values: List of [Integer]
    begin
        Values.Add(1033);
        Values.Add(1039);
    end;

    local procedure CompanyGuid() Value: Guid
    begin
        Evaluate(Value, CompanyIdTok);
    end;

    local procedure UserRequestId(): Guid
    var
        Approval: Record "Maventa Approval ori";
    begin
        Approval.Get(UserApprovalId);
        exit(Approval."Request Id");
    end;

    local procedure FilterLinks(var Link: Record "Maventa Company Link ori"; Customer: Code[20])
    begin
        Link.SetRange("Partner Code", PartnerCode);
        Link.SetRange("Customer No.", Customer);
    end;

    local procedure Initialize()
    begin
        if not Bound then
            Bound := BindSubscription(this);
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Real permission mocking is active.');
        GlobalLanguage(Lcid);
        SetRole('MAV PtnrAdmin ori');
        ResetCalls();
        ConfirmAnswer := true;
        CreateFixtures();
        CreateUser();
        ResetCalls();
    end;

    local procedure CreateFixtures()
    var
        Setup: Record "Maventa Partner Setup ori";
        Customer: Record Customer;
    begin
        PermissionsMock.Stop(); // Fixture construction only.
        PartnerCode := CopyStr('X' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, 20);
        CustomerNo := PartnerCode;
        OtherCustomerNo := CopyStr('Y' + PartnerCode, 1, 20);
        Customer."No." := CustomerNo;
        Customer.Name := 'X-TAKEOVER-CUSTOMER';
        Customer."Registration Number" := '410101-2345';
        Customer.Insert();
        Customer."No." := OtherCustomerNo;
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

    /// <summary>Creates the Maventa user through the real prepare, approve and execute flow.</summary>
    local procedure CreateUser()
    var
        Request: JsonObject;
        Response: JsonObject;
    begin
        Request.Add('partnerCode', PartnerCode);
        Request.Add('onboardingId', LowerCase(Format(CreateGuid(), 0, 4)));
        Request.Add('email', 'x-user@example.invalid');
        Response := PartnerMgt.Execute(3, Request);
        Evaluate(UserApprovalId, Response.GetText('approvalId'));
        ApprovalMgt.Approve(UserApprovalId);
        Commit();
        Request.Add('approvalId', LowerCase(Format(UserApprovalId, 0, 4)));
        Enqueue(201, '{"user_api_key":"bift-created-user-key"}');
        PartnerMgt.Execute(3, Request);
        Commit();
    end;

    local procedure Cleanup()
    var
        Setup: Record "Maventa Partner Setup ori";
        Link: Record "Maventa Company Link ori";
        Approval: Record "Maventa Approval ori";
        AuthRequest: Record "Maventa Auth Request ori";
        Customer: Record Customer;
    begin
        PermissionsMock.Stop(); // Delete only this run's synthetic records after assertions.
        AuthRequest.SetRange("Partner Code", PartnerCode);
        AuthRequest.DeleteAll();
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
        if Customer.Get(OtherCustomerNo) then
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

    local procedure ResetCalls()
    begin
        Clear(TokenCompanies);
        Clear(TokenUsers);
        Clear(Statuses);
        Clear(Bodies);
        Clear(Paths);
        Clear(Messages);
        Calls := 0;
        CompetingLink := false;
    end;

    local procedure Enqueue(Status: Integer; Body: Text)
    begin
        Statuses.Add(Status);
        Bodies.Add(Body);
    end;

    local procedure EnqueueReserved(Reachable: Text)
    begin
        Enqueue(200, TokenTok);
        Enqueue(200, ReservedTok);
        Enqueue(200, TokenTok);
        Enqueue(200, Reachable);
    end;

    local procedure EnqueueLink(CompanyId: Text; Kennitala: Text; State: Text)
    begin
        Enqueue(200, TokenTok);
        Enqueue(200, StrSubstNo(ListTok, CompanyId, Kennitala));
        Enqueue(200, TokenTok);
        Enqueue(200, StrSubstNo(StateTok, State));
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
        Assert.IsFalse(Url.Contains('takeover'), 'The experimental takeover endpoints are never called.');
        Paths.Add(Url);
        Sent := Statuses.Get(Calls) <> 0;
        StatusCode := Statuses.Get(Calls);
        Body := Bodies.Get(Calls);
        RetryAfter := '0';
        Handled := true;
    end;

    /// <summary>Stands in for a second session that links the same company to another customer.</summary>
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa Partner Mgt ori", OnAfterAdoptStateRead, '', false, false)]
    local procedure SaveCompetingLink()
    var
        Setup: Record "Maventa Partner Setup ori";
        Link: Record "Maventa Company Link ori";
    begin
        if not CompetingLink then
            exit;
        PermissionsMock.Stop();
        Setup.Get(PartnerCode);
        Link."Link Id" := CreateGuid();
        Link."Partner Code" := PartnerCode;
        Link.Environment := Setup.Environment;
        Link."Provider Company Id" := CompanyGuid();
        Link."BC Company Id" := CompanyProperty.Id();
        Link."Customer No." := OtherCustomerNo;
        Link.Insert(true);
        Commit();
        PermissionsMock.Start();
        SetRole('MAV PtnrAdmin ori');
    end;

    /// <summary>Person confirmation with explicit yes or cancel.</summary>
    [ConfirmHandler]
    procedure ConfirmPerson(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := ConfirmAnswer;
    end;

    /// <summary>Records the messages shown to the person.</summary>
    [MessageHandler]
    procedure MessageSeen(Message: Text[1024])
    begin
        Messages.Add(Message);
    end;

    /// <summary>Selects the created user on the approvals lookup.</summary>
    [ModalPageHandler]
    procedure PickUser(var Approvals: TestPage "Maventa Approvals ori")
    var
        Approval: Record "Maventa Approval ori";
    begin
        Approval.Get(UserApprovalId);
        Approvals.GoToRecord(Approval);
        Approvals.OK().Invoke();
    end;
}
