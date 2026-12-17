namespace Origo.Bifrost.Maventa;

/// <summary>
/// The Maventa environment a connection uses. The adapter maps each value to fixed host names; it is never inferred from credentials.
/// </summary>
enum 10075946 "Maventa Environment ori"
{
    Extensible = false;
    Access = Public;
    Caption = 'Maventa Environment', Comment = 'is-IS=Maventa-umhverfi';

    value(10077806; Test)
    {
        Caption = 'Test', Comment = 'is-IS=Prófun';
    }
    value(10077807; Production)
    {
        Caption = 'Production', Comment = 'is-IS=Raunumhverfi';
    }
}
