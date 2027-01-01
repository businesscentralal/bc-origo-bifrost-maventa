namespace Origo.Bifrost.Maventa.Test;

using Origo.Bifrost;
using Origo.Bifrost.Maventa;
using System.Security.Encryption;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>Issue #62: webhooks on Maventa Setup, with mocked HTTP and made-up keys, in 1033 and 1039. No call reaches Maventa.</summary>
codeunit 99628 "Mav Webhook Tests ori"
{
    Subtype = Test;
    TestPermissions = Restrictive;
    TestHttpRequestPolicy = BlockOutboundRequests;
    EventSubscriberInstance = Manual;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        Assert: Codeunit "Library Assert";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        PermissionsMock: Codeunit "Permissions Mock";
        TokenMgt: Codeunit "Maventa Token ori";
        StoredRows: JsonArray;
        Sequence: List of [Text];
        Questions: List of [Text];
        Messages: List of [Text];
        Refusals: List of [Text];
        PublicParts: List of [Text];
        BodyHashes: List of [Text];
        ConnectionCode: Code[20];
        DialogAddress: Text;
        DialogPassword: Text;
        ListBody: Text;
        PostBody: Text;
        ErrorBody: Text;
        TokenErrorBody: Text;
        TokenScope: Text;
        OriginalLanguage: Integer;
        Lcid: Integer;
        TokenCalls: Integer;
        MessagesBefore: Integer;
        ListStatus: Integer;
        LaterListStatus: Integer;
        PostStatus: Integer;
        DeleteStatus: Integer;
        TokenStatus: Integer;
        Bound: Boolean;
        ConfirmAnswer: Boolean;
        DialogCancel: Boolean;
        PostFails: Boolean;
        DeleteFails: Boolean;
        HttpBlocked: Boolean;
        KeepNewRowHidden: Boolean;
        AddressTok: Label 'https://hooks.example.invalid/maventa/In?code=Q%2F1', Locked = true;
        ShownTok: Label 'https://hooks.example.invalid/maventa/In', Locked = true;
        PasswordTok: Label 'Xtest-PASSWORD_0123456789-abcdefGHIJ', Locked = true;
        OldPasswordTok: Label 'Xold-PASSWORD_9876543210-zyxwvuTSRQ', Locked = true;
        ReceivedTok: Label 'DOCUMENTS.*.RECEIVED', Locked = true;
        OldIdTok: Label '00000000-0000-0000-0000-000000000061', Locked = true;
        NewIdTok: Label '00000000-0000-0000-0000-000000000062', Locked = true;
        OtherIdTok: Label '00000000-0000-0000-0000-000000000063', Locked = true;
        TokenTok: Label '{"access_token":"X-MOCK-TOKEN","token_type":"bearer","expires_in":3600}', Locked = true;

    /// <summary>AC1: no message type for webhooks is left.</summary>
    [Test]
    procedure AC1_NoMessageTypes()
    var
        TypeName: Text;
    begin
        foreach TypeName in Enum::"Message Type ori".Names() do
            Assert.IsFalse(TypeName.StartsWith('Maventa.Webhook'), 'Webhooks are managed on the page only.');
    end;

    /// <summary>AC2: the action on Maventa Setup opens the page, and Register sends one POST with user name, password, address and event.</summary>
    [Test]
    [HandlerFunctions('FillDialog,AnswerQuestion,SeeMessage')]
    procedure AC2_RegisterFromSetupPage()
    var
        Webhooks: TestPage "Maventa Webhooks ori";
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            OpenFromSetup(Webhooks);
            Assert.IsFalse(Webhooks.First(), 'The company has no webhook yet.');
            Assert.AreEqual('grant_type=client_credentials&scope=company:read', TokenScope, 'The page reads with read access only.');
            Webhooks.RegisterWebhook.Invoke();
            AssertSequence('GET|GET|POST|GET');
            Assert.AreEqual(1, BodyHashes.Count(), 'One body was built.');
            Assert.AreEqual(Hash(ExpectedBody(AddressTok, PasswordTok)), BodyHashes.Get(1), 'The body has the destination type, bifrost, the password, the address and the event.');
            Assert.AreNotEqual(Hash(ExpectedBody(AddressTok, OldPasswordTok)), BodyHashes.Get(1), 'The hash tells passwords apart.');
            Assert.AreEqual(1, Questions.Count(), 'One confirmation.');
            Assert.IsTrue(Questions.Get(1).Contains('hooks.example.invalid'), 'The question shows the host name: ' + Questions.Get(1));
            Assert.IsTrue(Questions.Get(1).Contains(CompanyProperty.DisplayName()), 'The question shows the company.');
            Assert.IsTrue(Questions.Get(1).Contains(Format(Enum::"Maventa Environment ori"::Test)), 'The question shows the environment.');
            Assert.IsTrue(Questions.Get(1).StartsWith(InLanguage('Do you want to register', 'Viltu skrá')), 'Question in the language of the user.');
            Assert.AreEqual(1, Messages.Count(), 'One message.');
            Assert.IsTrue(Messages.Get(1).Contains(NewIdTok), 'The message gives the ID.');
            Assert.IsTrue(Messages.Get(1).StartsWith(InLanguage('The webhook is registered', 'Vefkrókurinn er skráður')), 'Message in the language of the user.');
            Assert.IsTrue(Webhooks.First(), 'The new webhook is in the list.');
            Assert.AreEqual(NewIdTok, Webhooks."Webhook ID".Value(), 'ID.');
            Assert.AreEqual(ShownTok, Webhooks.Address.Value(), 'Address without user name, password and query.');
            Assert.AreEqual(ReceivedTok, Webhooks.Events.Value(), 'Events.');
            Webhooks.Close();
            AssertNothingStored();
            AssertNoPasswordSeen();
            Cleanup();
        end;
    end;

    /// <summary>AC2: a percent sign or placeholder text in the address reaches Maventa unchanged.</summary>
    [Test]
    [HandlerFunctions('AnswerQuestion')]
    procedure AC2_AddressWithPercentSigns()
    var
        Address: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Address := 'https://hooks.example.invalid/%1/%2?x=%25&y=%1';
            Assert.IsTrue(Register(Address).Contains(NewIdTok), 'Registered.');
            Assert.AreEqual(Hash(ExpectedBody(Address, PasswordTok)), BodyHashes.Get(1), 'Same address in the body.');
            Cleanup();
        end;
    end;

    /// <summary>AC3: wrong addresses are refused before any call, in the dialog and in the code behind it, without repeating the input.</summary>
    [Test]
    [HandlerFunctions('RefuseAddresses')]
    procedure AC3_WrongAddress()
    var
        Webhooks: TestPage "Maventa Webhooks ori";
        Address: Text;
        Refusal: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            OpenFromSetup(Webhooks);
            ResetCalls();
            Webhooks.RegisterWebhook.Invoke();
            Webhooks.Close();
            Assert.AreEqual(InvalidAddresses().Count(), Refusals.Count(), 'The dialog refuses every wrong address.');
            foreach Address in InvalidAddresses() do begin
                asserterror Register(Address);
                Refusals.Add(GetLastErrorText());
            end;
            foreach Refusal in Refusals do begin
                Assert.IsTrue(Refusal.Contains(InLanguage('The address must start with https://', 'Vefslóðin verður að byrja á https://')), 'Own text: ' + Refusal);
                Assert.IsFalse(Refusal.Contains('hooks.example'), 'The refusal does not repeat the address.');
            end;
            AssertNoCalls();
            Cleanup();
        end;
    end;

    /// <summary>AC3: wrong passwords are refused in the dialog before any call; the refusal does not repeat them, and OK stays refused.</summary>
    [Test]
    [HandlerFunctions('RefusePasswords')]
    procedure AC3_WrongPassword()
    var
        Webhooks: TestPage "Maventa Webhooks ori";
        Password: Text;
        Refusal: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            OpenFromSetup(Webhooks);
            ResetCalls();
            asserterror Webhooks.RegisterWebhook.Invoke();
            Refusals.Add(GetLastErrorText());
            Webhooks.Close();
            // One refusal per wrong value, and one for OK after the last of them.
            Assert.AreEqual(InvalidPasswords().Count() + 1, Refusals.Count(), 'Every wrong password is refused.');
            foreach Refusal in Refusals do begin
                Assert.IsTrue(Refusal.Contains(InLanguage('The password must have 32 to 100 characters', 'Lykilorðið verður að vera 32 til 100 stafir')), 'Own text: ' + Refusal);
                foreach Password in InvalidPasswords() do
                    Assert.IsFalse(Refusal.Contains(Password), 'The refusal does not repeat the password.');
            end;
            AssertNoCalls();
            Cleanup();
        end;
    end;

    /// <summary>AC3: the limits 32 and 100 and all allowed kinds of characters are accepted; an empty password is refused in the code as well.</summary>
    [Test]
    procedure AC3_PasswordLimits()
    var
        WebhookMgt: Codeunit "Maventa Webhook Mgt ori";
        Password: Text;
        Notice: Text;
        NoPassword: SecretText;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Assert.IsTrue(WebhookMgt.IsValidPassword(PadStr('', 32, 'a')), '32 characters.');
            Assert.IsTrue(WebhookMgt.IsValidPassword(PadStr('', 100, 'Z')), '100 characters.');
            Assert.IsTrue(WebhookMgt.IsValidPassword(PasswordTok), 'Letters, numbers, - and _.');
            Assert.IsFalse(WebhookMgt.IsValidPassword(''), 'Empty.');
            foreach Password in InvalidPasswords() do
                Assert.IsFalse(WebhookMgt.IsValidPassword(Password), 'Wrong password.');
            asserterror WebhookMgt.Register(ConnectionCode, AddressTok, NoPassword, Notice);
            AssertNoCalls();
            Cleanup();
        end;
    end;

    /// <summary>AC3: a cancelled dialog sends nothing, also when valid values were entered.</summary>
    [Test]
    [HandlerFunctions('FillDialog')]
    procedure AC3_CancelSendsNothing()
    var
        Webhooks: TestPage "Maventa Webhooks ori";
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            DialogCancel := true;
            OpenFromSetup(Webhooks);
            ResetCalls();
            Webhooks.RegisterWebhook.Invoke();
            Webhooks.Close();
            AssertNoCalls();
            Cleanup();
        end;
    end;

    /// <summary>AC4: the same address again. Yes: POST, then DELETE of the old one. The stored address has a user name and another password.</summary>
    [Test]
    [HandlerFunctions('FillDialog,AnswerQuestion,SeeMessage')]
    procedure AC4_ReplaceYes()
    var
        Webhooks: TestPage "Maventa Webhooks ori";
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            AddOldRow(AddressTok);
            OpenFromSetup(Webhooks);
            Webhooks.RegisterWebhook.Invoke();
            AssertSequence('GET|GET|POST|DELETE ' + OldIdTok + '|GET');
            Assert.AreEqual(1, Questions.Count(), 'One confirmation.');
            Assert.IsTrue(Questions.Get(1).Contains(InLanguage('replace the password', 'skipta um lykilorð')), 'The question is about the password.');
            Assert.IsTrue(Questions.Get(1).Contains(OldIdTok), 'The question names the old ID: ' + Questions.Get(1));
            Assert.IsTrue(Messages.Get(1).Contains(InLanguage('The password is replaced', 'Skipt var um lykilorð')), 'Result.');
            Assert.IsTrue(Messages.Get(1).Contains(NewIdTok), 'New ID.');
            Webhooks.First();
            Assert.AreEqual(NewIdTok, Webhooks."Webhook ID".Value(), 'Only the new webhook is left.');
            Assert.IsFalse(Webhooks.Next(), 'One row.');
            Webhooks.Close();
            AssertNoPasswordSeen();
            Cleanup();
        end;
    end;

    /// <summary>AC4: with No, nothing is sent, neither for a new address nor for a registered one.</summary>
    [Test]
    [HandlerFunctions('AnswerQuestion')]
    procedure AC4_AnswerNo()
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            ConfirmAnswer := false;
            Assert.AreEqual('', Register(AddressTok), 'New address: no result.');
            AddOldRow(AddressTok);
            Assert.AreEqual('', Register(AddressTok), 'Registered address: no result.');
            Assert.AreEqual(2, Questions.Count(), 'Asked both times.');
            AssertSequence('GET|GET');
            Cleanup();
        end;
    end;

    /// <summary>AC4: a failed DELETE of the old subscription leaves the new one and names the old ID. 404 means that it is gone.</summary>
    [Test]
    [HandlerFunctions('AnswerQuestion')]
    procedure AC4_DeleteOfOldFails()
    var
        Notice: Text;
        Status: Integer;
    begin
        foreach Lcid in Languages() do
            foreach Status in FailedStatuses() do begin
                Initialize();
                AddOldRow(AddressTok);
                DeleteStatus := Status;
                DeleteFails := Status = 0;
                Notice := Register(AddressTok);
                AssertSequence('GET|POST|DELETE ' + OldIdTok);
                Assert.IsTrue(Notice.Contains(NewIdTok), 'New ID.');
                if Status = 404 then
                    Assert.IsFalse(Notice.Contains(OldIdTok), 'The old one is gone.')
                else begin
                    Assert.IsTrue(Notice.Contains(OldIdTok), 'The old ID is named.');
                    Assert.IsTrue(Notice.Contains(InLanguage('may still be at Maventa', 'er hugsanlega enn hjá Maventa')), 'The old one may be left.');
                end;
                AddText(Notice);
                AssertNoPasswordSeen();
                Cleanup();
            end;
    end;

    /// <summary>AC4, ruling 1: scheme and host ignore case, a missing port is 443, and user name and password are not compared.</summary>
    [Test]
    [HandlerFunctions('AnswerQuestion')]
    procedure AC4_SameAddressVariants()
    var
        Stored: Text;
    begin
        foreach Lcid in Languages() do begin
            foreach Stored in SameAddresses() do begin
                Initialize();
                AddRow(OldIdTok, 'WEBHOOK', Stored, ReceivedTok);
                Register(AddressTok);
                AssertSequence('GET|POST|DELETE ' + OldIdTok);
                Cleanup();
            end;
            foreach Stored in DifferentAddresses() do begin
                Initialize();
                AddRow(OldIdTok, 'WEBHOOK', Stored, ReceivedTok);
                Register(AddressTok);
                AssertSequence('GET|POST');
                Cleanup();
            end;
            // A subscription of the software vendor or an e-mail is never compared or deleted.
            Initialize();
            AddRow(OldIdTok, 'VENDOR_WEBHOOK', AddressTok, ReceivedTok);
            AddRow(OtherIdTok, 'EMAIL', AddressTok, ReceivedTok);
            Register(AddressTok);
            AssertSequence('GET|POST');
            Cleanup();
        end;
    end;

    /// <summary>AC4, ruling 1: several matches or other events send nothing, ask nothing and name the IDs.</summary>
    [Test]
    procedure AC4_SeveralOrOtherEvents()
    var
        Refusal: Text;
        Events: Text;
    begin
        foreach Lcid in Languages() do begin
            foreach Events in OtherEvents() do begin
                Initialize();
                AddRow(OldIdTok, 'WEBHOOK', AddressTok, Events);
                asserterror Register(AddressTok);
                Refusal := GetLastErrorText();
                Assert.IsTrue(Refusal.Contains(OldIdTok), 'The ID is named: ' + Refusal);
                AssertSequence('GET');
                Cleanup();
            end;
            Initialize();
            AddOldRow(AddressTok);
            AddRow(OtherIdTok, 'WEBHOOK', AddressTok, ReceivedTok);
            asserterror Register(AddressTok);
            Refusal := GetLastErrorText();
            Assert.IsTrue(Refusal.Contains(OldIdTok) and Refusal.Contains(OtherIdTok), 'Both IDs are named.');
            Assert.IsTrue(Refusal.Contains(InLanguage('Delete the webhooks you do not want', 'Eyddu fyrst á þessari síðu')), 'What to do.');
            AddText(Refusal);
            AssertNoPasswordSeen();
            AssertSequence('GET');
            Cleanup();
        end;
    end;

    /// <summary>AC4, ruling 6: after an unclear POST nothing is repeated and the old subscription stays.</summary>
    [Test]
    [HandlerFunctions('AnswerQuestion')]
    procedure AC4_UnclearPost()
    var
        Notice: Text;
        Status: Integer;
    begin
        foreach Lcid in Languages() do
            foreach Status in UnclearStatuses() do begin
                Initialize();
                AddOldRow(AddressTok);
                PostStatus := Status;
                PostFails := Status = 0;
                Notice := Register(AddressTok);
                AssertSequence('GET|POST');
                Assert.IsTrue(Notice.Contains(InLanguage('It is unclear', 'Óljóst er')), 'Unclear: ' + Notice);
                Assert.IsTrue(Notice.Contains(OldIdTok), 'The old one was kept.');
                AddText(Notice);
                AssertNoPasswordSeen();
                Cleanup();
            end;
    end;

    /// <summary>AC4, ruling 6: a 201 without a usable ID reads the list again; the old one is deleted only when the list shows a new one.</summary>
    [Test]
    [HandlerFunctions('AnswerQuestion')]
    procedure AC4_CreatedWithoutId()
    var
        Notice: Text;
        Body: Text;
    begin
        foreach Lcid in Languages() do begin
            foreach Body in UnusableCreatedBodies() do begin
                Initialize();
                AddOldRow(AddressTok);
                PostBody := Body;
                Notice := Register(AddressTok);
                AssertSequence('GET|POST|GET|DELETE ' + OldIdTok);
                Assert.IsTrue(Notice.Contains(NewIdTok), 'The ID comes from the list.');
                Cleanup();

                Initialize();
                AddOldRow(AddressTok);
                PostBody := Body;
                KeepNewRowHidden := true;
                Notice := Register(AddressTok);
                AssertSequence('GET|POST|GET');
                Assert.IsTrue(Notice.Contains(OldIdTok), 'No new one in the list: the old one was kept.');
                Cleanup();

                Initialize();
                AddOldRow(AddressTok);
                PostBody := Body;
                LaterListStatus := 404;
                Notice := Register(AddressTok);
                AssertSequence('GET|POST|GET');
                Assert.IsTrue(Notice.Contains(OldIdTok), 'Unreadable list: the old one was kept.');
                Cleanup();
            end;
            // The same for a first registration.
            Initialize();
            PostBody := '{}';
            Assert.IsTrue(Register(AddressTok).Contains(NewIdTok), 'Found in the list.');
            Cleanup();
            Initialize();
            PostBody := '{}';
            KeepNewRowHidden := true;
            Assert.IsTrue(Register(AddressTok).Contains(InLanguage('unclear', 'Óljóst')), 'Not in the list.');
            AssertSequence('GET|POST|GET');
            Cleanup();
        end;
    end;

    /// <summary>AC5: Delete asks once, reads the list again and sends one DELETE for the selected row.</summary>
    [Test]
    [HandlerFunctions('AnswerQuestion,SeeMessage')]
    procedure AC5_DeleteFromPage()
    var
        Webhooks: TestPage "Maventa Webhooks ori";
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            AddOldRow(AddressTok);
            OpenFromSetup(Webhooks);
            Webhooks.First();
            ConfirmAnswer := false;
            Webhooks.DeleteWebhook.Invoke();
            AssertSequence('GET');
            ConfirmAnswer := true;
            Webhooks.DeleteWebhook.Invoke();
            AssertSequence('GET|GET|DELETE ' + OldIdTok + '|GET');
            Assert.AreEqual(2, Questions.Count(), 'Asked each time.');
            Assert.IsTrue(Questions.Get(2).StartsWith(InLanguage('Do you want to delete', 'Viltu eyða')), 'Question in the language of the user.');
            Assert.IsTrue(Questions.Get(2).Contains(OldIdTok) and Questions.Get(2).Contains(ShownTok), 'The question shows what is deleted.');
            Assert.IsTrue(Messages.Get(1).Contains(OldIdTok), 'Result.');
            Assert.IsFalse(Webhooks.First(), 'The list is empty.');
            Webhooks.Close();
            AssertNoPasswordSeen();
            Cleanup();
        end;
    end;

    /// <summary>AC5: nothing is sent for an ID outside the company's own list, without a selected row, or when the list can't be read.</summary>
    [Test]
    [HandlerFunctions('AnswerQuestion')]
    procedure AC5_DeleteOnlyOwn()
    var
        Body: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            AddRow(OldIdTok, 'VENDOR_WEBHOOK', AddressTok, ReceivedTok);
            AddRow(OtherIdTok, 'WEBHOOK', AddressTok, ReceivedTok);
            asserterror Delete(OldIdTok);
            Assert.IsTrue(GetLastErrorText().Contains(InLanguage('not in the list of this company', 'ekki á lista þessa fyrirtækis')), 'Not in the list.');
            AssertSequence('GET');
            asserterror Delete('');
            AssertSequence('GET');
            Cleanup();
            foreach Body in UnreadableLists() do begin
                Initialize();
                ListBody := Body;
                asserterror Delete(OldIdTok);
                asserterror Register(AddressTok);
                AssertSequence('GET|GET');
                Cleanup();
            end;
            Initialize();
            AddOldRow(AddressTok);
            ListStatus := 404;
            asserterror Delete(OldIdTok);
            Assert.IsTrue(GetLastErrorText().Contains('HTTP 404'), 'Status.');
            asserterror Register(AddressTok);
            AssertSequence('GET|GET');
            Cleanup();
        end;
    end;

    /// <summary>AC5: refused, unclear and already deleted.</summary>
    [Test]
    [HandlerFunctions('AnswerQuestion')]
    procedure AC5_DeleteOutcomes()
    var
        Notice: Text;
        Status: Integer;
    begin
        foreach Lcid in Languages() do
            foreach Status in FailedStatuses() do begin
                Initialize();
                AddOldRow(AddressTok);
                DeleteStatus := Status;
                DeleteFails := Status = 0;
                case Status of
                    400, 403, 409:
                        begin
                            asserterror Delete(OldIdTok);
                            Assert.IsTrue(GetLastErrorText().Contains('HTTP ' + Format(Status)), 'Refused with the status.');
                        end;
                    404:
                        Assert.IsTrue(Delete(OldIdTok).Contains(InLanguage('is deleted', 'var eytt')), 'Gone already.');
                    else begin
                        Notice := Delete(OldIdTok);
                        Assert.IsTrue(Notice.Contains(InLanguage('unclear', 'Óljóst')) and Notice.Contains(OldIdTok), 'Unclear: ' + Notice);
                    end;
                end;
                AssertSequence('GET|DELETE ' + OldIdTok);
                Cleanup();
            end;
    end;

    /// <summary>AC6: Maventa repeats the full address, the password or a part of it in its error, its code and the list; nothing of it is shown or stored.</summary>
    [Test]
    [HandlerFunctions('FillDialog,AnswerQuestion')]
    procedure AC6_EchoedPassword()
    var
        Webhooks: TestPage "Maventa Webhooks ori";
        Echo: Text;
        Status: Integer;
    begin
        foreach Lcid in Languages() do
            foreach Echo in EchoBodies() do begin
                Initialize();
                AddOldRow('https://other.example.invalid/x?key=' + OldPasswordTok);
                AddRow(OtherIdTok, 'WEBHOOK', 'https://bifrost:' + PasswordTok + '@bad host/', 'https://bifrost:' + PasswordTok + '@hooks.example.invalid');
                OpenFromSetup(Webhooks);
                Webhooks.First();
                repeat
                    AddText(Webhooks."Webhook ID".Value() + ' ' + Webhooks.Address.Value() + ' ' + Webhooks.Events.Value());
                until not Webhooks.Next();
                ErrorBody := Echo;
                foreach Status in EchoStatuses() do begin
                    PostStatus := Status;
                    asserterror Webhooks.RegisterWebhook.Invoke();
                    Assert.IsTrue(GetLastErrorText().Contains('HTTP ' + Format(Status)), 'Own text with the status: ' + GetLastErrorText());
                    AddText(GetLastErrorText());
                    DeleteStatus := Status;
                    asserterror Delete(OldIdTok);
                    AddText(GetLastErrorText());
                end;
                ListStatus := 400;
                asserterror Webhooks.RegisterWebhook.Invoke();
                AddText(GetLastErrorText());
                Webhooks.Close();
                AssertNoPasswordSeen();
                AssertNothingStored();
                Cleanup();
            end;
    end;

    /// <summary>AC6, ruling 4: a provider code is shown only when it is exactly one of the known codes.</summary>
    [Test]
    [HandlerFunctions('AnswerQuestion')]
    procedure AC6_KnownCodeOnly()
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            PostStatus := 422;
            ErrorBody := '{"code":"invalid_parameters","message":"own prose of the provider"}';
            asserterror Register(AddressTok);
            Assert.IsTrue(GetLastErrorText().Contains('HTTP 422, invalid_parameters'), 'Known code.');
            Assert.IsFalse(GetLastErrorText().Contains('own prose'), 'Provider text is not shown.');
            ErrorBody := '{"code":"invalid_parameters_abc"}';
            asserterror Register(AddressTok);
            Assert.IsTrue(GetLastErrorText().Contains('(HTTP 422)'), 'Unknown code is left out.');
            Cleanup();
        end;
    end;

    /// <summary>Ruling 4 and item 7: missing rights and a refused sign-in name the company ID, the API key and the right to company settings.</summary>
    [Test]
    [HandlerFunctions('AnswerQuestion')]
    procedure RightsInPlainWords()
    var
        Status: Integer;
    begin
        foreach Lcid in Languages() do
            foreach Status in RightsStatuses() do begin
                Initialize();
                AddOldRow('https://other.example.invalid/x');
                PostStatus := Status;
                asserterror Register(AddressTok);
                AssertRightsText();
                DeleteStatus := Status;
                asserterror Delete(OldIdTok);
                AssertRightsText();
                ListStatus := Status;
                asserterror Register(AddressTok);
                AssertRightsText();
                Cleanup();
                Initialize();
                TokenStatus := Status;
                TokenErrorBody := '{"error":"' + PasswordTok + '"}';
                asserterror Register(AddressTok);
                AssertRightsText();
                AssertSequence('');
                Cleanup();
            end;
    end;

    /// <summary>A request that Business Central blocks has not left: an error, and no unclear result.</summary>
    [Test]
    [HandlerFunctions('AnswerQuestion')]
    procedure BlockedRequestIsNotUnclear()
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            PostFails := true;
            HttpBlocked := true;
            asserterror Register(AddressTok);
            Assert.IsTrue(GetLastErrorText().Contains(InLanguage('Extension Management', 'Viðbótastjórnun')), 'Says what to allow: ' + GetLastErrorText());
            Cleanup();
        end;
    end;

    /// <summary>A failed refresh after a write never hides the result of the write, and the old rows stay.</summary>
    [Test]
    [HandlerFunctions('AnswerQuestion,SeeMessage')]
    procedure FailedRefreshKeepsResult()
    var
        Webhooks: TestPage "Maventa Webhooks ori";
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            AddOldRow(AddressTok);
            OpenFromSetup(Webhooks);
            Webhooks.First();
            LaterListStatus := 404;
            Webhooks.DeleteWebhook.Invoke();
            Assert.IsTrue(Messages.Get(1).Contains(OldIdTok), 'Result of the delete.');
            Assert.IsTrue(Messages.Get(1).Contains(InLanguage('could not be read again', 'Ekki tókst að lesa listann aftur')), 'The list is old.');
            Assert.IsTrue(Webhooks.First(), 'Old rows stay.');
            Webhooks.Close();
            Cleanup();
        end;
    end;

    /// <summary>AC7: without MAV Admin ori the page does not open and no action runs; no call is made. The Foundation Full role gets the page.</summary>
    [Test]
    [HandlerFunctions('AnswerQuestion')]
    procedure AC7_Permissions()
    var
        Webhooks: TestPage "Maventa Webhooks ori";
        Role: Code[20];
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            AddOldRow('https://other.example.invalid/x');
            foreach Role in RolesWithout() do begin
                SetRole(Role);
                RefusePage(ConnectionCode);
                asserterror Register(AddressTok);
                asserterror Delete(OldIdTok);
                AssertNoCalls();
            end;
            foreach Role in RolesWith() do begin
                SetRole(Role);
                ResetCalls();
                Webhooks.Trap();
                RunPage(ConnectionCode);
                Assert.IsTrue(Webhooks.First(), 'The page opens with ' + Role);
                Webhooks.Close();
                DeleteStatus := 403;
                asserterror Delete(OldIdTok);
                AssertSequence('GET|GET|DELETE ' + OldIdTok);
            end;
            Cleanup();
        end;
    end;

    /// <summary>The page opens only for a connection: without one, with a disabled one, or with an unreadable list there is an error.</summary>
    [Test]
    procedure PageNeedsConnectionAndList()
    var
        Setup: Record "Maventa Setup ori";
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            RefusePage('');
            AssertNoCalls();
            ListStatus := 404;
            RefusePage(ConnectionCode);
            Assert.IsTrue(GetLastErrorText().Contains('HTTP 404'), 'The reason is shown: ' + GetLastErrorText());
            ListStatus := 200;
            Setup.Get(ConnectionCode);
            Setup.Validate(Enabled, false);
            Setup.Modify(true);
            Commit();
            ResetCalls();
            RefusePage(ConnectionCode);
            AssertNoCalls();
            Cleanup();
        end;
    end;

    /// <summary>AC8: captions of the fields on the page and in the dialog in both languages.</summary>
    [Test]
    [HandlerFunctions('CheckDialogCaptions')]
    procedure AC8_Captions()
    var
        Webhooks: TestPage "Maventa Webhooks ori";
    begin
        // Captions on a page follow the language of the session, not GlobalLanguage. The suite runs in both.
        Lcid := GlobalLanguage();
        Initialize();
        AddOldRow(AddressTok);
        OpenFromSetup(Webhooks);
        Assert.AreEqual(InLanguage('ID', 'Auðkenni'), Webhooks."Webhook ID".Caption(), 'ID.');
        Assert.AreEqual(InLanguage('Address', 'Vefslóð'), Webhooks.Address.Caption(), 'Address.');
        Assert.AreEqual(InLanguage('Events', 'Atburðir'), Webhooks.Events.Caption(), 'Events.');
        Webhooks.RegisterWebhook.Invoke();
        Webhooks.Close();
        Cleanup();
    end;

    local procedure Initialize()
    var
        Setup: Record "Maventa Setup ori";
    begin
        if not Bound then begin
            Bound := BindSubscription(this);
            OriginalLanguage := GlobalLanguage();
        end;
        if Lcid = 0 then
            Lcid := 1033;
        GlobalLanguage(Lcid);
        MessagesBefore := CountMessages();
        SetRole('MAV Admin ori');
        Clear(StoredRows);
        Clear(Questions);
        Clear(Messages);
        Clear(Refusals);
        Clear(PublicParts);
        Clear(BodyHashes);
        ResetCalls();
        ListBody := '';
        PostBody := '{"id":"' + NewIdTok + '"}';
        ErrorBody := '{"code":"invalid_parameters","message":"reflected"}';
        TokenErrorBody := '';
        DialogAddress := AddressTok;
        DialogPassword := PasswordTok;
        ListStatus := 200;
        LaterListStatus := 200;
        PostStatus := 201;
        DeleteStatus := 204;
        TokenStatus := 200;
        ConfirmAnswer := true;
        DialogCancel := false;
        PostFails := false;
        DeleteFails := false;
        HttpBlocked := false;
        KeepNewRowHidden := false;
        ConnectionCode := CopyStr('X' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, 20);
        Setup.Init();
        Setup.Code := ConnectionCode;
        Setup.Insert(true);
        Setup.Validate("Company Reference", CreateGuid());
        Setup.Modify(true);
        TokenMgt.StoreKey(false, ConnectionCode, false, SecretText.SecretStrSubstNo('X-MOCK-USER-KEY'));
        TokenMgt.StoreKey(false, ConnectionCode, true, SecretText.SecretStrSubstNo('X-MOCK-VENDOR-KEY'));
        Setup.Get(ConnectionCode);
        Setup.Validate(Enabled, true);
        Setup.Modify(true);
        Commit();
    end;

    local procedure Cleanup()
    var
        Setup: Record "Maventa Setup ori";
    begin
        SetRole('MAV Admin ori');
        if Setup.Get(ConnectionCode) then
            Setup.Delete(true);
        Commit();
        GlobalLanguage(OriginalLanguage);
    end;

    local procedure ResetCalls()
    begin
        Clear(Sequence);
        TokenCalls := 0;
    end;

    local procedure SetRole(Role: Code[20])
    begin
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Permission mocking active.');
        LowerPermissions.SetExactPermissionSet(Role);
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('Maventa Test ori');
    end;

    local procedure OpenFromSetup(var Webhooks: TestPage "Maventa Webhooks ori")
    var
        Setup: TestPage "Maventa Setup ori";
    begin
        Setup.OpenView();
        Setup.GoToKey(ConnectionCode);
        Webhooks.Trap();
        Setup.Webhook.Invoke();
        Setup.Close();
    end;

    local procedure RefusePage(Connection: Code[20])
    var
        Webhooks: TestPage "Maventa Webhooks ori";
    begin
        Webhooks.Trap();
        asserterror RunPage(Connection);
        Assert.IsFalse(GetLastErrorText().Contains('Unhandled UI'), 'The page itself is refused: ' + GetLastErrorText());
        Refusals.Add(GetLastErrorText());
    end;

    local procedure RunPage(Connection: Code[20])
    var
        Webhooks: Page "Maventa Webhooks ori";
    begin
        Webhooks.SetConnection(Connection);
        Webhooks.Run();
    end;

    local procedure Register(Address: Text) Notice: Text
    var
        WebhookMgt: Codeunit "Maventa Webhook Mgt ori";
    begin
        WebhookMgt.Register(ConnectionCode, Address, SecretText.SecretStrSubstNo(PasswordTok), Notice);
    end;

    local procedure Delete(WebhookId: Text) Notice: Text
    var
        WebhookMgt: Codeunit "Maventa Webhook Mgt ori";
    begin
        WebhookMgt.Delete(ConnectionCode, WebhookId, ShownTok, Notice);
    end;

    local procedure AddOldRow(Address: Text)
    begin
        AddRow(OldIdTok, 'WEBHOOK', Address.Replace('https://', 'https://bifrost:' + OldPasswordTok + '@'), ReceivedTok);
    end;

    local procedure AddRow(Id: Text; DestinationType: Text; Address: Text; EventNames: Text)
    var
        Row: JsonObject;
        Events: JsonArray;
        EventName: Text;
    begin
        foreach EventName in EventNames.Split('|') do
            if EventName <> '' then
                Events.Add(EventName);
        Row.Add('id', Id);
        Row.Add('destination_type', DestinationType);
        Row.Add('destination', Address);
        Row.Add('events', Events);
        StoredRows.Add(Row);
    end;

    local procedure RemoveRow(Id: Text)
    var
        Row: JsonToken;
        Index: Integer;
    begin
        for Index := StoredRows.Count() - 1 downto 0 do begin
            StoredRows.Get(Index, Row);
            if Row.AsObject().GetText('id') = Id then
                StoredRows.RemoveAt(Index);
        end;
    end;

    local procedure ExpectedBody(Address: Text; Password: Text) Body: Text
    var
        Payload: JsonObject;
        Events: JsonArray;
    begin
        Events.Add(ReceivedTok);
        Payload.Add('destination_type', 'WEBHOOK');
        Payload.Add('destination', Address.Replace('https://', 'https://bifrost:' + Password + '@'));
        Payload.Add('events', Events);
        Payload.WriteTo(Body);
    end;

    local procedure Hash(Value: SecretText): Text
    var
        CryptographyManagement: Codeunit "Cryptography Management";
        HashAlgorithmType: Option HMACMD5,HMACSHA1,HMACSHA256,HMACSHA384,HMACSHA512;
    begin
        // A SecretText cannot be read back in a Cloud app. Used as the key of a hash it can still be compared.
        exit(CryptographyManagement.GenerateHash('mav62', Value, HashAlgorithmType::HMACSHA256));
    end;

    local procedure InLanguage(English: Text; Icelandic: Text): Text
    begin
        if Lcid = 1039 then
            exit(Icelandic);
        exit(English);
    end;

    local procedure AssertSequence(Expected: Text)
    var
        Actual: Text;
        Step: Text;
    begin
        foreach Step in Sequence do begin
            if Actual <> '' then
                Actual += '|';
            Actual += Step;
        end;
        Assert.AreEqual(Expected, Actual, 'Calls to the webhook endpoint, in order.');
    end;

    local procedure AssertNoCalls()
    begin
        AssertSequence('');
        Assert.AreEqual(0, TokenCalls, 'Not even a sign-in.');
    end;

    local procedure AssertRightsText()
    var
        Refusal: Text;
    begin
        Refusal := GetLastErrorText();
        Assert.IsTrue(Refusal.Contains(InLanguage('company ID', 'fyrirtækisauðkenni')), 'Company ID: ' + Refusal);
        Assert.IsTrue(Refusal.Contains(InLanguage('API key', 'API-l')), 'API key: ' + Refusal);
        Assert.IsTrue(Refusal.Contains(InLanguage('read and change company settings', 'lesa og breyta fyrirtækisstillingum')), 'Rights: ' + Refusal);
        Assert.IsFalse(Refusal.Contains(PasswordTok), 'No text from the answer.');
    end;

    local procedure AddText(Value: Text)
    begin
        Refusals.Add(Value);
    end;

    local procedure AssertNoPasswordSeen()
    begin
        AssertClean(Questions);
        AssertClean(Messages);
        AssertClean(Refusals);
        AssertClean(PublicParts);
        AssertClean(Sequence);
    end;

    local procedure AssertClean(Values: List of [Text])
    var
        Value: Text;
    begin
        foreach Value in Values do begin
            Assert.IsFalse(Value.Contains('Xtest-') or Value.Contains('PASSWORD') or Value.Contains('Xold-'), 'No part of a password: ' + Value);
            Assert.IsFalse(Value.Contains('bifrost:') or Value.Contains('@'), 'No user name: ' + Value);
        end;
    end;

    local procedure AssertNothingStored()
    var
        Approval: Record "Maventa Approval ori";
        Setup: Record "Maventa Setup ori";
        SetupText: Text;
    begin
        Approval.SetRange("Connection Code", ConnectionCode);
        Assert.IsTrue(Approval.IsEmpty(), 'No approval is made.');
        Setup.Get(ConnectionCode);
        SetupText := Format(Setup);
        Assert.IsFalse(SetupText.Contains('PASSWORD') or SetupText.Contains('hooks.example'), 'Neither password nor address in the connection.');
        Assert.AreEqual(MessagesBefore, CountMessages(), 'Nothing is written to the message log.');
    end;

    local procedure CountMessages() Result: Integer
    var
        MessageLog: RecordRef;
    begin
        // The message log of Foundation (table Message ori).
        SetRole('SUPER');
        MessageLog.Open(10077897);
        Result := MessageLog.Count();
        MessageLog.Close();
        SetRole('MAV Admin ori');
    end;

    local procedure Languages() Values: List of [Integer]
    begin
        Values.Add(1033);
        Values.Add(1039);
    end;

    local procedure InvalidAddresses() Values: List of [Text]
    begin
        Values.Add('http://hooks.example.invalid/x');
        Values.Add('hooks.example.invalid/x');
        Values.Add('https://');
        Values.Add('https:///hooks.example');
        Values.Add('https://user@hooks.example.invalid/x');
        Values.Add('https://user:secret@hooks.example.invalid/x');
        Values.Add('https://hooks.example.invalid/x#part');
        Values.Add('https://hooks.example.invalid/x y');
        Values.Add('https://hooks.example.invalid\x');
        Values.Add('https://hooks.example.invalid:port/x');
    end;

    local procedure InvalidPasswords() Values: List of [Text]
    begin
        Values.Add(PadStr('', 31, 'a'));
        Values.Add(PadStr('', 101, 'b'));
        Values.Add(PadStr('', 40, 'c') + '@');
        Values.Add(PadStr('', 40, 'd') + '%');
        Values.Add(PadStr('', 40, 'e') + 'á');
        Values.Add(PadStr('', 20, 'f') + ' ' + PadStr('', 20, 'f'));
        Values.Add(PadStr('', 40, 'g') + '/');
    end;

    local procedure SameAddresses() Values: List of [Text]
    begin
        Values.Add('HTTPS://Hooks.EXAMPLE.invalid/maventa/In?code=Q%2F1');
        Values.Add('https://hooks.example.invalid:443/maventa/In?code=Q%2F1');
        Values.Add('https://someone:else@hooks.example.invalid/maventa/In?code=Q%2F1');
        Values.Add('https://someone@hooks.example.invalid:443/maventa/In?code=Q%2F1');
    end;

    local procedure DifferentAddresses() Values: List of [Text]
    begin
        Values.Add('https://hooks.example.invalid:8443/maventa/In?code=Q%2F1');
        Values.Add('http://hooks.example.invalid/maventa/In?code=Q%2F1');
        Values.Add('https://hooks.example.invalid/maventa/in?code=Q%2F1');
        Values.Add('https://hooks.example.invalid/maventa/In?code=q%2F1');
        Values.Add('https://hooks.example.invalid/maventa/In');
        Values.Add('https://hooks2.example.invalid/maventa/In?code=Q%2F1');
        Values.Add('not an address');
    end;

    local procedure OtherEvents() Values: List of [Text]
    begin
        Values.Add('');
        Values.Add('DOCUMENTS.*.FAILED');
        Values.Add(ReceivedTok + '|DOCUMENTS.*.FAILED');
        Values.Add('documents.*.received');
    end;

    local procedure FailedStatuses() Values: List of [Integer]
    begin
        // 0 is a request without an answer.
        Values.Add(0);
        Values.Add(302);
        Values.Add(400);
        Values.Add(403);
        Values.Add(404);
        Values.Add(409);
        Values.Add(429);
        Values.Add(500);
    end;

    local procedure UnclearStatuses() Values: List of [Integer]
    begin
        Values.Add(0);
        Values.Add(200);
        Values.Add(302);
        Values.Add(429);
        Values.Add(500);
        Values.Add(503);
    end;

    local procedure RightsStatuses() Values: List of [Integer]
    begin
        Values.Add(401);
        Values.Add(403);
    end;

    local procedure EchoStatuses() Values: List of [Integer]
    begin
        Values.Add(400);
        Values.Add(403);
        Values.Add(422);
    end;

    local procedure UnusableCreatedBodies() Values: List of [Text]
    begin
        Values.Add('{}');
        Values.Add('not json');
        Values.Add('{"id":"not-an-id"}');
        Values.Add('{"id":"' + OldIdTok + '"}');
    end;

    local procedure UnreadableLists() Values: List of [Text]
    begin
        Values.Add('{"unexpected":true}');
        Values.Add('not json');
        Values.Add('["text"]');
        Values.Add('[{"id":"not-an-id","destination_type":"WEBHOOK","destination":"' + AddressTok + '","events":[]}]');
        Values.Add('[{"id":"' + OldIdTok + '","destination_type":"WEBHOOK","destination":"' + AddressTok + '"}]');
    end;

    local procedure EchoBodies() Values: List of [Text]
    begin
        Values.Add('{"code":"' + PasswordTok + '","message":"https://bifrost:' + PasswordTok + '@hooks.example.invalid"}');
        Values.Add('{"code":"Xtest-PASS","error":"Xtest-PASS","details":["' + PasswordTok + '"]}');
        Values.Add('https://bifrost:' + PasswordTok + '@hooks.example.invalid');
        Values.Add('"' + PasswordTok + '"');
    end;

    local procedure RolesWithout() Values: List of [Code[20]]
    begin
        Values.Add('BIFROST MAVRead ori');
        Values.Add('BIFROST Read ori');
    end;

    local procedure RolesWith() Values: List of [Code[20]]
    begin
        Values.Add('MAV Admin ori');
        Values.Add('BIFROST Full ori');
    end;

    /// <summary>Answers every request instead of the network and keeps the list like Maventa does.</summary>
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa HTTP ori", OnBeforeSendRequest, '', false, false)]
    local procedure AnswerRequest(Method: Text; Url: Text; PublicBodyPart: Text; HasToken: Boolean; var Sent: Boolean; var StatusCode: Integer; var Body: Text; var RetryAfter: Text; var Handled: Boolean)
    var
        Written: Boolean;
    begin
        Handled := true;
        Sent := true;
        RetryAfter := '0';
        PublicParts.Add(PublicBodyPart);
        PublicParts.Add(Url);
        if Url.EndsWith('/oauth2/token') then begin
            TokenCalls += 1;
            TokenScope := PublicBodyPart;
            StatusCode := TokenStatus;
            Body := TokenTok;
            if TokenStatus <> 200 then
                Body := TokenErrorBody;
            exit;
        end;
        Assert.IsTrue(HasToken, 'Every call has a token.');
        Assert.IsTrue(Url.StartsWith('https://ax-stage.maventa.com/v1/company/notifications'), 'Company level only.');
        case Method of
            'GET':
                begin
                    Written := Sequence.Contains('POST') or Sequence.Contains('DELETE ' + OldIdTok);
                    Sequence.Add('GET');
                    StatusCode := ListStatus;
                    if Written and (LaterListStatus <> 200) then
                        StatusCode := LaterListStatus;
                    StoredRows.WriteTo(Body);
                    if ListBody <> '' then
                        Body := ListBody;
                end;
            'POST':
                begin
                    Assert.IsTrue(Url.EndsWith('/v1/company/notifications'), 'Path of the POST.');
                    Assert.AreEqual('grant_type=client_credentials&scope=company:read+company:write', TokenScope, 'Write access.');
                    Sequence.Add('POST');
                    StatusCode := PostStatus;
                    Body := PostBody;
                    Sent := not PostFails;
                    if (PostStatus = 201) and not KeepNewRowHidden then
                        AddRow(NewIdTok, 'WEBHOOK', DialogAddress.Replace('https://', 'https://bifrost:' + PasswordTok + '@'), ReceivedTok);
                end;
            else begin
                Sequence.Add(Method + ' ' + Url.Substring(StrLen('https://ax-stage.maventa.com/v1/company/notifications/') + 1));
                StatusCode := DeleteStatus;
                Body := '';
                Sent := not DeleteFails;
                if DeleteStatus = 204 then
                    RemoveRow(OldIdTok);
            end;
        end;
        if StatusCode >= 400 then
            Body := ErrorBody;
        if not Sent then
            StatusCode := 0;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa HTTP ori", OnTransportFailure, '', false, false)]
    local procedure AnswerTransportFailure(TimeoutMs: Integer; ElapsedMs: BigInteger; var HttpAllowed: Boolean; var Handled: Boolean)
    begin
        HttpAllowed := not HttpBlocked;
        Handled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa Webhook Mgt ori", OnAfterBuildBody, '', false, false)]
    local procedure KeepBodyHash(Content: HttpContent)
    var
        Body: SecretText;
    begin
        Content.ReadAs(Body);
        BodyHashes.Add(Hash(Body));
    end;

    /// <summary>Enters the address and the password and answers OK or Cancel.</summary>
    [ModalPageHandler]
    procedure FillDialog(var Dialog: TestPage "Maventa Webhook Register ori")
    begin
        Dialog.WebhookAddress.SetValue(DialogAddress);
        Dialog.WebhookPassword.SetValue(DialogPassword);
        Assert.AreNotEqual(DialogPassword, Dialog.WebhookPassword.Value(), 'The password leaves the field at once.');
        if DialogCancel then
            Dialog.Cancel().Invoke()
        else
            Dialog.OK().Invoke();
    end;

    /// <summary>Enters every wrong address.</summary>
    [ModalPageHandler]
    procedure RefuseAddresses(var Dialog: TestPage "Maventa Webhook Register ori")
    var
        Address: Text;
    begin
        foreach Address in InvalidAddresses() do begin
            asserterror Dialog.WebhookAddress.SetValue(Address);
            Refusals.Add(GetLastErrorText());
        end;
        Dialog.Cancel().Invoke();
    end;

    /// <summary>Enters every wrong password after a good one, and then tries OK.</summary>
    [ModalPageHandler]
    procedure RefusePasswords(var Dialog: TestPage "Maventa Webhook Register ori")
    var
        Password: Text;
    begin
        Dialog.WebhookAddress.SetValue(AddressTok);
        Dialog.WebhookPassword.SetValue(PasswordTok);
        foreach Password in InvalidPasswords() do begin
            asserterror Dialog.WebhookPassword.SetValue(Password);
            Refusals.Add(GetLastErrorText());
        end;
        // This refusal ends the handler; the test reads it.
        Dialog.OK().Invoke();
    end;

    /// <summary>Reads the captions of the dialog.</summary>
    [ModalPageHandler]
    procedure CheckDialogCaptions(var Dialog: TestPage "Maventa Webhook Register ori")
    begin
        Assert.AreEqual(InLanguage('Address', 'Vefslóð'), Dialog.WebhookAddress.Caption(), 'Address.');
        Assert.AreEqual(InLanguage('Password', 'Lykilorð'), Dialog.WebhookPassword.Caption(), 'Password.');
        Dialog.Cancel().Invoke();
    end;

    /// <summary>A person answers the confirmation.</summary>
    [ConfirmHandler]
    procedure AnswerQuestion(Question: Text[1024]; var Reply: Boolean)
    begin
        Questions.Add(Question);
        Reply := ConfirmAnswer;
    end;

    /// <summary>Keeps the shown message.</summary>
    [MessageHandler]
    procedure SeeMessage(Message: Text[1024])
    begin
        Messages.Add(Message);
    end;
}
