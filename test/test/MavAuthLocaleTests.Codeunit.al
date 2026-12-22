namespace Origo.Bifrost.Maventa.Test;

using Microsoft.Sales.Customer;
using Origo.Bifrost;
using Origo.Bifrost.Maventa;
using System.Security.Encryption;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>Issue #31: fixed EN authorization through person-operated page actions, with synthetic legacy rows and intercepted HTTP in the active test-session language.</summary>
codeunit 99622 "Mav Auth Locale Tests ori"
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
        ApprovalMgt: Codeunit "Maventa Approval Mgt ori";
        Statuses: List of [Integer];
        Bodies: List of [Text];
        Methods: List of [Text];
        Paths: List of [Text];
        PublicParts: List of [Text];
        AuthorizationPayload: JsonObject;
        AuthorizationPath: Text;
        Calls: Integer;
        Writes: Integer;
        ApprovedAtWrite: Integer;
        Bound: Boolean;
        ConfirmAnswer: Boolean;
        Lcid: Integer;
        PartnerCode: Code[20];
        CustomerNo: Code[20];
        TokenTok: Label '{"access_token":"bift-p1b-token","token_type":"bearer","expires_in":3600}', Locked = true;
        KennitalaTok: Label '4101012345', Locked = true;
        RegistrationTok: Label '410101-2345', Locked = true;

    /// <summary>Q1: omission and explicit EN, including existing casing handling, prepare locally under the partner capability.</summary>
    [Test]
    procedure Scenario_AC01_OmittedOrEN_Prepares()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        Request: JsonObject;
        Response: JsonObject;
        LinkIds: List of [Guid];
        Locale: Text;
        Accepted: List of [Text];
    begin
        Accepted.Add('omitted');
        Accepted.Add('EN');
        Accepted.Add('en');
        Accepted.Add('eN');
        foreach Locale in Accepted do begin
            Initialize();
            LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
            Request := PrepareRequest(LinkIds, CustomerNo, Locale);
            if Locale = 'omitted' then
                Request.Remove('locale');
            Response := Dispatch(10076411, Request);
            AssertSuccess(Response, 'Accepted locale');
            AuthRequest.SetRange("Partner Code", PartnerCode);
            AuthRequest.FindFirst();
            if Locale = 'omitted' then
                Assert.AreEqual('EN', AuthRequest.Locale, 'Omission defaults to EN.');
            Assert.AreEqual(0, Calls, 'Preparation never sends HTTP.');
            Cleanup();
            Clear(LinkIds);
        end;
    end;

    /// <summary>Q1: every other supplied locale type/value refuses all rows and sends nothing, with localized recovery.</summary>
    [Test]
    procedure Scenario_AC01_InvalidLocale_RefusesAll()
    var
        Request: JsonObject;
        Value: JsonToken;
        LinkIds: List of [Guid];
        Invalid: List of [Text];
        Serialized: Text;
    begin
        Initialize();
        LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
        LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
        Invalid.Add('""');
        Invalid.Add('null');
        Invalid.Add('"FI"');
        Invalid.Add('"NO"');
        Invalid.Add('"SE"');
        Invalid.Add('"NL"');
        Invalid.Add('"DK"');
        Invalid.Add('"IS"');
        Invalid.Add('" EN"');
        Invalid.Add('"EN "');
        Invalid.Add('"ENG"');
        Invalid.Add('true');
        Invalid.Add('1');
        Invalid.Add('{}');
        Invalid.Add('[]');
        foreach Serialized in Invalid do begin
            Request := PrepareRequest(LinkIds, CustomerNo, 'EN');
            Value.ReadFrom(Serialized);
            Request.Replace('locale', Value);
            AssertPrepareRefused(Request, 'Invalid locale');
        end;
        Request := PrepareRequest(LinkIds, CustomerNo, 'FI');
        Request.Add('unknown', true);
        AssertPrepareRefused(Request, 'Invalid locale combined with unknown field');
        Cleanup();
    end;

    /// <summary>AC1/AC2/AC3: the single page action sends EN and stringified options for a newly prepared row.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson,MessageSeen')]
    procedure Scenario_AC01_SinglePage_SendsEN()
    begin
        SinglePage('EN');
    end;

    /// <summary>AC1/AC2/AC3: a historical FI preparation can be activated and retains its stored locale.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson,MessageSeen')]
    procedure Scenario_AC01_LegacySinglePage_SendsEN()
    begin
        SinglePage('FI');
    end;

    local procedure SinglePage(StoredLocale: Text)
    var
        AuthRequest: Record "Maventa Auth Request ori";
        Authorizations: TestPage "Maventa Authorizations ori";
        LinkIds: List of [Guid];
    begin
        Initialize();
        LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
        PrepareRow(LinkIds, AuthRequest);
        SetHistoricalLocale(AuthRequest, StoredLocale);
        EnqueueSingleSuccess();
        Authorizations.OpenEdit();
        Authorizations.GoToRecord(AuthRequest);
        AssertPageText(Authorizations);
        Authorizations.AcknowledgedField.SetValue(true);
        Authorizations.ActivateCompany.Invoke();
        Authorizations.Close();
        AssertPayload('/v1/company/authorization');
        AuthRequest.Get(AuthRequest."Request Id", AuthRequest."Link Id");
        Assert.AreEqual(StoredLocale, AuthRequest.Locale, 'Stored locale is unchanged.');
        Assert.AreEqual(AuthRequest.State::Completed, AuthRequest.State, 'Page activation completed.');
        Assert.AreEqual(1, Writes, 'Exactly one authorization.');
        Cleanup();
    end;

    /// <summary>AC1/AC2/AC3: the selected page action sends EN for a historical non-EN row after separate confirmation.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson,MessageSeen')]
    procedure Scenario_AC01_SelectedPage_SendsEN()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        Authorizations: TestPage "Maventa Authorizations ori";
        LinkIds: List of [Guid];
    begin
        Initialize();
        LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
        PrepareRow(LinkIds, AuthRequest);
        SetHistoricalLocale(AuthRequest, 'NO');
        EnqueueSingleSuccess();
        Authorizations.OpenEdit();
        Authorizations.GoToRecord(AuthRequest);
        Authorizations.AcknowledgedField.SetValue(true);
        Authorizations.ConfirmCompany.Invoke();
        Authorizations.ActivateSelected.Invoke();
        Authorizations.Close();
        AssertPayload('/v1/companies/authorizations');
        Assert.AreEqual(1, AuthorizationPayload.GetArray('company_ids').Count(), 'One selected company.');
        AuthRequest.Get(AuthRequest."Request Id", AuthRequest."Link Id");
        Assert.AreEqual('NO', AuthRequest.Locale, 'Stored legacy locale is unchanged.');
        Cleanup();
    end;

    /// <summary>AC1/AC2: additional depth after both page actions: a mixed EN/FI batch sends one EN payload for both companies.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson,MessageSeen')]
    procedure Scenario_AC01_MixedBatch_SendsEN()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        Authorizations: TestPage "Maventa Authorizations ori";
        LinkIds: List of [Guid];
        RequestId: Guid;
        Count: Integer;
    begin
        Initialize();
        LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
        LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
        PrepareRow(LinkIds, AuthRequest);
        RequestId := AuthRequest."Request Id";
        AuthRequest.SetRange("Link Id");
        AuthRequest.FindSet();
        repeat
            Count += 1;
            if Count = 2 then
                SetHistoricalLocale(AuthRequest, 'FI');
            Authorizations.OpenEdit();
            Authorizations.GoToRecord(AuthRequest);
            Authorizations.AcknowledgedField.SetValue(true);
            Authorizations.ConfirmCompany.Invoke();
            Authorizations.Close();
        until AuthRequest.Next() = 0;
        EnqueueSingleSuccess();
        Enqueue(200, '{"auth_state":"SIGNED","company_state":"VERIFIED"}');
        // TestPage has no multiple-row selection API; exercise the filtered batch after proving the selected action above.
        AuthMgt.ActivateBatch(AuthRequest);
        AssertPayload('/v1/companies/authorizations');
        Assert.AreEqual(2, AuthorizationPayload.GetArray('company_ids').Count(), 'Both mixed-locale companies sent together.');
        Assert.AreEqual(1, Writes, 'Exactly one batch write.');
        AuthRequest.Reset();
        AuthRequest.SetRange("Request Id", RequestId);
        AuthRequest.SetRange(Locale, 'FI');
        Assert.AreEqual(1, AuthRequest.Count(), 'Legacy locale preserved.');
        Cleanup();
    end;

    /// <summary>AC3 refusal: an unconfirmed selected row is refused in the current language before HTTP.</summary>
    [Test]
    procedure Scenario_AC03_UnconfirmedPage_Refuses()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        Authorizations: TestPage "Maventa Authorizations ori";
        LinkIds: List of [Guid];
    begin
        Initialize();
        LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
        PrepareRow(LinkIds, AuthRequest);
        Authorizations.OpenEdit();
        Authorizations.GoToRecord(AuthRequest);
        asserterror Authorizations.ActivateSelected.Invoke();
        if Lcid = 1039 then
            Assert.IsTrue(GetLastErrorText().Contains('Ekkert var sent'), 'Localized refusal.')
        else
            Assert.IsTrue(GetLastErrorText().Contains('Nothing was sent'), 'English refusal.');
        Assert.AreEqual(0, Calls, 'Unconfirmed row sends nothing.');
        Authorizations.Close();
        Cleanup();
    end;

    local procedure AssertPageText(var Authorizations: TestPage "Maventa Authorizations ori")
    begin
        if Lcid = 1039 then
            Assert.AreEqual('Tungumál', Authorizations.Locale.Caption(), 'Icelandic locale caption.')
        else
            Assert.AreEqual('Locale', Authorizations.Locale.Caption(), 'English locale caption.');
    end;

    local procedure EnqueueSingleSuccess()
    begin
        Enqueue(200, TokenTok);
        Enqueue(200, '{"status":"BIFT-EXAMPLE","count":1}');
        Enqueue(200, TokenTok);
        Enqueue(200, '{"auth_state":"SIGNED","company_state":"VERIFIED"}');
    end;

    local procedure AssertPayload(ExpectedPath: Text)
    var
        OptionsJson: JsonObject;
        Value: JsonToken;
        Serialized: Text;
    begin
        Assert.AreEqual(0, ApprovedAtWrite, 'Rows were claimed before the write.');
        Assert.AreEqual(ExpectedPath, AuthorizationPath, 'Exact authorization endpoint.');
        Assert.AreEqual('EN', AuthorizationPayload.GetText('locale'), 'Outbound locale is always EN.');
        AuthorizationPayload.Get('options', Value);
        Value.WriteTo(Serialized);
        Assert.IsTrue(Serialized.StartsWith('"'), 'Options is JSON object as text.');
        Assert.IsTrue(OptionsJson.ReadFrom(Value.AsValue().AsText()), 'Options text is a JSON object.');
        Assert.AreEqual(1, OptionsJson.Keys().Count(), 'Only authorization_method is present.');
        Assert.AreNotEqual('', OptionsJson.GetText('authorization_method'), 'Traceable authorization method.');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa Auth Mgt ori", OnBeforeSendAuthorization, '', false, false)]
    local procedure InspectPayload(Path: Text; Payload: Text)
    begin
        AuthorizationPath := Path;
        Assert.IsTrue(AuthorizationPayload.ReadFrom(Payload), 'Exact payload is JSON.');
    end;

    local procedure SetHistoricalLocale(var AuthRequest: Record "Maventa Auth Request ori"; StoredLocale: Text)
    var
        Setup: Record "Maventa Partner Setup ori";
        Link: Record "Maventa Company Link ori";
    begin
        // Construct a synthetic preparation as the earlier release did, with its original integrity binding.
        PermissionsMock.Stop();
        Setup.Get(PartnerCode);
        Link.Get(AuthRequest."Link Id");
        AuthRequest.Locale := CopyStr(StoredLocale, 1, MaxStrLen(AuthRequest.Locale));
        AuthRequest."Preparation Key" := PreparationKey(AuthRequest, Setup, Link);
        AuthRequest.Modify();
        Commit();
        PermissionsMock.Start();
        SetRole('MAV PtnrAdmin ori');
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

    local procedure Initialize()
    begin
        Lcid := GlobalLanguage();
        Assert.IsTrue(Lcid in [1033, 1039], 'Run in a genuine en-US or is-IS test session.');
        if not Bound then
            Bound := BindSubscription(this);
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Real permission mocking is active.');
        SetRole('MAV PtnrAdmin ori');
        ResetCalls();
        ConfirmAnswer := true;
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
        Clear(AuthorizationPayload);
        AuthorizationPath := '';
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

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa HTTP ori", OnBeforeSendRequest, '', false, false)]
    local procedure MockSend(Method: Text; Url: Text; PublicBodyPart: Text; HasToken: Boolean; var Sent: Boolean; var StatusCode: Integer; var Body: Text; var RetryAfter: Text; var Handled: Boolean)
    begin
        Calls += 1;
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
