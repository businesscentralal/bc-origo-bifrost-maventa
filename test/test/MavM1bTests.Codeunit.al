namespace Origo.Bifrost.Maventa.Test;

using Origo.Bifrost;
using Origo.Bifrost.Maventa;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>M1b public-dispatch tests in both supported languages, with real capabilities, synthetic HTTP and no outbound network.</summary>
codeunit 99603 "Mav M1b Tests ori"
{
    Subtype = Test;
    TestPermissions = Restrictive;
    TestHttpRequestPolicy = BlockOutboundRequests;
    EventSubscriberInstance = Manual;

    var
        Assert: Codeunit "Library Assert";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        PermissionsMock: Codeunit "Permissions Mock";
        TokenMgt: Codeunit "Maventa Token ori";
        ApprovalMgt: Codeunit "Maventa Approval Mgt ori";
        Statuses: List of [Integer];
        Bodies: List of [Text];
        Methods: List of [Text];
        Paths: List of [Text];
        PublicBodies: List of [Text];
        Calls: Integer;
        VendorCallsInWriteTransaction: Integer;
        Bound: Boolean;
        ConfirmAnswer: Boolean;
        Lcid: Integer;
        ClockOffset: Integer;
        ConnectionCode: Code[20];
        TokenTok: Label '{"access_token":"bift-test-token","token_type":"bearer","expires_in":3600}', Locked = true;
        CurrentTok: Label '{"user":{"email":"bift-test-example-invalid"},"company":{"country":"IS","disabled":false,"id":"00000000-0000-0000-0000-000000000001","bid":"bift-test-user-key"},"scopes":["invented"]}', Locked = true;
        ObservedTok: Label '{"company":{"country":"IS","disabled":false,"company_state":"UNVERIFIED","wizard_done":true}}', Locked = true;
        AuthorizationTok: Label '{"auth_state":"signed","company_state":"verified","auth_email":"bift-test-example-invalid"}', Locked = true;
        VendorTok: Label '{"state":"LINKED"}', Locked = true;
        ShortTokenTok: Label '{"access_token":"bift-test-token","token_type":"bearer","expires_in":30}', Locked = true;

    /// <summary>AC1: every unconfigured branch returns exactly configured=false with zero provider requests in both languages.</summary>
    [Test]
    procedure AC1_Unconfigured()
    var
        Setup: Record "Maventa Setup ori";
        Result: JsonObject;
        TextResult: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Result := Dispatch(false, '{"connectionCode":"XNONE"}');
            Result.WriteTo(TextResult);
            Assert.AreEqual('{"configured":false}', TextResult, 'Missing setup exact result.');
            CreateCustomer();
            Setup.Get(ConnectionCode);
            Setup.Enabled := false;
            Setup.Modify();
            Result := Dispatch(false, Request(false, CreateGuid(), false));
            Result.WriteTo(TextResult);
            Assert.AreEqual('{"configured":false}', TextResult, 'Disabled exact result.');
            Setup.Enabled := true;
            Clear(Setup."Company Reference");
            Setup.Modify();
            Result := Dispatch(false, Request(false, CreateGuid(), false));
            Result.WriteTo(TextResult);
            Assert.AreEqual('{"configured":false}', TextResult, 'Incomplete exact result.');
            Assert.AreEqual(0, Calls, 'No provider requests.');
        end;
    end;

    /// <summary>AC1: a customer reader sees only the fixed contract; current.scopes and undocumented state never pass through.</summary>
    [Test]
    procedure AC1_ReaderAndObservedFixture()
    var
        Fixture: Text;
        Result: JsonObject;
        TextResult: Text;
        Expected: Text;
    begin
        foreach Lcid in Languages() do
            foreach Fixture in Fixtures() do begin
                Initialize();
                CreateCustomer();
                SetRole('BIFROST MAVRead ori');
                Enqueue(200, TokenTok);
                Enqueue(200, Fixture);
                Enqueue(200, AuthorizationTok);
                Enqueue(200, VendorTok);
                Result := Dispatch(false, Request(false, CreateGuid(), false));
                Result.WriteTo(TextResult);
                Expected := '{"environment":"Test","configured":true,"currentCompany":{"country":"IS","disabled":false,"state":"VERIFIED"},"grantedScopes":["company:read","company:write","global"],"authorization":{"authState":"SIGNED","companyState":"VERIFIED"},"vendorLinkStatus":"Linked"}';
                Assert.AreEqual(Expected, TextResult, 'Exact allowlisted result in each language and fixture.');
                Assert.AreEqual(4, Calls, 'One token and exactly three GETs.');
                Assert.AreEqual('POST', Methods.Get(1), 'Token method.');
                Assert.IsTrue(PublicBodies.Get(1).Contains('scope=company:read+company:write+global'), 'Exact read scopes.');
                Assert.AreEqual('https://ax-stage.maventa.com/oauth2/current', Paths.Get(2), 'First read.');
                Assert.AreEqual('https://ax-stage.maventa.com/v1/company/authorization', Paths.Get(3), 'Second read.');
                Assert.AreEqual('https://ax-stage.maventa.com/v1/company/vendors', Paths.Get(4), 'Third read.');
            end;
    end;

    /// <summary>AC1 (verify-close 17.12.2026): a valid short-lived token reports its own scopes, never an empty or older set, and is not reused.</summary>
    [Test]
    procedure AC1_ShortLivedTokenScopes()
    var
        Result: JsonObject;
        TextResult: Text;
        Stale: Boolean;
    begin
        foreach Lcid in Languages() do
            foreach Stale in StaleOptions() do begin
                Initialize();
                CreateCustomer();
                if Stale then begin
                    // An earlier long-lived token for another scope set leaves its scopes on the setup.
                    Enqueue(200, TokenTok);
                    TokenMgt.GetToken(false, ConnectionCode, 'global');
                    Commit();
                end;
                SetRole('BIFROST MAVRead ori');
                Enqueue(200, ShortTokenTok);
                Enqueue(200, CurrentTok);
                Enqueue(200, AuthorizationTok);
                Enqueue(200, VendorTok);
                Result := Dispatch(false, Request(false, CreateGuid(), false));
                Result.WriteTo(TextResult);
                Assert.IsTrue(TextResult.Contains('"grantedScopes":["company:read","company:write","global"]'), 'Scopes of the 30 second token actually used: ' + TextResult);
                Assert.AreEqual(Calls, Statuses.Count(), 'One token and exactly three GETs.');

                // The short-lived token is not cached: the next call acquires a new one.
                Enqueue(200, ShortTokenTok);
                Enqueue(200, CurrentTok);
                Enqueue(200, AuthorizationTok);
                Enqueue(200, VendorTok);
                Result := Dispatch(false, Request(false, CreateGuid(), false));
                Result.WriteTo(TextResult);
                Assert.IsTrue(TextResult.Contains('"grantedScopes":["company:read","company:write","global"]'), 'Scopes on the second call: ' + TextResult);
                Assert.AreEqual(Statuses.Count(), Calls, 'A short-lived token is never reused.');
                Assert.AreEqual('POST', Methods.Get(Calls - 3), 'Second call starts with a new token request.');
            end;
    end;

    /// <summary>AC1: unknown auth and vendor values are UNKNOWN/Unknown, never identifiers or implicit success.</summary>
    [Test]
    procedure AC1_UnknownStates()
    var
        Result: JsonObject;
        TextResult: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            CreateCustomer();
            Enqueue(200, TokenTok);
            Enqueue(200, ObservedTok);
            Enqueue(200, '{"auth_state":"bift-test-user-key","company_state":"bift-test-token"}');
            Enqueue(200, '{"state":"bift-test-user-key"}');
            Result := Dispatch(false, Request(false, CreateGuid(), false));
            Result.WriteTo(TextResult);
            Assert.IsTrue(TextResult.Contains('"authState":"UNKNOWN"'), 'Unknown auth.');
            Assert.IsTrue(TextResult.Contains('"state":"UNKNOWN"'), 'Unknown company state.');
            Assert.IsTrue(TextResult.Contains('"vendorLinkStatus":"Unknown"'), 'Unknown vendor state.');
            AssertNoSecrets(TextResult);
        end;
    end;

    /// <summary>AC1: each failing read refuses the whole result, identifies the failed read and never echoes a key.</summary>
    [Test]
    procedure AC1_EachReadFails()
    var
        Failure: Integer;
        ReadNo: Integer;
        Response: Text;
    begin
        foreach Lcid in Languages() do
            for Failure := 1 to 3 do begin
                Initialize();
                CreateCustomer();
                Enqueue(200, TokenTok);
                for ReadNo := 1 to Failure - 1 do
                    if ReadNo = 1 then
                        Enqueue(200, CurrentTok)
                    else
                        Enqueue(200, AuthorizationTok);
                Enqueue(403, '{"code":"bift-test-token","message":"bift-test-user-key"}');
                Response := DispatchText(false, Request(false, CreateGuid(), false));
                Assert.IsTrue(Response.Contains('"status":"Error"'), 'No partial success: ' + Response);
                Assert.IsTrue(Response.Contains('403'), 'Sanitized HTTP status.');
                Assert.AreEqual(Failure + 1, Calls, 'Stop at the failed read.');
                AssertNoSecrets(Response);
            end;
    end;

    /// <summary>AC1: missing country and wrong boolean type refuse the answer instead of coercing it.</summary>
    [Test]
    procedure AC1_InvalidProviderShape()
    var
        Fixture: Text;
        InvalidFixtures: List of [Text];
        Response: Text;
    begin
        InvalidFixtures.Add('{"company":{"disabled":false}}');
        InvalidFixtures.Add('{"company":{"country":"XX","disabled":false}}');
        InvalidFixtures.Add('{"company":{"country":"IS","disabled":"false"}}');
        foreach Lcid in Languages() do
            foreach Fixture in InvalidFixtures do begin
                Initialize();
                CreateCustomer();
                Enqueue(200, TokenTok);
                Enqueue(200, Fixture);
                Enqueue(200, AuthorizationTok);
                Enqueue(200, VendorTok);
                Response := DispatchText(false, Request(false, CreateGuid(), false));
                Assert.IsTrue(Response.Contains('"status":"Error"'), 'Invalid provider shape: ' + Response);
                Assert.IsFalse(Response.Contains('"configured":true'), 'No partial result.');
            end;
    end;

    /// <summary>AC1/2 invalid input: unknown, absent, null, nonstring, too long and bad UUID all fail before HTTP.</summary>
    [Test]
    procedure AC12_InvalidRequests()
    var
        InvalidRequests: List of [Text];
        Payload: Text;
        Link: Boolean;
        Pass: Integer;
        Response: Text;
    begin
        InvalidRequests.Add('{}');
        InvalidRequests.Add('{"connectionCode":""}');
        InvalidRequests.Add('{"connectionCode":null}');
        InvalidRequests.Add('{"connectionCode":123}');
        InvalidRequests.Add('{"connectionCode":"XXXXXXXXXXXXXXXXXXXXX"}');
        InvalidRequests.Add('{"connectionCode":"X","unknown":true}');
        foreach Lcid in Languages() do
            for Pass := 1 to 2 do begin
                Link := Pass = 2;
                foreach Payload in InvalidRequests do begin
                    Initialize();
                    Response := DispatchText(Link, Payload);
                    Assert.IsTrue(Response.Contains('"status":"Error"'), 'Invalid request: ' + Response);
                    Assert.AreEqual(0, Calls, 'Validation before HTTP.');
                end;
            end;
        Initialize();
        Response := DispatchText(true, '{"connectionCode":"X","approvalId":"bad"}');
        Assert.IsTrue(Response.Contains('"status":"Error"'), 'Bad approval UUID.');
        Assert.AreEqual(0, Calls, 'Bad approval: no HTTP.');
    end;

    /// <summary>AC1 recovery: bounded 429 and 503 read retries; writes never use this policy.</summary>
    [Test]
    procedure AC1_ReadRetries()
    var
        Result: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            CreateCustomer();
            Enqueue(200, TokenTok);
            Enqueue(429, '{}');
            Enqueue(503, '{}');
            Enqueue(200, ObservedTok);
            Enqueue(200, AuthorizationTok);
            Enqueue(200, VendorTok);
            Result := Dispatch(false, Request(false, CreateGuid(), false));
            Assert.AreEqual(6, Calls, 'At most three attempts of the current read.');
        end;
    end;

    /// <summary>AC2: preparation creates one immutable approval and makes zero provider requests.</summary>
    [Test]
    procedure AC2_PrepareAndUnapprovedRefusal()
    var
        Result: JsonObject;
        ApprovalId: Guid;
        Response: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            CreateCustomer();
            Result := Dispatch(true, Request(false, CreateGuid(), false));
            ApprovalId := ReadApprovalId(Result);
            Assert.IsTrue(Result.GetBoolean('approvalRequired'), 'Preparation.');
            Assert.AreEqual('PendingApproval', Result.GetText('status'), 'Pending variant.');
            Assert.IsTrue(Result.GetText('pageReference').Contains('10075937'), 'Filtered approval page.');
            Assert.AreEqual(0, Calls, 'Preparation: no provider call.');
            Response := DispatchText(true, Request(true, ApprovalId, false));
            Assert.IsTrue(Response.Contains('"status":"Error"'), 'No unapproved write: ' + Response);
            Assert.AreEqual(0, Calls, 'Invalid approval before any HTTP.');
        end;
    end;

    /// <summary>AC2: person-approved link sends once, commits a terminal outcome and returns it to duplicates.</summary>
    [Test]
    [HandlerFunctions('ConfirmYes')]
    procedure AC2_LinkAndDuplicate()
    var
        Approval: Record "Maventa Approval ori";
        ApprovalId: Guid;
        Result: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            CreateCustomer();
            ApprovalId := PrepareApproved();
            Enqueue(200, TokenTok);
            Enqueue(201, VendorTok);
            Result := Dispatch(true, Request(true, ApprovalId, false));
            Assert.AreEqual('Linked', Result.GetText('status'), 'Confirmed link.');
            Assert.IsTrue(Result.GetBoolean('linked'), 'Linked true.');
            Assert.AreEqual(2, Result.Keys().Count(), 'Completion has no preparation-only fields.');
            Approval.Get(ApprovalId);
            Assert.AreEqual(Approval.State::Completed, Approval.State, 'Durable completed state.');
            Assert.IsTrue(Approval."Claimed At" <> 0DT, 'Claim precommitted.');
            Assert.AreEqual(201, Approval."Outcome HTTP Status", 'Recorded outcome.');
            Result := Dispatch(true, Request(true, ApprovalId, false));
            Assert.AreEqual('Linked', Result.GetText('status'), 'Recorded duplicate.');
            Assert.AreEqual(2, Calls, 'Duplicate sends neither token nor write.');
            Assert.AreEqual('POST', Methods.Get(2), 'Provider write method.');
            Assert.AreEqual('https://ax-stage.maventa.com/v1/company/vendors', Paths.Get(2), 'Provider write path.');
            Assert.AreEqual(0, VendorCallsInWriteTransaction, 'No database write transaction is open at the provider write after a token refresh.');
        end;
    end;

    /// <summary>AC2 recovery: uncertain POST is never repeated; later dispatches only reconcile.</summary>
    [Test]
    [HandlerFunctions('ConfirmYes')]
    procedure AC2_UnknownThenReconciles()
    var
        ApprovalId: Guid;
        Result: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            CreateCustomer();
            ApprovalId := PrepareApproved();
            Enqueue(200, TokenTok);
            Enqueue(0, '');
            Enqueue(200, '{"state":"uncertain"}');
            Result := Dispatch(true, Request(true, ApprovalId, false));
            Assert.AreEqual('Unknown', Result.GetText('status'), 'Uncertain outcome is preserved.');
            Enqueue(200, VendorTok);
            Result := Dispatch(true, Request(true, ApprovalId, false));
            Assert.AreEqual('Linked', Result.GetText('status'), 'Later reconciliation.');
            Assert.AreEqual(4, Calls, 'Token, one POST and two GETs.');
            Assert.AreEqual('GET', Methods.Get(3), 'First reconciliation.');
            Assert.AreEqual('GET', Methods.Get(4), 'Later reconciliation, never POST.');
            Assert.AreEqual(0, VendorCallsInWriteTransaction, 'No database write transaction is open at the provider write or reconciliation reads.');
        end;
    end;

    /// <summary>AC2: rejected provider write records Failed and duplicate returns the recorded refusal without HTTP.</summary>
    [Test]
    [HandlerFunctions('ConfirmYes')]
    procedure AC2_FailedNeverRetries()
    var
        ApprovalId: Guid;
        Response: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            CreateCustomer();
            ApprovalId := PrepareApproved();
            Enqueue(200, TokenTok);
            Enqueue(422, '{"code":"bift-test-token"}');
            Response := DispatchText(true, Request(true, ApprovalId, false));
            Assert.IsTrue(Response.Contains('422'), 'Failed outcome.');
            Response := DispatchText(true, Request(true, ApprovalId, false));
            Assert.IsTrue(Response.Contains('422'), 'Recorded failure.');
            Assert.AreEqual(2, Calls, 'Never a second POST.');
            AssertNoSecrets(Response);
        end;
    end;

    /// <summary>AC2: a changed vendor secret invalidates the immutable approval before HTTP.</summary>
    [Test]
    [HandlerFunctions('ConfirmYes')]
    procedure AC2_CredentialChanged()
    var
        ApprovalId: Guid;
        Response: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            CreateCustomer();
            ApprovalId := PrepareApproved();
            TokenMgt.StoreKey(false, ConnectionCode, true, SecretText.SecretStrSubstNo('bift-test-changed-vendor'));
            Response := DispatchText(true, Request(true, ApprovalId, false));
            Assert.IsTrue(Response.Contains('"status":"Error"'), 'Changed credential refused.');
            Assert.AreEqual(0, Calls, 'Changed credential: no HTTP.');
        end;
    end;

    /// <summary>AC3/4: customer reader can read status, cannot link or access partner setup or company links.</summary>
    [Test]
    procedure AC34_CustomerPermissionBoundaries()
    var
        CompanyLink: Record "Maventa Company Link ori";
        PartnerSetup: Record "Maventa Partner Setup ori";
        Setup: Record "Maventa Setup ori";
        Response: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            SetRole('BIFROST MAVRead ori');
            Assert.IsTrue(Setup.ReadPermission(), 'Reader can inspect setup.');
            Assert.IsFalse(Setup.WritePermission(), 'Provider company:write never grants BC write.');
            Assert.IsFalse(CompanyLink.ReadPermission(), 'Customer cannot read partner company links.');
            Assert.IsFalse(CompanyLink.WritePermission(), 'Customer cannot write partner company links.');
            Assert.IsFalse(PartnerSetup.ReadPermission(), 'Customer cannot inspect partner setup.');
            Response := DispatchText(true, '{"connectionCode":"XNONE"}');
            Assert.IsTrue(Response.Contains('"status":"Error"'), 'Reader cannot link.');
            Assert.AreEqual(0, Calls, 'Permission refusal before HTTP.');
            SetRole('MAV Admin ori');
            Assert.IsFalse(CompanyLink.ReadPermission(), 'Customer admin cannot read partner company links.');
            Assert.IsFalse(PartnerSetup.ReadPermission(), 'Customer admin cannot inspect partner setup.');
        end;
    end;

    /// <summary>AC4: explicit Partner Read grants only per-company link reads; generic writes are restricted even with force.</summary>
    [Test]
    procedure AC4_PartnerReadAndWriteGuard()
    var
        CompanyLink: Record "Maventa Company Link ori";
        TempArgument: Record "Message Argument ori" temporary;
    begin
        Initialize();
        SetRole('MAV PtnrRead ori');
        Assert.IsTrue(CompanyLink.ReadPermission(), 'Explicit partner read.');
        Assert.IsFalse(CompanyLink.WritePermission(), 'Partner Read cannot write.');
        Assert.IsTrue(TempArgument.IsTableWriteRestrictedForDataRecords(Database::"Maventa Company Link ori", true), 'Force never bypasses generic write restriction.');
    end;

    /// <summary>AC2: precommitted claims return InProgress to a duplicate and never send a second POST.</summary>
    [Test]
    [HandlerFunctions('ConfirmYes')]
    procedure AC2_InProgressClaim()
    var
        Setup: Record "Maventa Setup ori";
        Approval: Record "Maventa Approval ori";
        ApprovalId: Guid;
        Canonical: Text;
        Result: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            CreateCustomer();
            ApprovalId := PrepareApproved();
            Canonical := Request(false, ApprovalId, false);
            Setup.Get(ConnectionCode);
            Assert.IsTrue(ApprovalMgt.ConsumeByApprovalId(ApprovalId, ConnectionCode, Canonical, Setup."Timeout Milliseconds", Approval), 'First claim.');
            Assert.IsFalse(ApprovalMgt.ConsumeByApprovalId(ApprovalId, ConnectionCode, Canonical, Setup."Timeout Milliseconds", Approval), 'Second claim never sends.');
            Result := Dispatch(true, Request(true, ApprovalId, false));
            Assert.AreEqual('InProgress', Result.GetText('status'), 'Live claim is not reused.');
            Assert.AreEqual(0, Calls, 'Live claim duplicate: no HTTP.');
        end;
    end;

    /// <summary>AC2: a stale claim survives session loss and is reconciled without replaying the POST.</summary>
    [Test]
    [HandlerFunctions('ConfirmYes')]
    procedure AC2_StaleClaimReconciles()
    var
        Setup: Record "Maventa Setup ori";
        Approval: Record "Maventa Approval ori";
        ApprovalId: Guid;
        Result: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            CreateCustomer();
            ApprovalId := PrepareApproved();
            Setup.Get(ConnectionCode);
            Assert.IsTrue(ApprovalMgt.ConsumeByApprovalId(ApprovalId, ConnectionCode, Request(false, ApprovalId, false), Setup."Timeout Milliseconds", Approval), 'First claim.');
            ClockOffset := 120000;
            Enqueue(200, TokenTok);
            Enqueue(200, VendorTok);
            Result := Dispatch(true, Request(true, ApprovalId, false));
            Assert.AreEqual('Linked', Result.GetText('status'), 'Stale claim reconciles.');
            Assert.AreEqual(2, Calls, 'Token and GET only.');
            Assert.AreEqual('GET', Methods.Get(2), 'No POST after session loss.');
        end;
    end;

    /// <summary>AC2: approval from another connection is refused before HTTP.</summary>
    [Test]
    [HandlerFunctions('ConfirmYes')]
    procedure AC2_ForeignConnectionRefuses()
    var
        ApprovalId: Guid;
        Response: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            CreateCustomer();
            ApprovalId := PrepareApproved();
            CreateCustomer();
            Response := DispatchText(true, Request(true, ApprovalId, false));
            Assert.IsTrue(Response.Contains('"status":"Error"'), 'Foreign connection refused.');
            Assert.AreEqual(0, Calls, 'Foreign approval never reaches HTTP.');
        end;
    end;

    /// <summary>AC2 person confirmation: Unlink defaults to Cancel and cancellation sends zero HTTP.</summary>
    [Test]
    [HandlerFunctions('ConfirmCancel')]
    procedure AC2_UnlinkCancel()
    var
        Setup: Record "Maventa Setup ori";
        SetupPage: TestPage "Maventa Setup ori";
        OriginalLanguage: Integer;
    begin
        OriginalLanguage := GlobalLanguage();
        foreach Lcid in Languages() do begin
            GlobalLanguage(Lcid);
            Initialize();
            CreateCustomer();
            Setup.Get(ConnectionCode);
            SetupPage.OpenEdit();
            SetupPage.GoToRecord(Setup);
            SetupPage.UnlinkVendor.Invoke();
            SetupPage.Close();
            Assert.AreEqual(0, Calls, 'Cancel prevents every provider call.');
        end;
        GlobalLanguage(OriginalLanguage);
    end;

    /// <summary>AC2: person-confirmed Unlink makes one DELETE and reads the result; Unknown offers refresh rather than a resend.</summary>
    [Test]
    [HandlerFunctions('ConfirmYes,StatusMessage')]
    procedure AC2_UnlinkConfirmedOnce()
    var
        Setup: Record "Maventa Setup ori";
        SetupPage: TestPage "Maventa Setup ori";
        OriginalLanguage: Integer;
    begin
        OriginalLanguage := GlobalLanguage();
        foreach Lcid in Languages() do begin
            GlobalLanguage(Lcid);
            Initialize();
            CreateCustomer();
            Setup.Get(ConnectionCode);
            Enqueue(200, TokenTok);
            Enqueue(204, '');
            Enqueue(200, '{"state":"unknown-unlinked-fixture"}');
            ConfirmAnswer := true;
            SetupPage.OpenEdit();
            SetupPage.GoToRecord(Setup);
            SetupPage.UnlinkVendor.Invoke();
            SetupPage.Close();
            Assert.AreEqual(3, Calls, 'Token, DELETE, status GET.');
            Assert.AreEqual('DELETE', Methods.Get(2), 'Only person action can delete.');
            Assert.AreEqual('GET', Methods.Get(3), 'Read the resulting status.');
            Assert.AreEqual(0, VendorCallsInWriteTransaction, 'No database write transaction is open at the unlink write or status read.');
        end;
        GlobalLanguage(OriginalLanguage);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa Approval Mgt ori", OnReadApprovalClock, '', false, false)]
    local procedure MockClock(var Now: DateTime)
    begin
        Now += ClockOffset;
    end;

    /// <summary>Checks the actual default and cancels the person-operated action.</summary>
    [ConfirmHandler]
    procedure ConfirmCancel(Question: Text[1024]; var Reply: Boolean)
    begin
        Assert.IsFalse(Reply, 'Confirmation defaults to Cancel.');
        Reply := false;
    end;

    /// <summary>Checks that the person sees a status and recovery step without credentials.</summary>
    [MessageHandler]
    procedure StatusMessage(Value: Text[1024])
    begin
        AssertNoSecrets(Value);
        Assert.IsTrue(Value.Contains('Unknown'), 'Unpinned state remains Unknown.');
    end;

    /// <summary>AC2 ruling: Vendor.Link always commits, including a public dispatch with Omit Commit requested.</summary>
    [Test]
    [HandlerFunctions('ConfirmYes')]
    procedure AC2_OmitCommitStillCommits()
    var
        Dispatcher: Codeunit "Dispatcher ori";
        RequestContent: BigText;
        ResponseContent: BigText;
        ResponseType: Text[100];
        ResponseText: Text;
        Response: JsonObject;
        Result: JsonObject;
        ApprovalId: Guid;
        OriginalLanguage: Integer;
    begin
        OriginalLanguage := GlobalLanguage();
        foreach Lcid in Languages() do begin
            GlobalLanguage(Lcid);
            Initialize();
            CreateCustomer();
            RequestContent.AddText(Request(false, CreateGuid(), false));
            Dispatcher.Execute(Enum::"Message Type ori"::"Maventa.Vendor.Link", Enum::"Message Version ori"::"1.0", '', 'X-M1B-TEST', 'text/json', RequestContent, ResponseContent, ResponseType, true);
            ResponseContent.GetSubText(ResponseText, 1);
            Response.ReadFrom(ResponseText);
            Assert.AreEqual('Success', Response.GetText('status'), ResponseText);
            Result := Response.GetObject('result');
            ApprovalId := ReadApprovalId(Result);
            ConfirmAnswer := true;
            ApprovalMgt.Approve(ApprovalId);
            Commit();
            Enqueue(200, TokenTok);
            Enqueue(201, VendorTok);
            Clear(RequestContent);
            Clear(ResponseContent);
            RequestContent.AddText(Request(true, ApprovalId, false));
            Dispatcher.Execute(Enum::"Message Type ori"::"Maventa.Vendor.Link", Enum::"Message Version ori"::"1.0", '', 'X-M1B-TEST', 'text/json', RequestContent, ResponseContent, ResponseType, true);
            ResponseContent.GetSubText(ResponseText, 1);
            Clear(Response);
            Response.ReadFrom(ResponseText);
            Assert.AreEqual('Success', Response.GetText('status'), ResponseText);
            Result := Response.GetObject('result');
            Assert.AreEqual('Linked', Result.GetText('status'), 'Omit Commit cannot defer the provider claim/outcome.');
            Clear(RequestContent);
            Clear(ResponseContent);
        end;
        GlobalLanguage(OriginalLanguage);
    end;

    /// <summary>Help: both message types describe themselves in the caller language, with distinct English and Icelandic text.</summary>
    [Test]
    procedure Help_DescriptionKeywordsAndSelection_1033_1039()
    var
        ConnGet: Codeunit "Mav Conn Get Impl ori";
        VendorLink: Codeunit "Mav Vendor Link Impl ori";
        English: List of [Text];
        Icelandic: List of [Text];
        OriginalLanguage: Integer;
        Index: Integer;
    begin
        OriginalLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        English.Add(ConnGet.GetDescription());
        English.Add(ConnGet.GetKeywords());
        English.Add(ConnGet.GetSelectionDescription());
        English.Add(VendorLink.GetDescription());
        English.Add(VendorLink.GetKeywords());
        English.Add(VendorLink.GetSelectionDescription());
        GlobalLanguage(1039);
        Icelandic.Add(ConnGet.GetDescription());
        Icelandic.Add(ConnGet.GetKeywords());
        Icelandic.Add(ConnGet.GetSelectionDescription());
        Icelandic.Add(VendorLink.GetDescription());
        Icelandic.Add(VendorLink.GetKeywords());
        Icelandic.Add(VendorLink.GetSelectionDescription());
        GlobalLanguage(OriginalLanguage);
        for Index := 1 to English.Count() do begin
            Assert.AreNotEqual('', English.Get(Index), 'English help text ' + Format(Index));
            Assert.AreNotEqual('', Icelandic.Get(Index), 'Icelandic help text ' + Format(Index));
            Assert.AreNotEqual(English.Get(Index), Icelandic.Get(Index), 'Icelandic help text must be translated ' + Format(Index));
        end;
        Assert.IsTrue(StrLen(English.Get(1)) <= 250, 'Description length 250.');
        Assert.IsTrue(StrLen(Icelandic.Get(4)) <= 250, 'Description length 250.');
        Assert.AreNotEqual(English.Get(1), English.Get(4), 'Each type has its own description.');
        Assert.AreEqual(English.Get(1), English.Get(3), 'Selection text follows the description.');
        Assert.AreEqual(English.Get(4), English.Get(6), 'Selection text follows the description.');
    end;

    /// <summary>Help: every contract chapter exists for both types and never carries a secret or a user detail.</summary>
    [Test]
    procedure Help_ContractChapters_BothTypes()
    var
        Parts: Codeunit "Maventa Contract Parts ori";
        Chapter: JsonObject;
        ChapterList: JsonArray;
        Overview: Text;
        Notes: Text;
        Link: Boolean;
        Pass: Integer;
        Text: Text;
    begin
        for Pass := 1 to 2 do begin
            Link := Pass = 2;
            Assert.IsTrue(Parts.GetEnvelope(Link, Chapter), 'Envelope.');
            Chapter.WriteTo(Text);
            AssertNoSecrets(Text);
            Clear(Chapter);
            Assert.IsFalse(Parts.GetTarget(Link, ChapterList), 'No target chapter.');
            Assert.IsTrue(Parts.GetParameters(Link, ChapterList), 'Parameters.');
            Assert.IsTrue(ChapterList.Count() >= 1, 'Parameter list.');
            Assert.IsTrue(Parts.GetResponse(Link, Chapter), 'Response.');
            Chapter.WriteTo(Text);
            AssertNoSecrets(Text);
            Clear(Chapter);
            Assert.IsTrue(Parts.GetErrors(Link, ChapterList), 'Errors.');
            Assert.IsTrue(Parts.GetEffect(Link, Chapter), 'Effect.');
            Assert.IsTrue(Parts.GetMetering(Link, Chapter), 'Metering.');
            Assert.IsTrue(Parts.GetRelated(Link, ChapterList), 'Related.');
            Assert.IsTrue(Parts.GetWorkflow(Link, Chapter), 'Workflow.');
            Assert.IsTrue(Parts.GetExamples(Link, ChapterList), 'Examples.');
            Assert.IsTrue(Parts.GetOverview(Link, Overview), 'Overview.');
            Assert.AreNotEqual('', Overview, 'Overview text.');
            Assert.IsTrue(Parts.GetNotes(Link, Notes), 'Notes.');
            Assert.AreNotEqual('', Notes, 'Notes text.');
            AssertNoSecrets(Overview + Notes);
        end;
    end;

    /// <summary>Refusal: without the customer capability both types refuse before HTTP, in both languages, with a language-specific message.</summary>
    [Test]
    procedure Help_CapabilityRefusal_1033_1039()
    var
        Response: Text;
        English: Text;
        Link: Boolean;
        Pass: Integer;
    begin
        for Pass := 1 to 2 do begin
            Link := Pass = 2;
            Lcid := 1033;
            Initialize();
            LowerPermissions.SetExactPermissionSet('BIFROST API ori');
            LowerPermissions.AddPermissionSet('Maventa Test ori');
            English := DispatchText(Link, '{"connectionCode":"XNONE"}');
            Assert.IsTrue(English.Contains('"status":"Error"'), 'English refusal: ' + English);
            Lcid := 1039;
            Initialize();
            LowerPermissions.SetExactPermissionSet('BIFROST API ori');
            LowerPermissions.AddPermissionSet('Maventa Test ori');
            Response := DispatchText(Link, '{"connectionCode":"XNONE"}');
            Assert.IsTrue(Response.Contains('"status":"Error"'), 'Icelandic refusal: ' + Response);
            Assert.AreNotEqual(English, Response, 'Refusal text is translated.');
            Assert.AreEqual(0, Calls, 'Refusal before HTTP.');
        end;
    end;

    local procedure Languages() Values: List of [Integer]
    begin
        Values.Add(1033);
        Values.Add(1039);
    end;

    local procedure StaleOptions() Values: List of [Boolean]
    begin
        Values.Add(false);
        Values.Add(true);
    end;

    local procedure Fixtures() Values: List of [Text]
    begin
        Values.Add(CurrentTok);
        Values.Add(ObservedTok);
    end;

    /// <summary>Issue 37 AC1/2: the person-approved vendor link error includes a sanitized persisted reason.</summary>
    [Test]
    [HandlerFunctions('ConfirmYes')]
    procedure Refusal_StatusReasonReplay()
    var
        Approval: Record "Maventa Approval ori";
        ApprovalId: Guid;
        Response: Text;
        Status: Integer;
    begin
        foreach Lcid in Languages() do
            foreach Status in RefusalStatuses() do begin
                Initialize();
                CreateCustomer();
                ApprovalId := PrepareApproved();
                Enqueue(200, TokenTok);
                Enqueue(Status, '{"code":"invalid_request","message":"vendor invalid x@example.invalid 1234-5678 abcdefghijklmnopqrstuvwx 00000000-0000-0000-0000-000000000111","details":["email x@example.invalid is wrong for ' + ConnectionCode + '","recipient_post_code is missing for 410101-2345 bift-test-user-key"]}');
                Response := DispatchText(true, Request(true, ApprovalId, false));
                Assert.IsTrue(Response.Contains('vendor invalid'), 'Reason included in error.');
                AssertDetails(Response);
                Assert.IsFalse(Response.Contains('@') or Response.Contains('1234') or Response.Contains('abcdefghijkl'), 'Patterns absent.');
                Approval.Get(ApprovalId);
                Assert.AreEqual(Status, Approval."Outcome HTTP Status", 'Status persisted.');
                Assert.IsTrue(Approval."Refusal Reason".Contains('vendor invalid'), 'Reason persisted.');
                AssertDetails(Approval."Refusal Reason");
                Response := DispatchText(true, Request(true, ApprovalId, false));
                Assert.AreEqual(2, Calls, 'No repeated link.');
            end;
    end;

    local procedure AssertDetails(Value: Text)
    begin
        Assert.IsTrue(Value.Contains('; email *** is wrong for ***; recipient_post_code is missing for *** ***'), 'Both details texts, cleaned: ' + Value);
        Assert.IsFalse(Value.Contains(ConnectionCode) or Value.Contains('410101') or Value.Contains('bift-test-user-key'), 'No echoed value in details.');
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
        Clear(Statuses);
        Clear(Bodies);
        Clear(Methods);
        Clear(Paths);
        Clear(PublicBodies);
        Calls := 0;
        VendorCallsInWriteTransaction := 0;
        ClockOffset := 0;
        SetRole('MAV Admin ori');
    end;

    local procedure SetRole(Role: Code[20])
    begin
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Permission mocking must be active.');
        LowerPermissions.SetExactPermissionSet(Role);
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('Maventa Test ori');
    end;

    local procedure CreateCustomer()
    var
        Setup: Record "Maventa Setup ori";
    begin
        ConnectionCode := CopyStr('X' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, 20);
        Setup.Init();
        Setup.Code := ConnectionCode;
        Setup.Insert(true);
        Setup.Validate("Company Reference", CreateGuid());
        Setup.Modify(true);
        TokenMgt.StoreKey(false, ConnectionCode, false, SecretText.SecretStrSubstNo('bift-test-user-key'));
        TokenMgt.StoreKey(false, ConnectionCode, true, SecretText.SecretStrSubstNo('bift-test-vendor-key'));
        Setup.Get(ConnectionCode);
        Setup.Validate(Enabled, true);
        Setup.Modify(true);
        Commit();
    end;

    local procedure PrepareApproved(): Guid
    var
        Result: JsonObject;
        ApprovalId: Guid;
    begin
        Result := Dispatch(true, Request(false, CreateGuid(), false));
        ApprovalId := ReadApprovalId(Result);
        ConfirmAnswer := true;
        ApprovalMgt.Approve(ApprovalId);
        Commit();
        exit(ApprovalId);
    end;

    local procedure Request(WithApproval: Boolean; ApprovalId: Guid; UnknownField: Boolean) Payload: Text
    var
        Data: JsonObject;
    begin
        Data.Add('connectionCode', ConnectionCode);
        if WithApproval then
            Data.Add('approvalId', LowerCase(Format(ApprovalId, 0, 4)));
        if UnknownField then
            Data.Add('extra', true);
        Data.WriteTo(Payload);
    end;

    local procedure Dispatch(Link: Boolean; Payload: Text): JsonObject
    var
        Response: JsonObject;
        ResponseText: Text;
    begin
        ResponseText := DispatchText(Link, Payload);
        Assert.IsTrue(Response.ReadFrom(ResponseText), 'JSON response: ' + ResponseText);
        Assert.AreEqual('Success', Response.GetText('status'), ResponseText);
        exit(Response.GetObject('result'));
    end;

    local procedure DispatchText(Link: Boolean; Payload: Text) ResponseText: Text
    var
        Dispatcher: Codeunit "Dispatcher ori";
        RequestContent: BigText;
        ResponseContent: BigText;
        ContentType: Text[100];
        MessageId: Guid;
        EmptyTask: Guid;
        ResponseTime: Duration;
        MessageType: Enum "Message Type ori";
    begin
        if Link then
            MessageType := MessageType::"Maventa.Vendor.Link"
        else
            MessageType := MessageType::"Maventa.Connection.Get";
        RequestContent.AddText(Payload);
        Dispatcher.EnqueueAndProcess(MessageType, Enum::"Message Version ori"::"1.0", '', 'X-M1B-TEST', 'text/json', RequestContent, EmptyTask, Lcid, MessageId, ResponseContent, ContentType, ResponseTime);
        ResponseContent.GetSubText(ResponseText, 1);
        AssertNoSecrets(ResponseText);
    end;

    local procedure AssertNoSecrets(Value: Text)
    begin
        Assert.IsFalse(Value.Contains('bift-test-token'), 'Token never returned.');
        Assert.IsFalse(Value.Contains('bift-test-user-key'), 'User key never returned.');
        Assert.IsFalse(Value.Contains('bift-test-vendor-key'), 'Vendor key never returned.');
        Assert.IsFalse(Value.Contains('bift-test-example-invalid'), 'Email never returned.');
    end;

    local procedure Enqueue(Status: Integer; Body: Text)
    begin
        Statuses.Add(Status);
        Bodies.Add(Body);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa HTTP ori", OnBeforeSendRequest, '', false, false)]
    local procedure MockSend(Method: Text; Url: Text; PublicBodyPart: Text; HasToken: Boolean; var Sent: Boolean; var StatusCode: Integer; var Body: Text; var RetryAfter: Text; var Handled: Boolean)
    begin
        Calls += 1;
        Assert.IsTrue(Calls <= Statuses.Count(), 'Unexpected provider call: ' + Method + ' ' + Url);
        Methods.Add(Method);
        Paths.Add(Url);
        PublicBodies.Add(PublicBodyPart);
        if HasToken and Url.EndsWith('/v1/company/vendors') and Database.IsInWriteTransaction() then
            VendorCallsInWriteTransaction += 1;
        Sent := Statuses.Get(Calls) <> 0;
        StatusCode := Statuses.Get(Calls);
        Body := Bodies.Get(Calls);
        RetryAfter := '0';
        Handled := true;
    end;

    /// <summary>Confirms only in tests running the actual person approval path.</summary>
    [ConfirmHandler]
    procedure ConfirmYes(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := ConfirmAnswer;
    end;
    local procedure ReadApprovalId(Result: JsonObject) ApprovalId: Guid
    begin
        Evaluate(ApprovalId, Result.GetText('approvalId'));
    end;
}
