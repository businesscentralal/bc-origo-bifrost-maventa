namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>Public, chargeable customer message contracts. Webhook.Delete removes only an approved provider subscription, never BC data or documents.</summary>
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
    /// <summary>Maventa.Receivers.Lookup is a chargeable read with the customer connection only.</summary>
    value(10076413; "Maventa.Receivers.Lookup")
    {
        Caption = 'Maventa.Receivers.Lookup', Locked = true;
        Implementation = "Msg Interface ori" = "Mav Receivers Lookup Impl ori", "Msg Discovery ori" = "Mav Receivers Lookup Impl ori", "Msg Contract ori" = "Mav Receivers Lookup Impl ori";
    }
    /// <summary>Maventa.Endpoints.Lookup is a chargeable read with the customer connection only.</summary>
    value(10076414; "Maventa.Endpoints.Lookup")
    {
        Caption = 'Maventa.Endpoints.Lookup', Locked = true;
        Implementation = "Msg Interface ori" = "Mav Endpoints Lookup Impl ori", "Msg Discovery ori" = "Mav Endpoints Lookup Impl ori", "Msg Contract ori" = "Mav Endpoints Lookup Impl ori";
    }
    /// <summary>Maventa.Operators.List is a chargeable read with the customer connection only.</summary>
    value(10076415; "Maventa.Operators.List")
    {
        Caption = 'Maventa.Operators.List', Locked = true;
        Implementation = "Msg Interface ori" = "Mav Operators List Impl ori", "Msg Discovery ori" = "Mav Operators List Impl ori", "Msg Contract ori" = "Mav Operators List Impl ori";
    }
    /// <summary>Maventa.Document.Validate is a chargeable read with the customer connection only.</summary>
    value(10076416; "Maventa.Document.Validate")
    {
        Caption = 'Maventa.Document.Validate', Locked = true;
        Implementation = "Msg Interface ori" = "Mav Doc Validate Impl ori", "Msg Discovery ori" = "Mav Doc Validate Impl ori", "Msg Contract ori" = "Mav Doc Validate Impl ori";
    }
    /// <summary>Explicit partner operation with company-scoped capabilities.</summary>
    value(10076407; "Maventa.PartnerCompanies.Lookup")
    {
        Caption = 'Maventa.PartnerCompanies.Lookup', Locked = true;
        Implementation = "Msg Interface ori" = "Mav PtnrCos Lookup Impl ori", "Msg Discovery ori" = "Mav PtnrCos Lookup Impl ori", "Msg Contract ori" = "Mav PtnrCos Lookup Impl ori";
    }
    /// <summary>Explicit partner operation with company-scoped capabilities.</summary>
    value(10076408; "Maventa.PartnerCompanies.List")
    {
        Caption = 'Maventa.PartnerCompanies.List', Locked = true;
        Implementation = "Msg Interface ori" = "Mav PtnrCos List Impl ori", "Msg Discovery ori" = "Mav PtnrCos List Impl ori", "Msg Contract ori" = "Mav PtnrCos List Impl ori";
    }
    /// <summary>Explicit partner operation with company-scoped capabilities.</summary>
    value(10076409; "Maventa.PartnerCompany.Create")
    {
        Caption = 'Maventa.PartnerCompany.Create', Locked = true;
        Implementation = "Msg Interface ori" = "Mav PtnrCo Create Impl ori", "Msg Discovery ori" = "Mav PtnrCo Create Impl ori", "Msg Contract ori" = "Mav PtnrCo Create Impl ori";
    }
    /// <summary>Explicit partner operation with company-scoped capabilities.</summary>
    value(10076410; "Maventa.PartnerUser.Create")
    {
        Caption = 'Maventa.PartnerUser.Create', Locked = true;
        Implementation = "Msg Interface ori" = "Mav PtnrUser Create Impl ori", "Msg Discovery ori" = "Mav PtnrUser Create Impl ori", "Msg Contract ori" = "Mav PtnrUser Create Impl ori";
    }
    /// <summary>Local preparation of a person-confirmed company authorization. No provider call; it cannot confirm or activate.</summary>
    value(10076411; "Maventa.Authorization.Prepare")
    {
        Caption = 'Maventa.Authorization.Prepare', Locked = true;
        Implementation = "Msg Interface ori" = "Mav Auth Prepare Impl ori", "Msg Discovery ori" = "Mav Auth Prepare Impl ori", "Msg Contract ori" = "Mav Auth Prepare Impl ori";
    }
    /// <summary>Chargeable partner read of a linked company's authorization state.</summary>
    value(10076412; "Maventa.PartnerCompany.Status")
    {
        Caption = 'Maventa.PartnerCompany.Status', Locked = true;
        Implementation = "Msg Interface ori" = "Mav PtnrCo Status Impl ori", "Msg Discovery ori" = "Mav PtnrCo Status Impl ori", "Msg Contract ori" = "Mav PtnrCo Status Impl ori";
    }
    /// <summary>Person-approved invoice or credit memo send with durable UUID reconciliation.</summary>
    value(10076417; "Maventa.Invoice.Send")
    {
        Caption = 'Maventa.Invoice.Send', Locked = true;
        Implementation = "Msg Interface ori" = "Mav Inv Send Impl ori",
                         "Msg Discovery ori" = "Mav Inv Send Impl ori",
                         "Msg Contract ori" = "Mav Inv Send Impl ori";
    }
    /// <summary>List invoices in an immutable UTC window with bounded pages.</summary>
    value(10076418; "Maventa.Invoices.List")
    {
        Caption = 'Maventa.Invoices.List', Locked = true;
        Implementation = "Msg Interface ori" = "Mav Invs List Impl ori", "Msg Discovery ori" = "Mav Invs List Impl ori", "Msg Contract ori" = "Mav Invs List Impl ori";
    }
    /// <summary>Read invoice status, actions and file metadata.</summary>
    value(10076419; "Maventa.Invoice.Get")
    {
        Caption = 'Maventa.Invoice.Get', Locked = true;
        Implementation = "Msg Interface ori" = "Mav Inv Get Impl ori", "Msg Discovery ori" = "Mav Inv Get Impl ori", "Msg Contract ori" = "Mav Inv Get Impl ori";
    }
    /// <summary>Stage a file belonging to an invoice; provider receive charges may apply.</summary>
    value(10076420; "Maventa.Invoice.File")
    {
        Caption = 'Maventa.Invoice.File', Locked = true;
        Implementation = "Msg Interface ori" = "Mav Inv File Impl ori", "Msg Discovery ori" = "Mav Inv File Impl ori", "Msg Contract ori" = "Mav Inv File Impl ori";
    }
    /// <summary>Reroute an invoice after person approval and fresh status checks.</summary>
    value(10076421; "Maventa.Invoice.Reroute")
    {
        Caption = 'Maventa.Invoice.Reroute', Locked = true;
        Implementation = "Msg Interface ori" = "Mav Inv Reroute Impl ori", "Msg Discovery ori" = "Mav Inv Reroute Impl ori", "Msg Contract ori" = "Mav Inv Reroute Impl ori";
    }
    /// <summary>Person-approved import of received Maventa invoices as Incoming Documents.</summary>
    value(10076422; "Maventa.Invoice.Receive")
    {
        Caption = 'Maventa.Invoice.Receive', Locked = true;
        Implementation = "Msg Interface ori" = "Mav Inv Receive Impl ori",
                         "Msg Discovery ori" = "Mav Inv Receive Impl ori",
                         "Msg Contract ori" = "Mav Inv Receive Impl ori";
    }
    /// <summary>Prepare a person-approved company webhook registration.</summary>
    value(10076423; "Maventa.Webhook.Register")
    {
        Caption = 'Maventa.Webhook.Register', Locked = true;
        Implementation = "Msg Interface ori" = "Mav Webhook Reg Impl ori", "Msg Discovery ori" = "Mav Webhook Reg Impl ori", "Msg Contract ori" = "Mav Webhook Reg Impl ori";
    }
    /// <summary>List company webhooks as IDs, host names and events.</summary>
    value(10076424; "Maventa.Webhooks.List")
    {
        Caption = 'Maventa.Webhooks.List', Locked = true;
        Implementation = "Msg Interface ori" = "Mav Webhooks List Impl ori", "Msg Discovery ori" = "Mav Webhooks List Impl ori", "Msg Contract ori" = "Mav Webhooks List Impl ori";
    }
    /// <summary>Prepare a person-approved removal of a company webhook subscription.</summary>
    value(10076425; "Maventa.Webhook.Delete")
    {
        Caption = 'Maventa.Webhook.Delete', Locked = true;
        Implementation = "Msg Interface ori" = "Mav Webhook Del Impl ori", "Msg Discovery ori" = "Mav Webhook Del Impl ori", "Msg Contract ori" = "Mav Webhook Del Impl ori";
    }
}
