--  Ping_Capture: GNAT.Expect output filter plus a small line buffer.
--  The filter runs inside GNAT.Expect.Expect on the calling thread; the main
--  loop drains complete lines between draws.

with GNAT.Expect;
with System;

package Ping_Capture is

   --  Appends raw bytes from the child pipe to the internal line buffer.
   procedure Output_Filter
     (Descriptor : GNAT.Expect.Process_Descriptor'Class;
      Str        : String;
      User_Data  : System.Address := System.Null_Address);

   --  Removes the next complete line from the buffer, without CR and LF,
   --  and stores it in Line. Returns False when no complete line is ready.
   --  Removes the next complete line from the buffer, without CR and LF,
   --  and stores it in Line. Returns False when no complete line is ready.
   --  A line longer than Line is truncated and its remainder is discarded
   --  through the next LF, so no residual becomes the following line.
   function Pop_Line
     (Line : out String;
      Last : out Natural) return Boolean;

end Ping_Capture;
