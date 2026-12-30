package body Ping_Capture is

   --  Drain runs every 100 ms, so a few ping lines fit comfortably; the
   --  bound only guards against a runaway child.
   Buffer_Size : constant := 16_384;
   Buffer      : String (1 .. Buffer_Size);
   Length      : Natural := 0;
   Discarding  : Boolean := False;

   procedure Output_Filter
     (Descriptor : GNAT.Expect.Process_Descriptor'Class;
      Str        : String;
      User_Data  : System.Address := System.Null_Address)
   is
      pragma Unreferenced (Descriptor, User_Data);
   begin
      for C of Str loop
         if Discarding then
            if C = ASCII.LF then
               Discarding := False;
            end if;
         elsif Length < Buffer_Size then
            Length := Length + 1;
            Buffer (Length) := C;
         else
            --  The line outgrew the internal buffer. Drop its partial
            --  contents and everything through the next LF so it cannot
            --  masquerade as a complete line.
            Length := 0;
            if C /= ASCII.LF then
               Discarding := True;
            end if;
         end if;
      end loop;
   end Output_Filter;

   function Pop_Line
     (Line : out String;
      Last : out Natural) return Boolean
   is
      LF : Natural := 0;
   begin
      Last := 0;
      for I in 1 .. Length loop
         if Buffer (I) = ASCII.LF then
            LF := I;
            exit;
         end if;
      end loop;
      if LF = 0 then
         return False;
      end if;

      declare
         End_Index : Natural := LF - 1;
      begin
         if End_Index >= 1 and then Buffer (End_Index) = ASCII.CR then
            End_Index := End_Index - 1;
         end if;
         --  Copy at most Line'Length characters. Anything past that is the
         --  remainder of the same over-long line and is dropped together
         --  with the LF below, never left for the next Pop_Line call.
         for I in 1 .. End_Index loop
            exit when Last = Line'Length;
            Last := Last + 1;
            Line (Line'First + Last - 1) := Buffer (I);
         end loop;
      end;

      if LF < Length then
         Buffer (1 .. Length - LF) := Buffer (LF + 1 .. Length);
      end if;
      Length := Length - LF;
      return True;
   end Pop_Line;

end Ping_Capture;
