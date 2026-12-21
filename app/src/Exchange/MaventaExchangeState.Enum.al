namespace Origo.Bifrost.Maventa;

/// <summary>Durable document exchange states; an uncertain write is never treated as a failed send.</summary>
enum 10075947 "Maventa Exchange State ori"
{
    Extensible = false;
    /// <summary>Prepared exchange state.</summary>
    value(10077806; Prepared)
    {
        Caption = 'Prepared', Comment = 'is-IS=Undirbúið';
    }
    /// <summary>Approved exchange state.</summary>
    value(10077807; Approved)
    {
        Caption = 'Approved', Comment = 'is-IS=Samþykkt';
    }
    /// <summary>Sending exchange state.</summary>
    value(10077808; Sending)
    {
        Caption = 'Sending', Comment = 'is-IS=Í sendingu';
    }
    /// <summary>Unknown exchange state.</summary>
    value(10077809; Unknown)
    {
        Caption = 'Unknown', Comment = 'is-IS=Óvíst';
    }
    /// <summary>Sent exchange state.</summary>
    value(10077810; Sent)
    {
        Caption = 'Sent', Comment = 'is-IS=Sent';
    }
    /// <summary>Failed exchange state.</summary>
    value(10077811; Failed)
    {
        Caption = 'Failed', Comment = 'is-IS=Mistókst';
    }
    /// <summary>Received exchange state.</summary>
    value(10077812; Received)
    {
        Caption = 'Received', Comment = 'is-IS=Móttekið';
    }
    /// <summary>AckPending exchange state.</summary>
    value(10077813; AckPending)
    {
        Caption = 'Acknowledgment Pending', Comment = 'is-IS=Bíður staðfestingar';
    }
    /// <summary>Handled exchange state.</summary>
    value(10077814; Handled)
    {
        Caption = 'Handled', Comment = 'is-IS=Afgreitt';
    }
}
