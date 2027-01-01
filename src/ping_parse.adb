with Ping_Parse_Core;

package body Ping_Parse is

   pragma SPARK_Mode (Off);

   function Parse_Line (S : String; Found : out Boolean) return Sample is
      Result : constant Ping_Parse_Core.Parse_Result :=
        Ping_Parse_Core.Parse_Line_Core (S);
   begin
      Found := Result.Found;
      return Result.Value;
   end Parse_Line;

end Ping_Parse;
