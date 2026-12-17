namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>
/// The one Bifrost Maventa navigation action on the Bifrost page (after Bifrost Setup, also shown in its Apps action group): it opens Maventa Setup. Setup notifications stay with Foundation.
/// </summary>
pageextension 10075945 "Maventa Navigation ori" extends "Bifrost ori"
{
    actions
    {
        addafter(BifrostSetup)
        {
            action(MaventaSetup)
            {
                ApplicationArea = All;
                Caption = 'Maventa Setup', Comment = 'is-IS=Uppsetning Maventa';
                ToolTip = 'Set up the Maventa connections of this company.', Comment = 'is-IS=Settu upp Maventa-tengingar þessa fyrirtækis.';
                Image = Setup;
                RunObject = page "Maventa Setup ori";
            }
        }
        addlast(Category_Apps)
        {
            actionref(MaventaSetup_Promoted; MaventaSetup) { }
        }
    }
}
