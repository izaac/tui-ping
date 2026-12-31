--  Ping_Render: draws the tui-ping screen into a terminal frame. Split out
--  of the main procedure so snapshots and tests can render the same frame
--  headless through Tui.Testing.

with Ada.Calendar;
with Ping_Stats;
with Tui.Terminal;

package Ping_Render is

   --  Frames smaller than 40 columns by 12 rows render only the target on
   --  row 0 (when at least one cell is available), with no graph frame or
   --  stats. Otherwise row 0 carries target and stats, rows 1 .. H-3 hold
   --  the graph with a y-axis gutter, row H-2 the x-axis edge, and row H-1
   --  three HH:MM:SS time labels.
   --  Window_Seconds sets the x-axis span and number of shown ages.
   --  Y_Max > 0 fixes the top of the y axis in ms; otherwise it is the
   --  window maximum (at least 1.0). Y_Min is clamped into [0, top).
   procedure Render
     (F              : in out Tui.Terminal.Frame;
      Target         : String;
      Summary        : Ping_Stats.Stats;
      Hist           : Ping_Stats.History;
      Now            : Ada.Calendar.Time;
      Window_Seconds : Positive := 30;
      Y_Min          : Float := 0.0;
      Y_Max          : Float := 0.0);

end Ping_Render;
