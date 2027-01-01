namespace Origo.Bifrost.Maventa;

/// <summary>
/// Rows of the Maventa Webhooks page, in memory only. Holds nothing but the safe part of a subscription: the address has no user name,
/// password or query, because page inspection shows every field of the source table.
/// </summary>
table 10075932 "Maventa Webhook ori"
{
    Access = Internal;
    Extensible = false;
    Caption = 'Maventa Webhook', Comment = 'is-IS=Maventa-vefkrókur';
    TableType = Temporary;
    DataClassification = CustomerContent;

    fields
    {
        field(1; "Webhook ID"; Text[36])
        {
            Caption = 'ID', Comment = 'is-IS=Auðkenni';
            ToolTip = 'Specifies the ID of the webhook subscription at Maventa.', Comment = 'is-IS=Tilgreinir auðkenni vefkróksáskriftarinnar hjá Maventa.';
        }
        field(2; Address; Text[2048])
        {
            Caption = 'Address', Comment = 'is-IS=Vefslóð';
            ToolTip = 'Specifies the address that Maventa calls. A user name, password and query in the address are not shown.', Comment = 'is-IS=Tilgreinir vefslóðina sem Maventa kallar á. Notandanafn, lykilorð og fyrirspurnarhluti slóðarinnar eru ekki sýnd.';
        }
        field(3; Events; Text[2048])
        {
            Caption = 'Events', Comment = 'is-IS=Atburðir';
            ToolTip = 'Specifies the events that Maventa sends to the address.', Comment = 'is-IS=Tilgreinir atburðina sem Maventa sendir á vefslóðina.';
        }
    }

    keys
    {
        key(PK; "Webhook ID") { Clustered = true; }
    }
}
