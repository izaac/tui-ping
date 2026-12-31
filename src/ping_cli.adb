with Ada.Characters.Latin_1;

package body Ping_CLI is

   package Latin_1 renames Ada.Characters.Latin_1;

   use Ada.Strings.Unbounded;

   function Parse_Positive (S : String; Value : out Positive)
     return Boolean;
   function Parse_Ms (S : String; Value : out Float) return Boolean;
   function Parse_Interval (S : String; Value : out Float) return Boolean;

   function Parse_Positive (S : String; Value : out Positive) return Boolean
   is
      Acc : Natural := 0;
   begin
      Value := 1;
      if S'Length = 0 then
         return False;
      end if;
      for C of S loop
         if C not in '0' .. '9' then
            return False;
         end if;
         declare
            D : constant Natural :=
              Character'Pos (C) - Character'Pos ('0');
         begin
            if Acc > (Natural'Last - D) / 10 then
               return False;
            end if;
            Acc := Acc * 10 + D;
         end;
      end loop;
      if Acc = 0 then
         return False;
      end if;
      Value := Positive (Acc);
      return True;
   end Parse_Positive;

   function Parse_Ms (S : String; Value : out Float) return Boolean is
      Max_Value  : constant Long_Float := 1.0E12;
      Int_Part   : Long_Float := 0.0;
      Frac_Part  : Long_Float := 0.0;
      Scale      : Long_Float := 0.1;
      Seen_Dot   : Boolean := False;
      Seen_Digit : Boolean := False;
   begin
      Value := 0.0;
      if S'Length = 0 then
         return False;
      end if;
      for C of S loop
         if C = '.' then
            if Seen_Dot then
               return False;
            end if;
            Seen_Dot := True;
         elsif C in '0' .. '9' then
            Seen_Digit := True;
            declare
               D : constant Long_Float :=
                 Long_Float (Character'Pos (C) - Character'Pos ('0'));
            begin
               if not Seen_Dot then
                  Int_Part := Int_Part * 10.0 + D;
                  if Int_Part > Max_Value then
                     return False;
                  end if;
               else
                  Frac_Part := Frac_Part + D * Scale;
                  Scale := Scale * 0.1;
               end if;
            end;
         else
            return False;
         end if;
      end loop;
      if not Seen_Digit then
         return False;
      end if;
      declare
         Total : constant Long_Float := Int_Part + Frac_Part;
      begin
         if Total > Max_Value then
            return False;
         end if;
         Value := Float (Total);
      end;
      return True;
   end Parse_Ms;

   function Parse_Interval (S : String; Value : out Float) return Boolean is
      Total : Long_Float;
   begin
      if not Parse_Ms (S, Value) then
         return False;
      end if;
      Total := Long_Float (Value);
      if Total <= 0.0 or else Total > 60.0 then
         return False;
      end if;
      return True;
   end Parse_Interval;

   function Parse (Args : String_List) return Parse_Result is
      Result    : Parse_Result;
      End_Opts  : Boolean := False;
      Has_Host  : Boolean := False;
      Has_Y_Min : Boolean := False;
      Has_Y_Max : Boolean := False;
      Host      : Unbounded_String := Null_Unbounded_String;

      function Bad (Msg : String) return Parse_Result is
        ((Action  => Bad_Args,
          Target  => Null_Unbounded_String,
          Message => To_Unbounded_String (Msg),
          others  => <>));

      I : Natural := Args'First;
   begin
      while I <= Args'Last loop
         declare
            Arg : constant String := To_String (Args (I));
         begin
            if not End_Opts and then Arg = "--" then
               End_Opts := True;
               I := I + 1;
            elsif not End_Opts and then (Arg = "-h" or else Arg = "--help")
            then
               return
                 (Action  => Show_Help,
                  Target  => Null_Unbounded_String,
                  Message => Null_Unbounded_String,
                  others  => <>);
            elsif not End_Opts
              and then (Arg = "-v"
                        or else Arg = "-V"
                        or else Arg = "--version")
            then
               return
                 (Action  => Show_Version,
                  Target  => Null_Unbounded_String,
                  Message => Null_Unbounded_String,
                  others  => <>);
            elsif not End_Opts and then Arg = "-0" then
               Result.Y_Min := 0.0;
               Has_Y_Min := True;
               I := I + 1;
            elsif not End_Opts
              and then (Arg = "-b" or else Arg = "--buffer")
            then
               if I = Args'Last then
                  return Bad ("option requires an argument: " & Arg);
               end if;
               I := I + 1;
               declare
                  Raw  : constant String := To_String (Args (I));
                  Secs : Positive;
               begin
                  if not Parse_Positive (Raw, Secs) then
                     return Bad ("invalid buffer value: " & Raw);
                  end if;
                  Result.Window_Seconds := Secs;
               end;
               I := I + 1;
            elsif not End_Opts
              and then Arg'Length > 2
              and then Arg (Arg'First .. Arg'First + 1) = "-b"
            then
               declare
                  Raw  : constant String :=
                    Arg (Arg'First + 2 .. Arg'Last);
                  Secs : Positive;
               begin
                  if not Parse_Positive (Raw, Secs) then
                     return Bad ("invalid buffer value: " & Raw);
                  end if;
                  Result.Window_Seconds := Secs;
               end;
               I := I + 1;
            elsif not End_Opts
              and then Arg'Length >= 9
              and then Arg (Arg'First .. Arg'First + 8) = "--buffer="
            then
               declare
                  Raw  : constant String :=
                    (if Arg'Length > 9
                     then Arg (Arg'First + 9 .. Arg'Last)
                     else "");
                  Secs : Positive;
               begin
                  if not Parse_Positive (Raw, Secs) then
                     return Bad ("invalid buffer value: " & Raw);
                  end if;
                  Result.Window_Seconds := Secs;
               end;
               I := I + 1;
            elsif not End_Opts
              and then (Arg = "-n" or else Arg = "--watch-interval")
            then
               if I = Args'Last then
                  return Bad ("option requires an argument: " & Arg);
               end if;
               I := I + 1;
               declare
                  Raw : constant String := To_String (Args (I));
                  Val : Float;
               begin
                  if not Parse_Interval (Raw, Val) then
                     return Bad ("invalid watch interval: " & Raw);
                  end if;
                  Result.Interval_Seconds := Val;
               end;
               I := I + 1;
            elsif not End_Opts
              and then Arg'Length > 2
              and then Arg (Arg'First .. Arg'First + 1) = "-n"
            then
               declare
                  Raw : constant String :=
                    Arg (Arg'First + 2 .. Arg'Last);
                  Val : Float;
               begin
                  if not Parse_Interval (Raw, Val) then
                     return Bad ("invalid watch interval: " & Raw);
                  end if;
                  Result.Interval_Seconds := Val;
               end;
               I := I + 1;
            elsif not End_Opts
              and then Arg'Length >= 17
              and then Arg (Arg'First .. Arg'First + 16) = "--watch-interval="
            then
               declare
                  Raw : constant String :=
                    (if Arg'Length > 17
                     then Arg (Arg'First + 17 .. Arg'Last)
                     else "");
                  Val : Float;
               begin
                  if not Parse_Interval (Raw, Val) then
                     return Bad ("invalid watch interval: " & Raw);
                  end if;
                  Result.Interval_Seconds := Val;
               end;
               I := I + 1;
            elsif not End_Opts
              and then (Arg = "--ymin" or else Arg = "--ymax")
            then
               if I = Args'Last then
                  return Bad ("option requires an argument: " & Arg);
               end if;
               I := I + 1;
               declare
                  Raw : constant String := To_String (Args (I));
                  Val : Float;
               begin
                  if not Parse_Ms (Raw, Val) then
                     return Bad ("invalid " & Arg & " value: " & Raw);
                  end if;
                  if Arg = "--ymin" then
                     Result.Y_Min := Val;
                     Has_Y_Min := True;
                  else
                     if Val <= 0.0 then
                        return Bad ("--ymax must be greater than 0");
                     end if;
                     Result.Y_Max := Val;
                     Has_Y_Max := True;
                  end if;
               end;
               I := I + 1;
            elsif not End_Opts
              and then Arg'Length >= 7
              and then Arg (Arg'First .. Arg'First + 6) = "--ymin="
            then
               declare
                  Raw : constant String :=
                    (if Arg'Length > 7
                     then Arg (Arg'First + 7 .. Arg'Last)
                     else "");
                  Val : Float;
               begin
                  if not Parse_Ms (Raw, Val) then
                     return Bad ("invalid --ymin value: " & Raw);
                  end if;
                  Result.Y_Min := Val;
                  Has_Y_Min := True;
               end;
               I := I + 1;
            elsif not End_Opts
              and then Arg'Length >= 7
              and then Arg (Arg'First .. Arg'First + 6) = "--ymax="
            then
               declare
                  Raw : constant String :=
                    (if Arg'Length > 7
                     then Arg (Arg'First + 7 .. Arg'Last)
                     else "");
                  Val : Float;
               begin
                  if not Parse_Ms (Raw, Val) then
                     return Bad ("invalid --ymax value: " & Raw);
                  end if;
                  if Val <= 0.0 then
                     return Bad ("--ymax must be greater than 0");
                  end if;
                  Result.Y_Max := Val;
                  Has_Y_Max := True;
               end;
               I := I + 1;
            elsif not End_Opts
              and then Arg'Length > 0
              and then Arg (Arg'First) = '-'
            then
               return Bad ("unknown option: " & Arg);
            elsif Arg = "" then
               return Bad ("empty target");
            elsif Has_Host then
               return Bad ("unexpected argument: " & Arg);
            else
               Host := Args (I);
               Has_Host := True;
               I := I + 1;
            end if;
         end;
      end loop;
      if Has_Y_Min and then Has_Y_Max
        and then Result.Y_Min >= Result.Y_Max
      then
         return Bad ("--ymin must be less than --ymax");
      end if;
      Result.Action := Run;
      Result.Target := Host;
      return Result;
   end Parse;

   function Version_Text return String is
   begin
      return "tui-ping " & Version;
   end Version_Text;

   function Help_Text return String is
   begin
      return
        "Usage: tui-ping [OPTIONS] [HOST]" & Latin_1.LF &
        Latin_1.LF &
        "Live ping monitor: pings HOST and draws a braille latency" &
        " graph with running statistics." & Latin_1.LF &
        Latin_1.LF &
        "Arguments:" & Latin_1.LF &
        "  HOST                Host or address to ping (default:" &
        " 1.1.1.1)" & Latin_1.LF &
        Latin_1.LF &
        "Options:" & Latin_1.LF &
        "  -b, --buffer SEC    Seconds shown in the graph (default:" &
        " 30)" & Latin_1.LF &
        "  -n, --watch-interval SEC" &
        "  Ping interval in seconds (default: 0.2)" & Latin_1.LF &
        "  --ymin MS           Y-axis minimum in ms (default: 0)" &
        Latin_1.LF &
        "  --ymax MS           Y-axis maximum in ms (default:" &
        " auto)" & Latin_1.LF &
        "  -0                  Same as --ymin 0" & Latin_1.LF &
        "  -h, --help          Show this help and exit" & Latin_1.LF &
        "  -v, -V, --version   Show version and exit" & Latin_1.LF &
        "  --                  End of options; next argument is HOST" &
        Latin_1.LF &
        Latin_1.LF &
        "Keys:" & Latin_1.LF &
        "  q                   Quit" & Latin_1.LF &
        "  Ctrl-C              Quit" & Latin_1.LF &
        Latin_1.LF &
        "Arguments are processed left to right; the first help or" &
        " version option wins." & Latin_1.LF &
        Latin_1.LF &
        "Examples:" & Latin_1.LF &
        "  tui-ping" & Latin_1.LF &
        "  tui-ping example.com" & Latin_1.LF &
        "  tui-ping -- 192.0.2.10" & Latin_1.LF &
        "  tui-ping -b 60 example.com" & Latin_1.LF &
        "  tui-ping -n 0.5 example.com" & Latin_1.LF &
        "  tui-ping --ymin 10 --ymax 100 1.1.1.1" & Latin_1.LF &
        Latin_1.LF &
        "Exit status:" & Latin_1.LF &
        "  0  Success" & Latin_1.LF &
        "  1  Runtime failure (ping missing or failed to start)" &
        Latin_1.LF &
        "  2  Invalid command line arguments";
   end Help_Text;

end Ping_CLI;
