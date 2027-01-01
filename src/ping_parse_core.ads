--  Ping_Parse_Core: SPARK_Mode On parsing core behind Ping_Parse.Parse_Line.
--  Functions return small records so no subprogram needs an out parameter.

with Ping_Parse;

package Ping_Parse_Core is

   pragma SPARK_Mode (On);

   use type Ping_Parse.Sample;

   Max_Line : constant := 1_000_000;

   type Nat_Result is record
      Value : Natural := 0;
      Ok    : Boolean := False;
   end record;

   type Float_Result is record
      Value : Float := 0.0;
      Ok    : Boolean := False;
   end record;

   type Parse_Result is record
      Value : Ping_Parse.Sample;
      Found : Boolean := False;
   end record;

   function Index (S : String; Pattern : String) return Natural with
     Pre => Pattern'Length >= 1
       and then S'Last <= Max_Line
       and then Pattern'Last <= Max_Line,
     Post => Index'Result = 0
       or else (Index'Result in S'Range
                and then Index'Result + Pattern'Length - 1 <= S'Last);

   function Parse_Natural
     (S : String; Start : Positive) return Nat_Result with
     Pre => S'Last <= Max_Line
       and then Start >= S'First
       and then Start <= S'Last + 1;

   function Parse_Time
     (S : String; Start : Positive) return Float_Result with
     Pre => S'Last <= Max_Line
       and then Start >= S'First
       and then Start <= S'Last + 1,
     Post => (if Parse_Time'Result.Ok then
                Parse_Time'Result.Value >= 0.0);

   function Parse_Seq_After
     (S : String; Keyword : String) return Nat_Result with
     Pre => S'Last <= Max_Line
       and then Keyword'Length >= 1
       and then Keyword'Last <= Max_Line;

   function Parse_Line_Core (S : String) return Parse_Result with
     Pre => S'Last <= Max_Line,
     Post =>
       (if Parse_Line_Core'Result.Found then
          (if Parse_Line_Core'Result.Value.Lost then
             Parse_Line_Core'Result.Value.Time_Ms = 0.0
           else
             Parse_Line_Core'Result.Value.Time_Ms >= 0.0)
        else
          Parse_Line_Core'Result.Value =
            (Seq => 0, Time_Ms => 0.0, Lost => False));

end Ping_Parse_Core;
