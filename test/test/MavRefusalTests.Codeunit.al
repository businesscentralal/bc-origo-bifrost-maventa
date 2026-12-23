namespace Origo.Bifrost.Maventa.Test;

using Microsoft.Sales.Customer;
using Origo.Bifrost;
using Origo.Bifrost.Maventa;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>Issue 37: bounded refusal parsing and real-capability public-dispatch create refusals in both languages.</summary>
codeunit 99624 "Mav Refusal Tests ori"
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
        Writes: Integer;
        Bound: Boolean;
        RefuseStore: Boolean;
        ConfirmAnswer: Boolean;
        ClockOffset: Integer;
        UiFixture: Boolean;
        Lcid: Integer;
        PartnerCode: Code[20];
        CustomerNo: Code[20];
        OnboardingId: Guid;
        TokenTok: Label '{"access_token":"bift-p1a-token","token_type":"bearer","expires_in":3600}', Locked = true;

    /// <summary>AC1/2: both approved create calls return and retain each mocked status and sanitized reason.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure ApprovedCreate_StatusAndRedaction()
    var
        Approval: Record "Maventa Approval ori";
        Request: JsonObject;
        Response: JsonObject;
        Result: JsonObject;
        ApprovalId: Guid;
        Status: Integer;
        Operation: Integer;
        Before: Integer;
        Serialized: Text;
    begin
        foreach Lcid in Languages() do
            foreach Status in RefusedStatuses() do
                for Operation := 2 to 3 do begin
                    Initialize();
                    if Operation = 2 then begin
                        Request := CompanyRequest();
                        Preflight();
                    end else begin
                        Request := UserRequest();
                        Request.Add('firstName', 'Xenia');
                        Request.Add('lastName', 'Li');
                    end;
                    ApprovalId := Prepare(Operation, Request);
                    ResetCalls();
                    if Operation = 2 then
                        Preflight();
                    Request.Add('approvalId', LowerCase(Format(ApprovalId, 0, 4)));
                    Enqueue(Status, '{"code":"invalid_request","message":"email is invalid x-user@example.invalid Xenia Li X-COMPANY X-BID 101 1234-5678 aBcDefGhijklmnopqrstuvwx 00000000-0000-0000-0000-000000000111","details":"never show this"}');
                    Response := Dispatch(Operation, Request);
                    Assert.AreEqual('Error', Response.GetText('status'), 'Refused result remains typed.');
                    Result := Response.GetObject('result');
                    Assert.AreEqual(Status, Result.GetInteger('httpStatus'), 'HTTP status is not discarded.');
                    Assert.AreEqual('Failed', Result.GetText('status'), 'Existing state mapping.');
                    Assert.IsTrue(Result.GetText('reason').Contains('email is invalid'), 'Fixed route word is readable.');
                    Approval.Get(ApprovalId);
                    Assert.AreEqual(Result.GetText('reason'), Approval."Refusal Reason", 'Same sanitized reason stored.');
                    Assert.AreEqual(Status, Approval."Outcome HTTP Status", 'Status and reason belong together.');
                    Response.WriteTo(Serialized);
                    AssertNoEcho(Serialized, Operation = 3);
                    Assert.AreEqual(1, Writes, 'Exactly one approved create.');
                    Before := Calls;
                    Response := Dispatch(Operation, Request);
                    Assert.AreEqual(Before, Calls, 'No retry on replay.');
                    Assert.AreEqual(Approval."Refusal Reason", Response.GetObject('result').GetText('reason'), 'Durable replay.');
                    Cleanup();
                end;
    end;

    /// <summary>AC2/3: redact before truncation, split names, short whole names, numeric variants and XML values.</summary>
    [Test]
    procedure Sanitizer_BoundariesAndXml()
    var
        Refusal: Codeunit "Maventa Refusal ori";
        Request: JsonObject;
        Answer: JsonObject;
        Body: Text;
        ReasonText: Text;
        LongName: Text;
    begin
        Request.Add('name', 'Xenia Li');
        Request.Add('number', '123456');
        LongName := PadStr('', 260, 'Q');
        Request.Add('reference', LongName);
        Answer.Add('message', 'email is invalid XENIA Li link 123-456 ' + PadStr('', 220, '.') + LongName);
        Answer.WriteTo(Body);
        ReasonText := Refusal.Reason(Body, 400, Request, '', false);
        Assert.IsFalse(ReasonText.Contains('XENIA') or ReasonText.Contains('123') or ReasonText.Contains('QQ'), 'Every value redacted before cutting.');
        Assert.IsTrue(ReasonText.Contains('link'), 'Short name matches whole word only.');
        Assert.IsFalse(ReasonText.Contains(' Li '), 'Short name removed.');
        Answer.Replace('message', 'invoice invalid Xenia 101 XMLSECRET');
        Answer.WriteTo(Body);
        ReasonText := Refusal.Reason(Body, 422, Request, '<Invoice><Name>Xenia</Name><No>101</No><ID value="XMLSECRET"/></Invoice>', true);
        Assert.IsFalse(ReasonText.Contains('Xenia') or ReasonText.Contains('101') or ReasonText.Contains('XMLSECRET'), 'XML elements and attributes redacted.');
        Assert.AreEqual('', Refusal.Reason(Body, 422, Request, '<broken', true), 'Unreadable XML drops text.');
        Answer.Replace('message', PadStr('', 248, '.') + 'Xenia invalid');
        Answer.WriteTo(Body);
        ReasonText := Refusal.Reason(Body, 400, Request, '', false);
        Assert.IsFalse(ReasonText.Contains('Xe'), 'Value crossing character 250 removed before truncation.');
        Answer.Replace('message', PadStr('invalid ', 250, '.'));
        Answer.WriteTo(Body);
        Assert.AreEqual(250, StrLen(Refusal.Reason(Body, 400, Request, '', false)), 'Exact 250 boundary.');
        Answer.Replace('message', PadStr('invalid ', 251, '.'));
        Answer.WriteTo(Body);
        Assert.AreEqual(250, StrLen(Refusal.Reason(Body, 400, Request, '', false)), '251 truncated to 250.');
        Assert.AreEqual('', Refusal.Reason('{"message":"*** !!!"}', 400, Request, '', false), 'Punctuation alone is missing.');
        Assert.AreEqual('', Refusal.Reason('{"code":"abcdefghijklmnopqrstu"}', 400, Request, '', false), 'Long code segment dropped.');
        Assert.AreEqual('email is invalid', Refusal.Reason('{"error":"email is invalid","details":"PRIVATE"}', 400, Request, '', false), 'Noncode error string fallback.');
        Clear(Request);
        Request.Add('customer', '42');
        Request.Add('quantity', 7);
        Assert.AreEqual('customer *** has *** of 420 and 17', Refusal.Reason('{"message":"customer 42 has 7 of 420 and 17"}', 400, Request, '', false), 'Short JSON values removed as whole words only.');
        Assert.AreEqual('code *** is wrong for ***', Refusal.Reason('{"message":"code IS is wrong for Q"}', 422, Request, '<Invoice><Country>IS</Country><ID value="Q"/></Invoice>', true), 'Short XML elements and attributes removed, case-sensitive.');
    end;

    /// <summary>AC3/4/5: malformed bodies are never reflected, legacy fallback follows session language.</summary>
    [Test]
    procedure MissingAndLegacy_Localized()
    var
        Refusal: Codeunit "Maventa Refusal ori";
        Request: JsonObject;
        Body: Text;
        FirstText: Text;
        Answer: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            GlobalLanguage(Lcid);
            foreach Body in MissingBodies() do begin
                Assert.AreEqual('', Refusal.Reason(Body, 401, Request, '', false), 'Unreadable body absent.');
                Assert.IsTrue(Refusal.Display('', 401, true).Contains('401'), 'Fresh refusal includes status.');
            end;
            Assert.IsTrue(Refusal.Display('', 400, false).Contains('400'), 'Legacy status displayed.');
            Assert.AreEqual('', Refusal.Display('', 0, false), 'Legacy unknown status has no invented reason.');
            if FirstText = '' then
                FirstText := Refusal.Display('', 400, false)
            else
                Assert.AreNotEqual(FirstText, Refusal.Display('', 400, false), 'Icelandic fallback differs.');
            Answer.Add('message', PadStr('invalid ', 300, 'z'));
            Answer.WriteTo(Body);
            Assert.IsTrue(StrLen(Refusal.Reason(Body, 403, Request, '', false)) <= 250, 'Bounded output.');
            Clear(Answer);
        end;
        GlobalLanguage(1033);
    end;

    /// <summary>AC3: malformed and long refusal bodies pass through the public approved-call dispatcher.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure UnreadableAndLong_PublicRefusal()
    var
        Approval: Record "Maventa Approval ori";
        Refusal: Codeunit "Maventa Refusal ori";
        Request: JsonObject;
        Response: JsonObject;
        BodiesToTest: List of [Text];
        Body: Text;
        ApprovalId: Guid;
        ReasonText: Text;
    begin
        BodiesToTest := MissingBodies();
        BodiesToTest.Add('{"message":"' + PadStr('invalid ', 1000, '.') + '"}');
        foreach Lcid in Languages() do
            foreach Body in BodiesToTest do begin
                Initialize();
                Request := UserRequest();
                ApprovalId := Prepare(3, Request);
                Request.Add('approvalId', LowerCase(Format(ApprovalId, 0, 4)));
                Enqueue(400, Body);
                Response := Dispatch(3, Request);
                Assert.AreEqual('Error', Response.GetText('status'), 'Structured refused outcome.');
                Assert.AreEqual(400, Response.GetObject('result').GetInteger('httpStatus'), 'HTTP status retained.');
                Approval.Get(ApprovalId);
                ReasonText := Response.GetObject('result').GetText('reason');
                if StrLen(Body) > 1000 then begin
                    Assert.AreEqual(250, StrLen(Approval."Refusal Reason"), 'Readable long text is truncated after sanitization.');
                    Assert.AreEqual(Approval."Refusal Reason", ReasonText, 'Stored reason matches response.');
                end else begin
                    GlobalLanguage(Lcid);
                    Assert.AreEqual('', Approval."Refusal Reason", 'Unreadable raw bodies never stored.');
                    Assert.AreEqual(Refusal.Display('', 400, true), ReasonText, 'Localized fresh missing-reason message.');
                end;
                Cleanup();
            end;
        GlobalLanguage(1033);
    end;

    /// <summary>AC4: both real management pages open legacy 4xx rows with no recorded reason.</summary>
    [Test]
    procedure LegacyRows_OpenBothPages()
    var
        Approval: Record "Maventa Approval ori";
        AuthRequest: Record "Maventa Auth Request ori";
        Refusal: Codeunit "Maventa Refusal ori";
        Approvals: TestPage "Maventa Approvals ori";
        Authorizations: TestPage "Maventa Authorizations ori";
    begin
        foreach Lcid in Languages() do begin
            UI_PrepareFixture();
            PermissionsMock.Stop();
            Approval.SetRange("Connection Code", 'X-37-UI');
            Approval.FindFirst();
            Approval."Refusal Reason" := '';
            Approval.Modify();
            AuthRequest.SetRange("Partner Code", 'X-37-UI');
            AuthRequest.FindFirst();
            AuthRequest."Refusal Reason" := '';
            AuthRequest.Modify();
            Commit();
            PermissionsMock.Start();
            SetRole('MAV PtnrAdmin ori');
            GlobalLanguage(Lcid);
            Approvals.OpenView();
            Approvals.GoToRecord(Approval);
            Approvals.RefusalReason.AssertEquals(Refusal.Display('', 400, false));
            Approvals.Close();
            Authorizations.OpenEdit();
            Authorizations.GoToRecord(AuthRequest);
            Authorizations.RefusalReason.AssertEquals(Refusal.Display('', 400, false));
            Authorizations.Close();
            UI_CleanupFixture();
        end;
        GlobalLanguage(1033);
    end;

    /// <summary>Seeds invented refused rows for owned-tenant captures, without any provider request.</summary>
    [Test]
    procedure UI_PrepareFixture()
    var
        Approval: Record "Maventa Approval ori";
        AuthRequest: Record "Maventa Auth Request ori";
    begin
        UiFixture := true;
        Initialize();
        PermissionsMock.Stop();
        Evaluate(Approval."Approval Id", '00000037-0000-0000-0000-000000000001');
        Approval."Connection Kind" := ApprovalMgt.PartnerKind();
        Approval."Connection Code" := PartnerCode;
        Approval.Operation := 'Maventa.PartnerUser.Create';
        Approval.State := Approval.State::Failed;
        Approval."Outcome HTTP Status" := 400;
        Approval."Refusal Reason" := 'invalid_request: email is invalid';
        Approval.Summary := 'X refusal display fixture';
        Approval.Insert();
        Evaluate(AuthRequest."Request Id", '00000037-0000-0000-0000-000000000002');
        Evaluate(AuthRequest."Link Id", '00000037-0000-0000-0000-000000000003');
        AuthRequest."Partner Code" := PartnerCode;
        AuthRequest.State := AuthRequest.State::Failed;
        AuthRequest."Outcome HTTP Status" := 400;
        AuthRequest."Refusal Reason" := Approval."Refusal Reason";
        AuthRequest.Insert();
        Commit();
        UiFixture := false;
    end;

    /// <summary>Removes exactly the two capture rows and their synthetic setup; no provider request.</summary>
    [Test]
    procedure UI_CleanupFixture()
    var
        AuthRequest: Record "Maventa Auth Request ori";
    begin
        PermissionsMock.Stop();
        AuthRequest.SetRange("Partner Code", 'X-37-UI');
        AuthRequest.DeleteAll();
        PartnerCode := 'X-37-UI';
        CustomerNo := PartnerCode;
        Cleanup();
    end;

    local procedure MissingBodies() Values: List of [Text]
    begin
        Values.Add('');
        Values.Add('<html>private</html>');
        Values.Add('{broken');
        Values.Add('{"message":{"private":"nested"}}');
    end;

    local procedure RefusedStatuses() Values: List of [Integer]
    begin
        Values.Add(400);
        Values.Add(401);
        Values.Add(403);
        Values.Add(409);
        Values.Add(422);
    end;

    local procedure AssertNoEcho(Value: Text; UserCall: Boolean)
    begin
        Assert.IsFalse(Value.Contains('@') or Value.Contains('1234') or Value.Contains('aBcDef') or Value.Contains('00000000-0000') or Value.Contains('never show this'), 'No patterns or extra response fields.');
        if UserCall then
            Assert.IsFalse(Value.Contains('Xenia') or Value.Contains(' Li '), 'No names.');
    end;

    local procedure Languages() Values: List of [Integer]
    begin
        Values.Add(1033);
        Values.Add(1039);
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
        CreateFixtures();
    end;

    local procedure CreateFixtures()
    var
        Setup: Record "Maventa Partner Setup ori";
        Customer: Record Customer;
    begin
        PermissionsMock.Stop(); // Fixture construction only; every dispatch checks that mocking is active.
        if UiFixture then
            PartnerCode := 'X-37-UI'
        else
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

    local procedure Preflight()
    begin
        Enqueue(200, TokenTok);
        Enqueue(200, '[{"company_bid":"X-BID","company_status":"FREE"}]');
        Enqueue(200, TokenTok);
        Enqueue(200, '[]');
    end;

    local procedure ResetCalls()
    begin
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
