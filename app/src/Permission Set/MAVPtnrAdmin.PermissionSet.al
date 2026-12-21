namespace Origo.Bifrost.Maventa;

using Microsoft.Sales.Customer;
using Origo.Bifrost;
using System.Security.AccessControl;

/// <summary>
/// Partner capability of Bifrost Maventa: partner connections, their keys and Test Connection, and partner approvals.
/// It is assigned explicitly and is never part of MAV Admin ori, the Maventa Full role or the Foundation role extensions.
/// </summary>
permissionset 10075966 "MAV PtnrAdmin ori"
{
    Assignable = true;
    Access = Public;
    Caption = 'Maventa Partner Admin', MaxLength = 30, Comment = 'is-IS=Maventa - samstarfsstjórnun';
    IncludedPermissionSets = "MAV PtnrRead ori";
    Permissions =
        table "App Secret ori" = X,
        table Customer = X,
        tabledata Customer = R,
        codeunit "Mav PtnrCo Create Impl ori" = X,
        codeunit "Mav PtnrUser Create Impl ori" = X,
        tabledata User = R,
        table "Maventa Partner Setup ori" = X,
        tabledata "Maventa Partner Setup ori" = RIMD,
        table "Maventa Approval ori" = X,
        tabledata "Maventa Approval ori" = R,
        page "Maventa Partner Setup ori" = X,
        page "Maventa Approvals ori" = X,
        codeunit "Maventa HTTP ori" = X,
        codeunit "Maventa Token ori" = X,
        codeunit "Maventa Approval Mgt ori" = X,
        codeunit "Mav Auth Prepare Impl ori" = X,
        codeunit "Maventa Auth Mgt ori" = X,
        table "Maventa Auth Request ori" = X,
        tabledata "Maventa Auth Request ori" = R,
        page "Maventa Authorizations ori" = X;
}
