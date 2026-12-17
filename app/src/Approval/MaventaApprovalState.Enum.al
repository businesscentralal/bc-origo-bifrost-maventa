namespace Origo.Bifrost.Maventa;

/// <summary>
/// The life cycle of a payload-bound Maventa approval: Pending, then Approved or Refused by a person, then Consumed or Expired.
/// </summary>
enum 10075949 "Maventa Approval State ori"
{
    Extensible = false;
    Access = Public;
    Caption = 'Maventa Approval State', Comment = 'is-IS=Staða Maventa-samþykktar';

    value(10077806; Pending)
    {
        Caption = 'Pending', Comment = 'is-IS=Í bið';
    }
    value(10077807; Approved)
    {
        Caption = 'Approved', Comment = 'is-IS=Samþykkt';
    }
    value(10077808; Consumed)
    {
        Caption = 'Consumed', Comment = 'is-IS=Notað';
    }
    value(10077809; Expired)
    {
        Caption = 'Expired', Comment = 'is-IS=Útrunnið';
    }
    value(10077810; Refused)
    {
        Caption = 'Refused', Comment = 'is-IS=Hafnað';
    }
}
