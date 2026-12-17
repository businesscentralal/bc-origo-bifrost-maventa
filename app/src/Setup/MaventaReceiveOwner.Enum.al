namespace Origo.Bifrost.Maventa;

/// <summary>
/// Which process owns the import of received Maventa invoices into this Business Central company.
/// </summary>
enum 10075948 "Maventa Receive Owner ori"
{
    Extensible = false;
    Access = Public;
    Caption = 'Maventa Receive Owner', Comment = 'is-IS=Eigandi móttöku Maventa';

    value(10077806; Disabled)
    {
        Caption = 'Disabled', Comment = 'is-IS=Óvirkt';
    }
    value(10077807; Maventa)
    {
        Caption = 'Maventa', Comment = 'is-IS=Maventa';
    }
    value(10077808; OtherIntegration)
    {
        Caption = 'Other integration', Comment = 'is-IS=Önnur tenging';
    }
}
