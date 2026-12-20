namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>Public, chargeable customer message contracts. No message can unlink or delete data.</summary>
enumextension 10075950 "Maventa Message Types ori" extends "Message Type ori"
{
    /// <summary>Maventa.Connection.Get uses the customer connection only.</summary>
    value(10076405; "Maventa.Connection.Get")
    {
        Caption = 'Maventa.Connection.Get', Locked = true;
        Implementation = "Msg Interface ori" = "Mav Conn Get Impl ori", "Msg Discovery ori" = "Mav Conn Get Impl ori", "Msg Contract ori" = "Mav Conn Get Impl ori";
    }
    /// <summary>Maventa.Vendor.Link uses the customer connection only.</summary>
    value(10076406; "Maventa.Vendor.Link")
    {
        Caption = 'Maventa.Vendor.Link', Locked = true;
        Implementation = "Msg Interface ori" = "Mav Vendor Link Impl ori", "Msg Discovery ori" = "Mav Vendor Link Impl ori", "Msg Contract ori" = "Mav Vendor Link Impl ori";
    }
    /// <summary>Maventa.BillingCounts.Get reads billed counts of a partner connection; it is partner read only.</summary>
    value(10076462; "Maventa.BillingCounts.Get")
    {
        Caption = 'Maventa.BillingCounts.Get', Locked = true;
        Implementation = "Msg Interface ori" = "Mav BillCounts Get Impl ori", "Msg Discovery ori" = "Mav BillCounts Get Impl ori", "Msg Contract ori" = "Mav BillCounts Get Impl ori";
    }
}
