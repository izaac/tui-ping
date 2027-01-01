with Ada.Characters.Latin_1;
with Fuzz_Support;
with Ping_Parse;
with Ping_Stats;

procedure Fuzz_Ping_Stats is
   package Latin_1 renames Ada.Characters.Latin_1;

   Max_Samples : constant := 256;
   Max_Line    : constant := 512;
   Max_Ms      : constant Float := Ping_Stats.Max_Sample_Ms;

   Data  : String (1 .. Fuzz_Support.Max_Input) := [others => ' '];
   Len   : Natural;
   Stats : Ping_Stats.Stats;
   Hist  : Ping_Stats.History;
   Fed   : Natural := 0;

   procedure Check_Window (Check_P95 : Boolean);
   procedure Observe (Raw : Ping_Parse.Sample);

   procedure Check_Window (Check_P95 : Boolean) is
      W_Max  : constant Float := Ping_Stats.Window_Max (Hist);
      Jit    : constant Float := Ping_Stats.Jitter (Hist);
   begin
      if Ping_Stats.Length (Hist) > Ping_Stats.Max_Window then
         Fuzz_Support.Fail ("history longer than max window");
      end if;
      if Ping_Stats.Received (Stats) /= Stats.Sent - Stats.Lost then
         Fuzz_Support.Fail ("received count mismatch");
      end if;
      if Stats.Lost > Stats.Sent or else Stats.Sent /= Fed then
         Fuzz_Support.Fail ("stats counters inconsistent");
      end if;
      if Stats.Min_Ms < 0.0 or else Stats.Min_Ms > Max_Ms
        or else Stats.Avg_Ms < 0.0 or else Stats.Avg_Ms > Max_Ms
        or else Stats.Max_Ms < 0.0 or else Stats.Max_Ms > Max_Ms
        or else Stats.Last_Ms < 0.0 or else Stats.Last_Ms > Max_Ms
      then
         Fuzz_Support.Fail ("stats latency out of range");
      end if;
      if W_Max < 0.0 or else W_Max > Max_Ms then
         Fuzz_Support.Fail ("window max out of range");
      end if;
      if Jit < 0.0 or else Jit > Max_Ms then
         Fuzz_Support.Fail ("jitter out of range");
      end if;
      if Check_P95 then
         declare
            P : constant Float := Ping_Stats.P95 (Hist);
         begin
            if P < 0.0 or else P > W_Max or else P > Max_Ms then
               Fuzz_Support.Fail ("P95 out of range");
            end if;
         end;
      end if;
   end Check_Window;

   procedure Observe (Raw : Ping_Parse.Sample) is
      X : Ping_Parse.Sample := Raw;
   begin
      if X.Lost then
         X.Time_Ms := 0.0;
      elsif X.Time_Ms < 0.0 then
         X.Time_Ms := 0.0;
      elsif X.Time_Ms > Max_Ms then
         X.Time_Ms := Max_Ms;
      end if;
      Ping_Stats.Add (Stats, X);
      Ping_Stats.Push (Hist, X);
      Fed := Fed + 1;
      Check_Window (Fed mod 16 = 0 or else Fed = Max_Samples);
   end Observe;

   Start : Natural := 1;
begin
   Fuzz_Support.Read_All (Data, Len);
   Check_Window (True);

   for I in 1 .. Len loop
      exit when Fed = Max_Samples;
      if Data (I) = Latin_1.LF then
         declare
            Last : Natural := I - 1;
            Found : Boolean;
            S : Ping_Parse.Sample;
         begin
            if Last >= Start and then Data (Last) = Latin_1.CR then
               Last := Last - 1;
            end if;
            if Last >= Start then
               declare
                  Line : constant String := Data (Start .. Last);
                  Stop : constant Natural :=
                    Natural'Min (Line'Last, Line'First + Max_Line - 1);
               begin
                  S := Ping_Parse.Parse_Line
                    (Line (Line'First .. Stop), Found);
               end;
            else
               S := (Seq => 0, Time_Ms => 0.0, Lost => False);
               Found := False;
            end if;
            if Found then
               Observe (S);
            end if;
         end;
         Start := I + 1;
      end if;
   end loop;

   if Fed < Max_Samples and then Start <= Len then
      declare
         Line : constant String := Data (Start .. Len);
         Stop : constant Natural :=
           Natural'Min (Line'Last, Line'First + Max_Line - 1);
         Found : Boolean;
         S : constant Ping_Parse.Sample :=
           Ping_Parse.Parse_Line (Line (Line'First .. Stop), Found);
      begin
         if Found then
            Observe (S);
         end if;
      end;
   end if;

   --  Derive samples from four-byte groups for the rest of the run.
   declare
      Idx : Natural := 1;
      U0, U1, U2, U3 : Natural;
      V : Natural;
      Scale : Float;
      T : Float;
      Lost : Boolean;
   begin
      while Fed < Max_Samples and then Idx + 3 <= Len loop
         U0 := Character'Pos (Data (Idx));
         U1 := Character'Pos (Data (Idx + 1));
         U2 := Character'Pos (Data (Idx + 2));
         U3 := Character'Pos (Data (Idx + 3));
         V := U1 * 256 + U2;
         Lost := U3 mod 5 = 0;
         case U3 mod 6 is
            when 0 =>
               Scale := 1.0;
            when 1 =>
               Scale := 0.001;
            when 2 =>
               Scale := 1.0E6;
            when 3 =>
               Scale := Max_Ms / 65_535.0;
            when 4 =>
               Scale := 0.0;
            when others =>
               Scale := 0.01;
         end case;
         T := Float (V) * Scale;
         if U3 mod 6 = 5 and then U2 = 1 then
            case U1 mod 3 is
               when 0 => T := 0.0;
               when 1 => T := Max_Ms;
               when others => T := Max_Ms / 2.0;
            end case;
         end if;
         if T > Max_Ms then
            T := Max_Ms;
         end if;
         if Lost then
            T := 0.0;
         end if;
         Observe
           ((Seq => U0, Time_Ms => T, Lost => Lost));
         Idx := Idx + 4;
      end loop;
   end;

   Check_Window (True);
exception
   when others =>
      Fuzz_Support.Fail ("unexpected exception in ping stats harness");
end Fuzz_Ping_Stats;
