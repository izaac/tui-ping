--  Ping_Parse: pure parser for the ping output lines this app consumes.
--  No IO, no dependencies beyond the standard library, so it can be tested
--  headless. Handles macOS and Linux reply lines and timeout lines; any
--  other text is reported as not found.

package Ping_Parse is

   type Sample is record
      Seq     : Natural := 0;
      Time_Ms : Float := 0.0;
      Lost    : Boolean := False;
   end record;

   --  Parses one line S. Found is set True when S matched either a reply
   --  line (Lost is False, Time_Ms is the round-trip time) or a timeout
   --  line (Lost is True, Time_Ms is 0.0). When Found is False the caller
   --  gets the default Sample and should ignore the line.
   function Parse_Line (S : String; Found : out Boolean) return Sample with
     Post =>
       (if Found then
          (if Parse_Line'Result.Lost then
             Parse_Line'Result.Time_Ms = 0.0
           else
             Parse_Line'Result.Time_Ms >= 0.0)
        else
          Parse_Line'Result = (Seq => 0, Time_Ms => 0.0, Lost => False));

end Ping_Parse;
