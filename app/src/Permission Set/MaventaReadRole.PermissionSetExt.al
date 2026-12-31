namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>
/// Includes the matching Bifrost Maventa permissions in the Foundation Read role.
/// </summary>
permissionsetextension 10075924 "Maventa Read Role ori" extends "BIFROST Read ori"
{
    // Grant only this app's objects; the extended Foundation role supplies its own platform rights.
    Permissions =
        codeunit "Maventa Registration ori" = X,
        codeunit "Maventa App Status ori" = X,
        codeunit "Maventa Setup Events ori" = X,
        table "Maventa Setup ori" = X,
        tabledata "Maventa Setup ori" = R,
        codeunit "Mav Conn Get Impl ori" = X,
        codeunit "Mav Receivers Lookup Impl ori" = X,
        codeunit "Mav Endpoints Lookup Impl ori" = X,
        codeunit "Mav Operators List Impl ori" = X,
        codeunit "Mav Doc Validate Impl ori" = X,
        codeunit "Maventa Contract Parts ori" = X,
        codeunit "Maventa HTTP ori" = X,
        codeunit "Maventa Webhook Mgt ori" = X,
        codeunit "Mav Webhooks List Impl ori" = X,
        codeunit "Maventa Refusal ori" = X,
        codeunit "Maventa Token ori" = X;
}
