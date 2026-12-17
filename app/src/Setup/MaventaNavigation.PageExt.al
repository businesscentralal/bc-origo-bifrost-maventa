namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>
/// The one Bifrost Maventa navigation action on the Bifrost page: it opens Maventa Setup. Setup notifications stay with Foundation.
/// </summary>
pageextension 10075945 "Maventa Navigation ori" extends "Bifrost ori"
{
    actions
    {
        addlast(NavSetup)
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
    }
}
