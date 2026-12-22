namespace Origo.Bifrost.Maventa.Test;

using Origo.Bifrost;
using System.Globalization;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>
/// Asserts that Bifrost Maventa registers itself with Bifrost Foundation's application registry, answers the Foundation
/// app status event for its own app id only, and works with only its own permission sets, in LCID 1033 and 1039.
/// </summary>
codeunit 99600 "Maventa Scaffold Tst ori"
{
    Subtype = Test;
    TestPermissions = Restrictive;

    var
        Assert: Codeunit "Library Assert";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        PermissionsMock: Codeunit "Permissions Mock";
        OriginalDefaultLanguage: Text;
        AppNameTok: Label 'Bifrost Maventa', Locked = true;
        FoundationNameTok: Label 'Bifrost Foundation', Locked = true;
        AppIdNotFoundErr: Label 'The test app must depend on %1 for this test to resolve its app id.', Comment = '%1 = the app name', Locked = true;

    /// <summary>AC1: registered exactly once with the right id, name, setup page and Http Required, English.</summary>
    [Test]
    procedure Scenario_AC01_Registered_1033()
    begin
        VerifyRegistered(1033);
    end;

    /// <summary>AC1: registered exactly once with the right id, name, setup page and Http Required, Icelandic.</summary>
    [Test]
    procedure Scenario_AC01_Registered_1039()
    begin
        VerifyRegistered(1039);
    end;

    /// <summary>AC2: the status answer is given for this app id, English.</summary>
    [Test]
    procedure Scenario_AC02_StatusAnswered_1033()
    begin
        VerifyStatus(1033, 'No message types are available yet.');
    end;

    /// <summary>AC2: the status answer is given for this app id, Icelandic.</summary>
    [Test]
    procedure Scenario_AC02_StatusAnswered_1039()
    begin
        VerifyStatus(1039, 'Engar skilaboðagerðir');
    end;

    /// <summary>AC3: no answer is given for another app id, English.</summary>
    [Test]
    procedure Scenario_AC03_OtherAppIgnored_1033()
    begin
        VerifyOtherApp(1033);
    end;

    /// <summary>AC3: no answer is given for another app id, Icelandic.</summary>
    [Test]
    procedure Scenario_AC03_OtherAppIgnored_1039()
    begin
        VerifyOtherApp(1039);
    end;

    /// <summary>AC4: only BIFROST MAV ori, English.</summary>
    [Test]
    procedure Scenario_AC04_OwnSet_MAV_1033()
    begin
        VerifyRestricted('BIFROST MAV ori', 1033);
    end;

    /// <summary>AC4: only BIFROST MAV ori, Icelandic.</summary>
    [Test]
    procedure Scenario_AC04_OwnSet_MAV_1039()
    begin
        VerifyRestricted('BIFROST MAV ori', 1039);
    end;

    /// <summary>AC4: only BIFROST MAVRead ori, English.</summary>
    [Test]
    procedure Scenario_AC04_OwnSet_MAVRead_1033()
    begin
        VerifyRestricted('BIFROST MAVRead ori', 1033);
    end;

    /// <summary>AC4: only BIFROST MAVRead ori, Icelandic.</summary>
    [Test]
    procedure Scenario_AC04_OwnSet_MAVRead_1039()
    begin
        VerifyRestricted('BIFROST MAVRead ori', 1039);
    end;

    /// <summary>AC4: only BIFROST MAVFull ori, English.</summary>
    [Test]
    procedure Scenario_AC04_OwnSet_MAVFull_1033()
    begin
        VerifyRestricted('BIFROST MAVFull ori', 1033);
    end;

    /// <summary>AC4: only BIFROST MAVFull ori, Icelandic.</summary>
    [Test]
    procedure Scenario_AC04_OwnSet_MAVFull_1039()
    begin
        VerifyRestricted('BIFROST MAVFull ori', 1039);
    end;

    /// <summary>Licence administrator opens Bifrost Setup read-only with the app installed, English.</summary>
    [Test]
    procedure Scenario_AC04_LicenceAdmin_OpensReadOnlySetup_1033()
    begin
        VerifySetupAccess(1033);
    end;

    /// <summary>Licence administrator opens Bifrost Setup read-only with the app installed, Icelandic.</summary>
    [Test]
    procedure Scenario_AC04_LicenceAdmin_OpensReadOnlySetup_1039()
    begin
        VerifySetupAccess(1039);
    end;

    local procedure VerifyRegistered(Lcid: Integer)
    var
        TempApps: Record "Registered App ori" temporary;
        AppRegistry: Codeunit "App Registry ori";
        AppId: Guid;
        PreviousLanguage: Integer;
    begin
        AppId := GetAppId();
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(Lcid);
        AppRegistry.GetApps(TempApps);
        AppRegistry.GetApps(TempApps);
        GlobalLanguage(PreviousLanguage);
        TempApps.SetRange("App Id", AppId);
        Assert.AreEqual(1, TempApps.Count(), 'The app must be registered exactly once.');
        TempApps.FindFirst();
        Assert.AreEqual(AppNameTok, TempApps."App Name", 'The registry should carry the app display name.');
        Assert.AreEqual(10075933, TempApps."Setup Page Id", 'The setup page must be Maventa Setup ori.');
        Assert.IsTrue(TempApps."Http Required", 'Http Required must be true.');
    end;

    local procedure VerifyStatus(Lcid: Integer; ExpectedNote: Text)
    var
        Detail: JsonObject;
        Token: JsonToken;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := SetLanguage(Lcid);
        Detail := InvokeStatus(AppNameTok);
        RestoreLanguage(PreviousLanguage);
        AssertOwnAnswer(Detail, ExpectedNote);
        Detail.Get('notes', Token);
        Assert.AreEqual(1, Token.AsArray().Count(), 'One note.');
    end;

    local procedure VerifyOtherApp(Lcid: Integer)
    var
        Detail: JsonObject;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := SetLanguage(Lcid);
        Detail := InvokeStatus(FoundationNameTok);
        RestoreLanguage(PreviousLanguage);
        Assert.AreNotEqual('app', Detail.GetText('statusSource'), 'Maventa must not answer for Foundation: ' + Format(Detail));
        Assert.IsFalse(Format(Detail).Contains('No message types are available yet'), 'Foundation entry carries no Maventa note.');
    end;

    local procedure AssertOwnAnswer(Detail: JsonObject; ExpectedNote: Text)
    var
        Token: JsonToken;
    begin
        Assert.AreEqual('app', Detail.GetText('statusSource'), 'The app answered: ' + Format(Detail));
        Assert.IsFalse(Detail.GetBoolean('ready'), 'The app has no message types yet, so it is not ready.');
        Assert.IsFalse(Detail.Contains('nextMessageType'), 'No message type is named.');
        if ExpectedNote = '' then
            exit;
        Detail.Get('notes', Token);
        Token.AsArray().Get(0, Token);
        Assert.IsTrue(Token.AsValue().AsText().Contains(ExpectedNote), 'Note wording: ' + Token.AsValue().AsText());
    end;

    local procedure VerifyRestricted(PermissionSetName: Code[20]; Lcid: Integer)
    var
        TempApps: Record "Registered App ori" temporary;
        AppRegistry: Codeunit "App Registry ori";
        CustomerRef: RecordRef;
        AppId: Guid;
        Detail: JsonObject;
        PreviousLanguage: Integer;
        Count: Integer;
        CanWriteCustomer: Boolean;
        Found: Boolean;
    begin
        // [GIVEN] Permission mocking is active and the app id is resolved
        Assert.IsTrue(PermissionsMock.IsStarted(), 'The test runner must enable permission mocking.');
        AppId := GetAppId();
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(Lcid);

        // [WHEN] Only one of the app's own permission sets (plus the test platform set) is assigned
        LowerPermissions.SetExactPermissionSet(PermissionSetName);
        LowerPermissions.AddPermissionSet('Maventa Test ori');
        AppRegistry.GetApps(TempApps);
        TempApps.SetRange("App Id", AppId);
        Count := TempApps.Count();
        Found := TempApps.FindFirst();
        Detail := InvokeStatus(AppNameTok);
        CustomerRef.Open(18);
        CanWriteCustomer := CustomerRef.WritePermission();
        CustomerRef.Close();
        LowerPermissions.SetOutsideO365Scope();
        GlobalLanguage(PreviousLanguage);

        // [THEN] The app registers and answers, and gets no rights on Microsoft tables
        Assert.AreEqual(1, Count, 'The app must be registered exactly once.');
        Assert.IsTrue(Found, 'The app must be registered.');
        Assert.AreEqual(AppNameTok, TempApps."App Name", 'The registry should carry the app display name.');
        Assert.AreEqual(10075933, TempApps."Setup Page Id", 'The setup page must be Maventa Setup ori.');
        Assert.IsTrue(TempApps."Http Required", 'Http Required must be true.');
        AssertOwnAnswer(Detail, '');
        Assert.IsFalse(CanWriteCustomer, 'The app permission sets must give no write right on Microsoft tables.');
    end;

    local procedure VerifySetupAccess(LanguageId: Integer)
    var
        BifrostSetup: Record "Setup ori";
        TempApps: Record "Registered App ori" temporary;
        AppRegistry: Codeunit "App Registry ori";
        SetupPage: TestPage "Setup ori";
        AppId: Guid;
        PreviousLanguage: Integer;
        IsEditable: Boolean;
        CanWriteSetup: Boolean;
        IsRegistered: Boolean;
    begin
        Assert.IsTrue(PermissionsMock.IsStarted(), 'The test runner must enable permission mocking.');
        AppId := GetAppId();
        BifrostSetup.InsertIfNotExists();
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        LowerPermissions.SetExactPermissionSet('BIFROST LicAdm ori');
        LowerPermissions.AddPermissionSet('Maventa Test ori');

        SetupPage.OpenView();
        IsEditable := SetupPage.Editable();
        CanWriteSetup := BifrostSetup.WritePermission();
        SetupPage.Close();
        AppRegistry.GetApps(TempApps);
        IsRegistered := TempApps.Get(AppId);
        LowerPermissions.SetOutsideO365Scope();
        GlobalLanguage(PreviousLanguage);

        Assert.IsTrue(IsRegistered, 'Bifrost Maventa must be registered for the licence administrator.');
        Assert.IsFalse(IsEditable, 'A licence administrator must not edit Bifrost Setup.');
        Assert.IsFalse(CanWriteSetup, 'Opening setup must not grant direct setup-write permission.');
    end;

    local procedure GetAppId() AppId: Guid
    var
        TestAppInfo: ModuleInfo;
        Dependency: ModuleDependencyInfo;
    begin
        NavApp.GetCurrentModuleInfo(TestAppInfo);
        foreach Dependency in TestAppInfo.Dependencies() do
            if Dependency.Name() = AppNameTok then
                AppId := Dependency.Id();
        if IsNullGuid(AppId) then
            Error(AppIdNotFoundErr, AppNameTok);
    end;

    local procedure SetLanguage(Lcid: Integer) PreviousLanguage: Integer
    var
        Setup: Record "Setup ori";
        Language: Record Language;
        SetupRef: RecordRef;
        LanguageField: FieldRef;
    begin
        PreviousLanguage := GlobalLanguage();
        LowerPermissions.SetExactPermissionSet('BIFROST Full ori');
        LowerPermissions.AddPermissionSet('Maventa Test ori');
        Setup.GetRecordOnce();
        SetupRef.GetTable(Setup);
        LanguageField := SetupRef.Field(14);
        OriginalDefaultLanguage := Format(LanguageField.Value);
        Language.SetRange("Windows Language ID", Lcid);
        Language.FindFirst();
        LanguageField.Value := Language.Code;
        SetupRef.Modify();
        GlobalLanguage(Lcid);
    end;

    local procedure RestoreLanguage(PreviousLanguage: Integer)
    var
        Setup: Record "Setup ori";
        SetupRef: RecordRef;
        LanguageField: FieldRef;
    begin
        Setup.GetRecordOnce();
        SetupRef.GetTable(Setup);
        LanguageField := SetupRef.Field(14);
        LanguageField.Value := OriginalDefaultLanguage;
        SetupRef.Modify();
        LowerPermissions.SetOutsideO365Scope();
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure InvokeStatus(Subject: Text[250]) Reply: JsonObject
    var
        Dispatcher: Codeunit "Dispatcher ori";
        Request: BigText;
        Response: BigText;
        ResponseType: Text[100];
        TextResponse: Text;
        Token: JsonToken;
    begin
        Request.AddText('{}');
        Dispatcher.Execute(Enum::"Message Type ori"::"Help.Apps.Get", Enum::"Message Version ori"::"1.0", Subject, '', 'application/json', Request, Response, ResponseType, true);
        Response.GetSubText(TextResponse, 1);
        Assert.IsTrue(Reply.ReadFrom(TextResponse), 'Structured dispatch response: ' + TextResponse);
        Assert.AreEqual('Success', Reply.GetText('status'), 'Help.Apps.Get succeeded: ' + TextResponse);
        Reply.Get('result', Token);
        Reply := Token.AsObject();
    end;
}
