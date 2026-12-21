namespace Origo.Bifrost.Maventa;

using Microsoft.Utilities;

/// <summary>
/// Billed Maventa transaction counts of one month for a partner connection. The page reads through Maventa Billing Mgt ori,
/// the same code as Maventa.BillingCounts.Get, and holds the answer in a temporary buffer only. Counts only; no prices.
/// </summary>
page 10075967 "Maventa Billing Counts ori"
{
    Caption = 'Maventa Billing Counts', Comment = 'is-IS=Maventa-reikningsfjöldi';
    PageType = Worksheet;
    SourceTable = "Name/Value Buffer";
    SourceTableTemporary = true;
    UsageCategory = Lists;
    ApplicationArea = All;
    Extensible = false;
    Editable = true;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;

    layout
    {
        area(Content)
        {
            group(Request)
            {
                Caption = 'Request', Comment = 'is-IS=Beiðni';
                field(PartnerCodeField; PartnerCode)
                {
                    Caption = 'Partner Code', Comment = 'is-IS=Kóði samstarfsaðila';
                    ToolTip = 'Specifies the partner connection to read the billing counts of.', Comment = 'is-IS=Tilgreinir samstarfstenginguna sem lesa á reikningsfjölda fyrir.';
                    Editable = true;
                    TableRelation = "Maventa Partner Setup ori";
                }
                field(YearField; Year)
                {
                    Caption = 'Year', Comment = 'is-IS=Ár';
                    ToolTip = 'Specifies the calendar year of the month to read.', Comment = 'is-IS=Tilgreinir almanaksár mánaðarins sem lesa á.';
                    Editable = true;
                    BlankZero = true;
                }
                field(MonthField; Month)
                {
                    Caption = 'Month', Comment = 'is-IS=Mánuður';
                    ToolTip = 'Specifies the calendar month (1 to 12) to read.', Comment = 'is-IS=Tilgreinir almanaksmánuðinn (1 til 12) sem lesa á.';
                    Editable = true;
                    BlankZero = true;
                }
            }
            group(Completeness)
            {
                Caption = 'Completeness', Comment = 'is-IS=Fullgerð gögn';
                group(StaleGroup)
                {
                    ShowCaption = false;
                    Visible = StaleVisible;
                    field(StaleNotice; StaleNoticeText)
                    {
                        ShowCaption = false;
                        Editable = false;
                        MultiLine = true;
                        Style = Unfavorable;
                        ToolTip = 'Specifies that the latest complete month at Maventa is older than the previous month.', Comment = 'is-IS=Tilgreinir að síðasti fullgerði mánuður hjá Maventa er eldri en síðasti mánuður.';
                    }
                }
                field(LatestCompleteMonthField; LatestCompleteMonth)
                {
                    Caption = 'Latest Complete Month', Comment = 'is-IS=Síðasti fullgerði mánuður';
                    ToolTip = 'Specifies the latest month for which Maventa reports complete data (YYYY-MM).', Comment = 'is-IS=Tilgreinir síðasta mánuð sem Maventa skilar fullgerðum gögnum fyrir (ÁÁÁÁ-MM).';
                    Editable = false;
                }
                field(ProvisionalField; Provisional)
                {
                    Caption = 'Provisional', Comment = 'is-IS=Til bráðabirgða';
                    ToolTip = 'Specifies that the month is newer than the latest complete month. An empty answer is then no proof of zero charges.', Comment = 'is-IS=Tilgreinir að mánuðurinn er nýrri en síðasti fullgerði mánuður. Tómt svar sannar þá ekki að engin gjöld séu.';
                    Editable = false;
                }
                field(UnlinkedCountField; UnlinkedCount)
                {
                    Caption = 'Unlinked Count', Comment = 'is-IS=Ótengdur fjöldi';
                    ToolTip = 'Specifies the sum of the counts of rows that have no company link for this partner. No names are shown.', Comment = 'is-IS=Tilgreinir summu fjölda lína sem hafa enga fyrirtækjatengingu fyrir þennan samstarfsaðila. Engin nöfn eru sýnd.';
                    Editable = false;
                }
            }
            repeater(Transactions)
            {
                Caption = 'Transactions', Comment = 'is-IS=Færslur';
                field(TypeField; Rec.Name)
                {
                    Caption = 'Type', Comment = 'is-IS=Tegund';
                    Editable = false;
                    ToolTip = 'Specifies the type of the billed action.', Comment = 'is-IS=Tilgreinir tegund gjaldfærðu aðgerðarinnar.';
                }
                field(CountField; Rec.Value)
                {
                    Caption = 'Count', Comment = 'is-IS=Fjöldi';
                    Editable = false;
                    ToolTip = 'Specifies how many times the action was billed in the month.', Comment = 'is-IS=Tilgreinir hversu oft aðgerðin var gjaldfærð í mánuðinum.';
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(ReadCounts)
            {
                Caption = 'Read Counts', Comment = 'is-IS=Lesa fjölda';
                ToolTip = 'Reads the billed counts of the month from Maventa. Nothing is changed at Maventa.', Comment = 'is-IS=Les gjaldfærðan fjölda mánaðarins frá Maventa. Engu er breytt hjá Maventa.';
                Image = Refresh;
                Promoted = true;
                PromotedCategory = Process;
                PromotedOnly = true;

                trigger OnAction()
                begin
                    ReadFromMaventa();
                end;
            }
        }
    }

    var
        PartnerCode: Code[20];
        Year: Integer;
        Month: Integer;
        LatestCompleteMonth: Text[7];
        Provisional: Boolean;
        UnlinkedCount: Integer;
        StaleVisible: Boolean;
        StaleNoticeText: Text;
        StaleNoticeLbl: Label 'The latest complete month at Maventa is older than the previous month. Treat the numbers as incomplete.', Comment = 'is-IS=Síðasti fullgerði mánuður hjá Maventa er eldri en síðasti mánuður. Líttu á tölurnar sem ófullgerðar.';
        NoCapabilityErr: Label 'You need the permission set MAV PtnrRead ori to read Maventa billing counts.', Comment = 'is-IS=Þú þarft heimildasafnið MAV PtnrRead ori til að lesa Maventa-reikningsfjölda.';

    trigger OnOpenPage()
    var
        CompanyLink: Record "Maventa Company Link ori";
        Billing: Codeunit "Maventa Billing Mgt ori";
        UtcDay: Date;
    begin
        if not CompanyLink.ReadPermission() then
            Error(NoCapabilityErr);
        UtcDay := Billing.UtcToday();
        Year := Date2DMY(UtcDay, 3);
        Month := Date2DMY(UtcDay, 2);
    end;

    local procedure ReadFromMaventa()
    var
        Billing: Codeunit "Maventa Billing Mgt ori";
        RequestBody: JsonObject;
        Result: JsonObject;
        Item: JsonToken;
        Entry: JsonObject;
        Value: JsonToken;
        Stale: Boolean;
        Index: Integer;
    begin
        RequestBody.Add('partnerCode', PartnerCode);
        RequestBody.Add('year', Year);
        RequestBody.Add('month', Month);
        Billing.ValidateRequest(RequestBody, PartnerCode, Year, Month);
        Result := Billing.ReadCounts(PartnerCode, Year, Month, Stale);
        Rec.Reset();
        Rec.DeleteAll();
        Result.Get('transactions', Value);
        foreach Item in Value.AsArray() do begin
            Entry := Item.AsObject();
            Index += 1;
            Rec.Init();
            Rec.ID := Index;
            Entry.Get('type', Value);
            Rec.Name := CopyStr(Value.AsValue().AsText(), 1, MaxStrLen(Rec.Name));
            Entry.Get('count', Value);
            Rec.Value := CopyStr(Value.AsValue().AsText(), 1, MaxStrLen(Rec.Value));
            Rec.Insert();
        end;
        Result.Get('latestCompleteMonth', Value);
        LatestCompleteMonth := CopyStr(Value.AsValue().AsText(), 1, MaxStrLen(LatestCompleteMonth));
        Result.Get('provisional', Value);
        Provisional := Value.AsValue().AsBoolean();
        Result.Get('unlinkedCount', Value);
        UnlinkedCount := Value.AsValue().AsInteger();
        StaleVisible := Stale;
        if Stale then
            StaleNoticeText := StaleNoticeLbl
        else
            StaleNoticeText := '';
        if Rec.FindFirst() then;
        CurrPage.Update(false);
    end;
}
