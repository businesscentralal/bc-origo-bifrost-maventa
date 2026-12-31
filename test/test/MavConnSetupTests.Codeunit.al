namespace Origo.Bifrost.Maventa.Test;

using Microsoft.Sales.Customer;
using Origo.Bifrost;
using Origo.Bifrost.Maventa;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>Issue #35: Set Up Connection on the company link, on synthetic keys and mocked HTTP, in 1033 and 1039.</summary>
codeunit 99625 "Mav Conn Setup Tests ori"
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
        Paths: List of [Text];
        Messages: List of [Text];
        Questions: List of [Text];
        Calls: Integer;
        Lcid: Integer;
        PickIndex: Integer;
        Bound: Boolean;
        ConfirmAnswer: Boolean;
        PartnerCode: Code[20];
        CustomerNo: Code[20];
        ConnectionCode: Code[20];
        SecondCode: Code[20];
        LinkId: Guid;
        TokenTok: Label '{"access_token":"bift-setup-token","token_type":"bearer","expires_in":3600}', Locked = true;
        RefusedTok: Label '{"error":"invalid_client","error_description":"bift-created-user-key"}', Locked = true;
        FreeTok: Label '[{"company_bid":"X-BID","company_status":"FREE"}]', Locked = true;
        CompanyIdTok: Label '11111111-2222-3333-4444-555555555555', Locked = true;
        CreatedCompanyTok: Label '{"id":"%1"}', Locked = true;
        CompanyStateTok: Label '{"company_state":"%1"}', Locked = true;
        OtherCompanyIdTok: Label '99999999-2222-3333-4444-555555555555', Locked = true;
        CurrentTok: Label '{"company":{"id":"%1"},"scopes":["company:read"]}', Locked = true;

    /// <summary>AC1 and AC3: a company created by the app gets an enabled connection without typing a key; a second run asks before replacing.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson,MessageSeen')]
    procedure SetUp_CreatedCompanyEnabled()
    var
        Connection: Record "Maventa Setup ori";
        Link: Record "Maventa Company Link ori";
        Links: TestPage "Maventa Company Links ori";
        Texts: List of [Text];
        Revision: Integer;
    begin
        foreach Lcid in Languages() do begin
            Initialize('UNVERIFIED');
            EnqueueCompany(CompanyIdTok);
            Link.Get(LinkId);
            Links.OpenEdit();
            Links.GoToRecord(Link);
            Links.NewConnectionCode.SetValue(ConnectionCode);
            Links.SetUpConnection.Invoke();
            Links.Close();

            Connection.Get(ConnectionCode);
            Assert.IsTrue(Connection.Enabled, 'Enabled without typing a key.');
            Assert.AreEqual(Format(Link."Provider Company Id"), Format(Connection."Company Reference"), 'Company of the link.');
            Assert.IsTrue(Connection.Environment = Link.Environment, 'Environment of the link.');
            Assert.IsTrue(TokenMgt.IsKeySet(Connection."User Secret Code") and TokenMgt.IsKeySet(Connection."Vendor Secret Code"), 'Both keys stored.');
            Assert.AreEqual(2, Calls, 'One token and one company read.');
            Assert.IsTrue(Paths.Get(2).EndsWith('/oauth2/current'), 'The company is read with the key of the link.');
            Assert.AreEqual(1, Questions.Count(), 'A new connection is confirmed once.');
            Assert.AreEqual(1, Messages.Count(), 'One result message.');
            Assert.IsTrue(Messages.Get(1).Contains('Maventa'), 'An unverified company still needs authorization.');
            AssertNoKey(Messages.Get(1), Link, Connection);
            Texts.Add(Messages.Get(1));

            Revision := Connection."Credential Revision";
            Commit();
            ResetCalls();
            EnqueueCompany(CompanyIdTok);
            PartnerMgt.SetUpConnection(LinkId, '');
            Connection.Get(ConnectionCode);
            Assert.AreEqual(1, Questions.Count(), 'A connection with keys asks before replacing.');
            Assert.IsTrue(Connection."Credential Revision" > Revision, 'Changed keys invalidate tokens and approvals.');
            Assert.AreEqual('', Connection."Token Scopes", 'Saved token is cleared.');
            Assert.IsTrue(Connection.Enabled, 'Still enabled.');
            AssertNoKey(Messages.Get(1), Link, Connection);
            Cleanup();
        end;
        Assert.AreNotEqual(Texts.Get(1), Texts.Get(2), 'The message is translated to is-IS.');
    end;

    /// <summary>AC1: a verified company gives the message without the authorization reminder.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson,MessageSeen')]
    procedure SetUp_VerifiedCompanyMessage()
    var
        Verified: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize('VERIFIED');
            EnqueueCompany(CompanyIdTok);
            PartnerMgt.SetUpConnection(LinkId, ConnectionCode);
            Verified := Messages.Get(1);
            Assert.IsTrue(Verified.Contains(ConnectionCode), 'Names the connection.');
            Assert.IsFalse(Verified.Contains('Maventa'), 'No authorization reminder.');
            Cleanup();
        end;
    end;

    /// <summary>Ruling 2: cancel, refused sign-in, refused read, unreadable answer and another company leave an existing connection unchanged.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Existing_FailuresChangeNothing()
    var
        Before: Record "Maventa Setup ori";
        After: Record "Maventa Setup ori";
        Link: Record "Maventa Company Link ori";
        Scenario: Integer;
    begin
        foreach Lcid in Languages() do begin
            Initialize('UNVERIFIED');
            Link.Get(LinkId);
            CreateConnection(ConnectionCode, Link."Provider Company Id", true);
            Before.Get(ConnectionCode);
            for Scenario := 1 to 5 do begin
                ResetCalls();
                ConfirmAnswer := Scenario <> 1;
                case Scenario of
                    2:
                        Enqueue(401, RefusedTok);
                    3:
                        begin
                            Enqueue(200, TokenTok);
                            Enqueue(403, RefusedTok);
                        end;
                    4:
                        begin
                            Enqueue(200, TokenTok);
                            Enqueue(200, '{}');
                        end;
                    5:
                        EnqueueCompany(OtherCompanyIdTok);
                end;
                Commit();
                if Scenario = 1 then
                    PartnerMgt.SetUpConnection(LinkId, '')
                else begin
                    asserterror PartnerMgt.SetUpConnection(LinkId, '');
                    Assert.IsTrue(GetLastErrorText().Contains(ConnectionCode), 'Says which connection was kept.');
                    AssertNoKey(GetLastErrorText() + GetLastErrorCallStack(), Link, Before);
                    ClearLastError();
                end;
                if Scenario = 1 then
                    Assert.AreEqual(0, Calls, 'Cancel reads nothing.');
                After.Get(ConnectionCode);
                Assert.AreEqual(Before."Credential Revision", After."Credential Revision", 'Revision unchanged.');
                Assert.AreEqual(Format(Before."Company Reference"), Format(After."Company Reference"), 'Company unchanged.');
                Assert.AreEqual(Before.Enabled, After.Enabled, 'Enabled unchanged.');
                Assert.AreEqual(Format(Before.SystemModifiedAt), Format(After.SystemModifiedAt), 'No field written.');
            end;
            Cleanup();
        end;
    end;

    /// <summary>Ruling 2: for a new connection a cancel creates nothing; a refused read or another company leaves it disabled and without keys.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson,MessageSeen')]
    procedure New_CancelAndRefusedRead()
    var
        Connection: Record "Maventa Setup ori";
        Link: Record "Maventa Company Link ori";
        Scenario: Integer;
    begin
        foreach Lcid in Languages() do begin
            Initialize('UNVERIFIED');
            Link.Get(LinkId);
            ConfirmAnswer := false;
            PartnerMgt.SetUpConnection(LinkId, ConnectionCode);
            Assert.IsFalse(Connection.Get(ConnectionCode), 'Cancel creates nothing.');
            Assert.AreEqual(0, Calls, 'Cancel reads nothing.');
            ConfirmAnswer := true;
            for Scenario := 1 to 2 do begin
                ResetCalls();
                if Scenario = 1 then
                    Enqueue(401, RefusedTok)
                else
                    EnqueueCompany(OtherCompanyIdTok);
                Commit();
                PartnerMgt.SetUpConnection(LinkId, ConnectionCode);
                Connection.Get(ConnectionCode);
                Assert.IsFalse(Connection.Enabled, 'Disabled.');
                Assert.IsFalse(TokenMgt.IsKeySet(Connection."User Secret Code") or TokenMgt.IsKeySet(Connection."Vendor Secret Code"), 'Without keys.');
                Assert.AreEqual(1, Messages.Count(), 'The message says why.');
                Assert.IsTrue(Messages.Get(1).Contains(ConnectionCode), 'Names the connection.');
                AssertNoKey(Messages.Get(1), Link, Connection);
                Connection.Delete(true);
            end;
            Cleanup();
        end;
    end;

    /// <summary>AC2: every refusal happens before any provider call and creates no connection.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Refusals_BeforeAnyChange()
    var
        Connection: Record "Maventa Setup ori";
        Link: Record "Maventa Company Link ori";
        Original: Record "Maventa Company Link ori";
        PartnerSetup: Record "Maventa Partner Setup ori";
        Texts: List of [Text];
        Scenario: Integer;
        NewCode: Code[20];
    begin
        foreach Lcid in Languages() do begin
            Initialize('UNVERIFIED');
            Original.Get(LinkId);
            PartnerSetup.Get(PartnerCode);
            CreateConnection(SecondCode, CreateGuid(), false);
            for Scenario := 1 to 10 do begin
                NewCode := ConnectionCode;
                Link.Get(LinkId);
                case Scenario of
                    1:
                        Link."Owner Verified" := false;
                    2:
                        Link."User Secret Code" := '';
                    3:
                        Link."User Secret Code" := PartnerSetup."User Secret Code";
                    4:
                        Link."BC Company Id" := CreateGuid();
                    5:
                        Link.Environment := Link.Environment::Production;
                    6:
                        NewCode := '';
                    7:
                        NewCode := SecondCode;
                    8:
                        NewCode := 'X Y';
                    9:
                        begin
                            CreateConnection(ConnectionCode, Original."Provider Company Id", false);
                            SetProduction(ConnectionCode);
                        end;
                    10:
                        ClearVendorKey();
                end;
                ModifyLink(Link);
                ResetCalls();
                asserterror PartnerMgt.SetUpConnection(LinkId, NewCode);
                Assert.AreNotEqual('', GetLastErrorText(), 'Refused.');
                Assert.IsFalse(GetLastErrorText().Contains('bift-'), 'No key in the error.');
                Texts.Add(GetLastErrorText());
                ClearLastError();
                Assert.AreEqual(0, Calls, 'No provider call.');
                if Scenario = 9 then begin
                    Connection.Get(ConnectionCode);
                    Assert.IsFalse(Connection.Enabled, 'Untouched.');
                    Connection.Delete(true);
                    Commit();
                end else
                    Assert.IsFalse(Connection.Get(ConnectionCode), 'Nothing created.');
                Link.Get(LinkId);
                Link.TransferFields(Original, false);
                ModifyLink(Link);
            end;
            Cleanup();
        end;
        for Scenario := 1 to 10 do
            Assert.AreNotEqual(Texts.Get(Scenario), Texts.Get(Scenario + 10), 'Refusals are translated to is-IS.');
    end;

    /// <summary>Ruling 3: with several connections of the company the person picks one of them; closing the list changes nothing.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson,MessageSeen,PickConnection')]
    procedure Several_PersonPicks()
    var
        Connection: Record "Maventa Setup ori";
        Link: Record "Maventa Company Link ori";
    begin
        foreach Lcid in Languages() do begin
            Initialize('VERIFIED');
            Link.Get(LinkId);
            CreateConnection(ConnectionCode, Link."Provider Company Id", false);
            CreateConnection(SecondCode, Link."Provider Company Id", false);
            PickIndex := 0;
            PartnerMgt.SetUpConnection(LinkId, '');
            Assert.AreEqual(0, Calls, 'Closing the list reads nothing.');
            PickIndex := 2;
            EnqueueCompany(CompanyIdTok);
            Commit();
            PartnerMgt.SetUpConnection(LinkId, '');
            Assert.AreEqual(0, Questions.Count(), 'No question for a connection without keys.');
            Connection.Get(SecondCode);
            Assert.IsTrue(Connection.Enabled, 'The picked connection is set up.');
            Connection.Get(ConnectionCode);
            Assert.IsFalse(TokenMgt.IsKeySet(Connection."User Secret Code"), 'The other one is untouched.');
            Cleanup();
        end;
    end;

    /// <summary>Ruling 6: the action needs both capabilities, refused before any secret or provider access.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure BothCapabilitiesNeeded()
    begin
        foreach Lcid in Languages() do begin
            Initialize('UNVERIFIED');
            SetRole('MAV PtnrAdmin ori', '');
            asserterror PartnerMgt.SetUpConnection(LinkId, ConnectionCode);
            Assert.IsTrue(GetLastErrorText().Contains('MAV Admin ori'), 'Customer capability.');
            SetRole('MAV Admin ori', '');
            asserterror PartnerMgt.SetUpConnection(LinkId, ConnectionCode);
            Assert.IsTrue(GetLastErrorText().Contains('MAV PtnrAdmin ori'), 'Partner capability.');
            ClearLastError();
            Assert.AreEqual(0, Calls, 'No provider call.');
            SetRole('MAV PtnrAdmin ori', 'MAV Admin ori');
            Cleanup();
        end;
    end;

    local procedure Initialize(State: Text)
    var
        Setup: Record "Maventa Partner Setup ori";
        Customer: Record Customer;
        Request: JsonObject;
        Response: JsonObject;
        UserReference: Text;
        ApprovalId: Guid;
        LinkText: Guid;
        OnboardingId: Text;
    begin
        if not Bound then
            Bound := BindSubscription(this);
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Real permission mocking is active.');
        GlobalLanguage(Lcid);
        ResetCalls();
        ConfirmAnswer := true;

        PermissionsMock.Stop(); // Fixture construction only.
        PartnerCode := CopyStr(UpperCase('X' + DelChr(Format(CreateGuid(), 0, 4), '=', '-')), 1, 20);
        ConnectionCode := CopyStr('C' + PartnerCode, 1, 20);
        SecondCode := CopyStr('D' + PartnerCode, 1, 20);
        CustomerNo := PartnerCode;
        Customer."No." := CustomerNo;
        Customer.Name := 'X-SETUP-CUSTOMER';
        Customer.Insert();
        Setup.Code := PartnerCode;
        Setup.Insert(true);
        Setup.Validate("Partner Company Reference", CreateGuid());
        Setup.Modify(true);
        TokenMgt.StoreKey(true, PartnerCode, false, SecretText.SecretStrSubstNo('bift-partner-user-key'));
        TokenMgt.StoreKey(true, PartnerCode, true, SecretText.SecretStrSubstNo('bift-vendor-key'));
        Setup.Get(PartnerCode);
        Setup.Validate(Enabled, true);
        Setup.Modify(true);
        Commit();
        PermissionsMock.Start();
        SetRole('MAV PtnrAdmin ori', 'MAV Admin ori');

        // The real flow: create the Maventa user, then the company with that user's key.
        OnboardingId := LowerCase(Format(CreateGuid(), 0, 4));
        Request.Add('partnerCode', PartnerCode);
        Request.Add('onboardingId', OnboardingId);
        Request.Add('email', 'x-user@example.invalid');
        Response := PartnerMgt.Execute(3, Request);
        Evaluate(ApprovalId, Response.GetText('approvalId'));
        ApprovalMgt.Approve(ApprovalId);
        Commit();
        Request.Add('approvalId', LowerCase(Format(ApprovalId, 0, 4)));
        Enqueue(201, '{"user_api_key":"bift-created-user-key"}');
        Response := PartnerMgt.Execute(3, Request);
        UserReference := Response.GetText('userReference');
        Commit();

        Clear(Request);
        Request.Add('partnerCode', PartnerCode);
        Request.Add('onboardingId', OnboardingId);
        Request.Add('customerNo', CustomerNo);
        Request.Add('userReference', UserReference);
        Request.Add('country', 'IS');
        Request.Add('businessId', 'X-BID');
        Request.Add('name', 'X-COMPANY');
        Request.Add('address1', 'X-ADDRESS');
        Request.Add('postCode', '101');
        Request.Add('postOffice', 'X-OFFICE');
        Request.Add('city', 'X-CITY');
        Request.Add('contactEmail', 'x-company@example.invalid');
        ResetCalls();
        EnqueuePreflight();
        Response := PartnerMgt.Execute(2, Request);
        Evaluate(ApprovalId, Response.GetText('approvalId'));
        ApprovalMgt.Approve(ApprovalId);
        Commit();
        Request.Add('approvalId', LowerCase(Format(ApprovalId, 0, 4)));
        ResetCalls();
        EnqueuePreflight();
        Enqueue(201, StrSubstNo(CreatedCompanyTok, CompanyIdTok));
        Enqueue(200, TokenTok); // The created company status signs in with its own user.
        Enqueue(200, StrSubstNo(CompanyStateTok, State));
        Response := PartnerMgt.Execute(2, Request);
        Evaluate(LinkText, Response.GetText('linkId'));
        LinkId := LinkText;
        SetProviderState(State);
        ResetCalls();
    end;

    local procedure SetProviderState(State: Text)
    var
        Link: Record "Maventa Company Link ori";
    begin
        PermissionsMock.Stop(); // Fixture only: the state Refresh Status would store.
        Link.Get(LinkId);
        Link."Provider State" := CopyStr(State, 1, 30);
        Link.Modify();
        Commit();
        PermissionsMock.Start();
        SetRole('MAV PtnrAdmin ori', 'MAV Admin ori');
    end;

    local procedure CreateConnection(NewCode: Code[20]; CompanyReference: Guid; WithKeys: Boolean)
    var
        Connection: Record "Maventa Setup ori";
    begin
        Connection.Init();
        Connection.Code := NewCode;
        Connection."Company Reference" := CompanyReference;
        Connection.Insert(true);
        if WithKeys then begin
            TokenMgt.StoreKey(false, NewCode, false, SecretText.SecretStrSubstNo('bift-old-user-key'));
            TokenMgt.StoreKey(false, NewCode, true, SecretText.SecretStrSubstNo('bift-old-vendor-key'));
            Connection.Get(NewCode);
            Connection.Validate(Enabled, true);
            Connection.Modify(true);
        end;
        Commit();
    end;

    local procedure SetProduction(Code: Code[20])
    var
        Connection: Record "Maventa Setup ori";
    begin
        Connection.Get(Code);
        Connection.Environment := Connection.Environment::Production;
        Connection.Modify();
        Commit();
    end;

    local procedure ModifyLink(var Link: Record "Maventa Company Link ori")
    begin
        PermissionsMock.Stop(); // Fixture only.
        Link.Modify();
        Commit();
        PermissionsMock.Start();
        SetRole('MAV PtnrAdmin ori', 'MAV Admin ori');
    end;

    local procedure ClearVendorKey()
    var
        Setup: Record "Maventa Partner Setup ori";
    begin
        PermissionsMock.Stop(); // Fixture only.
        Setup.Get(PartnerCode);
        TokenMgt.UnregisterSecrets(Setup."Vendor Secret Code", '', '');
        Commit();
        PermissionsMock.Start();
        SetRole('MAV PtnrAdmin ori', 'MAV Admin ori');
    end;

    local procedure AssertNoKey(Shown: Text; Link: Record "Maventa Company Link ori"; Connection: Record "Maventa Setup ori")
    var
        All: TextBuilder;
    begin
        All.Append(Shown);
        All.Append(FieldValues(Link));
        All.Append(FieldValues(Connection));
        Assert.IsFalse(All.ToText().Contains('-key'), 'No key in messages, errors, call stack or record fields.');
    end;

    local procedure FieldValues(RecordVariant: Variant) Values: Text
    var
        Ref: RecordRef;
        i: Integer;
    begin
        Ref.GetTable(RecordVariant);
        for i := 1 to Ref.FieldCount() do
            Values += ' ' + Format(Ref.FieldIndex(i).Value());
    end;

    local procedure Cleanup()
    var
        Setup: Record "Maventa Partner Setup ori";
        Connection: Record "Maventa Setup ori";
        Link: Record "Maventa Company Link ori";
        Approval: Record "Maventa Approval ori";
        Customer: Record Customer;
    begin
        PermissionsMock.Stop(); // Delete only this run's synthetic records after assertions.
        if Connection.Get(ConnectionCode) then
            Connection.Delete(true);
        if Connection.Get(SecondCode) then
            Connection.Delete(true);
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
        SetRole('MAV PtnrAdmin ori', 'MAV Admin ori');
        ResetCalls();
    end;

    local procedure SetRole(Role: Code[20]; SecondRole: Code[20])
    begin
        LowerPermissions.SetExactPermissionSet(Role);
        if SecondRole <> '' then
            LowerPermissions.AddPermissionSet(SecondRole);
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('Maventa Test ori');
    end;

    local procedure ResetCalls()
    begin
        Clear(Statuses);
        Clear(Bodies);
        Clear(Paths);
        Clear(Messages);
        Clear(Questions);
        Calls := 0;
    end;

    local procedure Languages() Values: List of [Integer]
    begin
        Values.Add(1033);
        Values.Add(1039);
    end;

    local procedure Enqueue(Status: Integer; Body: Text)
    begin
        Statuses.Add(Status);
        Bodies.Add(Body);
    end;

    local procedure EnqueueCompany(CompanyId: Text)
    begin
        Enqueue(200, TokenTok);
        Enqueue(200, StrSubstNo(CurrentTok, CompanyId));
    end;

    local procedure EnqueuePreflight()
    begin
        Enqueue(200, TokenTok);
        Enqueue(200, FreeTok);
        Enqueue(200, TokenTok);
        Enqueue(200, '[]');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa HTTP ori", OnBeforeSendRequest, '', false, false)]
    local procedure MockSend(Method: Text; Url: Text; PublicBodyPart: Text; HasToken: Boolean; var Sent: Boolean; var StatusCode: Integer; var Body: Text; var RetryAfter: Text; var Handled: Boolean)
    begin
        Calls += 1;
        Assert.IsTrue(Calls <= Statuses.Count(), 'Unexpected provider request.');
        Paths.Add(Url);
        Sent := true;
        StatusCode := Statuses.Get(Calls);
        Body := Bodies.Get(Calls);
        RetryAfter := '0';
        Handled := true;
    end;

    /// <summary>Person confirmation with explicit yes or cancel.</summary>
    [ConfirmHandler]
    procedure ConfirmPerson(Question: Text[1024]; var Reply: Boolean)
    begin
        Questions.Add(Question);
        Reply := ConfirmAnswer;
    end;

    /// <summary>Records the messages shown to the person.</summary>
    [MessageHandler]
    procedure MessageSeen(Message: Text[1024])
    begin
        Messages.Add(Message);
    end;

    /// <summary>Picks a connection on the Maventa Setup list, or closes it.</summary>
    [ModalPageHandler]
    procedure PickConnection(var Connections: TestPage "Maventa Setup ori")
    var
        Connection: Record "Maventa Setup ori";
    begin
        if PickIndex = 0 then begin
            Connections.Cancel().Invoke();
            exit;
        end;
        Connection.Get(SecondCode);
        Connections.GoToRecord(Connection);
        Connections.OK().Invoke();
    end;
}
