namespace Origo.Bifrost.Maventa.Test;

using Microsoft.Sales.Customer;
using Origo.Bifrost;
using Origo.Bifrost.Maventa;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>Issue #34: the invented-test-company acknowledgement, with synthetic rows and intercepted HTTP in the active test-session language.</summary>
codeunit 99623 "Mav Invented Co Tests ori"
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
        AuthorizationPayload: JsonObject;
        AuthorizationPath: Text;
        Calls: Integer;
        Writes: Integer;
        ApprovedAtWrite: Integer;
        ClockOffset: Duration;
        Bound: Boolean;
        ConfirmAnswer: Boolean;
        Lcid: Integer;
        PartnerCode: Code[20];
        CustomerNo: Code[20];
        TokenTok: Label '{"access_token":"bift-inv-token","token_type":"bearer","expires_in":3600}', Locked = true;
        KennitalaTok: Label '4101012345', Locked = true;
        RegistrationTok: Label '410101-2345', Locked = true;
        InventedTok: Label 'invented test company, not in the registry, by user acknowledgement', Locked = true;
        RegistryTok: Label 'registry verified by user acknowledgement', Locked = true;

    /// <summary>AC1/AC4: the page tick stores the new method, never "registry verified", and the single activation sends the new wording.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson,MessageSeen')]
    procedure AC1_SinglePage_ActivatesWithInventedMethod()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        Authorizations: TestPage "Maventa Authorizations ori";
        MethodText: Text;
    begin
        Initialize();
        PrepareOne(AuthRequest);
        EnqueueSingleSuccess();
        Authorizations.OpenEdit();
        Authorizations.GoToRecord(AuthRequest);
        Assert.AreEqual(Expected('This is an invented test company. I have checked that this Registration Number is not in the Icelandic company registry.', 'Þetta er tilbúið prófunarfyrirtæki. Ég hef staðfest að þessi kennitala er ekki í fyrirtækjaskrá.'), Authorizations.InventedCompanyField.Caption(), 'Exact sentence.');
        Assert.IsTrue(Authorizations.InventedCompanyField.Visible(), 'Visible with an enabled Test connection.');
        Assert.IsTrue(Authorizations.InventedCompanyField.Editable(), 'Editable on a Test row.');
        Assert.IsFalse(Authorizations.ActivateCompany.Enabled(), 'No confirmation without a tick.');
        Authorizations.InventedCompanyField.SetValue(true);
        Assert.IsFalse(Authorizations.AcknowledgedField.AsBoolean(), 'The registry tick stays off.');
        Assert.AreEqual(Expected('Invented Test Company', 'Tilbúið prófunarfyrirtæki'), Authorizations.AcknowledgementMethodField.Value(), 'The page shows the method.');
        AssertInvented(AuthRequest);
        Assert.IsTrue(Authorizations.ActivateCompany.Enabled(), 'The new tick enables the confirm action.');
        Authorizations.ActivateCompany.Invoke();
        Authorizations.Close();
        AssertInvented(AuthRequest);
        Assert.AreEqual(AuthRequest.State::Completed, AuthRequest.State, 'Completed.');
        Assert.AreEqual(1, Writes, 'Exactly one authorization.');
        Assert.AreEqual(0, ApprovedAtWrite, 'Claimed before the write.');
        Assert.AreEqual('/v1/company/authorization', AuthorizationPath, 'Single endpoint.');
        MethodText := SentMethod();
        Assert.IsTrue(MethodText.Contains(';' + InventedTok + ';acknowledgedBy='), 'The provider gets the invented-company wording.');
        AssertNoRegistryClaim(MethodText);
        Cleanup();
    end;

    /// <summary>AC1: a batch of invented companies is accepted and states the new wording once.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson,MessageSeen')]
    procedure AC1_InventedBatch_Activates()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        MethodText: Text;
    begin
        Initialize();
        PrepareTwo(AuthRequest);
        AuthRequest.FindSet();
        repeat
            AuthMgt.AcknowledgeInventedCompany(AuthRequest, true);
            AuthMgt.ConfirmRow(AuthRequest);
        until AuthRequest.Next() = 0;
        Commit();
        EnqueueSingleSuccess();
        Enqueue(200, '{"auth_state":"SIGNED","company_state":"VERIFIED"}');
        AuthMgt.ActivateBatch(AuthRequest);
        Assert.AreEqual(1, Writes, 'One batch write.');
        Assert.AreEqual('/v1/companies/authorizations', AuthorizationPath, 'Batch endpoint.');
        Assert.AreEqual(2, AuthorizationPayload.GetArray('company_ids').Count(), 'Both companies.');
        MethodText := SentMethod();
        Assert.IsTrue(MethodText.Contains(';' + InventedTok + ';confirmedBy='), 'Batch wording.');
        AssertNoRegistryClaim(MethodText);
        Cleanup();
    end;

    /// <summary>AC1 refusal: a batch that mixes the two methods is refused before HTTP, whichever row comes first.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure AC1_MixedBatch_Refused()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        InventedFirst: Boolean;
        Invented: Boolean;
        i: Integer;
    begin
        for i := 1 to 2 do begin
            Initialize();
            InventedFirst := i = 1;
            Invented := InventedFirst;
            PrepareTwo(AuthRequest);
            AuthRequest.FindSet();
            repeat
                if Invented then
                    AuthMgt.AcknowledgeInventedCompany(AuthRequest, true)
                else
                    AuthMgt.Acknowledge(AuthRequest, true);
                AuthMgt.ConfirmRow(AuthRequest);
                Invented := not Invented;
            until AuthRequest.Next() = 0;
            Commit();
            asserterror AuthMgt.ActivateBatch(AuthRequest);
            Assert.ExpectedError(Expected('A batch cannot mix invented test companies with companies verified in the registry. Select rows with the same acknowledgement method. Nothing was sent.', 'Ekki er hægt að blanda saman tilbúnum prófunarfyrirtækjum og fyrirtækjum sem voru staðfest í skrá í sömu runu. Veldu línur með sömu aðferð staðfestingar. Ekkert var sent.'));
            Assert.AreEqual(0, Calls, 'No HTTP.');
            AuthRequest.SetRange(State, AuthRequest.State::Approved);
            Assert.AreEqual(2, AuthRequest.Count(), 'Both rows are unchanged.');
            AuthRequest.SetRange(State);
            Cleanup();
        end;
    end;

    /// <summary>AC2: a direct call in Production is refused with its own message, for tick and untick; the row is unchanged and nothing is sent.</summary>
    [Test]
    procedure AC2_ProductionDirectCall_Refused()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        Before: Record "Maventa Auth Request ori";
    begin
        Initialize();
        PrepareOne(AuthRequest);
        SetProduction();
        Before.Get(AuthRequest."Request Id", AuthRequest."Link Id");
        asserterror AuthMgt.AcknowledgeInventedCompany(AuthRequest, true);
        AssertEnvironmentRefusal(Before);
        asserterror AuthMgt.AcknowledgeInventedCompany(AuthRequest, false);
        AssertEnvironmentRefusal(Before);
        Cleanup();
    end;

    /// <summary>AC2: a Testing acknowledgement does not survive a change to Production: confirm, single and batch refuse with the same message.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure AC2_EnvironmentChangedAfterTick_Refused()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        Before: Record "Maventa Auth Request ori";
    begin
        Initialize();
        PrepareOne(AuthRequest);
        AuthMgt.AcknowledgeInventedCompany(AuthRequest, true);
        SetProduction();
        Before.Get(AuthRequest."Request Id", AuthRequest."Link Id");
        asserterror AuthMgt.ConfirmRow(AuthRequest);
        AssertEnvironmentRefusal(Before);
        asserterror AuthMgt.ActivateSingle(AuthRequest);
        AssertEnvironmentRefusal(Before);
        Cleanup();

        PrepareAfterInitialize(AuthRequest);
        AuthMgt.AcknowledgeInventedCompany(AuthRequest, true);
        AuthMgt.ConfirmRow(AuthRequest);
        SetProduction();
        Before.Get(AuthRequest."Request Id", AuthRequest."Link Id");
        asserterror AuthMgt.ActivateBatch(AuthRequest);
        AssertEnvironmentRefusal(Before);
        Cleanup();
    end;

    /// <summary>AC2: without an enabled Test connection the column is hidden and not editable; a disabled Test connection does not show it.</summary>
    [Test]
    procedure AC2_ProductionPage_ColumnHidden()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        Setup: Record "Maventa Partner Setup ori";
        Authorizations: TestPage "Maventa Authorizations ori";
        OtherCodes: List of [Code[20]];
        OtherCode: Code[20];
    begin
        Initialize();
        PrepareOne(AuthRequest);
        PermissionsMock.Stop(); // Fixture only: other enabled connections of this company are switched off and restored below.
        Setup.SetFilter(Code, '<>%1', PartnerCode);
        Setup.SetRange(Enabled, true);
        if Setup.FindSet() then
            repeat
                OtherCodes.Add(Setup.Code);
            until Setup.Next() = 0;
        Setup.ModifyAll(Enabled, false);
        SetProduction();
        Authorizations.OpenEdit();
        Authorizations.GoToRecord(AuthRequest);
        Assert.IsFalse(Authorizations.InventedCompanyField.Visible(), 'Hidden in Production.');
        Assert.IsTrue(Authorizations.AcknowledgedField.Visible(), 'The registry tick stays.');
        Authorizations.Close();
        Assert.IsFalse(AuthMgt.IsTestConnection(PartnerCode), 'A Production row is not editable.');
        Assert.IsFalse(AuthMgt.IsTestConnection('X-NONE'), 'A missing connection is not editable.');
        PermissionsMock.Stop();
        Setup.Get(PartnerCode);
        Setup.Environment := Setup.Environment::Test;
        Setup.Enabled := false;
        Setup.Modify(false);
        PermissionsMock.Start();
        SetRole('MAV PtnrAdmin ori');
        Assert.IsFalse(AuthMgt.HasEnabledTestConnection(), 'A disabled Test connection does not show the column.');
        PermissionsMock.Stop();
        foreach OtherCode in OtherCodes do begin
            Setup.Get(OtherCode);
            Setup.Enabled := true;
            Setup.Modify(false);
        end;
        PermissionsMock.Start();
        Cleanup();
    end;

    /// <summary>AC1/AC3: only one method is active; the other tick replaces it with its own key, and clearing resets every field.</summary>
    [Test]
    procedure AC1_OtherTickReplaces_ClearResets()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        RegistryKey: Text;
    begin
        Initialize();
        PrepareOne(AuthRequest);
        AuthMgt.Acknowledge(AuthRequest, true);
        AssertRegistry(AuthRequest);
        RegistryKey := AuthRequest."Acknowledgement Key";
        AuthMgt.AcknowledgeInventedCompany(AuthRequest, true);
        AssertInvented(AuthRequest);
        Assert.AreNotEqual(RegistryKey, AuthRequest."Acknowledgement Key", 'The key binds the method.');
        AuthMgt.Acknowledge(AuthRequest, true);
        AssertRegistry(AuthRequest);
        Assert.AreEqual(RegistryKey, AuthRequest."Acknowledgement Key", 'The registry key is unchanged.');
        AuthMgt.AcknowledgeInventedCompany(AuthRequest, true);
        AuthMgt.AcknowledgeInventedCompany(AuthRequest, false);
        AssertCleared(AuthRequest);
        Assert.AreEqual(0, Calls, 'No HTTP.');
        Cleanup();
    end;

    /// <summary>AC1: a changed Registration Number clears the new acknowledgement and refuses before HTTP.</summary>
    [Test]
    procedure AC1_ChangeClearsInvented()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        Customer: Record Customer;
    begin
        Initialize();
        PrepareOne(AuthRequest);
        AuthMgt.AcknowledgeInventedCompany(AuthRequest, true);
        PermissionsMock.Stop(); // Fixture only.
        Customer.Get(CustomerNo);
        Customer."Registration Number" := '410101-2346';
        Customer.Modify();
        Commit();
        PermissionsMock.Start();
        SetRole('MAV PtnrAdmin ori');
        asserterror AuthMgt.ActivateSingle(AuthRequest);
        Assert.IsTrue(GetLastErrorText().Contains(Expected('so the acknowledgement was cleared', 'og því var hún hreinsuð')), 'Localized change refusal.');
        AssertCleared(AuthRequest);
        Assert.AreEqual(0, Calls, 'No HTTP.');
        Cleanup();
    end;

    /// <summary>AC1: the 15-minute expiry refuses both the new tick and the activation after it.</summary>
    [Test]
    procedure AC1_ExpiredInvented_Refused()
    var
        AuthRequest: Record "Maventa Auth Request ori";
    begin
        Initialize();
        PrepareOne(AuthRequest);
        ClockOffset := 16 * 60 * 1000;
        asserterror AuthMgt.AcknowledgeInventedCompany(AuthRequest, true);
        AssertExpired();
        AssertCleared(AuthRequest);
        ClockOffset := 0;
        AuthMgt.AcknowledgeInventedCompany(AuthRequest, true);
        Commit();
        ClockOffset := 16 * 60 * 1000;
        asserterror AuthMgt.ActivateSingle(AuthRequest);
        AssertExpired();
        AssertInvented(AuthRequest);
        Cleanup();
    end;

    /// <summary>AC1: the read capability cannot acknowledge an invented company; the row is unchanged.</summary>
    [Test]
    procedure AC1_ReadCapability_Refused()
    var
        AuthRequest: Record "Maventa Auth Request ori";
    begin
        Initialize();
        PrepareOne(AuthRequest);
        SetRole('MAV PtnrRead ori');
        asserterror AuthMgt.AcknowledgeInventedCompany(AuthRequest, true);
        Assert.AreEqual(Expected('Only a person with the partner administration capability can confirm a Maventa authorization on the Maventa Authorizations page.', 'Aðeins einstaklingur með stjórnunarheimild samstarfsaðila getur staðfest Maventa-auðkenningu á síðunni Maventa-auðkenningar.'), GetLastErrorText(), 'Exact capability refusal.');
        Assert.AreEqual(0, Calls, 'No HTTP.');
        AssertCleared(AuthRequest);
        Cleanup();
    end;

    /// <summary>AC3: a row ticked before the method field existed (blank method) counts as Registry and sends the unchanged registry wording.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson,MessageSeen')]
    procedure AC3_OldRegistryRow_StillActivates()
    var
        AuthRequest: Record "Maventa Auth Request ori";
        MethodText: Text;
    begin
        Initialize();
        PrepareOne(AuthRequest);
        AuthMgt.Acknowledge(AuthRequest, true);
        PermissionsMock.Stop(); // Fixture only: the row as the earlier version stored it.
        AuthRequest."Acknowledgement Method" := AuthRequest."Acknowledgement Method"::" ";
        AuthRequest.Modify();
        Commit();
        PermissionsMock.Start();
        SetRole('MAV PtnrAdmin ori');
        Assert.AreEqual(AuthRequest."Acknowledgement Method"::Registry, AuthMgt.ActiveMethod(AuthRequest), 'Counts as Registry.');
        EnqueueSingleSuccess();
        AuthMgt.ActivateSingle(AuthRequest);
        MethodText := SentMethod();
        Assert.IsTrue(MethodText.Contains(';' + RegistryTok + ';acknowledgedBy='), 'Unchanged registry wording.');
        Assert.IsFalse(MethodText.Contains(InventedTok), 'No invented wording.');
        Cleanup();
    end;

    local procedure Expected(English: Text; Icelandic: Text): Text
    begin
        if Lcid = 1039 then
            exit(Icelandic);
        exit(English);
    end;

    local procedure PrepareOne(var AuthRequest: Record "Maventa Auth Request ori")
    var
        LinkIds: List of [Guid];
    begin
        LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
        PrepareRow(LinkIds, AuthRequest);
    end;

    local procedure PrepareAfterInitialize(var AuthRequest: Record "Maventa Auth Request ori")
    begin
        Initialize();
        PrepareOne(AuthRequest);
    end;

    local procedure PrepareTwo(var AuthRequest: Record "Maventa Auth Request ori")
    var
        LinkIds: List of [Guid];
    begin
        LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
        LinkIds.Add(SeedLink(KennitalaTok, 'UNVERIFIED'));
        PrepareRow(LinkIds, AuthRequest);
        AuthRequest.SetRange("Link Id");
        Assert.AreEqual(2, AuthRequest.Count(), 'Two prepared rows.');
    end;

    local procedure SetProduction()
    var
        Setup: Record "Maventa Partner Setup ori";
    begin
        PermissionsMock.Stop(); // Fixture only: Production cannot be enabled through the setup page yet.
        Setup.Get(PartnerCode);
        Setup.Environment := Setup.Environment::Production;
        Setup.Modify(false);
        Commit();
        PermissionsMock.Start();
        SetRole('MAV PtnrAdmin ori');
    end;

    local procedure AssertEnvironmentRefusal(Before: Record "Maventa Auth Request ori")
    var
        After: Record "Maventa Auth Request ori";
    begin
        Assert.AreEqual(Expected('A company can be acknowledged as an invented test company only when the partner connection uses the Maventa Test environment. Nothing was sent.', 'Aðeins er hægt að staðfesta fyrirtæki sem tilbúið prófunarfyrirtæki þegar samstarfsaðilatengingin notar prófunarumhverfi Maventa. Ekkert var sent.'), GetLastErrorText(), 'Exact environment refusal.');
        After.Get(Before."Request Id", Before."Link Id");
        Assert.AreEqual(Format(Before), Format(After), 'The row is unchanged.');
        Assert.AreEqual(0, Calls, 'No HTTP.');
    end;

    local procedure AssertInvented(var AuthRequest: Record "Maventa Auth Request ori")
    begin
        AuthRequest.Get(AuthRequest."Request Id", AuthRequest."Link Id");
        Assert.AreEqual(AuthRequest."Acknowledgement Method"::"Invented Test Company", AuthRequest."Acknowledgement Method", 'Stored method.');
        Assert.IsFalse(AuthRequest."Registry Acknowledged", 'Never stored as registry verified.');
        AssertAttribution(AuthRequest);
    end;

    local procedure AssertRegistry(var AuthRequest: Record "Maventa Auth Request ori")
    begin
        AuthRequest.Get(AuthRequest."Request Id", AuthRequest."Link Id");
        Assert.AreEqual(AuthRequest."Acknowledgement Method"::Registry, AuthRequest."Acknowledgement Method", 'Stored method.');
        Assert.IsTrue(AuthRequest."Registry Acknowledged", 'Registry verified.');
        AssertAttribution(AuthRequest);
    end;

    local procedure AssertAttribution(AuthRequest: Record "Maventa Auth Request ori")
    begin
        Assert.AreEqual(UserId(), AuthRequest."Acknowledged By", 'By whom.');
        Assert.AreNotEqual(0DT, AuthRequest."Acknowledged At", 'When.');
        Assert.AreEqual(64, StrLen(AuthRequest."Acknowledgement Key"), 'Bound to the content by a hash.');
    end;

    local procedure AssertCleared(var AuthRequest: Record "Maventa Auth Request ori")
    begin
        AuthRequest.Get(AuthRequest."Request Id", AuthRequest."Link Id");
        Assert.AreEqual(AuthRequest."Acknowledgement Method"::" ", AuthRequest."Acknowledgement Method", 'No method.');
        Assert.IsFalse(AuthRequest."Registry Acknowledged", 'No registry tick.');
        Assert.AreEqual('', AuthRequest."Acknowledged By", 'No user.');
        Assert.AreEqual(0DT, AuthRequest."Acknowledged At", 'No time.');
        Assert.AreEqual('', AuthRequest."Acknowledgement Key", 'No key.');
    end;

    local procedure AssertExpired()
    begin
        Assert.IsTrue(GetLastErrorText().Contains(Expected('has expired', 'er útrunnin')), 'Localized expiry refusal.');
        Assert.AreEqual(0, Calls, 'No HTTP.');
    end;

    local procedure SentMethod(): Text
    var
        OptionsJson: JsonObject;
    begin
        Assert.IsTrue(OptionsJson.ReadFrom(AuthorizationPayload.GetText('options')), 'Options text is a JSON object.');
        exit(OptionsJson.GetText('authorization_method'));
    end;

    local procedure AssertNoRegistryClaim(MethodText: Text)
    begin
        Assert.IsFalse(MethodText.Contains(RegistryTok), 'No registry claim for an invented company.');
        Assert.IsFalse(MethodText.Contains(KennitalaTok) or MethodText.Contains(RegistrationTok), 'No registration number.');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa Auth Mgt ori", OnReadAuthorizationClock, '', false, false)]
    local procedure MoveClock(var Now: DateTime)
    begin
        Now += ClockOffset;
    end;

    local procedure EnqueueSingleSuccess()
    begin
        Enqueue(200, TokenTok);
        Enqueue(200, '{"status":"BIFT-EXAMPLE","count":1}');
        Enqueue(200, TokenTok);
        Enqueue(200, '{"auth_state":"SIGNED","company_state":"VERIFIED"}');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa Auth Mgt ori", OnBeforeSendAuthorization, '', false, false)]
    local procedure InspectPayload(Path: Text; Payload: Text)
    begin
        AuthorizationPath := Path;
        Assert.IsTrue(AuthorizationPayload.ReadFrom(Payload), 'Exact payload is JSON.');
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
        Customer.Name := 'X-INV-CUSTOMER';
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
        Dispatcher.EnqueueAndProcess(Enum::"Message Type ori".FromInteger(TypeId), Enum::"Message Version ori"::"1.0", '', 'X-INV-TEST', 'text/json', RequestContent, EmptyTask, Lcid, MessageId, ResponseContent, ContentType, ResponseTime);
        ResponseContent.GetSubText(ResponseText, 1);
        Assert.IsFalse(ResponseText.Contains('bift-inv-token') or ResponseText.Contains('bift-secret-echo') or ResponseText.Contains(KennitalaTok), 'No secret or kennitala in the response.');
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
        ClockOffset := 0;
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
