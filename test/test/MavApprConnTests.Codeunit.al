namespace Origo.Bifrost.Maventa.Test;

using Microsoft.Sales.Customer;
using Origo.Bifrost;
using Origo.Bifrost.Maventa;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>
/// Issue 45: an approval belongs to one connection record, not to its code. Both connection kinds, both languages, real capabilities,
/// synthetic HTTP and no outbound network.
/// </summary>
codeunit 99626 "Mav Appr Conn Tests ori"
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
        Calls: Integer;
        VendorWrites: Integer;
        Lcid: Integer;
        Bound: Boolean;
        ReplaceAtToken: Boolean;
        ConnectionCode: Code[20];
        OnboardingId: Guid;
        TokenTok: Label '{"access_token":"bift-test-token","token_type":"bearer","expires_in":3600}', Locked = true;
        CanonicalTok: Label '{"x":1}', Locked = true;
        OperationTok: Label 'Maventa.Test.Write', Locked = true;
        VendorLinkTok: Label 'Maventa.Vendor.Link', Locked = true;
        UserCreateTok: Label 'Maventa.PartnerUser.Create', Locked = true;
        CompanyCreateTok: Label 'Maventa.PartnerCompany.Create', Locked = true;

    /// <summary>AC1/AC3: deleting a customer connection closes its open approvals only; the finished ones stay.</summary>
    [Test]
    [HandlerFunctions('ConfirmYes')]
    procedure AC3_Customer_DeleteClosesOpenOnly()
    begin
        VerifyDeleteClosesOpenOnly(false);
    end;

    /// <summary>AC2/AC3: deleting a partner connection closes its open approvals only; the finished ones stay.</summary>
    [Test]
    [HandlerFunctions('ConfirmYes')]
    procedure AC3_Partner_DeleteClosesOpenOnly()
    begin
        VerifyDeleteClosesOpenOnly(true);
    end;

    /// <summary>AC1: after deletion and re-creation with the same revision, a Pending customer approval cannot be approved.</summary>
    [Test]
    procedure AC1_Customer_PendingNotApprovable()
    begin
        VerifyPendingNotApprovable(false, true);
    end;

    /// <summary>AC2: after deletion and re-creation with the same revision, a Pending partner approval cannot be approved.</summary>
    [Test]
    procedure AC2_Partner_PendingNotApprovable()
    begin
        VerifyPendingNotApprovable(true, true);
    end;

    /// <summary>AC1: the record check alone refuses a Pending customer approval that deletion left open.</summary>
    [Test]
    procedure AC1_Customer_PendingRecordCheckAlone()
    begin
        VerifyPendingNotApprovable(false, false);
    end;

    /// <summary>AC2: the record check alone refuses a Pending partner approval that deletion left open.</summary>
    [Test]
    procedure AC2_Partner_PendingRecordCheckAlone()
    begin
        VerifyPendingNotApprovable(true, false);
    end;

    /// <summary>AC1: an Approved Vendor.Link approval of the deleted record is refused with no provider call.</summary>
    [Test]
    [HandlerFunctions('ConfirmYes')]
    procedure AC1_Customer_ApprovedNotUsable()
    begin
        VerifyApprovedNotUsable(VendorLinkTok, true);
    end;

    /// <summary>AC2: an Approved PartnerUser.Create approval of the deleted record is refused with no provider call.</summary>
    [Test]
    [HandlerFunctions('ConfirmYes')]
    procedure AC2_Partner_ApprovedNotUsable()
    begin
        VerifyApprovedNotUsable(UserCreateTok, true);
    end;

    /// <summary>AC1: the record check alone refuses an Approved Vendor.Link approval that deletion left open.</summary>
    [Test]
    [HandlerFunctions('ConfirmYes')]
    procedure AC1_Customer_ApprovedRecordCheckAlone()
    begin
        VerifyApprovedNotUsable(VendorLinkTok, false);
    end;

    /// <summary>AC2: the record check alone refuses an Approved PartnerUser.Create approval that deletion left open.</summary>
    [Test]
    [HandlerFunctions('ConfirmYes')]
    procedure AC2_Partner_ApprovedRecordCheckAlone()
    begin
        VerifyApprovedNotUsable(UserCreateTok, false);
    end;

    /// <summary>AC2: PartnerCompany.Create refuses before its FREE preflight, so no read reaches the provider either.</summary>
    [Test]
    [HandlerFunctions('ConfirmYes')]
    procedure AC2_PartnerCompany_NoPreflight()
    begin
        VerifyApprovedNotUsable(CompanyCreateTok, false);
    end;

    /// <summary>AC1/AC2: the request-id path refuses an approval of the deleted record for both kinds.</summary>
    [Test]
    [HandlerFunctions('ConfirmYes')]
    procedure AC12_ConsumeByRequestIdRefuses()
    var
        Approval: Record "Maventa Approval ori";
        ApprovalId: Guid;
        RequestId: Guid;
        Partner: Boolean;
    begin
        foreach Lcid in Languages() do
            foreach Partner in Kinds() do begin
                Initialize(Partner);
                RequestId := CreateGuid();
                ApprovalId := ApprovalMgt.CreatePending(Partner, ConnectionCode, OperationTok, RequestId, 'x', CanonicalTok);
                ApprovalMgt.Approve(ApprovalId);
                Commit();
                Recreate(Partner, false);
                asserterror ApprovalMgt.Consume(Partner, ConnectionCode, OperationTok, RequestId, CanonicalTok);
                AssertReplaced(GetLastErrorText());
                Approval.Get(ApprovalId);
                Assert.AreEqual(Approval.State::Approved, Approval.State, 'Never consumed.');
                Cleanup();
            end;
    end;

    /// <summary>Clarification 1: an approval without a stored record never allows a new write, but a claimed one still replays.</summary>
    [Test]
    procedure Clarify1_EmptySystemId()
    var
        Approval: Record "Maventa Approval ori";
        ApprovalId: Guid;
        RequestId: Guid;
        Partner: Boolean;
        State: Enum "Maventa Approval State ori";
    begin
        foreach Lcid in Languages() do
            foreach Partner in Kinds() do begin
                Initialize(Partner);
                RequestId := CreateGuid();
                ApprovalId := ApprovalMgt.CreatePending(Partner, ConnectionCode, OperationTok, RequestId, 'x', CanonicalTok);
                SetApproval(ApprovalId, State::Pending, true);
                asserterror ApprovalMgt.Approve(ApprovalId);
                AssertReplaced(GetLastErrorText());
                SetApproval(ApprovalId, State::Approved, true);
                asserterror ApprovalMgt.ConsumeOperationByApprovalId(Partner, OperationTok, ApprovalId, ConnectionCode, CanonicalTok, 30000, Approval);
                AssertReplaced(GetLastErrorText());
                foreach State in ClaimedStates() do begin
                    SetApproval(ApprovalId, State, true);
                    Assert.IsFalse(ApprovalMgt.ConsumeOperationByApprovalId(Partner, OperationTok, ApprovalId, ConnectionCode, CanonicalTok, 30000, Approval), 'A claimed approval never sends again.');
                    Assert.AreEqual(ApprovalId, ApprovalMgt.CreatePending(Partner, ConnectionCode, OperationTok, RequestId, 'x', CanonicalTok), 'The claimed intent is still found.');
                end;
                Cleanup();
            end;
    end;

    /// <summary>Clarification 3: preparing the same request again for the new record is refused instead of returning a dead approval id.</summary>
    [Test]
    [HandlerFunctions('ConfirmYes')]
    procedure Clarify3_PrepareAgainRefused()
    var
        Approval: Record "Maventa Approval ori";
        RequestId: Guid;
        NewId: Guid;
        OldId: Guid;
        Partner: Boolean;
        WithTrigger: Boolean;
    begin
        foreach Lcid in Languages() do
            foreach Partner in Kinds() do
                foreach WithTrigger in Options() do begin
                    Initialize(Partner);
                    RequestId := CreateGuid();
                    OldId := ApprovalMgt.CreatePending(Partner, ConnectionCode, OperationTok, RequestId, 'x', CanonicalTok);
                    Commit();
                    Recreate(Partner, WithTrigger);
                    asserterror ApprovalMgt.CreatePending(Partner, ConnectionCode, OperationTok, RequestId, 'x', CanonicalTok);
                    AssertReplaced(GetLastErrorText());
                    // A new request on the new record follows the normal path.
                    RequestId := CreateGuid();
                    NewId := ApprovalMgt.CreatePending(Partner, ConnectionCode, OperationTok, RequestId, 'x', CanonicalTok);
                    Assert.AreNotEqual(OldId, NewId, 'New approval.');
                    ApprovalMgt.Approve(NewId);
                    ApprovalMgt.Consume(Partner, ConnectionCode, OperationTok, RequestId, CanonicalTok);
                    Approval.Get(NewId);
                    Assert.AreEqual(Approval.State::Consumed, Approval.State, 'Normal path on the new connection.');
                    Cleanup();
                end;
    end;

    /// <summary>Clarification 3: deleting a partner connection is no way around an uncertain create.</summary>
    [Test]
    [HandlerFunctions('ConfirmYes')]
    procedure Clarify3_UnresolvedCreateStillBlocks()
    var
        Approval: Record "Maventa Approval ori";
        ApprovalId: Guid;
        Response: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize(true);
            ApprovalId := PrepareApproved(UserCreateTok);
            SetApproval(ApprovalId, Approval.State::Unknown, false);
            Recreate(true, true);
            OnboardingId := CreateGuid();
            Response := DispatchText(UserCreateTok, Request(UserCreateTok));
            Assert.IsTrue(Response.Contains('"status":"Error"'), 'Unresolved create blocks the partner code: ' + Response);
            Assert.AreEqual(0, Calls, 'No provider call.');
            Cleanup();
        end;
    end;

    /// <summary>Clarification 4: a connection replaced between the claim and the provider write records Failed and sends nothing.</summary>
    [Test]
    [HandlerFunctions('ConfirmYes')]
    procedure Clarify4_ReplacedAfterClaim()
    var
        Approval: Record "Maventa Approval ori";
        ApprovalId: Guid;
        Payload: JsonObject;
        Response: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize(false);
            ApprovalId := PrepareApproved(VendorLinkTok);
            Enqueue(200, TokenTok);
            Enqueue(201, '{"state":"LINKED"}');
            ReplaceAtToken := true;
            Payload := Request(VendorLinkTok);
            Payload.Add('approvalId', LowerCase(Format(ApprovalId, 0, 4)));
            Response := DispatchText(VendorLinkTok, Payload);
            Assert.IsFalse(ReplaceAtToken, 'The connection was replaced after the claim.');
            Assert.IsTrue(Response.Contains('"status":"Error"'), 'Refused: ' + Response);
            Assert.AreEqual(1, Calls, 'Only the token request.');
            Assert.AreEqual(0, VendorWrites, 'No vendor link was sent.');
            Approval.Get(ApprovalId);
            Assert.AreEqual(Approval.State::Failed, Approval.State, 'Recorded as Failed.');
            Assert.IsTrue(Approval."Claimed At" <> 0DT, 'It was claimed first.');
            Cleanup();
        end;
    end;

    /// <summary>AC4: the normal link, and the refusal after a credential change, work as before with the record check in place.</summary>
    [Test]
    [HandlerFunctions('ConfirmYes')]
    procedure AC4_NormalAndCredentialChange()
    var
        Approval: Record "Maventa Approval ori";
        ApprovalId: Guid;
        Payload: JsonObject;
        Response: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize(false);
            ApprovalId := PrepareApproved(VendorLinkTok);
            Enqueue(200, TokenTok);
            Enqueue(201, '{"state":"LINKED"}');
            Payload := Request(VendorLinkTok);
            Payload.Add('approvalId', LowerCase(Format(ApprovalId, 0, 4)));
            Response := DispatchText(VendorLinkTok, Payload);
            Assert.IsTrue(Response.Contains('"status":"Success"'), 'Normal link: ' + Response);
            Assert.AreEqual(1, VendorWrites, 'One link sent.');
            Approval.Get(ApprovalId);
            Assert.AreEqual(Approval.State::Completed, Approval.State, 'Completed.');

            ApprovalId := PrepareApproved(VendorLinkTok);
            TokenMgt.StoreKey(false, ConnectionCode, false, SecretText.SecretStrSubstNo('bift-test-user-key-2'));
            Commit();
            Clear(Payload);
            Payload := Request(VendorLinkTok);
            Payload.Add('approvalId', LowerCase(Format(ApprovalId, 0, 4)));
            Response := DispatchText(VendorLinkTok, Payload);
            Assert.IsTrue(Response.Contains('"status":"Error"'), 'Changed credentials refused: ' + Response);
            Assert.IsFalse(Response.Contains(ReplacedText()), 'The credential text is kept: ' + Response);
            Assert.AreEqual(1, VendorWrites, 'No second link.');
            Cleanup();
        end;
    end;

    local procedure VerifyDeleteClosesOpenOnly(Partner: Boolean)
    var
        Approval: Record "Maventa Approval ori";
        ApprovalIds: Dictionary of [Integer, Guid];
        LegacyId: Guid;
        OtherKindId: Guid;
        OtherKindRequestId: Guid;
        OtherRecordId: Guid;
        DecidedBy: Guid;
        StateValue: Integer;
        Expected: Enum "Maventa Approval State ori";
        Approvals: TestPage "Maventa Approvals ori";
    begin
        foreach Lcid in Languages() do begin
            Initialize(Partner);
            CreateConnection(not Partner);
            SetBothRoles();
            Clear(ApprovalIds);
            foreach StateValue in Expected.Ordinals() do begin
                ApprovalIds.Add(StateValue, ApprovalMgt.CreatePending(Partner, ConnectionCode, OperationTok, CreateGuid(), 'x', CanonicalTok));
                SetApproval(ApprovalIds.Get(StateValue), Enum::"Maventa Approval State ori".FromInteger(StateValue), false);
            end;
            LegacyId := ApprovalMgt.CreatePending(Partner, ConnectionCode, OperationTok, CreateGuid(), 'x', CanonicalTok);
            SetApproval(LegacyId, Expected::Approved, true);
            OtherRecordId := ApprovalMgt.CreatePending(Partner, ConnectionCode, OperationTok, CreateGuid(), 'x', CanonicalTok);
            SetConnectionSystemId(OtherRecordId, CreateGuid());
            OtherKindRequestId := CreateGuid();
            OtherKindId := ApprovalMgt.CreatePending(not Partner, ConnectionCode, OperationTok, OtherKindRequestId, 'x', CanonicalTok);
            Approval.Get(ApprovalIds.Get(Expected::Approved.AsInteger()));
            DecidedBy := Approval."Approved By";
            Commit();

            SetRole(Partner); // The product role only reads approvals; the close brings its own right.
            Assert.IsFalse(Approval.WritePermission(), 'The deleting user cannot write approvals.');
            DeleteConnection(Partner, true);
            Commit();

            foreach StateValue in Expected.Ordinals() do begin
                Expected := Enum::"Maventa Approval State ori".FromInteger(StateValue);
                if Expected in [Expected::Pending, Expected::Approved] then
                    Expected := Expected::Expired;
                Approval.Get(ApprovalIds.Get(StateValue));
                Assert.AreEqual(Expected, Approval.State, 'State after deletion of approval in state ' + Format(StateValue));
            end;
            Approval.Get(ApprovalIds.Get(Expected::Approved.AsInteger()));
            Assert.AreEqual(DecidedBy, Approval."Approved By", 'Who approved stays recorded.');
            Approval.Get(LegacyId);
            Assert.AreEqual(Expected::Expired, Approval.State, 'An approval without a stored record is closed too.');
            Approval.Get(OtherRecordId);
            Assert.AreEqual(Expected::Pending, Approval.State, 'Another record with the same code is not touched.');

            Approvals.OpenView();
            foreach StateValue in Expected.Ordinals() do begin
                Approval.Get(ApprovalIds.Get(StateValue));
                Assert.IsTrue(Approvals.GoToRecord(Approval), 'Finished approvals stay in the list: ' + Format(StateValue));
            end;
            Approvals.Close();

            SetRole(not Partner);
            ApprovalMgt.Approve(OtherKindId);
            ApprovalMgt.Consume(not Partner, ConnectionCode, OperationTok, OtherKindRequestId, CanonicalTok);
            Approval.Get(OtherKindId);
            Assert.AreEqual(Expected::Consumed, Approval.State, 'The other kind with the same code still works.');
            Cleanup();
        end;
    end;

    local procedure VerifyPendingNotApprovable(Partner: Boolean; WithTrigger: Boolean)
    var
        Approval: Record "Maventa Approval ori";
        ApprovalId: Guid;
    begin
        foreach Lcid in Languages() do begin
            Initialize(Partner);
            ApprovalId := ApprovalMgt.CreatePending(Partner, ConnectionCode, OperationTok, CreateGuid(), 'x', CanonicalTok);
            Commit();
            Recreate(Partner, WithTrigger);
            asserterror ApprovalMgt.Approve(ApprovalId);
            Approval.Get(ApprovalId);
            if WithTrigger then
                Assert.AreEqual(Approval.State::Expired, Approval.State, 'Closed by the deletion.')
            else begin
                AssertReplaced(GetLastErrorText());
                Assert.AreEqual(Approval.State::Pending, Approval.State, 'Not approved.');
            end;
            Assert.AreEqual(0DT, Approval."Approved At", 'No decision recorded.');
            Assert.AreEqual(0, Calls, 'No provider call.');
            Cleanup();
        end;
    end;

    local procedure VerifyApprovedNotUsable(Operation: Text; WithTrigger: Boolean)
    var
        Approval: Record "Maventa Approval ori";
        ApprovalId: Guid;
        Payload: JsonObject;
        Response: Text;
        Partner: Boolean;
    begin
        Partner := Operation <> VendorLinkTok;
        foreach Lcid in Languages() do begin
            Initialize(Partner);
            ApprovalId := PrepareApproved(Operation);
            Recreate(Partner, WithTrigger);
            ResetCalls();
            // Answers are ready, so code that accepts the old approval would reach the provider and be caught by the call count.
            Enqueue(200, TokenTok);
            Enqueue(201, '{"state":"LINKED"}');
            Payload := Request(Operation);
            Payload.Add('approvalId', LowerCase(Format(ApprovalId, 0, 4)));
            Response := DispatchText(Operation, Payload);
            Assert.AreEqual(0, Calls, 'Nothing reaches the provider: ' + Response);
            Assert.IsTrue(Response.Contains('"status":"Error"'), 'Refused: ' + Response);
            AssertReplaced(Response);
            Approval.Get(ApprovalId);
            if WithTrigger then
                Assert.AreEqual(Approval.State::Expired, Approval.State, 'Closed by the deletion.')
            else
                Assert.AreEqual(Approval.State::Approved, Approval.State, 'Never claimed.');
            Assert.AreEqual(0DT, Approval."Claimed At", 'No claim recorded.');
            Cleanup();
        end;
    end;

    local procedure Languages() Values: List of [Integer]
    begin
        Values.Add(1033);
        Values.Add(1039);
    end;

    local procedure Kinds(): List of [Boolean]
    begin
        exit(Options());
    end;

    local procedure Options() Values: List of [Boolean]
    begin
        Values.Add(false);
        Values.Add(true);
    end;

    local procedure ClaimedStates() Values: List of [Enum "Maventa Approval State ori"]
    begin
        Values.Add(Enum::"Maventa Approval State ori"::Consumed);
        Values.Add(Enum::"Maventa Approval State ori"::Unknown);
        Values.Add(Enum::"Maventa Approval State ori"::Completed);
        Values.Add(Enum::"Maventa Approval State ori"::Failed);
    end;

    local procedure ReplacedText(): Text
    begin
        if Lcid = 1039 then
            exit('Tengingunni ' + ConnectionCode + ' var eytt');
        exit('Connection ' + ConnectionCode + ' was deleted and created again');
    end;

    local procedure AssertReplaced(Value: Text)
    begin
        Assert.IsTrue(Value.Contains(ReplacedText()), 'The refusal names the replaced connection in the user language: ' + Value);
    end;

    local procedure Initialize(Partner: Boolean)
    begin
        if not Bound then
            Bound := BindSubscription(this);
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Permission mocking must be active.');
        GlobalLanguage(Lcid);
        ResetCalls();
        ReplaceAtToken := false;
        OnboardingId := CreateGuid();
        ConnectionCode := CopyStr('X' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, 20);
        CreateConnection(Partner);
        SetRole(Partner);
    end;

    local procedure SetRole(Partner: Boolean)
    begin
        if Partner then
            LowerPermissions.SetExactPermissionSet('MAV PtnrAdmin ori')
        else
            LowerPermissions.SetExactPermissionSet('MAV Admin ori');
        AddPlatformSets();
    end;

    local procedure SetBothRoles()
    begin
        LowerPermissions.SetExactPermissionSet('MAV PtnrAdmin ori');
        LowerPermissions.AddPermissionSet('MAV Admin ori');
        AddPlatformSets();
    end;

    local procedure AddPlatformSets()
    begin
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('Maventa Test ori');
    end;

    /// <summary>Always makes the same number of credential changes, so a re-created connection reaches the same revision.</summary>
    local procedure CreateConnection(Partner: Boolean)
    var
        Setup: Record "Maventa Setup ori";
        PartnerSetup: Record "Maventa Partner Setup ori";
    begin
        PermissionsMock.Stop(); // Fixture construction only.
        if Partner then begin
            PartnerSetup.Code := ConnectionCode;
            PartnerSetup.Insert(true);
            PartnerSetup.Validate("Partner Company Reference", CreateGuid());
            PartnerSetup.Modify(true);
        end else begin
            Setup.Code := ConnectionCode;
            Setup.Insert(true);
            Setup.Validate("Company Reference", CreateGuid());
            Setup.Modify(true);
        end;
        TokenMgt.StoreKey(Partner, ConnectionCode, false, SecretText.SecretStrSubstNo('bift-test-user-key'));
        TokenMgt.StoreKey(Partner, ConnectionCode, true, SecretText.SecretStrSubstNo('bift-test-vendor-key'));
        if Partner then begin
            PartnerSetup.Get(ConnectionCode);
            PartnerSetup.Validate(Enabled, true);
            PartnerSetup.Modify(true);
        end else begin
            Setup.Get(ConnectionCode);
            Setup.Validate(Enabled, true);
            Setup.Modify(true);
        end;
        Commit();
        PermissionsMock.Start();
    end;

    local procedure DeleteConnection(Partner: Boolean; WithTrigger: Boolean)
    var
        Setup: Record "Maventa Setup ori";
        PartnerSetup: Record "Maventa Partner Setup ori";
    begin
        if Partner then begin
            PartnerSetup.Get(ConnectionCode);
            PartnerSetup.Delete(WithTrigger);
        end else begin
            Setup.Get(ConnectionCode);
            Setup.Delete(WithTrigger);
        end;
    end;

    local procedure Recreate(Partner: Boolean; WithTrigger: Boolean)
    var
        Revision: Integer;
        OldSystemId: Guid;
    begin
        Revision := TokenMgt.GetCredentialRevision(Partner, ConnectionCode);
        OldSystemId := ConnectionSystemId(Partner);
        DeleteConnection(Partner, WithTrigger);
        CreateConnection(Partner);
        SetRole(Partner);
        Assert.AreEqual(Revision, TokenMgt.GetCredentialRevision(Partner, ConnectionCode), 'The new connection has the same revision.');
        Assert.AreNotEqual(OldSystemId, ConnectionSystemId(Partner), 'The new connection is another record.');
    end;

    local procedure ConnectionSystemId(Partner: Boolean): Guid
    var
        Setup: Record "Maventa Setup ori";
        PartnerSetup: Record "Maventa Partner Setup ori";
    begin
        if Partner then begin
            PartnerSetup.Get(ConnectionCode);
            exit(PartnerSetup.SystemId);
        end;
        Setup.Get(ConnectionCode);
        exit(Setup.SystemId);
    end;

    local procedure SetApproval(ApprovalId: Guid; State: Enum "Maventa Approval State ori"; ClearSystemId: Boolean)
    var
        Approval: Record "Maventa Approval ori";
    begin
        PermissionsMock.Stop(); // Puts a synthetic approval into the state under test.
        Approval.Get(ApprovalId);
        Approval.State := State;
        if State <> State::Pending then
            Approval."Approved By" := UserSecurityId();
        if State = State::Consumed then
            Approval."Claimed At" := CurrentDateTime();
        if ClearSystemId then
            Clear(Approval."Connection SystemId");
        Approval.Modify();
        Commit();
        PermissionsMock.Start();
    end;

    local procedure SetConnectionSystemId(ApprovalId: Guid; NewSystemId: Guid)
    var
        Approval: Record "Maventa Approval ori";
    begin
        PermissionsMock.Stop(); // Simulates an approval of an earlier record with the same code.
        Approval.Get(ApprovalId);
        Approval."Connection SystemId" := NewSystemId;
        Approval.Modify();
        Commit();
        PermissionsMock.Start();
    end;

    local procedure Cleanup()
    var
        Setup: Record "Maventa Setup ori";
        PartnerSetup: Record "Maventa Partner Setup ori";
        Approval: Record "Maventa Approval ori";
        Customer: Record Customer;
    begin
        PermissionsMock.Stop(); // Deletes only this run's synthetic records.
        Approval.SetRange("Connection Code", ConnectionCode);
        Approval.DeleteAll();
        if Setup.Get(ConnectionCode) then
            Setup.Delete(true);
        if PartnerSetup.Get(ConnectionCode) then
            PartnerSetup.Delete(true);
        if Customer.Get(ConnectionCode) then
            Customer.Delete();
        Commit();
        PermissionsMock.Start();
    end;

    local procedure PrepareApproved(Operation: Text) ApprovalId: Guid
    var
        Customer: Record Customer;
        Response: JsonObject;
        ResponseText: Text;
    begin
        if Operation = CompanyCreateTok then begin
            PermissionsMock.Stop(); // Fixture customer only.
            Customer."No." := ConnectionCode;
            Customer.Name := 'X-CUSTOMER';
            Customer.Insert();
            Commit();
            PermissionsMock.Start();
            SetRole(true);
            Enqueue(200, TokenTok);
            Enqueue(200, '[{"company_bid":"X-BID","company_status":"FREE"}]');
            Enqueue(200, TokenTok);
            Enqueue(200, '[]');
        end;
        ResponseText := DispatchText(Operation, Request(Operation));
        Response.ReadFrom(ResponseText);
        Assert.AreEqual('Success', Response.GetText('status'), 'Prepared: ' + ResponseText);
        Evaluate(ApprovalId, Response.GetObject('result').GetText('approvalId'));
        ApprovalMgt.Approve(ApprovalId);
        Commit();
    end;

    local procedure Request(Operation: Text) Payload: JsonObject
    var
        PartnerSetup: Record "Maventa Partner Setup ori";
    begin
        if Operation = VendorLinkTok then begin
            Payload.Add('connectionCode', ConnectionCode);
            exit;
        end;
        Payload.Add('partnerCode', ConnectionCode);
        Payload.Add('onboardingId', LowerCase(Format(OnboardingId, 0, 4)));
        if Operation = UserCreateTok then begin
            Payload.Add('email', 'x-user@example.invalid');
            exit;
        end;
        PartnerSetup.Get(ConnectionCode);
        Payload.Add('customerNo', ConnectionCode);
        Payload.Add('userReference', PartnerSetup."User Secret Code");
        Payload.Add('country', 'IS');
        Payload.Add('businessId', 'X-BID');
        Payload.Add('name', 'X-COMPANY');
        Payload.Add('address1', 'X-ADDRESS');
        Payload.Add('postCode', '101');
        Payload.Add('postOffice', 'X-OFFICE');
        Payload.Add('city', 'X-CITY');
        Payload.Add('contactEmail', 'x-company@example.invalid');
    end;

    local procedure DispatchText(Operation: Text; Payload: JsonObject) ResponseText: Text
    var
        Dispatcher: Codeunit "Dispatcher ori";
        RequestContent: BigText;
        ResponseContent: BigText;
        PayloadText: Text;
        ContentType: Text[100];
        MessageId: Guid;
        EmptyTask: Guid;
        ResponseTime: Duration;
        MessageType: Enum "Message Type ori";
    begin
        case Operation of
            VendorLinkTok:
                MessageType := MessageType::"Maventa.Vendor.Link";
            UserCreateTok:
                MessageType := MessageType::"Maventa.PartnerUser.Create";
            CompanyCreateTok:
                MessageType := MessageType::"Maventa.PartnerCompany.Create";
        end;
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Public entry point must run with restricted permissions.');
        Payload.WriteTo(PayloadText);
        RequestContent.AddText(PayloadText);
        Dispatcher.EnqueueAndProcess(MessageType, Enum::"Message Version ori"::"1.0", '', 'X-MAV45-TEST', 'text/json', RequestContent, EmptyTask, Lcid, MessageId, ResponseContent, ContentType, ResponseTime);
        ResponseContent.GetSubText(ResponseText, 1);
        Assert.IsFalse(ResponseText.Contains('bift-test-'), 'No key or token in the response.');
    end;

    local procedure ResetCalls()
    begin
        Clear(Statuses);
        Clear(Bodies);
        Calls := 0;
        VendorWrites := 0;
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
        Handled := true;
        RetryAfter := '0';
        if (Method = 'POST') and Url.EndsWith('/v1/company/vendors') then
            VendorWrites += 1;
        Assert.IsTrue(Calls <= Statuses.Count(), 'Unexpected provider call: ' + Method + ' ' + Url);
        if ReplaceAtToken then begin
            ReplaceAtToken := false;
            Recreate(false, true);
        end;
        Sent := true;
        StatusCode := Statuses.Get(Calls);
        Body := Bodies.Get(Calls);
    end;

    /// <summary>The person confirms the approval.</summary>
    [ConfirmHandler]
    procedure ConfirmYes(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;
}
