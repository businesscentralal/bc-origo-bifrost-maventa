namespace Origo.Bifrost.Maventa.Test;

using Origo.Bifrost;
using Origo.Bifrost.Maventa;
using System.Environment.Configuration;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>
/// Issue #13: a request that Business Central blocked (Allow HttpClient Requests off for Bifrost Maventa) is refused at once with the
/// blocked-request error and no retry; other transport failures report "timeout" only when the measured time reached the timeout, else
/// "no connection". HTTP answers come from the adapter's internal seams (OnBeforeSendRequest, OnTransportFailure); the NAV App Setting row
/// is written by the test before permissions are lowered and restored by Initialize. Every scenario runs in 1033 and 1039 against the
/// en-US source and the is-IS translation of the product labels. Product rights come from the real product roles through Permissions Mock.
/// </summary>
codeunit 99607 "Mav HttpBlock Tests ori"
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
        MaventaHttp: Codeunit "Maventa HTTP ori";
        MockStatus: List of [Integer];
        CallCount: Integer;
        AllowedMode: Integer;
        ElapsedOverride: BigInteger;
        UseElapsedOverride: Boolean;
        Bound: Boolean;
        RowSaved: Boolean;
        SavedRowExists: Boolean;
        SavedRowAllowed: Boolean;
        ConnectionCode: Code[20];
        MaventaAppIdTok: Label '95501eac-4ebf-4b40-80d2-195d90bb7971', Locked = true;
        CurrentPathTok: Label '/oauth2/current', Locked = true;
        BlockedEnTok: Label 'The Business Central environment blocked the request to Maventa. Allow outgoing HTTP requests for Bifrost Maventa in Extension Management and try again.', Locked = true;
        BlockedIsTok: Label 'Business Central-umhverfið hindraði beiðnina til Maventa. Leyfðu HTTP-beiðnir út fyrir Bifröst Maventa í Viðbótastjórnun og reyndu aftur.', Locked = true;
        UnavailableEnTok: Label 'Maventa could not be reached after %1 attempts (last answer: %2). Try again later.', Locked = true;
        UnavailableIsTok: Label 'Ekki náðist í Maventa eftir %1 tilraunir (síðasta svar: %2). Reyndu aftur síðar.', Locked = true;
        TimeoutEnTok: Label 'timeout', Locked = true;
        TimeoutIsTok: Label 'tímamörk', Locked = true;
        NoConnectionEnTok: Label 'no connection', Locked = true;
        NoConnectionIsTok: Label 'engin tenging', Locked = true;

    // ---------------------------------------------------------------- AC01-AC05: blocked requests refused at once

    /// <summary>AC01: Connection.Get through the Dispatcher with the row off and the seam reading the setting returns status Error with the blocked-request text.</summary>
    [Test]
    procedure Scenario_AC01_ConnGet_SettingOff_BlockedErr()
    var
        Lcid: Integer;
        Response: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            SetRow(true, false);
            CreateCustomer();
            Enqueue(0);
            AllowedMode := ReadSettingMode();
            SetApiRole();
            Response := DispatchConnectionGet(Lcid);
            Assert.IsTrue(Response.Contains('"status":"Error"'), 'Blocked request is an Error: ' + Response);
            Assert.IsTrue(Response.Contains(ExpectedBlocked(Lcid)), 'Blocked-request text in ' + Format(Lcid) + ': ' + Response);
            RestoreLanguage();
        end;
    end;

    /// <summary>AC02: the AC01 case sends exactly one request: no retry after a blocked request.</summary>
    [Test]
    procedure Scenario_AC02_ConnGet_SettingOff_OneRequest()
    var
        Lcid: Integer;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            SetRow(true, false);
            CreateCustomer();
            Enqueue(0);
            Enqueue(0);
            Enqueue(0);
            AllowedMode := ReadSettingMode();
            SetApiRole();
            DispatchConnectionGet(Lcid);
            Assert.AreEqual(1, CallCount, 'A blocked request is not retried.');
            RestoreLanguage();
        end;
    end;

    /// <summary>AC03: partner Test Connection with the seam answering "blocked" raises the blocked-request error.</summary>
    [Test]
    procedure Scenario_AC03_PartnerBlocked_BlockedErr()
    var
        Lcid: Integer;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            CreatePartner();
            Enqueue(0);
            Enqueue(0);
            Enqueue(0);
            AllowedMode := OffMode();
            SetRoles('MAV PtnrAdmin ori', 'Maventa Test ori');
            GlobalLanguage(Lcid);
            asserterror TokenMgt.TestConnection(true, ConnectionCode);
            Assert.ExpectedError(ExpectedBlocked(Lcid));
            Assert.AreEqual(1, CallCount, 'A blocked partner request is not retried.');
            RestoreLanguage();
        end;
    end;

    /// <summary>AC04: a non-retryable Send with the seam answering "blocked" raises the blocked-request error.</summary>
    [Test]
    procedure Scenario_AC04_NonRetryableBlocked_BlockedErr()
    var
        Lcid: Integer;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Enqueue(0);
            AllowedMode := OffMode();
            SetRoles('MAV Admin ori', 'Maventa Test ori');
            GlobalLanguage(Lcid);
            asserterror SendRead(false);
            Assert.ExpectedError(ExpectedBlocked(Lcid));
            RestoreLanguage();
        end;
    end;

    /// <summary>AC05: the AC04 case sends exactly one request.</summary>
    [Test]
    procedure Scenario_AC05_NonRetryableBlocked_OneRequest()
    var
        Lcid: Integer;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Enqueue(0);
            Enqueue(0);
            AllowedMode := OffMode();
            SetRoles('MAV Admin ori', 'Maventa Test ori');
            GlobalLanguage(Lcid);
            asserterror SendRead(false);
            Assert.AreEqual(1, CallCount, 'One request only.');
            RestoreLanguage();
        end;
    end;

    // ---------------------------------------------------------------- AC06-AC10: allowed failures

    /// <summary>AC06: Connection.Get, HTTP allowed, three fast transport failures: UnavailableErr(3, no connection).</summary>
    [Test]
    procedure Scenario_AC06_ConnGet_FastFailure_NoConnection()
    var
        Lcid: Integer;
        Response: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            CreateCustomer();
            Enqueue(0);
            Enqueue(0);
            Enqueue(0);
            SetApiRole();
            Response := DispatchConnectionGet(Lcid);
            Assert.IsTrue(Response.Contains('"status":"Error"'), 'Unreachable is an Error: ' + Response);
            Assert.IsTrue(Response.Contains(ExpectedUnavailable(Lcid, 3, false)), 'No-connection text in ' + Format(Lcid) + ': ' + Response);
            Assert.IsFalse(Response.Contains(ExpectedAnswer(Lcid, true)), 'A fast failure is no timeout: ' + Response);
            RestoreLanguage();
        end;
    end;

    /// <summary>AC07: the AC06 case sends three requests.</summary>
    [Test]
    procedure Scenario_AC07_ConnGet_FastFailure_ThreeRequests()
    var
        Lcid: Integer;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            CreateCustomer();
            Enqueue(0);
            Enqueue(0);
            Enqueue(0);
            SetApiRole();
            DispatchConnectionGet(Lcid);
            Assert.AreEqual(3, CallCount, 'Reads retry transport failures, at most 3 attempts.');
            RestoreLanguage();
        end;
    end;

    /// <summary>AC08: a non-retryable Send, HTTP allowed, one fast failure: UnavailableErr(1, no connection).</summary>
    [Test]
    procedure Scenario_AC08_NonRetryable_FastFailure_NoConnection()
    var
        Lcid: Integer;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Enqueue(0);
            SetRoles('MAV Admin ori', 'Maventa Test ori');
            GlobalLanguage(Lcid);
            asserterror SendRead(false);
            Assert.ExpectedError(ExpectedUnavailable(Lcid, 1, false));
            RestoreLanguage();
        end;
    end;

    /// <summary>AC09: the AC08 case sends one request.</summary>
    [Test]
    procedure Scenario_AC09_NonRetryable_FastFailure_OneRequest()
    var
        Lcid: Integer;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Enqueue(0);
            Enqueue(0);
            SetRoles('MAV Admin ori', 'Maventa Test ori');
            GlobalLanguage(Lcid);
            asserterror SendRead(false);
            Assert.AreEqual(1, CallCount, 'A write-like call is not retried.');
            RestoreLanguage();
        end;
    end;

    /// <summary>AC10: a read whose failures each took the full timeout (seam ElapsedMs := TimeoutMs) reports UnavailableErr(3, timeout).</summary>
    [Test]
    procedure Scenario_AC10_ElapsedAtTimeout_ReportsTimeout()
    var
        Lcid: Integer;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Enqueue(0);
            Enqueue(0);
            Enqueue(0);
            UseElapsedOverride := true;
            ElapsedOverride := MaventaHttp.DefaultTimeout();
            SetRoles('MAV Admin ori', 'Maventa Test ori');
            GlobalLanguage(Lcid);
            asserterror SendRead(true);
            Assert.ExpectedError(ExpectedUnavailable(Lcid, 3, true));
            Assert.AreEqual(3, CallCount, 'Timeouts of reads are retried, at most 3 attempts.');
            RestoreLanguage();
        end;
    end;

    // ---------------------------------------------------------------- AC11-AC12: answer word

    /// <summary>AC11: 30000 and 30001 ms of a 30000 ms timeout report "timeout" (no tolerance).</summary>
    [Test]
    procedure Scenario_AC11_Answer_AtOrAboveTimeout()
    var
        Lcid: Integer;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            SetRoles('MAV Admin ori', 'Maventa Test ori');
            GlobalLanguage(Lcid);
            Assert.AreEqual(ExpectedAnswer(Lcid, true), MaventaHttp.TransportFailureAnswer(30000, 30000), 'Elapsed = timeout.');
            Assert.AreEqual(ExpectedAnswer(Lcid, true), MaventaHttp.TransportFailureAnswer(30001, 30000), 'Elapsed > timeout.');
            RestoreLanguage();
        end;
    end;

    /// <summary>AC12: 0, 27000 and 29999 ms of a 30000 ms timeout report "no connection".</summary>
    [Test]
    procedure Scenario_AC12_Answer_BelowTimeout()
    var
        Lcid: Integer;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            SetRoles('MAV Admin ori', 'Maventa Test ori');
            GlobalLanguage(Lcid);
            Assert.AreEqual(ExpectedAnswer(Lcid, false), MaventaHttp.TransportFailureAnswer(0, 30000), 'Elapsed 0.');
            Assert.AreEqual(ExpectedAnswer(Lcid, false), MaventaHttp.TransportFailureAnswer(27000, 30000), 'Elapsed 27000.');
            Assert.AreEqual(ExpectedAnswer(Lcid, false), MaventaHttp.TransportFailureAnswer(29999, 30000), 'Elapsed 1 ms short.');
            RestoreLanguage();
        end;
    end;

    // ---------------------------------------------------------------- AC13-AC17: reading the extension setting

    /// <summary>AC13: without a NAV App Setting row for the app, IsHttpAllowed returns true. Maventa Test ori grants the read indirectly (r), so the adapter reads the table while the test codeunit itself does not.</summary>
    [Test]
    procedure Scenario_AC13_MissingRow_Allowed()
    var
        AppSetting: Record "NAV App Setting";
        Lcid: Integer;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            SetRow(false, false);
            SetRoles('MAV Admin ori', 'Maventa Test ori');
            GlobalLanguage(Lcid);
            Assert.IsFalse(AppSetting.Get(MaventaAppId()), 'Precondition: no row for the app.');
            Assert.IsTrue(MaventaHttp.IsHttpAllowed(), 'Missing row = allowed.');
            // Control with the same sets: a row that is off is read and reported, so the read path (not the permission fallback) ran above.
            LowerPermissions.SetOutsideO365Scope();
            SetRow(true, false);
            SetRoles('MAV Admin ori', 'Maventa Test ori');
            Assert.IsFalse(MaventaHttp.IsHttpAllowed(), 'Control: row off with the same sets = not allowed.');
            RestoreLanguage();
        end;
    end;

    /// <summary>AC14: row off, MAV Admin ori + Maventa Test ori (read on NAV App Setting): IsHttpAllowed returns false.</summary>
    [Test]
    procedure Scenario_AC14_RowOff_ReadSet_NotAllowed()
    var
        Lcid: Integer;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            SetRow(true, false);
            SetRoles('MAV Admin ori', 'Maventa Test ori');
            GlobalLanguage(Lcid);
            Assert.IsFalse(MaventaHttp.IsHttpAllowed(), 'Row off = not allowed.');
            RestoreLanguage();
        end;
    end;

    /// <summary>AC15: row on: IsHttpAllowed returns true.</summary>
    [Test]
    procedure Scenario_AC15_RowOn_Allowed()
    var
        Lcid: Integer;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            SetRow(true, true);
            SetRoles('MAV Admin ori', 'Maventa Test ori');
            GlobalLanguage(Lcid);
            Assert.IsTrue(MaventaHttp.IsHttpAllowed(), 'Row on = allowed.');
            RestoreLanguage();
        end;
    end;

    /// <summary>AC16: row off, MAV Admin ori + Maventa NoAppSet ori (no read on NAV App Setting): IsHttpAllowed returns true without a permission error.</summary>
    [Test]
    procedure Scenario_AC16_NoPermission_FallbackAllowed()
    var
        AppSetting: Record "NAV App Setting";
        Lcid: Integer;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            SetRow(true, false);
            SetRoles('MAV Admin ori', 'Maventa NoAppSet ori');
            GlobalLanguage(Lcid);
            Assert.IsFalse(AppSetting.ReadPermission(), 'Precondition: the caller has no read on NAV App Setting.');
            Assert.IsTrue(MaventaHttp.IsHttpAllowed(), 'No permission = allowed, no permission error.');
            RestoreLanguage();
        end;
    end;

    /// <summary>AC17: customer Test Connection with the AC16 sets, row off, seam reading the setting, three fast failures: UnavailableErr(3, no connection).</summary>
    [Test]
    procedure Scenario_AC17_NoPermission_ConnTest_NoConnection()
    var
        Lcid: Integer;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            SetRow(true, false);
            CreateCustomer();
            Enqueue(0);
            Enqueue(0);
            Enqueue(0);
            AllowedMode := ReadSettingMode();
            SetRoles('MAV Admin ori', 'Maventa NoAppSet ori');
            GlobalLanguage(Lcid);
            asserterror TokenMgt.TestConnection(false, ConnectionCode);
            Assert.ExpectedError(ExpectedUnavailable(Lcid, 3, false));
            Assert.AreEqual(3, CallCount, 'Unknown setting = allowed: reads retry, at most 3 attempts.');
            RestoreLanguage();
        end;
    end;

    // ---------------------------------------------------------------- helpers

    local procedure Initialize()
    var
        AppSetting: Record "NAV App Setting";
    begin
        if not Bound then
            Bound := BindSubscription(this);
        Clear(MockStatus);
        CallCount := 0;
        AllowedMode := NotHandledMode();
        ElapsedOverride := 0;
        UseElapsedOverride := false;
        LowerPermissions.SetOutsideO365Scope();
        if not RowSaved then begin
            SavedRowExists := AppSetting.Get(MaventaAppId());
            SavedRowAllowed := AppSetting."Allow HttpClient Requests";
            RowSaved := true;
        end;
        SetRow(SavedRowExists, SavedRowAllowed);
    end;

    /// <summary>Writes or deletes the app's NAV App Setting row; called before permissions are lowered.</summary>
    local procedure SetRow(Exists: Boolean; Allowed: Boolean)
    var
        AppSetting: Record "NAV App Setting";
    begin
        if AppSetting.Get(MaventaAppId()) then begin
            if Exists then begin
                AppSetting."Allow HttpClient Requests" := Allowed;
                AppSetting.Modify();
            end else
                AppSetting.Delete();
        end else
            if Exists then begin
                AppSetting.Init();
                AppSetting."App ID" := MaventaAppId();
                AppSetting."Allow HttpClient Requests" := Allowed;
                AppSetting.Insert();
            end;
        Commit(); // asserterror rolls back; the fixture must survive it (isolation per codeunit removes it afterwards)
    end;

    local procedure SetRoles(Role: Code[20]; TestSet: Code[20])
    begin
        Assert.IsTrue(PermissionsMock.IsStarted(), 'The test runner must enable permission mocking.');
        LowerPermissions.SetExactPermissionSet(Role);
        LowerPermissions.AddPermissionSet(TestSet);
    end;

    local procedure SetApiRole()
    begin
        SetRoles('MAV Admin ori', 'Maventa Test ori');
        LowerPermissions.AddPermissionSet('BIFROST API ori');
    end;

    local procedure CreateCustomer()
    var
        Setup: Record "Maventa Setup ori";
    begin
        ConnectionCode := CopyStr('H' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, 20);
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

    local procedure CreatePartner()
    var
        PartnerSetup: Record "Maventa Partner Setup ori";
    begin
        ConnectionCode := CopyStr('P' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, 20);
        PartnerSetup.Init();
        PartnerSetup.Code := ConnectionCode;
        PartnerSetup.Insert(true);
        PartnerSetup.Validate("Partner Company Reference", CreateGuid());
        PartnerSetup.Modify(true);
        TokenMgt.StoreKey(true, ConnectionCode, false, SecretText.SecretStrSubstNo('bift-test-user-key'));
        TokenMgt.StoreKey(true, ConnectionCode, true, SecretText.SecretStrSubstNo('bift-test-vendor-key'));
        Commit();
    end;

    local procedure SendRead(Retryable: Boolean)
    var
        EmptySecret: SecretText;
        StatusCode: Integer;
        ResponseText: Text;
    begin
        MaventaHttp.Send(Enum::"Maventa Environment ori"::Test, 'GET', CurrentPathTok, EmptySecret, false, EmptySecret, false, MaventaHttp.DefaultTimeout(), Retryable, '', StatusCode, ResponseText);
    end;

    local procedure DispatchConnectionGet(Lcid: Integer) ResponseText: Text
    var
        Dispatcher: Codeunit "Dispatcher ori";
        RequestContent: BigText;
        ResponseContent: BigText;
        ContentType: Text[100];
        Payload: Text;
        Data: JsonObject;
        MessageId: Guid;
        EmptyTask: Guid;
        ResponseTime: Duration;
    begin
        GlobalLanguage(Lcid);
        Data.Add('connectionCode', ConnectionCode);
        Data.WriteTo(Payload);
        RequestContent.AddText(Payload);
        Dispatcher.EnqueueAndProcess(Enum::"Message Type ori"::"Maventa.Connection.Get", Enum::"Message Version ori"::"1.0", '', 'X-M13-TEST', 'text/json', RequestContent, EmptyTask, Lcid, MessageId, ResponseContent, ContentType, ResponseTime);
        ResponseContent.GetSubText(ResponseText, 1);
        Assert.IsFalse(ResponseText.Contains('bift-test-user-key'), 'User key never returned.');
        Assert.IsFalse(ResponseText.Contains('bift-test-vendor-key'), 'Vendor key never returned.');
    end;

    local procedure Enqueue(StatusCode: Integer)
    begin
        MockStatus.Add(StatusCode);
    end;

    local procedure ExpectedBlocked(Lcid: Integer): Text
    begin
        if Lcid = 1039 then
            exit(BlockedIsTok);
        exit(BlockedEnTok);
    end;

    local procedure ExpectedAnswer(Lcid: Integer; Timeout: Boolean): Text
    begin
        if Lcid = 1039 then begin
            if Timeout then
                exit(TimeoutIsTok);
            exit(NoConnectionIsTok);
        end;
        if Timeout then
            exit(TimeoutEnTok);
        exit(NoConnectionEnTok);
    end;

    local procedure ExpectedUnavailable(Lcid: Integer; Attempts: Integer; Timeout: Boolean): Text
    begin
        if Lcid = 1039 then
            exit(StrSubstNo(UnavailableIsTok, Attempts, ExpectedAnswer(Lcid, Timeout)));
        exit(StrSubstNo(UnavailableEnTok, Attempts, ExpectedAnswer(Lcid, Timeout)));
    end;

    local procedure MaventaAppId() AppId: Guid
    begin
        Evaluate(AppId, MaventaAppIdTok);
    end;

    local procedure Languages() Values: List of [Integer]
    begin
        Values.Add(1033);
        Values.Add(1039);
    end;

    local procedure RestoreLanguage()
    begin
        GlobalLanguage(1033);
    end;

    local procedure NotHandledMode(): Integer
    begin
        exit(0);
    end;

    local procedure OffMode(): Integer
    begin
        exit(1);
    end;

    local procedure ReadSettingMode(): Integer
    begin
        exit(2);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa HTTP ori", OnBeforeSendRequest, '', false, false)]
    local procedure MockSend(Method: Text; Url: Text; PublicBodyPart: Text; HasToken: Boolean; var Sent: Boolean; var StatusCode: Integer; var Body: Text; var RetryAfter: Text; var Handled: Boolean)
    begin
        CallCount += 1;
        Assert.IsTrue(CallCount <= MockStatus.Count(), 'Unexpected provider call ' + Format(CallCount) + ': ' + Url);
        Sent := MockStatus.Get(CallCount) <> 0;
        StatusCode := MockStatus.Get(CallCount);
        Body := '';
        RetryAfter := '0';
        Handled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa HTTP ori", OnTransportFailure, '', false, false)]
    local procedure MockTransportFailure(TimeoutMs: Integer; var ElapsedMs: BigInteger; var HttpAllowed: Boolean; var Handled: Boolean)
    begin
        if UseElapsedOverride then
            ElapsedMs := ElapsedOverride;
        case AllowedMode of
            OffMode():
                begin
                    HttpAllowed := false;
                    Handled := true;
                end;
            ReadSettingMode():
                begin
                    HttpAllowed := MaventaHttp.IsHttpAllowed();
                    Handled := true;
                end;
        end;
    end;
}
