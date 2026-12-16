namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>
/// Answers the Foundation event Help.Apps.Get raises for each installed app (OnGetAppStatus) for Bifrost Maventa.
/// The app has no message types yet, so it is not ready and says so in one note.
/// Read-only, no external calls, no table reads, no licence state.
/// </summary>
codeunit 10075921 "Maventa App Status ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        NoMessageTypesNoteLbl: Label 'No message types are available yet.', Comment = 'is-IS=Engar skilaboðagerðir eru í boði ennþá.';

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Help Apps Events ori", OnGetAppStatus, '', false, false)]
    local procedure OnGetAppStatus(AppId: Guid; Detail: Boolean; var AppStatus: Codeunit "Help App Status ori")
    var
        AppInfo: ModuleInfo;
    begin
        NavApp.GetCurrentModuleInfo(AppInfo);
        if AppId <> AppInfo.Id() then
            exit;
        AppStatus.SetReady(false);
        AppStatus.AddNote(NoMessageTypesNoteLbl);
    end;
}
