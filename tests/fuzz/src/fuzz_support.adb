with Ada.Text_IO;
with GNAT.OS_Lib;

package body Fuzz_Support is

   procedure Abort_Process
     with Import, Convention => C, External_Name => "abort", No_Return;

   procedure Read_All (Data : out String; Len : out Natural) is
      Chunk : String (1 .. 8_192);
      N     : Integer;
      Space : Natural;
   begin
      Len := 0;
      loop
         exit when Len = Data'Length;
         N := GNAT.OS_Lib.Read
           (GNAT.OS_Lib.Standin, Chunk'Address, Chunk'Length);
         exit when N <= 0;
         Space := Data'Length - Len;
         declare
            Take : constant Natural :=
              Natural'Min (Natural (N), Space);
         begin
            Data (Data'First + Len .. Data'First + Len + Take - 1)
              := Chunk (1 .. Take);
            Len := Len + Take;
         end;
      end loop;
   end Read_All;

   procedure Fail (Msg : String) is
   begin
      Ada.Text_IO.Put_Line
        (Ada.Text_IO.Standard_Error, "FUZZ FAIL: " & Msg);
      Ada.Text_IO.Flush (Ada.Text_IO.Standard_Error);
      Abort_Process;
   end Fail;

end Fuzz_Support;
