namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>Explicit partner read capability for company links; never included in a customer role.</summary>
permissionset 10075965 "MAV PtnrRead ori"
{
    Access = Public;
    Assignable = true;
    Caption = 'Maventa Partner Read', MaxLength = 30, Comment = 'is-IS=Maventa-samstarfsaðili lestur';
    IncludedPermissionSets = "BIFROST MAV ori";
    Permissions = table "Maventa Company Link ori" = X,
                  tabledata "Maventa Company Link ori" = R,
                  table "App Secret ori" = X,
                  codeunit "Mav BillCounts Get Impl ori" = X,
                  codeunit "Maventa Billing Mgt ori" = X,
                  codeunit "Maventa HTTP ori" = X,
                  codeunit "Maventa Token ori" = X,
                  page "Maventa Billing Counts ori" = X,
                  page "Maventa Company Links ori" = X,
                  codeunit "Maventa Partner Mgt ori" = X,
                  codeunit "Mav PtnrCos Lookup Impl ori" = X,
                  codeunit "Mav PtnrCos List Impl ori" = X,
                  codeunit "Mav PtnrCo Status Impl ori" = X,
                  codeunit "Maventa Auth Mgt ori" = X,
                  table "Maventa Auth Request ori" = X,
                  tabledata "Maventa Auth Request ori" = R,
                  page "Maventa Authorizations ori" = X;
}
