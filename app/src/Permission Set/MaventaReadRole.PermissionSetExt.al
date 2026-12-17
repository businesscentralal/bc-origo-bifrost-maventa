namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>
/// Includes the matching Bifrost Maventa permissions in the Foundation Read role.
/// </summary>
permissionsetextension 10075924 "Maventa Read Role ori" extends "BIFROST Read ori"
{
    IncludedPermissionSets = "BIFROST MAVRead ori";
}
