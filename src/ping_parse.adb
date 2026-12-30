with Ada.Strings.Fixed;

package body Ping_Parse is

   use Ada.Strings.Fixed;

   function Parse_Natural
     (S : String; Start : Positive; Value : out Natural) return Boolean;

   function Parse_Natural
     (S : String; Start : Positive; Value : out Natural) return Boolean
   is
      Digit : Natural;
      Acc   : Natural := 0;
      Seen  : Boolean := False;
   begin
      Value := 0;
      if Start > S'Last then
         return False;
      end if;
      for I in Start .. S'Last loop
         exit when S (I) not in '0' .. '9';
         Seen := True;
         Digit := Character'Pos (S (I)) - Character'Pos ('0');
         if Acc > (Natural'Last - Digit) / 10 then
            return False;
         end if;
         Acc := Acc * 10 + Digit;
      end loop;
      if not Seen then
         return False;
      end if;
      Value := Acc;
      return True;
   end Parse_Natural;

   function Parse_Time
     (S : String; Start : Positive; Value : out Float) return Boolean;

   function Parse_Time
     (S : String; Start : Positive; Value : out Float) return Boolean
   is
      Whole     : Natural := 0;
      I         : Natural := Start;
      Frac      : Float := 0.0;
      Scale     : Float := 0.1;
      Digit_Cnt : Natural := 0;
   begin
      Value := 0.0;
      if Start > S'Last then
         return False;
      end if;
      while I <= S'Last and then S (I) in '0' .. '9' loop
         declare
            D : constant Natural :=
              Character'Pos (S (I)) - Character'Pos ('0');
         begin
            if Whole > 1_000_000 then
               return False;
            end if;
            Whole := Whole * 10 + D;
            Digit_Cnt := Digit_Cnt + 1;
            I := I + 1;
         end;
      end loop;
      if I <= S'Last and then S (I) = '.' then
         I := I + 1;
         while I <= S'Last and then S (I) in '0' .. '9' loop
            Frac := Frac
              + Float (Character'Pos (S (I)) - Character'Pos ('0')) * Scale;
            Scale := Scale * 0.1;
            Digit_Cnt := Digit_Cnt + 1;
            I := I + 1;
         end loop;
      end if;
      if Digit_Cnt = 0 then
         return False;
      end if;
      --  The value must be followed by optional spaces and then either
      --  the unit "ms" or the end of the string.
      while I <= S'Last and then S (I) = ' ' loop
         I := I + 1;
      end loop;
      if I <= S'Last then
         if I + 1 > S'Last
           or else S (I .. I + 1) /= "ms"
         then
            return False;
         end if;
         I := I + 2;
         while I <= S'Last and then S (I) = ' ' loop
            I := I + 1;
         end loop;
         if I <= S'Last then
            return False;
         end if;
      end if;
      Value := Float (Whole) + Frac;
      return True;
   end Parse_Time;

   function Parse_Seq_After
     (S : String; Keyword : String; Value : out Natural) return Boolean;

   function Parse_Seq_After
     (S : String; Keyword : String; Value : out Natural) return Boolean
   is
      Pos : constant Natural := Index (S, Keyword);
   begin
      Value := 0;
      if Pos = 0 then
         return False;
      end if;
      declare
         I : Natural := Pos + Keyword'Length;
      begin
         while I <= S'Last
           and then (S (I) = ' ' or else S (I) = '=')
         loop
            I := I + 1;
         end loop;
         if I > S'Last then
            return False;
         end if;
         if not Parse_Natural (S, I, Value) then
            return False;
         end if;
         --  The digits must end at a separator, the '=' sign, or the end,
         --  so "icmp_seq=12abc" is not a sequence number.
         declare
            J : Natural := I;
         begin
            while J <= S'Last and then S (J) in '0' .. '9' loop
               J := J + 1;
            end loop;
            if J <= S'Last
              and then S (J) /= ' '
              and then S (J) /= '='
            then
               Value := 0;
               return False;
            end if;
         end;
         return True;
      end;
   end Parse_Seq_After;

   function Parse_Line (S : String; Found : out Boolean) return Sample is
      Result : Sample;
      Pos    : Natural;
   begin
      Found := False;
      if S'Length = 0 then
         return Result;
      end if;

      --  Timeout lines: macOS "Request timeout for icmp_seq 0" and Linux
      --  "no answer yet for icmp_seq=1".
      if Index (S, "timeout for icmp_seq") > 0
        or else Index (S, "no answer yet for icmp_seq") > 0
      then
         declare
            Seq : Natural;
         begin
            if Parse_Seq_After (S, "icmp_seq", Seq) then
               Found := True;
               return (Seq => Seq, Time_Ms => 0.0, Lost => True);
            end if;
         end;
         return Result;
      end if;

      --  Reply lines, common to macOS and Linux:
      --  64 bytes from HOST: icmp_seq=N ttl=N time=X.Y ms
      Pos := Index (S, "icmp_seq=");
      if Pos = 0 then
         return Result;
      end if;
      declare
         Seq : Natural;
         J   : Natural;
      begin
         if not Parse_Natural (S, Pos + 9, Seq) then
            return Result;
         end if;
         --  Require a separator after the sequence digits so a suffix such
         --  as "icmp_seq=12abc" is rejected.
         J := Pos + 9;
         while J <= S'Last and then S (J) in '0' .. '9' loop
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
         declare
            Ms : Float;
         begin
            if not Parse_Time (S, Pos + 5, Ms) then
               return Result;
            end if;
            Found := True;
            return (Seq => Seq, Time_Ms => Ms, Lost => False);
         end;
      end;
   end Parse_Line;

end Ping_Parse;
