with Ada.Characters.Latin_1;
with Fuzz_Support;
with Ping_Parse;

procedure Fuzz_Ping_Parse is
   package Latin_1 renames Ada.Characters.Latin_1;

   Data       : String (1 .. Fuzz_Support.Max_Input) := [others => ' '];
   Len        : Natural;
   Max_Line   : constant := 4_096;

   procedure Check_Line (Line : String);
   procedure Check_Slice (First, Last : Natural);

   procedure Check_Line (Line : String) is
      Found  : Boolean;
      Sample : Ping_Parse.Sample;
   begin
      Sample := Ping_Parse.Parse_Line (Line, Found);
      if Found then
         if Sample.Lost then
            if Sample.Time_Ms /= 0.0 then
               Fuzz_Support.Fail ("lost line has nonzero time");
            end if;
         elsif Sample.Time_Ms < 0.0 then
            Fuzz_Support.Fail ("reply line has negative time");
         end if;
      else
         if Sample.Seq /= 0
           or else Sample.Time_Ms /= 0.0
           or else Sample.Lost
         then
            Fuzz_Support.Fail ("not found sample is not default");
         end if;
      end if;
   end Check_Line;

   procedure Check_Slice (First, Last : Natural) is
   begin
      if First > Last then
         Check_Line ("");
      else
         declare
            Line : constant String := Data (First .. Last);
         begin
            if Line'Length > Max_Line then
               Check_Line
                 (Line (Line'First .. Line'First + Max_Line - 1));
               Check_Line
                 (Line (Line'Last - Max_Line + 1 .. Line'Last));
            else
               Check_Line (Line);
            end if;
         end;
      end if;
   end Check_Slice;

   Start : Natural := 1;
begin
   Fuzz_Support.Read_All (Data, Len);
   if Len = 0 then
      Check_Line ("");
   end if;
   for I in 1 .. Len loop
      if Data (I) = Latin_1.LF then
         declare
            Last : Natural := I - 1;
         begin
            if Last >= Start and then Data (Last) = Latin_1.CR then
               Last := Last - 1;
            end if;
            Check_Slice (Start, Last);
         end;
         Start := I + 1;
      end if;
   end loop;
   if Start <= Len then
      Check_Slice (Start, Len);
   end if;
exception
   when others =>
      Fuzz_Support.Fail ("unexpected exception in parse harness");
end Fuzz_Ping_Parse;
