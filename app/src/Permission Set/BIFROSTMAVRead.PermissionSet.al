namespace Origo.Bifrost.Maventa;

/// <summary>
/// Read-only Bifrost Maventa role. Includes the base role; it has no rights of its own yet.
/// </summary>
permissionset 10075922 "BIFROST MAVRead ori"
{
    Assignable = true;
    Access = Public;
    Caption = 'Bifrost Maventa Read', MaxLength = 30, Comment = 'is-IS=Bifröst - Maventa (lestur)';
    IncludedPermissionSets = "BIFROST MAV ori";
}
