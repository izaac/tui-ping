with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;

package body Capture_Filter is
   Data : Unbounded_String;

   procedure Filter
     (Descriptor : GNAT.Expect.Process_Descriptor'Class;
      Str        : String;
      User_Data  : System.Address := System.Null_Address)
   is
      pragma Unreferenced (Descriptor, User_Data);
   begin
      Append (Data, Str);
   end Filter;

   function Captured return String is
   begin
      return To_String (Data);
   end Captured;

   procedure Reset is
   begin
      Data := Null_Unbounded_String;
   end Reset;
end Capture_Filter;
