namespace Origo.Bifrost.Maventa.Test;

using Origo.Bifrost;
using Origo.Bifrost.Maventa;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>P4 (#8) public-dispatch tests of Maventa.BillingCounts.Get in 1033 and 1039, with real capabilities, synthetic HTTP and no outbound network.</summary>
codeunit 99619 "Mav P4 Tests ori"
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
        Statuses: List of [Integer];
        Bodies: List of [Text];
        Methods: List of [Text];
        Paths: List of [Text];
        PublicBodies: List of [Text];
        Calls: Integer;
        Bound: Boolean;
        Lcid: Integer;
        ClockNow: DateTime;
        PartnerCode: Code[20];
        LinkedCompany: Guid;
        TokenTok: Label '{"access_token":"bift-test-token","token_type":"bearer","scope":"billing:reports","expires_in":3600}', Locked = true;
        AvailableTok: Label '{"latest_available_month":"%1"}', Locked = true;
        RowTok: Label '{"company_id":"%1","company_name":"bift-test-name","company_bid":"bift-test-bid","software_name":"x","action_name":"%2","licensing_system":"x","license_key":"bift-test-license","license_meta":"x","action_count":%3}', Locked = true;
        ReportPathTok: Label 'https://bling-stage.maventa.com/api/billing/v2/reports/billing_company_transactions', Locked = true;
        RequestTok: Label '{"partnerCode":"%1","year":%2,"month":%3}', Locked = true;

    /// <summary>AC1/AC2: provisional newer month, linked rows by link id, unlinked sum 3+7+5, other-partner and other-environment links count as unlinked.</summary>
    [Test]
    procedure AC12_HappyPathProvisionalAndUnlinked()
    var
        Result: JsonObject;
        Text: Text;
        Other: Guid;
        Third: Guid;
    begin
        foreach Lcid in Languages() do begin
            Initialize(2026, 12, 20);
            CreatePartner(true);
            LinkedCompany := CreateGuid();
            Other := CreateGuid();
            Third := CreateGuid();
            CreateLink(PartnerCode, Enum::"Maventa Environment ori"::Test, LinkedCompany);
            CreateLink('XOTHERPARTNER', Enum::"Maventa Environment ori"::Test, Other);
            CreateLink(PartnerCode, Enum::"Maventa Environment ori"::Production, Third);
            EnqueueToken();
            Enqueue(200, StrSubstNo(AvailableTok, '2026-11'));
            Enqueue(200, '[' + Row(LinkedCompany, 'BIFT-EXAMPLE', '2') + ',' + Row(CreateGuid(), 'BIFT-EXAMPLE', '3') + ',' + Row(Other, 'Invoice', '7') + ',' + Row(Third, 'Invoice', '5') + ']');
            SetRole('MAV PtnrRead ori');
            Result := Dispatch(Request(PartnerCode, 2026, 12));
            Result.WriteTo(Text);
            Assert.IsTrue(Text.Contains('"latestCompleteMonth":"2026-11","provisional":true'), 'Provisional newer month: ' + Text);
            Assert.IsTrue(Text.Contains('"type":"BIFT-EXAMPLE","count":2,"period":"2026-12"'), 'Linked row: ' + Text);
            Assert.IsTrue(Text.EndsWith('"unlinkedCount":15}'), 'Unlinked 3+7+5: ' + Text);
            Assert.IsFalse(Text.Contains(Format(Other, 0, 4).ToLower()), 'No provider id of another partner link.');
            AssertNoLeak(Text);
            Assert.AreEqual(3, Calls, 'Token, available, report.');
            Assert.AreEqual('POST', Methods.Get(1), 'Token method.');
            Assert.IsTrue(PublicBodies.Get(1).Contains('scope=billing:reports'), 'Billing scope only.');
            Assert.AreEqual('GET', Methods.Get(2), 'Available method.');
            Assert.AreEqual(ReportPathTok + '/available', Paths.Get(2), 'Available is read first.');
            Assert.AreEqual(ReportPathTok + '?year=2026&month=12', Paths.Get(3), 'Report path.');
            Cleanup();
        end;
    end;

    /// <summary>AC3: observed fixture, December with marker 2026-05 and no rows is an ordinary empty provisional result; a stale marker adds no field.</summary>
    [Test]
    procedure AC3_ObservedStaleMarkerEmpty()
    var
        Result: JsonObject;
        Text: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize(2026, 12, 20);
            CreatePartner(true);
            EnqueueToken();
            Enqueue(200, StrSubstNo(AvailableTok, '2026-05'));
            Enqueue(200, '[]');
            SetRole('MAV PtnrRead ori');
            Result := Dispatch(Request(PartnerCode, 2026, 12));
            Result.WriteTo(Text);
            Assert.AreEqual('{"latestCompleteMonth":"2026-05","provisional":true,"transactions":[],"unlinkedCount":0}', Text, 'Exact stale empty result.');
            Cleanup();
        end;
    end;

    /// <summary>AC1: a month at or before the marker is not provisional.</summary>
    [Test]
    procedure AC1_CompleteMonthNotProvisional()
    var
        Text: Text;
    begin
        Initialize(2026, 12, 20);
        CreatePartner(true);
        EnqueueToken();
        Enqueue(200, StrSubstNo(AvailableTok, '2026-11'));
        Enqueue(200, '[]');
        SetRole('MAV PtnrRead ori');
        Dispatch(Request(PartnerCode, 2026, 11)).WriteTo(Text);
        Assert.IsTrue(Text.Contains('"provisional":false'), Text);
        Cleanup();
    end;

    /// <summary>AC1: invalid input is refused before any HTTP in both languages.</summary>
    [Test]
    procedure AC1_InvalidInputBeforeHttp()
    var
        Payload: Text;
        Response: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize(2026, 12, 20);
            CreatePartner(true);
            SetRole('MAV PtnrRead ori');
            foreach Payload in InvalidPayloads() do begin
                Response := DispatchText(Payload);
                Assert.IsTrue(Response.Contains('"status":"Error"'), 'Refused: ' + Payload + ' => ' + Response);
            end;
            Assert.AreEqual(0, Calls, 'No HTTP for invalid input.');
            Cleanup();
        end;
    end;

    /// <summary>AC3: blank Billing Company Reference refuses before HTTP; changing it clears the cached token.</summary>
    [Test]
    procedure AC3_BillingReferenceRules()
    var
        PartnerSetup: Record "Maventa Partner Setup ori";
        Response: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize(2026, 12, 20);
            CreatePartner(false);
            SetRole('MAV PtnrRead ori');
            Response := DispatchText(Request(PartnerCode, 2026, 12));
            Assert.IsTrue(Response.Contains('"status":"Error"'), 'Blank billing reference refused: ' + Response);
            Assert.AreEqual(0, Calls, 'No HTTP when blank.');
            FixtureRole();
            PartnerSetup.Get(PartnerCode);
            PartnerSetup.Validate("Billing Company Reference", CreateGuid());
            PartnerSetup.Modify(true);
            Commit();
            SetRole('MAV PtnrRead ori');
            EnqueueToken();
            Enqueue(200, StrSubstNo(AvailableTok, '2026-11'));
            Enqueue(200, '[]');
            Dispatch(Request(PartnerCode, 2026, 12));
            FixtureRole();
            PartnerSetup.Get(PartnerCode);
            Assert.AreEqual('billing:reports', PartnerSetup."Token Scopes", 'Token bound to billing scope.');
            PartnerSetup.Validate("Billing Company Reference", CreateGuid());
            Assert.AreEqual('', PartnerSetup."Token Scopes", 'Changing the billing reference clears the cache.');
            Assert.AreEqual(0DT, PartnerSetup."Token Expires At", 'Expiry cleared.');
            Cleanup();
        end;
    end;

    /// <summary>AC3: months older than the retention rule are refused with PeriodUnavailable after the marker read and before the report call; the oldest readable month is named.</summary>
    [Test]
    procedure AC3_PeriodUnavailableAndRetentionWindow()
    var
        Response: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize(2026, 12, 20);
            CreatePartner(true);
            SetRole('MAV PtnrRead ori');
            EnqueueToken();
            Enqueue(200, StrSubstNo(AvailableTok, '2026-11'));
            Response := DispatchText(Request(PartnerCode, 2026, 9));
            Assert.IsTrue(Response.Contains('PeriodUnavailable') and Response.Contains('2026-10'), 'Oldest month named: ' + Response);
            Assert.AreEqual(2, Calls, 'No report call.');
            Cleanup();
            // Up to the 15th of the first month of the quarter the previous quarter is readable.
            Initialize(2026, 10, 15);
            CreatePartner(true);
            SetRole('MAV PtnrRead ori');
            EnqueueToken();
            Enqueue(200, StrSubstNo(AvailableTok, '2026-09'));
            Enqueue(200, '[]');
            Dispatch(Request(PartnerCode, 2026, 7));
            Cleanup();
            Initialize(2026, 10, 16);
            CreatePartner(true);
            SetRole('MAV PtnrRead ori');
            EnqueueToken();
            Enqueue(200, StrSubstNo(AvailableTok, '2026-09'));
            Response := DispatchText(Request(PartnerCode, 2026, 8));
            Assert.IsTrue(Response.Contains('PeriodUnavailable') and Response.Contains('2026-09'), 'After the 15th only the previous month remains: ' + Response);
            Cleanup();
        end;
    end;

    /// <summary>AC3 (review 7893190005): retention and the current month use the UTC calendar date, never the session's time zone. 2026-10-16 00:30 UTC is October 16: July is refused and September named; 2026-10-15 23:30 UTC is still October 15: July is readable.</summary>
    [Test]
    procedure AC3_RetentionUsesUtcCalendarDate()
    var
        Billing: Codeunit "Maventa Billing Mgt ori";
        AfterCutoff: DateTime;
        BeforeCutoff: DateTime;
        Response: Text;
    begin
        Evaluate(AfterCutoff, '2026-10-16T00:30:00Z', 9);
        Evaluate(BeforeCutoff, '2026-10-15T23:30:00Z', 9);
        Assert.AreEqual(DMY2Date(16, 10, 2026), Billing.UtcDate(AfterCutoff), 'UTC date after midnight UTC.');
        Assert.AreEqual(DMY2Date(15, 10, 2026), Billing.UtcDate(BeforeCutoff), 'UTC date before midnight UTC.');
        foreach Lcid in Languages() do begin
            Initialize(2026, 10, 16);
            ClockNow := AfterCutoff;
            CreatePartner(true);
            SetRole('MAV PtnrRead ori');
            EnqueueToken();
            Enqueue(200, StrSubstNo(AvailableTok, '2026-09'));
            Response := DispatchText(Request(PartnerCode, 2026, 7));
            Assert.IsTrue(Response.Contains('PeriodUnavailable') and Response.Contains('2026-09'), 'After 15 October UTC only September remains: ' + Response);
            Assert.AreEqual(2, Calls, 'No report call.');
            Cleanup();
            Initialize(2026, 10, 15);
            ClockNow := BeforeCutoff;
            CreatePartner(true);
            SetRole('MAV PtnrRead ori');
            EnqueueToken();
            Enqueue(200, StrSubstNo(AvailableTok, '2026-09'));
            Enqueue(200, '[]');
            Dispatch(Request(PartnerCode, 2026, 7));
            Cleanup();
        end;
    end;

    /// <summary>AC3: missing, malformed and future markers are refused without a report call.</summary>
    [Test]
    procedure AC3_InvalidMarkerRefused()
    var
        Marker: Text;
        Response: Text;
    begin
        foreach Marker in Markers() do begin
            Initialize(2026, 12, 20);
            CreatePartner(true);
            SetRole('MAV PtnrRead ori');
            EnqueueToken();
            Enqueue(200, Marker);
            Response := DispatchText(Request(PartnerCode, 2026, 12));
            Assert.IsTrue(Response.Contains('"status":"Error"'), 'Refused marker ' + Marker + ': ' + Response);
            Assert.AreEqual(2, Calls, 'No report call for ' + Marker);
            AssertNoLeak(Response);
            Cleanup();
        end;
    end;

    /// <summary>Secret boundary: action names that look like keys or tokens come back as Unknown with the count kept, nowhere else.</summary>
    [Test]
    procedure Secret_ActionNameVocabulary()
    var
        Text: Text;
        Guid: Guid;
    begin
        Initialize(2026, 12, 20);
        CreatePartner(true);
        LinkedCompany := CreateGuid();
        CreateLink(PartnerCode, Enum::"Maventa Environment ori"::Test, LinkedCompany);
        Guid := CreateGuid();
        EnqueueToken();
        Enqueue(200, StrSubstNo(AvailableTok, '2026-12'));
        Enqueue(200, '[' + Row(LinkedCompany, LowerCase(Format(Guid, 0, 4)), '1') + ',' + Row(LinkedCompany, DelChr(Format(Guid, 0, 4), '=', '-'), '2') + ',' + Row(LinkedCompany, 'bift-test-token-ABCDEFGHIJKLMNOPQRSTUVWXYZ', '3') + ',' + Row(LinkedCompany, 'bad/char', '4') + ',' + Row(LinkedCompany, 'Peppol send_1', '5') + ']');
        SetRole('MAV PtnrRead ori');
        Dispatch(Request(PartnerCode, 2026, 12)).WriteTo(Text);
        Assert.IsTrue(Text.Contains('"type":"Unknown","count":1'), Text);
        Assert.IsTrue(Text.Contains('"type":"Unknown","count":2'), Text);
        Assert.IsTrue(Text.Contains('"type":"Unknown","count":3'), Text);
        Assert.IsTrue(Text.Contains('"type":"Unknown","count":4'), Text);
        Assert.IsTrue(Text.Contains('"type":"Peppol send_1","count":5'), Text);
        Assert.IsFalse(Text.Contains(DelChr(Format(Guid, 0, 4), '=', '-')), 'Key never returned.');
        AssertNoLeak(Text);
        Cleanup();
    end;

    /// <summary>Refusal: missing, empty, numeric action_name and bad counts give a structured error with no partial result.</summary>
    [Test]
    procedure Refusal_InvalidRows()
    var
        RowText: Text;
        Response: Text;
    begin
        foreach RowText in InvalidRows() do begin
            Initialize(2026, 12, 20);
            CreatePartner(true);
            SetRole('MAV PtnrRead ori');
            EnqueueToken();
            Enqueue(200, StrSubstNo(AvailableTok, '2026-12'));
            Enqueue(200, '[' + RowText + ']');
            Response := DispatchText(Request(PartnerCode, 2026, 12));
            Assert.IsTrue(Response.Contains('"status":"Error"'), 'Refused: ' + RowText + ' => ' + Response);
            Assert.IsFalse(Response.Contains('"transactions"'), 'No partial result: ' + RowText + ' => ' + Response);
            AssertNoLeak(Response);
            Cleanup();
        end;
    end;

    /// <summary>Edge: unlinked counts that overflow are refused.</summary>
    [Test]
    procedure Edge_OverflowRefused()
    var
        Response: Text;
    begin
        Initialize(2026, 12, 20);
        CreatePartner(true);
        SetRole('MAV PtnrRead ori');
        EnqueueToken();
        Enqueue(200, StrSubstNo(AvailableTok, '2026-12'));
        Enqueue(200, '[' + Row(CreateGuid(), 'A', '2147483647') + ',' + Row(CreateGuid(), 'A', '1') + ']');
        Response := DispatchText(Request(PartnerCode, 2026, 12));
        Assert.IsTrue(Response.Contains('"status":"Error"'), Response);
        Cleanup();
    end;

    /// <summary>Recovery: 503 is retried for the read, 400 is not; error bodies never leak.</summary>
    [Test]
    procedure Edge_RetryAndRefusal()
    var
        Text: Text;
        Response: Text;
    begin
        Initialize(2026, 12, 20);
        CreatePartner(true);
        SetRole('MAV PtnrRead ori');
        EnqueueToken();
        Enqueue(503, '{}');
        Enqueue(200, StrSubstNo(AvailableTok, '2026-12'));
        Enqueue(429, '{}');
        Enqueue(200, '[]');
        Dispatch(Request(PartnerCode, 2026, 12)).WriteTo(Text);
        Assert.AreEqual(5, Calls, 'Token, 503+200, 429+200.');
        Cleanup();
        Initialize(2026, 12, 20);
        CreatePartner(true);
        SetRole('MAV PtnrRead ori');
        EnqueueToken();
        Enqueue(400, '{"error":"invalid_request","detail":"bift-test-token"}');
        Response := DispatchText(Request(PartnerCode, 2026, 12));
        Assert.IsTrue(Response.Contains('"status":"Error"') and Response.Contains('400'), Response);
        Assert.AreEqual(2, Calls, '400 is not retried.');
        AssertNoLeak(Response);
        Cleanup();
    end;

    /// <summary>Permission boundary: every customer role is denied with zero HTTP; the partner read set is enough.</summary>
    [Test]
    procedure Permission_CustomerRolesDenied()
    var
        Role: Text;
        Response: Text;
    begin
        foreach Lcid in Languages() do
            foreach Role in 'BIFROST MAVRead ori,MAV Admin ori,BIFROST MAVFull ori'.Split(',') do begin
                Initialize(2026, 12, 20);
                CreatePartner(true);
                SetRole(CopyStr(Role, 1, 20));
                Response := DispatchText(Request(PartnerCode, 2026, 12));
                Assert.IsTrue(Response.Contains('"status":"Error"'), Role + ': ' + Response);
                Assert.AreEqual(0, Calls, 'Denied before HTTP: ' + Role);
                Cleanup();
            end;
    end;

    /// <summary>Help: description, keywords are translated and every contract chapter exists without secrets.</summary>
    [Test]
    procedure Help_TranslatedAndChapters()
    var
        Impl: Codeunit "Mav BillCounts Get Impl ori";
        Chapter: JsonObject;
        List: JsonArray;
        Overview: Text;
        Notes: Text;
        English: Text;
        Icelandic: Text;
        Original: Integer;
    begin
        Original := GlobalLanguage();
        GlobalLanguage(1033);
        English := Impl.GetDescription() + Impl.GetKeywords();
        GlobalLanguage(1039);
        Icelandic := Impl.GetDescription() + Impl.GetKeywords();
        GlobalLanguage(Original);
        Assert.AreNotEqual(English, Icelandic, 'Translated.');
        Assert.IsTrue(Impl.GetEnvelope(Chapter), 'Envelope');
        Assert.IsFalse(Impl.GetTarget(List), 'Target');
        Assert.IsTrue(Impl.GetParameters(List), 'Parameters');
        Assert.AreEqual(3, List.Count(), 'Three parameters.');
        Assert.IsTrue(Impl.GetResponse(Chapter), 'Response');
        Assert.IsTrue(Impl.GetErrors(List), 'Errors');
        Assert.IsTrue(Impl.GetEffect(Chapter), 'Effect');
        Assert.IsTrue(Impl.GetMetering(Chapter), 'Metering');
        Assert.IsTrue(Impl.GetRelated(List), 'Related');
        Assert.IsTrue(Impl.GetWorkflow(Chapter), 'Workflow');
        Assert.IsTrue(Impl.GetExamples(List), 'Examples');
        Assert.IsTrue(Impl.GetOverview(Overview), 'Overview');
        Assert.IsTrue(Impl.GetNotes(Notes), 'Notes');
        AssertNoLeak(Overview + Notes);
    end;

    /// <summary>Retention rule unit: plain-code vocabulary.</summary>
    [Test]
    procedure Vocabulary_PlainCode()
    var
        Billing: Codeunit "Maventa Billing Mgt ori";
    begin
        Assert.IsTrue(Billing.IsPlainCode('BIFT-EXAMPLE'), 'Fixture');
        Assert.IsFalse(Billing.IsPlainCode(''), 'Empty');
        Assert.IsFalse(Billing.IsPlainCode(PadStr('', 51, ' ')), 'Too long');
        Assert.IsFalse(Billing.IsPlainCode(PadStr('', 20, 'a')), 'Run of 20');
        Assert.IsTrue(Billing.IsPlainCode(PadStr('', 19, 'a')), 'Run of 19');
        Assert.IsFalse(Billing.IsPlainCode('12345678-1234-1234-1234-123456789012'), 'Guid');
        Assert.IsFalse(Billing.IsPlainCode('a.b'), 'Dot');
    end;

    local procedure Languages() Values: List of [Integer]
    begin
        Values.Add(1033);
        Values.Add(1039);
    end;

    local procedure InvalidPayloads() Values: List of [Text]
    begin
        Values.Add('{"partnerCode":"' + PartnerCode + '","year":2026,"month":13}');
        Values.Add('{"partnerCode":"' + PartnerCode + '","year":2026,"month":0}');
        Values.Add('{"partnerCode":"' + PartnerCode + '","year":"2026","month":12}');
        Values.Add('{"partnerCode":"' + PartnerCode + '","year":2026.5,"month":12}');
        Values.Add('{"partnerCode":"' + PartnerCode + '","year":2026}');
        Values.Add('{"year":2026,"month":12}');
        Values.Add('{"partnerCode":"' + PartnerCode + '","year":2026,"month":12,"extra":true}');
        Values.Add('{"partnerCode":"' + PartnerCode + '","year":2027,"month":1}');
        Values.Add('{"partnerCode":"bad code!","year":2026,"month":12}');
        Values.Add('{"partnerCode":"XNOSUCHPARTNER","year":2026,"month":12}');
    end;

    local procedure Markers() Values: List of [Text]
    begin
        Values.Add('{}');
        Values.Add('{"latest_available_month":null}');
        Values.Add('{"latest_available_month":"2026-13"}');
        Values.Add('{"latest_available_month":"2027-01"}');
        Values.Add('{"latest_available_month":"abc"}');
        Values.Add('{"latest_available_month":202611}');
        Values.Add('[]');
    end;

    local procedure InvalidRows() Values: List of [Text]
    begin
        Values.Add('{"company_id":"' + Format(CreateGuid(), 0, 4) + '","action_count":1}');
        Values.Add(Row(CreateGuid(), '', '1'));
        Values.Add('{"company_id":"' + Format(CreateGuid(), 0, 4) + '","action_name":7,"action_count":1}');
        Values.Add(Row(CreateGuid(), 'A', '-1'));
        Values.Add(Row(CreateGuid(), 'A', '1.5'));
        Values.Add(Row(CreateGuid(), 'A', '99999999999'));
        Values.Add(Row(CreateGuid(), 'A', '"3"'));
        Values.Add('{"company_id":"not-a-guid","action_name":"A","action_count":1}');
        Values.Add('7');
    end;

    local procedure Row(CompanyId: Guid; ActionName: Text; Count: Text): Text
    begin
        exit(StrSubstNo(RowTok, LowerCase(Format(CompanyId, 0, 4)), ActionName, Count));
    end;

    local procedure Initialize(Year: Integer; Month: Integer; Day: Integer)
    begin
        if not Bound then
            Bound := BindSubscription(this);
        Clear(Statuses);
        Clear(Bodies);
        Clear(Methods);
        Clear(Paths);
        Clear(PublicBodies);
        Calls := 0;
        ClockNow := CreateDateTime(DMY2Date(Day, Month, Year), 120000T);
        PartnerCode := '';
    end;

    local procedure SetRole(Role: Code[20])
    begin
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Permission mocking must be active.');
        LowerPermissions.SetExactPermissionSet(Role);
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('Maventa Test ori');
    end;

    local procedure FixtureRole()
    begin
        SetRole('MAV PtnrAdmin ori');
        LowerPermissions.AddPermissionSet('Maventa Fixture ori');
    end;

    local procedure CreatePartner(WithBilling: Boolean)
    var
        PartnerSetup: Record "Maventa Partner Setup ori";
    begin
        FixtureRole();
        PartnerCode := CopyStr('X' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, 20);
        PartnerSetup.Init();
        PartnerSetup.Code := PartnerCode;
        PartnerSetup.Insert(true);
        PartnerSetup.Validate("Partner Company Reference", CreateGuid());
        if WithBilling then
            PartnerSetup.Validate("Billing Company Reference", CreateGuid());
        PartnerSetup.Modify(true);
        TokenMgt.StoreKey(true, PartnerCode, false, SecretText.SecretStrSubstNo('bift-test-user-key'));
        TokenMgt.StoreKey(true, PartnerCode, true, SecretText.SecretStrSubstNo('bift-test-vendor-key'));
        PartnerSetup.Get(PartnerCode);
        PartnerSetup.Validate(Enabled, true);
        PartnerSetup.Modify(true);
        Commit();
    end;

    local procedure CreateLink(Partner: Code[20]; Environment: Enum "Maventa Environment ori"; ProviderId: Guid)
    var
        CompanyLink: Record "Maventa Company Link ori";
    begin
        CompanyLink.Init();
        CompanyLink."Link Id" := CreateGuid();
        CompanyLink."Partner Code" := Partner;
        CompanyLink.Environment := Environment;
        CompanyLink."Provider Company Id" := ProviderId;
        CompanyLink.Insert();
        Commit();
    end;

    local procedure Cleanup()
    var
        PartnerSetup: Record "Maventa Partner Setup ori";
        CompanyLink: Record "Maventa Company Link ori";
    begin
        FixtureRole();
        CompanyLink.SetFilter("Partner Code", '%1|%2', PartnerCode, 'XOTHERPARTNER');
        CompanyLink.DeleteAll();
        if PartnerSetup.Get(PartnerCode) then begin
            PartnerSetup.Enabled := false;
            PartnerSetup.Modify();
            PartnerSetup.Delete(true);
        end;
        Commit();
    end;

    local procedure Request(Partner: Code[20]; Year: Integer; Month: Integer): Text
    begin
        exit(StrSubstNo(RequestTok, Partner, Format(Year, 0, 9), Format(Month, 0, 9)));
    end;

    local procedure Dispatch(Payload: Text): JsonObject
    var
        Response: JsonObject;
        ResponseText: Text;
    begin
        ResponseText := DispatchText(Payload);
        Assert.IsTrue(Response.ReadFrom(ResponseText), 'JSON response: ' + ResponseText);
        Assert.AreEqual('Success', Response.GetText('status'), ResponseText);
        exit(Response.GetObject('result'));
    end;

    local procedure DispatchText(Payload: Text) ResponseText: Text
    var
        Dispatcher: Codeunit "Dispatcher ori";
        RequestContent: BigText;
        ResponseContent: BigText;
        ContentType: Text[100];
        MessageId: Guid;
        EmptyTask: Guid;
        ResponseTime: Duration;
    begin
        RequestContent.AddText(Payload);
        Dispatcher.EnqueueAndProcess(Enum::"Message Type ori"::"Maventa.BillingCounts.Get", Enum::"Message Version ori"::"1.0", '', 'X-P4-TEST', 'text/json', RequestContent, EmptyTask, Lcid, MessageId, ResponseContent, ContentType, ResponseTime);
        ResponseContent.GetSubText(ResponseText, 1);
        AssertNoLeak(ResponseText);
    end;

    local procedure AssertNoLeak(Value: Text)
    begin
        Assert.IsFalse(Value.Contains('bift-test-token'), 'Token never returned.');
        Assert.IsFalse(Value.Contains('bift-test-user-key'), 'User key never returned.');
        Assert.IsFalse(Value.Contains('bift-test-vendor-key'), 'Vendor key never returned.');
        Assert.IsFalse(Value.Contains('bift-test-name'), 'Company name never returned.');
        Assert.IsFalse(Value.Contains('bift-test-bid'), 'Business id never returned.');
        Assert.IsFalse(Value.Contains('bift-test-license'), 'License key never returned.');
    end;

    local procedure EnqueueToken()
    begin
        Enqueue(200, TokenTok);
    end;

    local procedure Enqueue(Status: Integer; Body: Text)
    begin
        Statuses.Add(Status);
        Bodies.Add(Body);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa Billing Mgt ori", OnReadBillingClock, '', false, false)]
    local procedure MockClock(var Value: DateTime)
    begin
        if ClockNow <> 0DT then
            Value := ClockNow;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa HTTP ori", OnBeforeSendRequest, '', false, false)]
    local procedure MockSend(Method: Text; Url: Text; PublicBodyPart: Text; HasToken: Boolean; var Sent: Boolean; var StatusCode: Integer; var Body: Text; var RetryAfter: Text; var Handled: Boolean)
    begin
        Calls += 1;
        Assert.IsTrue(Calls <= Statuses.Count(), 'Unexpected provider call: ' + Method + ' ' + Url);
        Methods.Add(Method);
        Paths.Add(Url);
        PublicBodies.Add(PublicBodyPart);
        Sent := Statuses.Get(Calls) <> 0;
        StatusCode := Statuses.Get(Calls);
        Body := Bodies.Get(Calls);
        RetryAfter := '0';
        Handled := true;
    end;
}
