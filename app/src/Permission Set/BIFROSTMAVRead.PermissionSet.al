namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>
/// Read-only Bifrost Maventa role. Includes the base role; it has no rights of its own yet.
/// </summary>
permissionset 10075922 "BIFROST MAVRead ori"
{
    Assignable = true;
    Access = Public;
    Caption = 'Bifrost Maventa Read', MaxLength = 30, Comment = 'is-IS=Bifröst - Maventa (lestur)';
    IncludedPermissionSets = "BIFROST MAV ori";
    Permissions = table "Maventa Setup ori" = X,
                  tabledata "Maventa Setup ori" = R,
                  table "App Secret ori" = X,
                  codeunit "Mav Conn Get Impl ori" = X,
                  codeunit "Mav Receivers Lookup Impl ori" = X,
                  codeunit "Mav Endpoints Lookup Impl ori" = X,
                  codeunit "Mav Operators List Impl ori" = X,
                  codeunit "Mav Doc Validate Impl ori" = X,
                  codeunit "Maventa Contract Parts ori" = X,
                  codeunit "Maventa HTTP ori" = X,
        codeunit "Maventa Webhook Mgt ori" = X,
        codeunit "Mav Webhooks List Impl ori" = X,
                  codeunit "Mav Invs List Impl ori" = X,
                  codeunit "Mav Inv Get Impl ori" = X,
                  codeunit "Mav Inv File Impl ori" = X,
                  codeunit "Maventa Token ori" = X;
}
