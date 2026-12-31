namespace Origo.Bifrost.Maventa.Test;

using Origo.Bifrost;
using Origo.Bifrost.Maventa;
using System.Apps;
using System.Environment.Configuration;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>
/// Supplies platform reads and execute on the test codeunit and libraries for the restricted tests.
/// Product rights must come from the real product roles.
/// </summary>
permissionset 99601 "Maventa Test ori"
{
    Assignable = true;
    Caption = 'Maventa test platform', Locked = true;
    IncludedPermissionSets = "Guided Experience - View", "Extension Management - Read";
    Permissions =
        tabledata "NAV App Setting" = r,
        tabledata "Setup ori" = R,
        codeunit "Maventa Scaffold Tst ori" = X,
        codeunit "Mav M1a Tests ori" = X,
        codeunit "Mav M1b Tests ori" = X,
        codeunit "Mav Webhook Tests ori" = X,
        codeunit "Mav P4 Tests ori" = X,
        codeunit "Mav M2 Tests ori" = X,
        codeunit "Mav M3a Tests ori" = X,
        codeunit "Mav M3b Tests ori" = X,
        codeunit "Mav M4 Tests ori" = X,
        codeunit "Mav P1a Tests ori" = X,
        codeunit "Mav Refusal Tests ori" = X,
        codeunit "Mav Takeover Tests ori" = X,
        codeunit "Mav Auth Locale Tests ori" = X,
        codeunit "Mav Appr Conn Tests ori" = X,
        codeunit "Mav HttpBlock Tests ori" = X,
        codeunit "Library Assert" = X,
        codeunit "Library - Lower Permissions" = X,
        codeunit "Permissions Mock" = X;
}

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

/// <summary>Fixture rights for the P4 tests: partner setup and company links are written only while creating or removing test data.</summary>
permissionset 99602 "Maventa Fixture ori"
{
    Assignable = true;
    Caption = 'Maventa test data', Locked = true;
    Permissions =
        tabledata "Maventa Company Link ori" = RIMD,
        tabledata "Maventa Partner Setup ori" = RIMD;
}
