namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;
using System.Security.AccessControl;

/// <summary>
/// Customer capability of Bifrost Maventa: customer connections, their keys and Test Connection, and customer approvals.
/// It reads User only because Foundation's Secret Store records who entered a key. It grants nothing of the partner setup. Approvals are read-only here; only Maventa Approval Mgt ori changes them.
/// </summary>
permissionset 10075964 "MAV Admin ori"
{
    Assignable = true;
    Access = Public;
    Caption = 'Maventa Customer Admin', MaxLength = 30, Comment = 'is-IS=Maventa - stjórnun viðskiptav.';
    IncludedPermissionSets = "BIFROST MAVRead ori";
    Permissions =
        table "App Secret ori" = X,
        tabledata User = R,
        table "Maventa Setup ori" = X,
        tabledata "Maventa Setup ori" = RIMD,
        table "Maventa Approval ori" = X,
        tabledata "Maventa Approval ori" = R,
        page "Maventa Setup ori" = X,
        page "Maventa Approvals ori" = X,
        codeunit "Maventa HTTP ori" = X,
        codeunit "Maventa Webhook Mgt ori" = X,
        codeunit "Mav Webhook Reg Impl ori" = X,
        codeunit "Mav Webhooks List Impl ori" = X,
        codeunit "Mav Webhook Del Impl ori" = X,
        codeunit "Maventa Token ori" = X,
        codeunit "Maventa Approval Mgt ori" = X,
        codeunit "Mav Vendor Link Impl ori" = X;
}
