namespace Origo.Bifrost.Maventa;

/// <summary>
/// Grants execute on the Bifrost Maventa registration and app status codeunits. It grants no table of the base application.
/// </summary>
permissionset 10075920 "BIFROST MAV ori"
{
    Assignable = true;
    Access = Public;
    Caption = 'Bifrost Maventa', MaxLength = 30, Comment = 'is-IS=Bifröst - Maventa';
    Permissions =
        codeunit "Maventa Refusal ori" = X,
        codeunit "Maventa Registration ori" = X,
        codeunit "Maventa App Status ori" = X,
        codeunit "Maventa Setup Events ori" = X;
}
