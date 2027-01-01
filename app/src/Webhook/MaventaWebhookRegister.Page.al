namespace Origo.Bifrost.Maventa;

/// <summary>
/// Asks for the address and the password of a new webhook. The typed password is checked, moved to SecretText and removed from the field at once;
/// it is never stored. The caller takes the values once with TakeInput, which also clears them here.
/// </summary>
page 10075940 "Maventa Webhook Register ori"
{
    Caption = 'Register Webhook', Comment = 'is-IS=Skrá vefkrók';
    PageType = StandardDialog;
    UsageCategory = None;
    ApplicationArea = All;
    Extensible = false;

    layout
    {
        area(Content)
        {
            group(Webhook)
            {
                ShowCaption = false;
                InstructionalText = 'Enter the address of the webhook endpoint and the webhook password that is stored in your own Key Vault. Maventa sends the password with every event.', Comment = 'is-IS=Sláðu inn vefslóð móttökustaðar vefkróksins og lykilorð vefkróksins sem er geymt í ykkar eigin Key Vault. Maventa sendir lykilorðið með hverjum atburði.';

                field(WebhookAddress; AddressValue)
                {
                    Caption = 'Address', Comment = 'is-IS=Vefslóð';
                    ToolTip = 'Specifies the address that Maventa calls. It must start with https:// and have no user name, password, space or #.', Comment = 'is-IS=Tilgreinir vefslóðina sem Maventa kallar á. Hún verður að byrja á https:// og vera án notandanafns, lykilorðs, bils og #.';
                    ExtendedDatatype = URL;

                    trigger OnValidate()
                    begin
                        WebhookMgt.CheckAddress(AddressValue);
                    end;
                }
                field(WebhookPassword; MaskedValue)
                {
                    Caption = 'Password', Comment = 'is-IS=Lykilorð';
                    ToolTip = 'Specifies the webhook password: 32 to 100 characters, only letters A to Z, numbers, - and _. It is sent to Maventa and is not stored in Business Central.', Comment = 'is-IS=Tilgreinir lykilorð vefkróksins: 32 til 100 stafir, aðeins bókstafir A til Z, tölustafir, - og _. Það er sent til Maventa og er ekki vistað í Business Central.';
                    ExtendedDatatype = Masked;

                    trigger OnValidate()
                    begin
                        AcceptPassword();
                    end;
                }
            }
        }
    }

    var
        WebhookMgt: Codeunit "Maventa Webhook Mgt ori";
        PasswordValue: SecretText;
        // A trigger cannot be NonDebuggable, so the variables with typed values have the attribute.
        [NonDebuggable]
        AddressValue: Text[2048];
        [NonDebuggable]
        MaskedValue: Text;
        EnteredMarkTok: Label '********', Locked = true;

    trigger OnQueryClosePage(CloseAction: Action): Boolean
    begin
        if CloseAction <> Action::OK then begin
            ClearInput();
            exit(true);
        end;
        WebhookMgt.CheckAddress(AddressValue);
        WebhookMgt.CheckPasswordEntered(PasswordValue);
        exit(true);
    end;

    /// <summary>Hands the entered values to the caller once and clears them in the dialog.</summary>
    /// <param name="Address">Receives the address.</param>
    /// <param name="Password">Receives the password.</param>
    [NonDebuggable]
    internal procedure TakeInput(var Address: Text; var Password: SecretText)
    begin
        Address := AddressValue;
        Password := PasswordValue;
        ClearInput();
    end;

    [NonDebuggable]
    local procedure AcceptPassword()
    var
        Valid: Boolean;
    begin
        // The only place with the password as plain text. It leaves the field before anything else happens, also when it is refused.
        Clear(PasswordValue);
        Valid := WebhookMgt.IsValidPassword(MaskedValue);
        if Valid then
            PasswordValue := MaskedValue;
        Clear(MaskedValue);
        WebhookMgt.CheckPasswordEntered(PasswordValue);
        // A fixed mark, not the password, shows that a value was entered. It is not a valid password itself.
        MaskedValue := EnteredMarkTok;
    end;

    [NonDebuggable]
    local procedure ClearInput()
    begin
        Clear(PasswordValue);
        Clear(MaskedValue);
        Clear(AddressValue);
    end;
}
