with AUnit.Assertions;
with Ping_Parse;

package body Test_Parse is
   use AUnit.Assertions;
   use Ping_Parse;

   overriding procedure Register_Tests (T : in out Test_Case) is
      use AUnit.Test_Cases.Registration;
   begin
      Register_Routine
        (T, Test_Mac_Reply'Access, "Parse macOS reply line");
      Register_Routine
        (T, Test_Linux_Reply'Access, "Parse Linux reply line");
      Register_Routine
        (T, Test_Mac_Timeout'Access, "Parse macOS timeout line");
      Register_Routine
        (T, Test_Linux_Timeout'Access, "Parse Linux timeout line");
      Register_Routine
        (T, Test_Garbage'Access, "Reject garbage lines");
      Register_Routine
        (T, Test_Time_Integer'Access, "Parse integer time unit");
      Register_Routine
        (T, Test_Time_Leading_Dot'Access, "Parse leading dot time");
      Register_Routine
        (T, Test_Reject_Bad_Time'Access, "Reject malformed time unit");
      Register_Routine
        (T, Test_Reject_Bad_Seq'Access, "Reject malformed sequence");
   end Register_Tests;

   overriding function Name (T : Test_Case) return AUnit.Message_String is
      pragma Unreferenced (T);
   begin
      return AUnit.Format ("Test_Parse");
   end Name;

   overriding function Location (T : Test_Case)
     return AUnit.Test_Info.Tested_Location
   is
      pragma Unreferenced (T);
   begin
      return (Tested_File => null, Tested_Line => -1,
              Tested_Column => -1, Tested_Name => null);
   end Location;

   procedure Test_Mac_Reply
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      Found : Boolean;
      S     : Sample;
   begin
      S := Parse_Line
        ("64 bytes from 1.1.1.1: icmp_seq=3 ttl=57 time=12.345 ms",
         Found);
      Assert (Found, "macOS reply must be recognized");
      Assert (S.Seq = 3, "sequence number must be 3");
      Assert (not S.Lost, "reply must not be marked lost");
      Assert (abs (S.Time_Ms - 12.345) < 0.001,
              "round-trip time must be 12.345 ms");
   end Test_Mac_Reply;

   procedure Test_Linux_Reply
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      Found : Boolean;
      S     : Sample;
   begin
      S := Parse_Line
        ("64 bytes from 8.8.8.8: icmp_seq=12 ttl=118 time=8.21 ms",
         Found);
      Assert (Found, "Linux reply must be recognized");
      Assert (S.Seq = 12, "sequence number must be 12");
      Assert (not S.Lost, "reply must not be marked lost");
      Assert (abs (S.Time_Ms - 8.21) < 0.001,
              "round-trip time must be 8.21 ms");

      S := Parse_Line
        ("64 bytes from 8.8.8.8: icmp_seq=13 ttl=118 time=0.032 ms",
         Found);
      Assert (Found, "sub-millisecond reply must be recognized");
      Assert (abs (S.Time_Ms - 0.032) < 0.0001,
              "round-trip time must be 0.032 ms");
   end Test_Linux_Reply;

   procedure Test_Mac_Timeout
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      Found : Boolean;
      S     : Sample;
   begin
      S := Parse_Line ("Request timeout for icmp_seq 4", Found);
      Assert (Found, "macOS timeout must be recognized");
      Assert (S.Lost, "timeout must be marked lost");
      Assert (S.Seq = 4, "timeout sequence number must be 4");
      Assert (S.Time_Ms = 0.0, "timeout has no latency");
   end Test_Mac_Timeout;

   procedure Test_Linux_Timeout
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      Found : Boolean;
      S     : Sample;
   begin
      S := Parse_Line ("no answer yet for icmp_seq=5", Found);
      Assert (Found, "Linux timeout must be recognized");
      Assert (S.Lost, "timeout must be marked lost");
      Assert (S.Seq = 5, "timeout sequence number must be 5");
   end Test_Linux_Timeout;

   procedure Test_Garbage
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);

      procedure Check_Reject (Line : String) is
         Found : Boolean;
         S     : constant Sample := Parse_Line (Line, Found);
      begin
         Assert (not Found, "must not match: " & Line);
         Assert (S = (Seq => 0, Time_Ms => 0.0, Lost => False),
                 "garbage returns default sample");
      end Check_Reject;
   begin
      Check_Reject ("");
      Check_Reject ("PING 1.1.1.1 (1.1.1.1): 56 data bytes");
      Check_Reject
        ("64 bytes from 1.1.1.1: icmp_seq=abc ttl=57 time=1.0 ms");
      Check_Reject
        ("64 bytes from 1.1.1.1: icmp_seq=1 ttl=57 time=fast ms");
   end Test_Garbage;

   procedure Test_Time_Integer
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      Found : Boolean;
      S     : Sample;
   begin
      S := Parse_Line
        ("64 bytes from 1.1.1.1: icmp_seq=7 ttl=57 time=12 ms", Found);
      Assert (Found, "integer time must be recognized");
      Assert (S.Seq = 7, "sequence number must be 7");
      Assert (abs (S.Time_Ms - 12.0) < 0.001,
              "round-trip time must be 12.0 ms");
   end Test_Time_Integer;

   procedure Test_Time_Leading_Dot
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      Found : Boolean;
      S     : Sample;
   begin
      S := Parse_Line
        ("64 bytes from 1.1.1.1: icmp_seq=8 ttl=57 time=.5 ms", Found);
      Assert (Found, "leading dot time must be recognized");
      Assert (abs (S.Time_Ms - 0.5) < 0.001,
              "round-trip time must be 0.5 ms");
   end Test_Time_Leading_Dot;

   procedure Test_Reject_Bad_Time
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      Found : Boolean;
      S     : Sample;
   begin
      S := Parse_Line
        ("64 bytes from 1.1.1.1: icmp_seq=1 ttl=57 time=12mal", Found);
      Assert (not Found, "time with malformed unit must be rejected");
      Assert (S = (Seq => 0, Time_Ms => 0.0, Lost => False),
              "rejection returns default sample");
   end Test_Reject_Bad_Time;

   procedure Test_Reject_Bad_Seq
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      Found : Boolean;
      S     : Sample;
   begin
      S := Parse_Line
        ("64 bytes from 1.1.1.1: icmp_seq=12abc ttl=57 time=1.0 ms",
         Found);
      Assert (not Found, "sequence with trailing letters must be rejected");
      Assert (S = (Seq => 0, Time_Ms => 0.0, Lost => False),
              "rejection returns default sample");
   end Test_Reject_Bad_Seq;
end Test_Parse;
