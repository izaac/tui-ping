with Ada.Characters.Latin_1;
with Ada.Strings.Unbounded;
with Fuzz_Support;
with Ping_CLI;

procedure Fuzz_Ping_CLI is
   package Latin_1 renames Ada.Characters.Latin_1;
   package Strings renames Ada.Strings.Unbounded;

   Max_Args  : constant := 32;
   Max_Token : constant := 128;

   Data : String (1 .. Fuzz_Support.Max_Input) := [others => ' '];
   Len  : Natural;

   Args  : Ping_CLI.String_List (1 .. Max_Args) :=
     [others => Strings.Null_Unbounded_String];
   Count : Natural := 0;
   Cur   : String (1 .. Max_Token) := [others => ' '];
   Cur_Len : Natural := 0;
   Last_Sep : Boolean := False;

   procedure Flush;

   procedure Flush is
   begin
      if Count < Max_Args then
         Count := Count + 1;
         Args (Count) :=
           Strings.To_Unbounded_String (Cur (1 .. Cur_Len));
      end if;
      Cur_Len := 0;
   end Flush;

   I : Natural := 1;
begin
   Fuzz_Support.Read_All (Data, Len);
   while I <= Len and then Count < Max_Args loop
      declare
         B : constant Character := Data (I);
         Sep : constant Boolean :=
           B = Latin_1.LF or else B = ASCII.NUL;
      begin
         if Sep then
            Flush;
            Last_Sep := True;
         elsif B = Latin_1.CR
           and then I < Len
           and then Data (I + 1) = Latin_1.LF
         then
            null;
         else
            if Cur_Len < Max_Token then
               Cur_Len := Cur_Len + 1;
               Cur (Cur_Len) := B;
            end if;
            Last_Sep := False;
         end if;
      end;
      I := I + 1;
   end loop;
   if Count < Max_Args and then Len > 0 and then not Last_Sep then
      Flush;
   end if;

   declare
      R : constant Ping_CLI.Parse_Result :=
        Ping_CLI.Parse (Args (1 .. Count));
   begin
      case R.Action is
         when Ping_CLI.Bad_Args =>
            if Strings.To_String (R.Message) = "" then
               Fuzz_Support.Fail ("Bad_Args with empty message");
            end if;
            if Strings.To_String (R.Target) /= "" then
               Fuzz_Support.Fail ("Bad_Args with non-empty target");
            end if;
         when Ping_CLI.Run =>
            if Strings.To_String (R.Message) /= "" then
               Fuzz_Support.Fail ("Run with non-empty message");
            end if;
         when Ping_CLI.Show_Help | Ping_CLI.Show_Version =>
            null;
      end case;
   end;

   if Ping_CLI.Version_Text /= "tui-ping " & Ping_CLI.Version then
      Fuzz_Support.Fail ("Version_Text mismatch");
   end if;
   if Ping_CLI.Help_Text = "" then
      Fuzz_Support.Fail ("empty Help_Text");
   end if;
exception
   when others =>
      Fuzz_Support.Fail ("unexpected exception in ping CLI harness");
end Fuzz_Ping_CLI;
