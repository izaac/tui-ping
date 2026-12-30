with GNAT.Expect;
with System;

package Capture_Filter is
   procedure Filter
     (Descriptor : GNAT.Expect.Process_Descriptor'Class;
      Str        : String;
      User_Data  : System.Address := System.Null_Address);
   function Captured return String;
   procedure Reset;
end Capture_Filter;
