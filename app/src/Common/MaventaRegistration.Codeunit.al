namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>
/// Registers Bifrost Maventa with Foundation for application discovery and setup notifications.
/// Only temporary application metadata is added, with Maventa Setup ori as the setup page; Foundation owns all setup notifications.
/// </summary>
codeunit 10075920 "Maventa Registration ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"App Registry ori", OnRegisterApps, '', false, false)]
    local procedure RegisterApp(var Apps: Record "Registered App ori" temporary)
    var
        AppRegistry: Codeunit "App Registry ori";
        AppInfo: ModuleInfo;
    begin
        NavApp.GetCurrentModuleInfo(AppInfo);
        // HttpClient in app/src/Http/MaventaHTTP.Codeunit.al (Client.Send). Foundation licensing calls do not count.
        AppRegistry.AddApp(Apps, AppInfo.Id(), CopyStr(AppInfo.Name(), 1, 250), Page::"Maventa Setup ori", true);
    end;
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Msg Contract Mgt ori", OnIsSensitiveParameterName, '', false, false)]
    local procedure ClassifyWebhookAddress(ParameterName: Text; var IsSensitive: Boolean)
    begin
        // Foundation restores known parameters for execution, but masks them if strict validation refuses first.
        if LowerCase(ParameterName) = 'address' then
            IsSensitive := true;
    end;
}
