namespace Origo.Bifrost.Maventa;

/// <summary>
/// Full Bifrost Maventa role. Includes the read role; it has no rights of its own yet.
/// </summary>
permissionset 10075921 "BIFROST MAVFull ori"
{
    Assignable = true;
    Access = Public;
    Caption = 'Bifrost Maventa Full', MaxLength = 30, Comment = 'is-IS=Bifröst - Maventa (fullt)';
    IncludedPermissionSets = "BIFROST MAVRead ori";
}
