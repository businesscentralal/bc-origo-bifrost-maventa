namespace Origo.Bifrost.Maventa;

/// <summary>Shows the immutable document identity and recorded send outcome without exposing payload bytes or account identifiers.</summary>
page 10075936 "Maventa Exchange Log ori"
{
    Caption = 'Maventa Exchange Log', Comment = 'is-IS=Maventa-samskiptaskrá';
    PageType = List;
    SourceTable = "Maventa Exchange Entry ori";
    UsageCategory = Lists;
    ApplicationArea = All;
    Editable = false;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;
    Extensible = false;

    layout
    {
        area(Content)
        {
            repeater(Entries)
            {
                field("Connection Code"; Rec."Connection Code") { }
                field("Document Kind"; Rec."Document Kind") { }
                field("External Reference"; Rec."External Reference") { }
                field(State; Rec.State) { }
                field("File Name"; Rec."File Name") { }
                field("Payload SHA256"; Rec."Payload SHA256") { }
                field("Attempted At"; Rec."Attempted At") { }
                field("Last HTTP Status"; Rec."Last HTTP Status") { }
                field("Error Code"; Rec."Error Code") { }
                field(RefusalReason; Refusal.AcknowledgmentReason(Rec))
                {
                    Caption = 'Refusal Reason', Comment = 'is-IS=Ástæða höfnunar';
                    ToolTip = 'Specifies the cleaned reason Maventa gave for refusing to mark the invoice as handled. The invoice stays imported.', Comment = 'is-IS=Tilgreinir hreinsaða ástæðu sem Maventa gaf fyrir að hafna því að merkja reikninginn sem afgreiddan. Reikningurinn er áfram innfluttur.';
                    Editable = false;
                }
            }
        }
    }

    var
        Refusal: Codeunit "Maventa Refusal ori";
}
