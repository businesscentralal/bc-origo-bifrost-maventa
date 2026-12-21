namespace Origo.Bifrost.Maventa;

using Microsoft.eServices.EDocument;
using System.Apps;

/// <summary>Customer receive capability. Imports received Maventa documents as Incoming Documents; no posting.</summary>
permissionset 10075963 "MAV Receive ori"
{
    Assignable = true;
    Access = Public;
    Caption = 'Maventa Receive', MaxLength = 30, Comment = 'is-IS=Maventa - móttaka';
    IncludedPermissionSets = "BIFROST MAVRead ori";
    Permissions =
        table "Maventa Poll Cursor ori" = X,
        tabledata "Maventa Poll Cursor ori" = RIM,
        table "Maventa Exchange Entry ori" = X,
        tabledata "Maventa Exchange Entry ori" = RIM,
        table "Maventa Approval ori" = X,
        tabledata "Maventa Approval ori" = R,
        tabledata "Incoming Document" = RIM,
        tabledata "Incoming Document Attachment" = RIM,
        tabledata "Incoming Documents Setup" = R,
        tabledata "NAV App Installed App" = R,
        page "Maventa Exchange Log ori" = X,
        page "Maventa Approvals ori" = X,
        codeunit "Maventa Receive Mgt ori" = X,
        codeunit "Mav Inv Receive Impl ori" = X,
        codeunit "Maventa Approval Mgt ori" = X;
}
