namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>
/// Includes the matching Bifrost Maventa permissions in the Foundation Full role.
/// </summary>
permissionsetextension 10075923 "Maventa Full Role ori" extends "BIFROST Full ori"
{
    // Grant only this app's objects; the extended Foundation role supplies its own platform rights.
    Permissions =
        codeunit "Maventa Registration ori" = X,
        codeunit "Maventa App Status ori" = X,
        codeunit "Maventa Setup Events ori" = X,
        table "Maventa Setup ori" = X,
        tabledata "Maventa Setup ori" = RIMD,
        codeunit "Mav Conn Get Impl ori" = X,
        codeunit "Mav Receivers Lookup Impl ori" = X,
        codeunit "Mav Endpoints Lookup Impl ori" = X,
        codeunit "Mav Operators List Impl ori" = X,
        codeunit "Mav Doc Validate Impl ori" = X,
        codeunit "Maventa Contract Parts ori" = X,
        codeunit "Maventa HTTP ori" = X,
        codeunit "Maventa Webhook Mgt ori" = X,
        codeunit "Mav Webhook Reg Impl ori" = X,
        codeunit "Mav Webhooks List Impl ori" = X,
        codeunit "Mav Webhook Del Impl ori" = X,
        codeunit "Maventa Refusal ori" = X,
        codeunit "Maventa Token ori" = X,
        table "Maventa Approval ori" = X,
        tabledata "Maventa Approval ori" = R,
        page "Maventa Setup ori" = X,
        page "Maventa Approvals ori" = X,
        codeunit "Maventa Approval Mgt ori" = X,
        codeunit "Mav Vendor Link Impl ori" = X;
}
