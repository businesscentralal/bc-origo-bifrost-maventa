namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>
/// Keeps the Maventa control, secret-reference and authorization data out of Bifrost's generic data-record messages.
/// Every write to Maventa Setup ori, Maventa Partner Setup ori and Maventa Approval ori is restricted, even with force = true;
/// partner setup and approvals cannot be read through them either, and the secret-reference, company-reference and approval
/// fields of the customer setup cannot be read. Only the Maventa pages and codeunits change these tables.
/// </summary>
codeunit 10075954 "Maventa Setup Events ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", OnAfterIsTableWriteRestrictedForDataRecords, '', false, false)]
    local procedure OnAfterIsTableWriteRestricted(TableNo: Integer; Force: Boolean; var IsRestricted: Boolean)
    begin
        if IsMaventaTable(TableNo) then
            IsRestricted := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", OnAfterIsFieldWriteRestrictedForDataRecords, '', false, false)]
    local procedure OnAfterIsFieldWriteRestricted(TableNo: Integer; FieldNo: Integer; Force: Boolean; var IsRestricted: Boolean)
    begin
        if IsMaventaTable(TableNo) then
            IsRestricted := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", OnAfterIsTableReadRestrictedForDataRecords, '', false, false)]
    local procedure OnAfterIsTableReadRestricted(TableNo: Integer; var IsRestricted: Boolean)
    begin
        if TableNo in [Database::"Maventa Partner Setup ori", Database::"Maventa Approval ori", Database::"Maventa Exchange Entry ori"] then
            IsRestricted := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", OnAfterIsFieldReadRestrictedForDataRecords, '', false, false)]
    local procedure OnAfterIsFieldReadRestricted(TableNo: Integer; FieldNo: Integer; var IsRestricted: Boolean)
    var
        MaventaSetup: Record "Maventa Setup ori";
    begin
        if TableNo in [Database::"Maventa Partner Setup ori", Database::"Maventa Approval ori", Database::"Maventa Exchange Entry ori"] then begin
            IsRestricted := true;
            exit;
        end;
        if TableNo <> Database::"Maventa Setup ori" then
            exit;
        if FieldNo in [MaventaSetup.FieldNo("Company Reference"), MaventaSetup.FieldNo("User Secret Code"), MaventaSetup.FieldNo("Vendor Secret Code"),
                       MaventaSetup.FieldNo("Token Secret Code"), MaventaSetup.FieldNo("Token Expires At"), MaventaSetup.FieldNo("Token Scopes"),
                       MaventaSetup.FieldNo("Credential Revision")] then
            IsRestricted := true;
    end;

    /// <summary>Tells whether a table is one of the Maventa control tables.</summary>
    /// <param name="TableNo">The table number.</param>
    /// <returns>Boolean. True for Maventa Setup ori, Maventa Partner Setup ori and Maventa Approval ori, Maventa Company Link ori, Maventa Exchange Entry ori and Maventa Poll Cursor ori.</returns>
    procedure IsMaventaTable(TableNo: Integer): Boolean
    begin
        exit(TableNo in [Database::"Maventa Setup ori", Database::"Maventa Partner Setup ori", Database::"Maventa Approval ori", Database::"Maventa Company Link ori", Database::"Maventa Exchange Entry ori", Database::"Maventa Poll Cursor ori"]);
    end;
}
