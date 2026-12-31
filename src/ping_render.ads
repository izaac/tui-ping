--  Ping_Render: draws the tui-ping screen into a terminal frame. Split out
--  of the main procedure so snapshots and tests can render the same frame
--  headless through Tui.Testing.

with Ping_Stats;
with Tui.Terminal;

package Ping_Render is

   procedure Render
     (F       : in out Tui.Terminal.Frame;
      Target  : String;
      Summary : Ping_Stats.Stats;
      Hist    : Ping_Stats.History);

end Ping_Render;
