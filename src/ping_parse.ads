--  Ping_Parse: pure parser for the ping output lines this app consumes.
--  No IO, no dependencies beyond the standard library, so it can be tested
--  headless. Handles macOS and Linux reply lines and timeout lines; any
--  other text is reported as not found.

package Ping_Parse is

   pragma SPARK_Mode (On);

   type Sample is record
      Seq     : Natural := 0;
      Time_Ms : Float := 0.0;
      Lost    : Boolean := False;
   end record;

   --  Parses one line S. Found is set True when S matched either a reply
   --  line (Lost is False, Time_Ms is the round-trip time) or a timeout
   --  line (Lost is True, Time_Ms is 0.0). When Found is False the caller
   --  gets the default Sample and should ignore the line. SPARK forbids out
   --  parameters on functions, so the proved core and contract live on
   --  Ping_Parse_Core.Parse_Line_Core and this wrapper keeps the old API.
   function Parse_Line (S : String; Found : out Boolean) return Sample with
     Pre => S'Last <= 1_000_000,
     Post =>
       (if Found then
          (if Parse_Line'Result.Lost then
             Parse_Line'Result.Time_Ms = 0.0
           else
             Parse_Line'Result.Time_Ms >= 0.0)
        else
          Parse_Line'Result = (Seq => 0, Time_Ms => 0.0, Lost => False)),
     SPARK_Mode => Off;

end Ping_Parse;
