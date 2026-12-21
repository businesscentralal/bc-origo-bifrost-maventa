namespace Origo.Bifrost.Maventa;

using Microsoft.Sales.History;
using Origo.Bifrost;

/// <summary>Customer send capability. Exchange control data remains read-only to callers; only the send manager writes it.</summary>
permissionset 10075962 "MAV Send ori"
{
    Assignable = true;
    Access = Public;
    Caption = 'Maventa Send', MaxLength = 30, Comment = 'is-IS=Maventa - sendingar';
    IncludedPermissionSets = "BIFROST MAVRead ori";
    Permissions =
        table "Maventa Exchange Entry ori" = X,
        tabledata "Maventa Exchange Entry ori" = R,
        tabledata "Sales Invoice Header" = R,
        tabledata "Sales Cr.Memo Header" = R,
        table "Maventa Approval ori" = X,
        tabledata "Maventa Approval ori" = R,
        page "Maventa Exchange Log ori" = X,
        page "Maventa Approvals ori" = X,
        codeunit "Maventa Send Mgt ori" = X,
        codeunit "Mav Inv Send Impl ori" = X,
        codeunit "Mav Inv Reroute Impl ori" = X,
                  codeunit "Maventa Approval Mgt ori" = X;
}
