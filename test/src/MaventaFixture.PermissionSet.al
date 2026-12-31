namespace Origo.Bifrost.Maventa.Test;

using Origo.Bifrost.Maventa;

/// <summary>Fixture rights for the P4 tests: partner setup and company links are written only while creating or removing test data.</summary>
permissionset 99602 "Maventa Fixture ori"
{
    Assignable = true;
    Caption = 'Maventa test data', Locked = true;
    Permissions =
        tabledata "Maventa Company Link ori" = RIMD,
        tabledata "Maventa Partner Setup ori" = RIMD;
}
