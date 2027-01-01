namespace Origo.Bifrost.Maventa;

/// <summary>
/// Company webhook subscriptions of one Maventa connection, read from Maventa when the page opens. Nothing is stored in Business Central.
/// Opens from Maventa Setup only. Register and delete are confirmed by a person; both need the permission set MAV Admin ori.
/// </summary>
page 10075939 "Maventa Webhooks ori"
{
    Caption = 'Maventa Webhooks', Comment = 'is-IS=Maventa-vefkrókar';
    PageType = List;
    SourceTable = "Maventa Webhook ori";
    SourceTableTemporary = true;
    UsageCategory = None;
    ApplicationArea = All;
    Extensible = false;
    Editable = false;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;

    layout
    {
        area(Content)
        {
            repeater(Webhooks)
            {
                field("Webhook ID"; Rec."Webhook ID") { }
                field(Address; Rec.Address) { }
                field(Events; Rec.Events) { }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(RegisterWebhook)
            {
                Caption = 'Register Webhook', Comment = 'is-IS=Skrá vefkrók';
                ToolTip = 'Register an address that Maventa calls when a document is received. You enter the address and the webhook password. The password is not stored in Business Central.', Comment = 'is-IS=Skrá vefslóð sem Maventa kallar á þegar skjal berst. Þú slærð inn vefslóðina og lykilorð vefkróksins. Lykilorðið er ekki vistað í Business Central.';
                Image = Add;

                trigger OnAction()
                begin
                    RegisterFromDialog();
                end;
            }
            action(DeleteWebhook)
            {
                Caption = 'Delete Webhook', Comment = 'is-IS=Eyða vefkrók';
                ToolTip = 'Delete the selected webhook subscription at Maventa. Maventa then stops calling the address.', Comment = 'is-IS=Eyða valinni vefkróksáskrift hjá Maventa. Maventa hættir þá að kalla á vefslóðina.';
                Image = Delete;

                trigger OnAction()
                var
                    Notice: Text;
                begin
                    if WebhookMgt.Delete(ConnectionCode, Rec."Webhook ID", Rec.Address, Notice) then
                        ShowResult(Notice);
                end;
            }
        }
        area(Promoted)
        {
            actionref(RegisterWebhook_Promoted; RegisterWebhook) { }
            actionref(DeleteWebhook_Promoted; DeleteWebhook) { }
        }
    }

    var
        WebhookMgt: Codeunit "Maventa Webhook Mgt ori";
        ConnectionCode: Code[20];

    trigger OnOpenPage()
    begin
        WebhookMgt.ReadRows(ConnectionCode, Rec);
        if Rec.FindFirst() then;
    end;

    /// <summary>Sets the customer connection whose company subscriptions the page shows. Call it before the page opens.</summary>
    /// <param name="NewConnectionCode">The code of the connection on Maventa Setup.</param>
    internal procedure SetConnection(NewConnectionCode: Code[20])
    begin
        ConnectionCode := NewConnectionCode;
    end;

    [NonDebuggable]
    local procedure RegisterFromDialog()
    var
        RegisterDialog: Page "Maventa Webhook Register ori";
        Password: SecretText;
        NewAddress: Text;
        Notice: Text;
        Sent: Boolean;
    begin
        WebhookMgt.CheckPerson();
        if RegisterDialog.RunModal() <> Action::OK then
            exit;
        RegisterDialog.TakeInput(NewAddress, Password);
        Sent := WebhookMgt.Register(ConnectionCode, NewAddress, Password, Notice);
        Clear(Password);
        if Sent then
            ShowResult(Notice);
    end;

    local procedure ShowResult(Notice: Text)
    begin
        Message(WebhookMgt.RefreshRows(ConnectionCode, Rec, Notice));
        if Rec.FindFirst() then;
        CurrPage.Update(false);
    end;
}
