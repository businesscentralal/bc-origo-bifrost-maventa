namespace Origo.Bifrost.Maventa.Test;

using Origo.Bifrost;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>
/// Restricted tests of issue #13 without any read on NAV App Setting: the codeunit X lines the test needs and Setup ori R, no included sets.
/// Product rights must come from the real product roles.
/// </summary>
permissionset 99603 "Maventa NoAppSet ori"
{
    Assignable = true;
    Caption = 'Maventa test without app setting', Locked = true;
    Permissions =
        tabledata "Setup ori" = R,
        codeunit "Mav HttpBlock Tests ori" = X,
        codeunit "Library Assert" = X,
        codeunit "Library - Lower Permissions" = X,
        codeunit "Permissions Mock" = X;
}
