package Fuzz_Support is

   Max_Input : constant := 65_536;

   --  Read all of standard input up to Data'Length bytes.
   procedure Read_All (Data : out String; Len : out Natural);

   --  Report an invariant violation to stderr and abort so AFL saves it
   --  as a crash.
   procedure Fail (Msg : String) with No_Return;

end Fuzz_Support;
