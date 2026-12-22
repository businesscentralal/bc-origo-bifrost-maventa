namespace Origo.Bifrost.Maventa;

/// <summary>
/// What a person acknowledged before a Maventa company authorization: verified in the registry, or an invented test company (Test environment only).
/// </summary>
enum 10075970 "Maventa Ack Method ori"
{
    Extensible = false;
    Access = Internal;
    Caption = 'Maventa Acknowledgement Method', Comment = 'is-IS=Aðferð Maventa-staðfestingar';

    value(0; " ")
    {
        Caption = ' ', Locked = true;
    }
    value(10077806; Registry)
    {
        Caption = 'Registry', Comment = 'is-IS=Athugað í skrá';
    }
    value(10077807; "Invented Test Company")
    {
        Caption = 'Invented Test Company', Comment = 'is-IS=Tilbúið prófunarfyrirtæki';
    }
}
