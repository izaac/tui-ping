package body Ping_Parse_Core is

   pragma SPARK_Mode (On);

   function Index (S : String; Pattern : String) return Natural is
      Plen : constant Natural := Pattern'Length;
   begin
      if S'Length < Plen then
         return 0;
      end if;
      for I in S'First .. S'Last - Plen + 1 loop
         declare
            Match : Boolean := True;
         begin
            for J in 0 .. Plen - 1 loop
               if S (I + J) /= Pattern (Pattern'First + J) then
                  Match := False;
                  exit;
               end if;
            end loop;
            if Match then
               return I;
            end if;
         end;
      end loop;
      return 0;
   end Index;

   function Parse_Natural
     (S : String; Start : Positive) return Nat_Result
   is
      Result : Nat_Result;
      Digit  : Natural;
      Acc    : Natural := 0;
      Seen   : Boolean := False;
   begin
      if Start > S'Last then
         return Result;
      end if;
      for I in Start .. S'Last loop
         exit when S (I) not in '0' .. '9';
         Seen := True;
         Digit := Character'Pos (S (I)) - Character'Pos ('0');
         if Acc > (Natural'Last - Digit) / 10 then
            return Result;
         end if;
         Acc := Acc * 10 + Digit;
      end loop;
      if not Seen then
         return Result;
      end if;
      Result.Value := Acc;
      Result.Ok := True;
      return Result;
   end Parse_Natural;

   function Parse_Time
     (S : String; Start : Positive) return Float_Result
   is
      Result    : Float_Result;
      Whole     : Natural := 0;
      I         : Natural := Start;
      Frac      : Float := 0.0;
      Scale     : Float := 0.1;
      Digit_Cnt : Natural := 0;
   begin
      if Start > S'Last then
         return Result;
      end if;
      while I <= S'Last and then S (I) in '0' .. '9' loop
         pragma Loop_Invariant (I >= S'First and then I <= S'Last + 1);
         pragma Loop_Invariant (Whole <= 10_000_009);
         pragma Loop_Invariant (Digit_Cnt <= I - Start);
         pragma Loop_Variant (Increases => I);
         declare
            D : constant Natural :=
              Character'Pos (S (I)) - Character'Pos ('0');
         begin
            if Whole > 1_000_000 then
               return Result;
            end if;
            Whole := Whole * 10 + D;
            Digit_Cnt := Digit_Cnt + 1;
            I := I + 1;
         end;
      end loop;
      if I <= S'Last and then S (I) = '.' then
         I := I + 1;
         while I <= S'Last and then S (I) in '0' .. '9' loop
            pragma Loop_Invariant (I >= S'First and then I <= S'Last + 1);
            pragma Loop_Invariant (Digit_Cnt <= I - Start);
            pragma Loop_Invariant (Frac >= 0.0 and then Frac <= 100.0);
            pragma Loop_Invariant (Scale >= 0.0 and then Scale <= 0.1);
            pragma Loop_Variant (Increases => I);
            Frac := Frac
              + Float (Character'Pos (S (I)) - Character'Pos ('0')) * Scale;
            if Frac > 100.0 then
               return Result;
            end if;
            Scale := Scale * 0.1;
            Digit_Cnt := Digit_Cnt + 1;
            I := I + 1;
         end loop;
      end if;
      if Digit_Cnt = 0 then
         return Result;
      end if;
      --  The value must be followed by optional spaces and then either
      --  the unit "ms" or the end of the string.
      while I <= S'Last and then S (I) = ' ' loop
         pragma Loop_Invariant (I >= S'First and then I <= S'Last + 1);
         pragma Loop_Variant (Increases => I);
         I := I + 1;
      end loop;
      if I <= S'Last then
         if I + 1 > S'Last
           or else S (I .. I + 1) /= "ms"
         then
            return Result;
         end if;
         I := I + 2;
         while I <= S'Last and then S (I) = ' ' loop
            pragma Loop_Invariant (I >= S'First and then I <= S'Last + 1);
            pragma Loop_Variant (Increases => I);
            I := I + 1;
         end loop;
         if I <= S'Last then
            return Result;
         end if;
      end if;
      declare
         Whole_F : constant Float := Float (Whole);
         Frac_F  : constant Float := Frac;
      begin
         pragma Assert (Whole_F in 0.0 .. 20_000_000.0);
         pragma Assert (Frac_F in 0.0 .. 100.0);
         Result.Value := Whole_F + Frac_F;
      end;
      Result.Ok := True;
      return Result;
   end Parse_Time;

   function Parse_Seq_After
     (S : String; Keyword : String) return Nat_Result
   is
      Result : Nat_Result;
      Pos    : constant Natural := Index (S, Keyword);
   begin
      if Pos = 0 then
         return Result;
      end if;
      declare
         I : Natural := Pos + Keyword'Length;
      begin
         while I <= S'Last
           and then (S (I) = ' ' or else S (I) = '=')
         loop
            pragma Loop_Invariant (I >= S'First and then I <= S'Last + 1);
            pragma Loop_Variant (Increases => I);
            I := I + 1;
         end loop;
         if I > S'Last then
            return Result;
         end if;
         declare
            Num : constant Nat_Result := Parse_Natural (S, I);
         begin
            if not Num.Ok then
               return Result;
            end if;
            Result.Value := Num.Value;
         end;
         --  The digits must end at a separator, the '=' sign, or the end,
         --  so "icmp_seq=12abc" is not a sequence number.
         declare
            J : Natural := I;
         begin
            while J <= S'Last and then S (J) in '0' .. '9' loop
               pragma Loop_Invariant (J >= S'First and then J <= S'Last + 1);
               pragma Loop_Variant (Increases => J);
               J := J + 1;
            end loop;
            if J <= S'Last
              and then S (J) /= ' '
              and then S (J) /= '='
            then
               return Result;
            end if;
         end;
         Result.Ok := True;
         return Result;
      end;
   end Parse_Seq_After;

   function Parse_Line_Core (S : String) return Parse_Result is
      Result : Parse_Result;
      Pos    : Natural;
      Seq    : Nat_Result;
      Time   : Float_Result;
      J      : Natural;
   begin
      if S'Length = 0 then
         return Result;
      end if;

      --  Timeout lines: macOS "Request timeout for icmp_seq 0" and Linux
      --  "no answer yet for icmp_seq=1".
      if Index (S, "timeout for icmp_seq") > 0
        or else Index (S, "no answer yet for icmp_seq") > 0
      then
         Seq := Parse_Seq_After (S, "icmp_seq");
         if Seq.Ok then
            Result.Found := True;
            Result.Value := (Seq => Seq.Value, Time_Ms => 0.0, Lost => True);
         end if;
         return Result;
      end if;

      --  Reply lines, common to macOS and Linux:
      --  64 bytes from HOST: icmp_seq=N ttl=N time=X.Y ms
      Pos := Index (S, "icmp_seq=");
      if Pos = 0 then
         return Result;
      end if;
      Seq := Parse_Natural (S, Pos + 9);
      if not Seq.Ok then
         return Result;
      end if;
      --  Require a separator after the sequence digits so a suffix such
      --  as "icmp_seq=12abc" is rejected.
      J := Pos + 9;
      while J <= S'Last and then S (J) in '0' .. '9' loop
         pragma Loop_Invariant (J >= S'First and then J <= S'Last + 1);
         pragma Loop_Variant (Increases => J);
         J := J + 1;
      end loop;
      if J <= S'Last
        and then S (J) /= ' '
        and then S (J) /= '='
      then
         return Result;
      end if;

      Pos := Index (S, "time=");
      if Pos = 0 then
         return Result;
      end if;
      Time := Parse_Time (S, Pos + 5);
      if not Time.Ok then
         return Result;
      end if;
      Result.Found := True;
      Result.Value :=
        (Seq => Seq.Value, Time_Ms => Time.Value, Lost => False);
      return Result;
   end Parse_Line_Core;

end Ping_Parse_Core;
